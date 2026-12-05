///|
/// A sequence of operations on a project list. Each number is a choice, so each
/// sequence is valid, and shrinking keeps it valid.
#derive(Debug)
priv struct ListCase {
  /// The kind of the operation, and the folder or the project that it uses.
  choices : ReadOnlyArray[(UInt32, UInt32)]
}

///|
let max_operations : Int32 = 20

///|
impl @quickcheck.Arbitrary for ListCase with fn arbitrary(size, state) {
  let choices : Array[(UInt32, UInt32)] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { choices: ReadOnlyArray::from_iter(choices.iter().take(max_operations)), }
}

///|
impl @shrink.Shrink for ListCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(choices => { choices, })
}

///|
let platforms : ReadOnlyArray[@core.Platform] = [Windows, MacOs, Linux]

///|
/// A path, and the number of the folder that it names.
priv struct Spelling {
  text : String
  /// Two paths are one folder when they have the same number. The numbers are
  /// written by hand, so the laws do not use the comparison that they test.
  folder : Int32
}

///|
/// Paths of a few folders, with each folder in one or more forms. The case of
/// letters tells two folders apart on Linux and macOS, and not on Windows.
fn spellings(platform : @core.Platform) -> ReadOnlyArray[Spelling] {
  match platform {
    Windows =>
      [
        { text: "C:\\code\\Docs", folder: 0, },
        { text: "c:/code/docs/", folder: 0, },
        { text: "\\\\?\\C:\\CODE\\x\\..\\docs", folder: 0, },
        { text: "D:\\code\\docs", folder: 1, },
        { text: "C:\\code\\docs-old", folder: 2, },
        { text: "\\\\server\\share\\docs", folder: 3, },
        { text: "//SERVER/share/Docs/", folder: 3, },
        { text: "\\\\server\\other\\docs", folder: 4, },
        { text: "C:\\", folder: 5, },
        { text: "C:\\目標 🌙", folder: 6, },
      ]
    MacOs | Linux =>
      [
        { text: "/code/Docs", folder: 0, },
        { text: "//code/./Docs/", folder: 0, },
        { text: "/code/x/../Docs", folder: 0, },
        { text: "/code/docs", folder: 1, },
        { text: "/code/docs/", folder: 1, },
        { text: "/Code/docs", folder: 2, },
        { text: "/code/docs-old", folder: 3, },
        { text: "/", folder: 4, },
        { text: "/目標 🌙", folder: 5, },
        { text: "/quote \" and \\ and\nline", folder: 6, },
      ]
  }
}

///|
fn pick(choice : UInt32, length : Int32) -> Int32 {
  (choice % length.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// The result after one operation, with a model of the list.
priv struct Step {
  list : @core.ProjectList
  /// The folder numbers that must be in the list, in the order of adding.
  folders : ReadOnlyArray[Int32]
  /// The folder number of each ID in `issued`, at the same index.
  issued_folders : ReadOnlyArray[Int32]
  /// The ID of each project that was added, in the order of adding.
  issued : ReadOnlyArray[@app.ProjectId]
  /// The same IDs without the removed projects.
  kept : ReadOnlyArray[@app.ProjectId]
}

///|
/// Adds a folder, or opens or removes a project that was added before. The
/// project can be removed already. The list then stays as it is.
fn Step::next(
  self : Step,
  platform : @core.Platform,
  choice : (UInt32, UInt32),
  now : @app.UnixMillis,
) -> Step raise {
  let (kind, value) = choice
  match (pick(kind, 4), self.issued.length()) {
    (2, issued) if issued > 0 => {
      let (list, _) = self.list.open(self.issued[pick(value, issued)], now) catch {
        UnknownProject(_) => return self
      }
      { ..self, list, }
    }
    (3, issued) if issued > 0 => {
      let index = pick(value, issued)
      let id = self.issued[index]
      let folder = self.issued_folders[index]
      // An ID that was removed before must not remove the folder again.
      let folders = if self.kept.contains(id) {
        self.folders.filter(other => other != folder)
      } else {
        self.folders
      }
      let kept = self.kept.filter(other => other != id)
      let (list, _) = self.list.remove(id) catch {
        UnknownProject(_) => return { ..self, folders, kept, }
      }
      { ..self, list, folders, kept, }
    }
    _ => {
      let choices = spellings(platform)
      let { text, folder, } = choices[pick(value, choices.length())]
      let path = @core.FolderPath::FolderPath(text, platform)
      let folders = if self.folders.contains(folder) {
        self.folders
      } else {
        ReadOnlyArray::from_array([..self.folders, folder])
      }
      match self.list.add(path, now) {
        (list, _, AlreadyListed) => { ..self, list, folders, }
        (list, entry, New) =>
          {
            list,
            folders,
            issued_folders: ReadOnlyArray::from_array(
              [..self.issued_folders, folder],
            ),
            issued: ReadOnlyArray::from_array([..self.issued, entry.id]),
            kept: ReadOnlyArray::from_array([..self.kept, entry.id]),
          }
      }
    }
  }
}

///|
/// The folder number of each entry, in the order of the list.
fn Step::listed_folders(self : Step) -> ReadOnlyArray[Int32] {
  self.list
  .entries()
  .filter_map(entry => {
    self.issued.search(entry.id).map(index => self.issued_folders[index])
  })
}

///|
/// The result after each operation of the sequence, the empty list first.
fn ListCase::steps(
  self : ListCase,
  platform : @core.Platform,
) -> Array[Step] raise {
  let mut step : Step = {
    list: @core.ProjectList::empty(),
    folders: [],
    issued_folders: [],
    issued: [],
    kept: [],
  }
  let steps = [step]
  for i, choice in self.choices {
    step = step.next(
      platform,
      choice,
      @app.UnixMillis::UnixMillis(1764720000000L + i.to_int64()),
    )
    steps.push(step)
  }
  steps
}

///|
/// Checks a rule after each operation, on each platform.
fn for_all_lists(
  rule : (@expect.Scope, Step, @core.Platform, String) -> Unit raise,
  seed~ : UInt64,
) -> Unit raise {
  @expect.for_all(
    (input : ListCase) => {
      @expect.expect_all(s => {
        for platform in platforms {
          for i, step in input.steps(platform) {
            rule(s, step, platform, "\{i} operations on \{name(platform)}")
          }
        }
      })
    },
    count=200,
    max_size=20,
    max_shrinks=200,
    seed~,
  )
}

///|
fn name(platform : @core.Platform) -> String {
  match platform {
    Windows => "Windows"
    MacOs => "macOS"
    Linux => "Linux"
  }
}

///|
/// The model has each added folder one time, by its number. So a folder that is
/// in the list two times, and two folders that became one entry, both fail.
test "law: each added folder has exactly one entry" {
  for_all_lists(
    (s, step, _, label) => {
      s.expect(step.listed_folders(), label~).to_equal(step.folders)
    },
    seed=4001,
  )
}

///|
test "law: deterministic URN IDs match the same folder and separate distinct folders" {
  for_all_lists(
    (s, step, _, label) => {
      for i, id in step.issued {
        let folder = step.issued_folders[i]
        for j in (i + 1)..<step.issued.length() {
          let same_folder = step.issued_folders[j] == folder
          s
          .expect(
            step.issued[j] == id,
            label="\{label}: ID \{id.to_string()} vs \{step.issued[j].to_string()}",
          )
          .to_equal(same_folder)
        }
      }
    },
    seed=4002,
  )
}

///|
test "law: the order is the order of adding" {
  for_all_lists(
    (s, step, _, label) => {
      s
      .expect(step.list.entries().map(entry => entry.id), label~)
      .to_equal(step.kept)
    },
    seed=4003,
  )
}

///|
test "law: the file gives the same list" {
  for_all_lists(
    (s, step, platform, label) => {
      let text = step.list.to_file_text()
      s
      .expect(
        @core.ProjectList::of_file_text(text, platform),
        label="\{label}: \{text}",
      )
      .to_equal(step.list)
    },
    seed=4004,
  )
}
