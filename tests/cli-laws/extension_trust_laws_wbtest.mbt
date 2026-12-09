///|
/// The four files that can set a key of a declaration, in the order of the search.
let trust_files : Array[String] = [
  "/etc/mission-control/mission-control.toml", "/home/ana/.config/mission-control/mission-control.toml",
  "/w/mission-control.toml", "/w/mission-control.local.toml",
]

///|
/// The keys of a declaration, each with a valid value.
let trust_keys : Array[(String, String)] = [
  ("file", "\"modules/team-notes.wasm\""),
  (
    "sha256", "\"9f2c0000000000000000000000000000000000000000000000000000000000aa\"",
  ),
  ("memory_mib", "128"),
  ("instructions", "1000000"),
  ("deadline_ms", "5000"),
  ("total_ms", "60000"),
]

///|
/// For each key of the declaration of `team-notes`, the files that set it. Bit 0 is the
/// system file, bit 1 the user file, bit 2 the project file and bit 3 the local override
/// file. One file or more sets the key `file`, so each case declares the extension.
#derive(Debug)
priv struct TrustCase {
  setters : Array[Int32]
}

///|
/// A case from one number for each key and one more number. When the last number is even,
/// only the files of the machine set a key, so half of the cases are trusted declarations.
fn TrustCase::of_numbers(numbers : Array[UInt32]) -> TrustCase {
  let machine_only = numbers.get(trust_keys.length()).unwrap_or(0) % 2 == 0
  let setters = trust_keys.mapi((index, _) => {
    let setter = numbers
      .get(index)
      .map(n => (n % 16).reinterpret_as_int())
      .unwrap_or(0)
    if machine_only {
      setter & 0b0011
    } else {
      setter
    }
  })
  if setters[0] == 0 {
    setters[0] = 2
  }
  { setters, }
}

///|
impl @quickcheck.Arbitrary for TrustCase with fn arbitrary(size, state) {
  let numbers : Array[UInt32] = []
  for _ in 0..<=trust_keys.length() {
    numbers.push(@quickcheck.Arbitrary::arbitrary(size, state))
  }
  TrustCase::of_numbers(numbers)
}

///|
impl @shrink.Shrink for TrustCase with fn shrink(self) {
  // The last number is odd, so a shrunk case keeps each file that it has.
  @shrink.Shrink::shrink(self.setters.map(n => n.reinterpret_as_uint())).map(numbers => {
    TrustCase::of_numbers([..numbers, 1])
  })
}

///|
/// The text of each file of the case.
fn TrustCase::disk(self : TrustCase) -> Map[String, String] {
  let disk : Map[String, String] = Map([])
  for file_index, file in trust_files {
    let lines = []
    for key_index, key in trust_keys {
      if ((self.setters[key_index] >> file_index) & 1) == 1 {
        lines.push("\{key.0} = \{key.1}")
      }
    }
    if !lines.is_empty() {
      disk[file] = "[kb.extensions.team-notes]\n" + lines.join("\n") + "\n"
    }
  }
  // The local override file is next to a project file.
  if disk.contains(trust_files[3]) && !disk.contains(trust_files[2]) {
    disk[trust_files[2]] = "[kb]\ndisable = [\"link-broken\"]\n"
  }
  disk
}

///|
/// True when a file of the project sets one or more keys of the declaration.
fn TrustCase::project_sets_a_key(self : TrustCase) -> Bool {
  self.setters.iter().any(setter => (setter & 0b1100) != 0)
}

///|
/// Loads a configuration, with each file request answered from `disk`.
fn load_sync(
  builder : @config.ConfigBuilder,
  disk : Map[String, String],
) -> @config.Config raise {
  let mut tree = @config.FileTree::new()
  for _ in 0..<64 {
    match @config.load(builder, tree) {
      Done(config) => return config
      Need(requests) =>
        for request in requests {
          tree = match request {
            ReadFile(path) =>
              match disk.get(path.to_string()) {
                Some(text) => tree.with_file(path, text)
                None => tree.with_missing(path)
              }
            ListDir(dir) => {
              let prefix = if dir.to_string() == "/" {
                "/"
              } else {
                dir.to_string() + "/"
              }
              let entries : Array[@config.DirEntry] = []
              for text, _ in disk {
                guard text.has_prefix(prefix) else { continue }
                let rest = text[prefix.length():].to_owned()
                let entry : @config.DirEntry = match rest.find("/") {
                  Some(at) => { name: rest[:at].to_owned(), kind: Directory, }
                  None => { name: rest, kind: File, }
                }
                if !entries.contains(entry) {
                  entries.push(entry)
                }
              }
              tree.with_listing(dir, entries)
            }
          }
        }
    }
  }
  fail("the search for the configuration files did not end")
}

///|
/// The trust that the command gives the declaration of the case.
fn TrustCase::trust(self : TrustCase) -> @settings.DeclarationTrust raise {
  let place = @settings.SearchPlace(
    env_vars=Map([("HOME", "/home/ana")]),
    platform=Some(Linux),
  ).in_folder("/w")
  let disk = self.disk()
  let own = load_sync(place.own_files(), disk)
  let config = load_sync(place.all_files(), disk)
  let (settings, problems) = @settings.kb_settings_of_config(config)
  guard problems.is_empty() else {
    fail("the case has a wrong setting: \{problems[0].message}")
  }
  let declared = @settings.declared_extensions(
    config,
    settings,
    machine_files=@settings.machine_files(own),
  )
  guard declared is [extension] else {
    fail("the case declares \{declared.length()} extensions")
  }
  extension.trust
}

///|
test "law: a declaration with a key from a project file or a local override file is never trusted" {
  @expect.for_all(
    (case : TrustCase) => {
      let expected : @settings.DeclarationTrust = if case.project_sets_a_key() {
        OfProject
      } else {
        Trusted
      }
      @expect.expect(case.trust(), label=@debug.to_string(case)).to_equal(
        expected,
      )
    },
    count=300,
    max_size=40,
    max_shrinks=200,
    seed=0xe106_0504UL,
  )
}

///|
test "the cases of the law have trusted declarations and declarations of a project" {
  let trusted = TrustCase::of_numbers([3, 1, 2, 0, 3, 1, 0])
  assert_eq(trusted.project_sets_a_key(), false)
  assert_eq(trusted.trust(), Trusted)
  // The same case with one limit from the local override file.
  let of_project = TrustCase::of_numbers([3, 1, 8, 0, 3, 1, 1])
  assert_eq(of_project.project_sets_a_key(), true)
  assert_eq(of_project.trust(), OfProject)
}

///|
/// A list of places that set the keys of a declaration.
#derive(Debug)
priv struct PlacesCase {
  places : Array[@settings.KeyPlace]
}

///|
fn place_of_number(number : UInt32) -> @settings.KeyPlace {
  match number % 5 {
    0 => SystemFile
    1 => UserFile
    2 => ProjectFile
    3 => LocalOverrideFile
    _ => OtherPlace
  }
}

///|
impl @quickcheck.Arbitrary for PlacesCase with fn arbitrary(size, state) {
  let numbers : Array[UInt32] = @quickcheck.Arbitrary::arbitrary(size, state)
  { places: numbers.map(place_of_number), }
}

///|
impl @shrink.Shrink for PlacesCase with fn shrink(self) {
  // A shorter list of the same places.
  Iter::singleton(self.places.length())
  .filter(length => length > 0)
  .flat_map(length => {
    (0)
    .until(length)
    .map(drop => {
      let places = self.places.copy()
      places.remove(drop) |> ignore
      { places, }
    })
  })
}

///|
test "law: a declaration is trusted exactly when it has a place and each place is of the machine" {
  @expect.for_all(
    (case : PlacesCase) => {
      let expected : @settings.DeclarationTrust = if !case.places.is_empty() &&
        case.places.iter().all(place => place is (SystemFile | UserFile)) {
        Trusted
      } else {
        OfProject
      }
      @expect.expect(
        @settings.declaration_trust(case.places),
        label=@debug.to_string(case),
      ).to_equal(expected)
    },
    count=300,
    max_size=12,
    max_shrinks=100,
    seed=0xe106_0505UL,
  )
}

///|
test "law: one more place that is not of the machine makes a trusted declaration a declaration of a project" {
  @expect.for_all(
    (pair : (PlacesCase, UInt32)) => {
      let (case, number) = pair
      let added = place_of_number(number % 3 + 2)
      let places = [..case.places, added]
      @expect.expect(
        @settings.declaration_trust(places),
        label=@debug.to_string(places),
      ).to_equal(OfProject)
    },
    count=300,
    max_size=12,
    max_shrinks=100,
    seed=0xe106_0506UL,
  )
}
