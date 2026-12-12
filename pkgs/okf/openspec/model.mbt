///|
/// One OpenSpec scenario: `#### Scenario: name` with its WHEN, THEN and AND
/// clauses. The name and the clauses are free text.
#derive(Eq, Debug)
pub struct Scenario {
  name : String
  when_ : ReadOnlyArray[String]
  then_ : ReadOnlyArray[String]
  line : Int32
}

///|
/// One OpenSpec requirement: `### Requirement: name`, its text and its
/// scenarios, and the EARS sentences of its text.
#derive(Eq, Debug)
pub struct Requirement {
  name : RequirementName
  text : String
  scenarios : ReadOnlyArray[Scenario]
  line : Int32
  /// The file line of each line of the text, in order.
  text_lines : ReadOnlyArray[Int32]
  /// The EARS requirements of the text, one for each sentence that parses.
  sentences : ReadOnlyArray[@ears.Occurrence]
  /// The sentences of the text that do not parse as EARS. Their spans are
  /// relative to the text.
  sentence_diagnostics : ReadOnlyArray[@ears.Diagnostic]
}

///|
/// A delta operation of a change spec.
#derive(Eq, Debug)
pub(all) enum DeltaOp {
  Added
  Modified
  Removed
  Renamed
}

///|
/// The value of the `requirement-change` fact for a requirement of a delta
/// section with this operation: the operation in lower case. `Renamed` has no
/// value, because a rename has no requirement part in the text.
pub fn DeltaOp::requirement_change(self : DeltaOp) -> String? {
  match self {
    Added => Some("added")
    Modified => Some("modified")
    Removed => Some("removed")
    Renamed => None
  }
}

///|
/// One complete rename of a `RENAMED Requirements` section: a `FROM:` line and
/// the `TO:` line after it.
#derive(Eq, Debug)
pub struct Rename {
  from : RequirementName
  to : RequirementName
  /// The file line of the `FROM:` line.
  line : Int32
}

///|
/// A rename with one part only. The view gives no rename for it, and
/// validation reports it.
#derive(Eq, Debug)
pub(all) enum IncompleteRename {
  /// A `FROM:` line without a `TO:` line after it.
  MissingTo(from~ : RequirementName, line~ : Int32)
  /// A `TO:` line without a `FROM:` line before it.
  MissingFrom(to~ : RequirementName, line~ : Int32)
}

///|
/// One delta section: `## ADDED Requirements` and so on.
#derive(Eq, Debug)
pub struct DeltaSection {
  op : DeltaOp
  requirements : ReadOnlyArray[Requirement]
  /// For `RENAMED`: the complete renames.
  renames : ReadOnlyArray[Rename]
  /// For `RENAMED`: the renames with one part only.
  incomplete_renames : ReadOnlyArray[IncompleteRename]
}

///|
/// The structured content of one spec file: a main specification, or a delta.
#derive(Eq, Debug)
pub struct SpecModel {
  capability : CapabilityPath
  purpose : String?
  /// The requirements of a main spec (`## Requirements`).
  requirements : ReadOnlyArray[Requirement]
  /// The delta sections of a change spec.
  deltas : ReadOnlyArray[DeltaSection]
  /// The file lines of `### Requirement:` headings without a name. The view
  /// gives no requirement for them, and validation reports them.
  unnamed_requirements : ReadOnlyArray[Int32]
}

///|
/// One task of a `tasks.md`: `- [ ] 1.1 text`. A task without a number has
/// no number.
#derive(Eq, Debug)
pub struct Task {
  number : TaskNumber?
  text : String
  done : Bool
  line : Int32
}

///|
/// One `## N. Group` of a `tasks.md`. Tasks before the first `##` heading
/// form a group without a heading.
#derive(Eq, Debug)
pub struct TaskGroup {
  heading : String?
  tasks : ReadOnlyArray[Task]
}

///|
/// One OpenSpec change.
#derive(Eq, Debug)
pub struct Change {
  name : ChangeName
  state : ChangeState
  proposal : String?
  design : String?
  task_groups : ReadOnlyArray[TaskGroup]
  deltas : ReadOnlyArray[SpecModel]
}

///|
/// The structured view of OpenSpec content.
#derive(Eq, Debug)
pub struct OpenSpecView {
  specs : ReadOnlyArray[SpecModel]
  changes : ReadOnlyArray[Change]
}

///|
fn[T] frozen(items : Array[T]) -> ReadOnlyArray[T] {
  ReadOnlyArray::from_array(items)
}

///|
/// A requirement line as EARS reads it: without a list marker at the start
/// and without `**` and `__` emphasis marks.
fn ears_line(line : String) -> String {
  let t = line.trim_start(chars=" \t").to_owned()
  let indent = line.length() - t.length()
  let marker = if t.has_prefix("- ") || t.has_prefix("* ") || t.has_prefix("+ ") {
    2
  } else {
    let mut d = 0
    while d < t.length() && t.code_unit_at(d) >= 48 && t.code_unit_at(d) <= 57 {
      d += 1
    }
    if d > 0 && t[d:].has_prefix(". ") {
      d + 2
    } else {
      0
    }
  }
  let rest = line[indent + marker:].to_owned()
  rest.replace_all(old="**", new="").replace_all(old="__", new="")
}

///|
fn heading(line : String) -> (Int32, String)? {
  let t = line.trim_start(chars=" ").to_owned()
  let mut level = 0
  while level < t.length() && t[level] == '#' {
    level += 1
  }
  if level == 0 || level > 6 || (level < t.length() && t[level] != ' ') {
    None
  } else {
    Some((level, t[level:].trim(chars=" \t").to_owned()))
  }
}

///|
priv struct DeltaBuilder {
  op : DeltaOp
  requirements : Array[Requirement]
  renames : Array[Rename]
  incomplete : Array[IncompleteRename]
}

///|
fn DeltaBuilder::build(self : DeltaBuilder) -> DeltaSection {
  {
    op: self.op,
    requirements: frozen(self.requirements),
    renames: frozen(self.renames),
    incomplete_renames: frozen(self.incomplete),
  }
}

///|
pub extend Scenario with Eq::{not_equal, equal}

///|
pub extend Scenario with @debug.Debug::{to_repr}

///|
pub extend Requirement with Eq::{not_equal, equal}

///|
pub extend Requirement with @debug.Debug::{to_repr}

///|
pub extend DeltaOp with Eq::{not_equal, equal}

///|
pub extend DeltaOp with @debug.Debug::{to_repr}

///|
pub extend DeltaSection with Eq::{not_equal, equal}

///|
pub extend DeltaSection with @debug.Debug::{to_repr}

///|
pub extend SpecModel with Eq::{not_equal, equal}

///|
pub extend SpecModel with @debug.Debug::{to_repr}

///|
pub extend Task with Eq::{not_equal, equal}

///|
pub extend Task with @debug.Debug::{to_repr}

///|
pub extend TaskGroup with Eq::{not_equal, equal}

///|
pub extend TaskGroup with @debug.Debug::{to_repr}

///|
pub extend Change with Eq::{not_equal, equal}

///|
pub extend Change with @debug.Debug::{to_repr}

///|
pub extend OpenSpecView with Eq::{not_equal, equal}

///|
pub extend OpenSpecView with @debug.Debug::{to_repr}

///|
pub extend Rename with Eq::{not_equal, equal}

///|
pub extend Rename with @debug.Debug::{to_repr}

///|
pub extend IncompleteRename with Eq::{not_equal, equal}

///|
pub extend IncompleteRename with @debug.Debug::{to_repr}
