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
/// Paths of a few folders. Some of them are one folder in two forms, so that
/// a sequence adds a listed folder again.
fn folder_texts(platform : @core.Platform) -> ReadOnlyArray[String] {
  match platform {
    Windows =>
      [
        "C:\\code\\research", "c:/Code/Research/", "\\\\?\\C:\\code\\x\\..\\research",
        "C:\\work\\docs", "D:\\work\\docs", "\\\\server\\share\\docs", "//SERVER/share/Docs/",
        "C:\\", "C:\\目標 🌙",
      ]
    MacOs | Linux =>
      [
        "/code/research", "//code/./research/", "/code/x/../research", "/work/docs",
        "/Work/Docs", "/home/docs", "/", "/目標 🌙", "/quote \" and \\ and\nline",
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
      let id = self.issued[pick(value, issued)]
      let kept = self.kept.filter(other => other != id)
      let (list, _) = self.list.remove(id) catch {
        UnknownProject(_) => return { ..self, kept, }
      }
      { ..self, list, kept, }
    }
    _ => {
      let texts = folder_texts(platform)
      let folder = @core.FolderPath::FolderPath(
        texts[pick(value, texts.length())],
        platform,
      )
      match self.list.add(folder, now) {
        (list, _, AlreadyListed) => { ..self, list, }
        (list, entry, New) =>
          {
            list,
            issued: ReadOnlyArray::from_array([..self.issued, entry.id]),
            kept: ReadOnlyArray::from_array([..self.kept, entry.id]),
          }
      }
    }
  }
}

///|
/// The result after each operation of the sequence, the empty list first.
fn ListCase::steps(
  self : ListCase,
  platform : @core.Platform,
) -> Array[Step] raise {
  let mut step : Step = {
    list: @core.ProjectList::empty(),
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
test "law: no two entries are the same folder" {
  for_all_lists(
    (s, step, _, label) => {
      let entries = step.list.entries()
      for i, entry in entries {
        for other in entries.iter().drop(i + 1) {
          s
          .expect(
            entry.folder.same_folder(other.folder),
            label="\{label}: \{entry.folder.to_string()} and \{other.folder.to_string()}",
          )
          .to_equal(false)
        }
      }
    },
    seed=4001,
  )
}

///|
test "law: an ID is for one project only" {
  for_all_lists(
    (s, step, _, label) => {
      for i, id in step.issued {
        s
        .expect(
          step.issued.iter().drop(i + 1).contains(id),
          label="\{label}: ID \{id.to_int()} again",
        )
        .to_equal(false)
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
