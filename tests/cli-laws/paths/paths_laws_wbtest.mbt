///|
/// Generation choices for a run of a `kb` command and one path of the machine:
/// the platform, the working folder and the path. Each value that it renders is
/// a valid path of the platform, and shrinking the choices keeps it valid.
#derive(Debug)
priv struct PathCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for PathCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size + 8, state), }
}

///|
impl @shrink.Shrink for PathCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(choices => { choices, })
}

///|
fn PathCase::pick(self : PathCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
/// Names that each platform keeps as they are: no separator, and no dot or
/// space at the end.
let law_names : Array[String] = [
  "docs", "Docs", "a b", "café", "目標", ".t3", "x.md", "release-1.4", "kb",
]

///|
let law_platforms : Array[@core.Platform] = [Linux, MacOs, Windows]

///|
fn PathCase::platform(self : PathCase) -> @core.Platform {
  law_platforms[self.pick(0, law_platforms.length())]
}

///|
/// The names of a folder, from the choices at `start`.
fn PathCase::names(self : PathCase, start : Int32) -> Array[String] {
  let n = self.pick(start, 4)
  Array::makei(n, i => law_names[self.pick(start + 1 + i, law_names.length())])
}

///|
/// The root of a path of the platform: `/`, or a drive.
fn PathCase::root(self : PathCase, i : Int32) -> String {
  match self.platform() {
    Windows => ["C:\\", "D:\\", "c:/"][self.pick(i, 3)]
    Linux | MacOs => "/"
  }
}

///|
fn folder(
  root : String,
  names : Array[String],
  platform : @core.Platform,
) -> @core.FolderPath {
  let separator = if platform is Windows { "\\" } else { "/" }
  @core.FolderPath(root + names.join(separator), platform) catch {
    _ => panic()
  }
}

///|
/// The working folder of the run.
fn PathCase::working(self : PathCase) -> @core.FolderPath {
  folder(self.root(1), self.names(2), self.platform())
}

///|
/// A path of the machine: below the working folder, or anywhere.
fn PathCase::path(self : PathCase) -> @core.FolderPath {
  let platform = self.platform()
  if self.pick(7, 2) == 0 {
    let working = self.working()
    folder(
      working.to_string() + (if platform is Windows { "\\" } else { "/" }),
      self.names(8),
      platform,
    )
  } else {
    folder(self.root(13), self.names(14), platform)
  }
}

///|
fn PathCase::run(self : PathCase) -> @paths.RunPaths {
  @paths.RunPaths(self.working().to_string(), self.platform()) catch {
    _ => panic()
  }
}

///|
fn same(a : @core.FolderPath, b : @core.FolderPath) -> Bool {
  a.same_folder(b)
}

///|
test "law: a path and its store path map both ways" {
  @expect.for_all(
    (input : PathCase) => {
      let run = input.run()
      let path = input.path()
      @expect.expect_all(s => {
        let dir = run.store_dir(path) catch { _ => panic() }
        s.expect(run.folder_of(dir), label=path.to_string()).to_equal(path)
        s
        .expect(run.store_dir(run.folder_of(dir)), label=dir.to_string())
        .to_equal(dir)
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=1206,
  )
}

///|
test "law: the text form and the JSONL form read back to the path" {
  @expect.for_all(
    (input : PathCase) => {
      let run = input.run()
      let path = input.path()
      @expect.expect_all(s => {
        let shown = run.shown(path)
        let written = run.written(path)
        s
        .expect(same(run.resolve(shown), path), label="shown \{shown}")
        .to_equal(true)
        s
        .expect(same(run.resolve(written), path), label="written \{written}")
        .to_equal(true)
        // The JSONL form has `/` between names on each platform.
        s.expect(written.contains("\\"), label=written).to_equal(false)
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=1207,
  )
}

///|
test "law: a committed path reads the same with `\\` and with `/`" {
  @expect.for_all(
    (input : PathCase) => {
      let run = input.run()
      let base = input.working()
      let names = input.names(20)
      @expect.expect_all(s => {
        guard !names.is_empty() else { return }
        let slash = run.resolve_in_file(names.join("/"), base) catch {
          _ => panic()
        }
        let backslash = run.resolve_in_file(names.join("\\"), base) catch {
          _ => panic()
        }
        s.expect(backslash, label=names.join("/")).to_equal(slash)
        s.expect(base.contains(slash), label=slash.to_string()).to_equal(true)
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=1208,
  )
}

///|
test "law: a path of the command line with `\\` in a name is refused on Linux and macOS" {
  @expect.for_all(
    (input : PathCase) => {
      let run = input.run()
      let names = input.names(20)
      @expect.expect_all(s => {
        guard !(input.platform() is Windows) && names.length() >= 2 else {
          return
        }
        let text = names.join("\\")
        let refused = try {
          ignore(run.resolve(text))
          None
        } catch {
          e => Some(e)
        }
        s.expect(refused, label=text).to_equal(Some(BackslashInName(text)))
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=1209,
  )
}

///|
test "law: Windows reads a name without its dots and spaces at the end" {
  @expect.for_all(
    (input : PathCase) => {
      let run = input.run()
      let names = input.names(20)
      @expect.expect_all(s => {
        guard input.platform() is Windows && !names.is_empty() else { return }
        let ends = [".", " ", "..", ". ", " ."]
        let padded = names.mapi((i, name) => {
          name + ends[input.pick(24 + i, ends.length())]
        })
        let plain = run.resolve(names.join("\\")) catch { _ => panic() }
        let read = run.resolve(padded.join("\\")) catch { _ => panic() }
        s.expect(read, label=padded.join("\\")).to_equal(plain)
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=1210,
  )
}

///|
test "law: each label of a bundle reads back to its folder" {
  @expect.for_all(
    (input : PathCase) => {
      let run = input.run()
      let root = input.path()
      @expect.expect_all(s => {
        let label = run.label(root)
        let (near, far) = run.label_folders(label)
        let below = run.working().contains(root)
        if below {
          s.expect(same(near, root), label~).to_equal(true)
        } else {
          s.expect(far.map(f => same(f, root)), label~).to_equal(Some(true))
        }
        // A label has no `:`.
        s.expect(label.contains(":"), label~).to_equal(false)
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=1211,
  )
}
