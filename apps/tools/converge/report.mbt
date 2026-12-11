///|
/// The folder of one OpenSpec change, such as `openspec/changes/add-widget`
/// or `openspec/changes/archive/2026-01-01-add-widget`. Only
/// `change_folders` makes one, from the paths of the commits.
#derive(Eq, Debug)
pub struct ChangeFolder {
  priv path : String
  priv name : String
}

///|
/// The folder of the change of a requirement file, or `None` when the file is
/// not in the folder of a change, or when the folder name itself is not UTF-8.
/// A change in `openspec/changes/archive/` keeps its folder there.
fn RepoFile::change_folder(self : RepoFile) -> ChangeFolder? {
  match self.segments[:] {
    [Utf8("openspec"), Utf8("changes"), Utf8("archive"), Utf8(name), _, ..] if !name.is_empty() =>
      Some({ path: "openspec/changes/archive/\{name}", name, })
    [Utf8("openspec"), Utf8("changes"), Utf8("archive"), ..] => None
    [Utf8("openspec"), Utf8("changes"), Utf8(name), _, ..] if !name.is_empty() =>
      Some({ path: "openspec/changes/\{name}", name, })
    _ => None
  }
}

///|
/// The path of the folder in the repository.
pub fn ChangeFolder::path(self : ChangeFolder) -> String {
  self.path
}

///|
/// The name of the change: the last name of its folder.
pub fn ChangeFolder::name(self : ChangeFolder) -> String {
  self.name
}

///|
/// The path of the `tasks.md` file of the change in the repository.
pub fn ChangeFolder::tasks_file(self : ChangeFolder) -> String {
  "\{self.path}/tasks.md"
}

///|
/// The folders of the changes that the commits change, in the order of their
/// paths.
pub fn change_folders(commits : ArrayView[Commit]) -> Array[ChangeFolder] {
  let folders : Array[ChangeFolder] = []
  for commit in commits {
    for change in commit.changes {
      guard change.path.change_folder() is Some(folder) else { continue }
      if !folders.contains(folder) {
        folders.push(folder)
      }
    }
  }
  // `String::compare` puts a shorter text first, not the first name.
  folders.sort_by((a, b) => a.path.lexical_compare(b.path))
  folders
}

///|
/// The ticked and the open tasks of one change.
#derive(Eq, Debug)
pub struct TaskCount {
  folder : ChangeFolder
  ticked : Int32
  open : Int32
}

///|
/// Counts the task lines of the `tasks.md` text of the change in `folder`:
/// `- [x]` and `- [X]` are ticked, `- [ ]` is open.
pub fn TaskCount::of(folder : ChangeFolder, text : String) -> TaskCount {
  let mut ticked = 0
  let mut open = 0
  for line in text.split("\n") {
    let line = line.trim()
    if line.has_prefix("- [x]") || line.has_prefix("- [X]") {
      ticked += 1
    } else if line.has_prefix("- [ ]") {
      open += 1
    }
  }
  { folder, ticked, open, }
}

///|
/// The name of the change.
pub fn TaskCount::change(self : TaskCount) -> String {
  self.folder.name
}

///|
/// The facts of a branch.
#derive(Eq, Debug)
pub struct Report {
  commits : Int32
  requirement_lines : Int32
  delivery_lines : Int32
  commits_since_delivery : Int32
  requirement_lines_since_delivery : Int32
  tasks : ReadOnlyArray[TaskCount]
}

///|
/// Makes the report from the commits, newest first, and the task counts.
/// The report puts the task counts in the order of the paths of their
/// changes.
pub fn Report::Report(
  commits : ArrayView[Commit],
  tasks : Array[TaskCount],
) -> Report {
  let mut commits_since_delivery = 0
  let mut requirement_lines_since_delivery = 0
  for commit in commits {
    if commit.delivers() {
      break
    }
    commits_since_delivery += 1
    requirement_lines_since_delivery += commit.added(Requirement)
  }
  let tasks = tasks.copy()
  tasks.sort_by((a, b) => a.folder.path.lexical_compare(b.folder.path))
  {
    commits: commits.length(),
    requirement_lines: commits
    .iter()
    .fold(init=0, (sum, commit) => sum + commit.added(Requirement)),
    delivery_lines: commits
    .iter()
    .fold(init=0, (sum, commit) => sum + commit.added(Delivery)),
    commits_since_delivery,
    requirement_lines_since_delivery,
    tasks: ReadOnlyArray::from_array(tasks),
  }
}

///|
/// A budget that the branch exceeds.
#derive(Eq, Debug)
pub enum Exceeded {
  /// The requirement lines after the last delivery commit, and the line
  /// budget.
  LineBudget(lines~ : Int32, budget~ : Budget)
  /// The commits after the last delivery commit, and the commit budget.
  CommitBudget(commits~ : Int32, budget~ : Budget)
}

///|
/// The line of the exceeded budget, for a person.
pub fn Exceeded::describe(self : Exceeded) -> String {
  match self {
    LineBudget(lines~, budget~) =>
      "line budget exceeded: \{lines} requirement lines after the last delivery commit, budget \{budget.value}"
    CommitBudget(commits~, budget~) =>
      "commit budget exceeded: \{commits} commits after the last delivery commit, budget \{budget.value}"
  }
}

///|
/// The budgets of `options` that the report exceeds: `LineBudget` before
/// `CommitBudget`, each at most one time.
pub fn Report::exceeded(self : Report, options : Options) -> Array[Exceeded] {
  let exceeded = []
  if self.requirement_lines_since_delivery > options.max_lines.value {
    exceeded.push(
      LineBudget(
        lines=self.requirement_lines_since_delivery,
        budget=options.max_lines,
      ),
    )
  }
  if self.commits_since_delivery > options.max_commits.value {
    exceeded.push(
      CommitBudget(
        commits=self.commits_since_delivery,
        budget=options.max_commits,
      ),
    )
  }
  exceeded
}

///|
/// Escapes control characters and Unicode line separators in `text` so a
/// change name stays on one line in the text report.
fn escape_control_chars(text : String) -> String {
  let out = StringBuilder()
  for c in text {
    let code = c.to_int()
    match c {
      '\u{7}' => out.write_string("\\a")
      '\u{8}' => out.write_string("\\b")
      '\t' => out.write_string("\\t")
      '\n' => out.write_string("\\n")
      '\u{b}' => out.write_string("\\v")
      '\u{c}' => out.write_string("\\f")
      '\r' => out.write_string("\\r")
      _ =>
        if code < 0x20 || code == 0x7f {
          out.write_char('\\')
          out.write_string((code / 64).to_string())
          out.write_string((code / 8 % 8).to_string())
          out.write_string((code % 8).to_string())
        } else if (code >= 0x80 && code <= 0x9f) ||
          code == 0x2028 ||
          code == 0x2029 {
          let hex = code.to_string(radix=16).pad_start(4, '0').to_string()
          out.write_string("\\u{\{hex}}")
        } else {
          out.write_char(c)
        }
    }
  }
  out.to_string()
}

///|
/// The report lines of the text form, without the first line that names the
/// base. Control characters in a change name are escaped so each task entry
/// stays on one line.
pub fn Report::render(self : Report) -> String {
  let lines = [
    "commits: \{self.commits}",
    "requirement lines: \{self.requirement_lines}",
    "delivery lines: \{self.delivery_lines}",
    "commits after the last delivery commit: \{self.commits_since_delivery}",
    "requirement lines after the last delivery commit: \{self.requirement_lines_since_delivery}",
  ]
  for task in self.tasks {
    lines.push(
      "tasks of \{escape_control_chars(task.change())}: \{task.ticked} ticked, \{task.open} open",
    )
  }
  lines.join("\n")
}
