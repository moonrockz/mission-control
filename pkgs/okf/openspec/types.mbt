///|
/// Raised when a text is not a valid OpenSpec name.
#derive(Eq, Debug)
pub(all) suberror NameError {
  /// A value of `key` (`capability`, `change`, `requirement` or `task`) that
  /// breaks the rules of its name type. The rules are on each type.
  InvalidName(key~ : String, value~ : String)
}

///|
/// True when `part` is a safe OpenSpec path segment: not empty, not `.` or
/// `..`, does not start or end with `.`, does not end with a space, is not a
/// Windows device name such as `CON`, and has no control character and none of
/// `\ / : * ? " < > |`.
fn is_safe_segment(part : StringView) -> Bool {
  part.length() > 0 &&
  part != "." &&
  part != ".." &&
  !part.has_prefix(".") &&
  !part.has_suffix(".") &&
  !part.has_suffix(" ") &&
  !is_windows_device(part.to_owned()) &&
  part.iter().all(c => c.to_int() >= 32 && !"\\/:*?\"<>|".contains_char(c))
}

///|
/// True for a Windows device name, such as `CON` or `com1.txt`, which a Windows
/// file system cannot use as a file name.
fn is_windows_device(part : String) -> Bool {
  let stem = match part.find(".") {
    Some(i) => part[:i].to_owned()
    None => part
  }
  let upper = stem.to_upper()
  ["CON", "PRN", "AUX", "NUL"].contains(upper) ||
  (
    upper.length() == 4 &&
    (upper.has_prefix("COM") || upper.has_prefix("LPT")) &&
    upper[3] >= '1' &&
    upper[3] <= '9'
  )
}

///|
/// A capability path such as `okf/documents`: one or more safe segments
/// joined with `/`, so that a path built from it stays inside its directory.
#derive(Eq, Hash, Debug)
struct CapabilityPath {
  text : String
}

///|
pub fn CapabilityPath::CapabilityPath(
  text : String,
) -> CapabilityPath raise NameError {
  if !text.split("/").all(is_safe_segment) {
    raise InvalidName(key="capability", value=text)
  }
  { text, }
}

///|
pub fn CapabilityPath::to_string(self : CapabilityPath) -> String {
  self.text
}

///|
pub impl Show for CapabilityPath with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for CapabilityPath with fn compare(self, other) {
  @okf.lexical_compare(self.text, other.text)
}

///|
/// A change name such as `add-okf-module`: one safe segment.
#derive(Eq, Hash, Debug)
struct ChangeName {
  text : String
}

///|
pub fn ChangeName::ChangeName(text : String) -> ChangeName raise NameError {
  if !is_safe_segment(text) {
    raise InvalidName(key="change", value=text)
  }
  { text, }
}

///|
pub fn ChangeName::to_string(self : ChangeName) -> String {
  self.text
}

///|
pub impl Show for ChangeName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for ChangeName with fn compare(self, other) {
  @okf.lexical_compare(self.text, other.text)
}

///|
/// A requirement name: one line that is not blank, without surrounding white
/// space.
#derive(Eq, Hash, Debug)
struct RequirementName {
  text : String
}

///|
/// Parses a requirement name. Surrounding spaces and tabs are removed.
pub fn RequirementName::RequirementName(
  text : String,
) -> RequirementName raise NameError {
  let t = text.trim(chars=" \t").to_owned()
  if t.length() == 0 || t.contains("\n") || t.contains("\r") {
    raise InvalidName(key="requirement", value=text)
  }
  { text: t, }
}

///|
pub fn RequirementName::to_string(self : RequirementName) -> String {
  self.text
}

///|
pub impl Show for RequirementName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// A task number such as `1.2`: dot-separated positive integers. Task numbers
/// order by their numbers, so `1.2` comes before `1.10`. The text is
/// normalized, so `01.2` and `1.2` are the same number.
#derive(Eq, Hash, Debug)
struct TaskNumber {
  parts : ReadOnlyArray[Int32]
  text : String
}

///|
pub fn TaskNumber::TaskNumber(text : String) -> TaskNumber raise NameError {
  let parts = []
  for part in text.split(".") {
    let ok = part.length() > 0 &&
      part.length() <= 9 &&
      part.iter().all(c => c >= '0' && c <= '9')
    guard ok else { raise InvalidName(key="task", value=text) }
    // At most nine digits, so the value fits in an `Int`.
    let mut n = 0
    for c in part {
      n = n * 10 + (c.to_int() - '0'.to_int())
    }
    guard n > 0 else { raise InvalidName(key="task", value=text) }
    parts.push(n)
  }
  let text = parts.map(n => n.to_string()).join(".")
  { parts: ReadOnlyArray::from_array(parts), text, }
}

///|
/// The numbers, such as `[1, 2]` for `1.2`.
pub fn TaskNumber::parts(self : TaskNumber) -> ReadOnlyArray[Int32] {
  self.parts
}

///|
pub fn TaskNumber::to_string(self : TaskNumber) -> String {
  self.text
}

///|
pub impl Show for TaskNumber with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for TaskNumber with fn compare(self, other) {
  let n = if self.parts.length() < other.parts.length() {
    self.parts.length()
  } else {
    other.parts.length()
  }
  for i in 0..<n {
    let c = self.parts[i].compare(other.parts[i])
    if c != 0 {
      return c
    }
  }
  self.parts.length().compare(other.parts.length())
}

///|
/// The OKF types that the OpenSpec profile defines. `Specification` (a main
/// specification) and `SpecDelta` (a spec delta of a change) are the two kinds
/// of an OpenSpec spec file. The two have the type text
/// `Requirements Specification`, and the baseline tells them apart.
#derive(Eq, Hash, Debug)
pub(all) enum OpenSpecType {
  Specification
  ChangeProposal
  Design
  TaskList
  SpecDelta
  RequirementConcept
  ScenarioConcept
}

///|
/// Every OpenSpec type, in a fixed order.
pub let openspec_types : ReadOnlyArray[OpenSpecType] = [
  Specification,
  ChangeProposal,
  Design,
  TaskList,
  SpecDelta,
  RequirementConcept,
  ScenarioConcept,
]

///|
/// The type text of a requirements specification, for each baseline.
let requirements_specification : String = "Requirements Specification"

///|
/// The concept type text, such as `Requirements Specification`. A main
/// specification and a spec delta have the same text.
pub fn OpenSpecType::to_string(self : OpenSpecType) -> String {
  match self {
    Specification | SpecDelta => requirements_specification
    ChangeProposal => "Change"
    Design => "Design"
    TaskList => "Tasks"
    RequirementConcept => "Requirement"
    ScenarioConcept => "Scenario"
  }
}

///|
/// The baseline of this type: `Current` for a main specification, `Proposed`
/// for a spec delta, and `None` for each other type.
pub fn OpenSpecType::baseline(self : OpenSpecType) -> Baseline? {
  match self {
    Specification => Some(Current)
    SpecDelta => Some(Proposed)
    ChangeProposal | Design | TaskList | RequirementConcept | ScenarioConcept =>
      None
  }
}

///|
pub impl Show for OpenSpecType with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// The OKF concept type of this OpenSpec type.
pub fn OpenSpecType::concept_type(self : OpenSpecType) -> @okf.ConceptType {
  @okf.ConceptType(
    // Each text above is not blank.
    self.to_string(),
  ) catch {
    _ => abort("an OpenSpec type text is blank")
  }
}

///|
/// The OpenSpec type for a type text and an optional baseline text. The type
/// text is compared as a concept type. `Requirements Specification` needs a
/// valid baseline: `current` gives `Specification`, `proposed` gives
/// `SpecDelta`, and a missing or invalid baseline gives `None`. The baseline
/// has no effect on each other type.
pub fn OpenSpecType::of_type_and_baseline(
  type_text : String,
  baseline : String?,
) -> OpenSpecType? {
  let concept_type = @okf.ConceptType(type_text) catch { _ => return None }
  if concept_type == OpenSpecType::Specification.concept_type() {
    return match baseline.bind(Baseline::parse) {
      Some(Current) => Some(Specification)
      Some(Proposed) => Some(SpecDelta)
      None => None
    }
  }
  openspec_types.iter().find_first(o => o.concept_type() == concept_type)
}

///|
/// The OpenSpec type of a document, from its concept type and its `baseline`
/// field.
pub fn OpenSpecType::of_document(doc : @okf.Document) -> OpenSpecType? {
  match doc.concept_type() {
    Some(t) =>
      OpenSpecType::of_type_and_baseline(
        t.to_string(),
        doc.metadata().text(baseline_key),
      )
    None => None
  }
}

///|
/// The OpenSpec type of a resource view, from the facts `type` and `baseline`
/// about the full resource that the built-in origin trusts.
pub fn OpenSpecType::of_view(view : @view.ResourceView) -> OpenSpecType? {
  let trusted = view.trusted_by(BuiltIn)
  match trusted.value_of(Whole, @view.FactKey::type_key()) {
    Some(t) =>
      OpenSpecType::of_type_and_baseline(
        t,
        trusted.value_of(Whole, openspec_fact_key(baseline_key)),
      )
    None => None
  }
}

///|
/// The OpenSpec type of a document, from its concept type and its baseline.
fn type_of(doc : @okf.Document) -> OpenSpecType? {
  OpenSpecType::of_document(doc)
}

///|
/// The field and the fact key of the baseline of a requirements specification.
let baseline_key : String = "baseline"

///|
/// The baseline of a requirements specification: `Current` for a specification
/// that is accepted, `Proposed` for a specification that a change proposes.
#derive(Eq, Hash, Debug)
pub(all) enum Baseline {
  Current
  Proposed
}

///|
/// The text of the baseline: `current` or `proposed`.
pub fn Baseline::to_string(self : Baseline) -> String {
  match self {
    Current => "current"
    Proposed => "proposed"
  }
}

///|
pub impl Show for Baseline with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Parses `current` or `proposed`.
pub fn Baseline::parse(text : String) -> Baseline? {
  match text {
    "current" => Some(Current)
    "proposed" => Some(Proposed)
    _ => None
  }
}

///|
/// The reason why a native concept that states requirements has no kind: the
/// profile cannot tell if it is a main specification or a spec delta. The
/// `openspec-invalid-name` rule reports it, and the export refuses it.
#derive(Eq, Debug)
pub(all) enum SpecificationKindProblem {
  /// The type is a name of an earlier version: `Specification`, which is now
  /// the type `Requirements Specification` with the baseline `Current`, or
  /// `Spec Delta`, which is now that type with the baseline `Proposed`.
  EarlierTypeName(Baseline)
  /// The type is `Requirements Specification`, and the `baseline` value is not
  /// `current` or `proposed`.
  InvalidBaseline(value~ : String)
  /// The type is `Requirements Specification`, and there is no `baseline`.
  MissingBaseline
}

///|
/// The type name of an earlier version for a requirements specification with
/// the baseline `baseline`.
fn earlier_type_name(baseline : Baseline) -> String {
  match baseline {
    Current => "Specification"
    Proposed => "Spec Delta"
  }
}

///|
/// The problem of the type and the `baseline` of a document. `None` when the
/// document is not a concept, when its type is not the type of a requirements
/// specification, and when its `baseline` is valid.
pub fn SpecificationKindProblem::of_document(
  doc : @okf.Document,
) -> SpecificationKindProblem? {
  guard doc.concept_type() is Some(t) else { return None }
  for baseline in [Baseline::Current, Baseline::Proposed] {
    if concept_type_is(t, earlier_type_name(baseline)) {
      return Some(EarlierTypeName(baseline))
    }
  }
  guard concept_type_is(t, requirements_specification) else { return None }
  match doc.metadata().text(baseline_key) {
    Some(value) if Baseline::parse(value) is Some(_) => None
    Some(value) => Some(InvalidBaseline(value~))
    None => Some(MissingBaseline)
  }
}

///|
/// The frontmatter key that has the problem: `type` or `baseline`.
pub fn SpecificationKindProblem::key(self : SpecificationKindProblem) -> String {
  match self {
    EarlierTypeName(_) => "type"
    InvalidBaseline(..) | MissingBaseline => baseline_key
  }
}

///|
/// The value of the key that has the problem: the type name of an earlier
/// version or the `baseline` value. `None` when there is no `baseline`.
pub fn SpecificationKindProblem::value(
  self : SpecificationKindProblem,
) -> String? {
  match self {
    EarlierTypeName(baseline) => Some(earlier_type_name(baseline))
    InvalidBaseline(value~) => Some(value)
    MissingBaseline => None
  }
}

///|
/// The text of the problem. It names the key and its value. For a type name
/// of an earlier version, it also names the type and the baseline to write.
pub fn SpecificationKindProblem::message(
  self : SpecificationKindProblem,
) -> String {
  match self {
    EarlierTypeName(baseline) =>
      "the type `\{earlier_type_name(baseline)}` is a name of an earlier version: write `type: \{requirements_specification}` and `\{baseline_key}: \{baseline}`"
    InvalidBaseline(value~) =>
      "the `\{baseline_key}` value `\{value}` is not `\{Baseline::Current}` or `\{Baseline::Proposed}`"
    MissingBaseline =>
      "the \{requirements_specification} concept has no `\{baseline_key}`"
  }
}

///|
/// The correction of a `baseline` that is missing or not valid. `None` for a
/// type name of an earlier version, because its message has the correction.
pub fn SpecificationKindProblem::hint(
  self : SpecificationKindProblem,
) -> String? {
  match self {
    EarlierTypeName(_) => None
    InvalidBaseline(..) | MissingBaseline =>
      Some(
        "Write `\{baseline_key}: \{Baseline::Current}` for an accepted specification, or `\{baseline_key}: \{Baseline::Proposed}` for a specification that a change proposes.",
      )
  }
}

///|
/// The state of a change.
#derive(Eq, Hash, Debug)
pub(all) enum ChangeState {
  Active
  Archived
}

///|
pub fn ChangeState::to_string(self : ChangeState) -> String {
  match self {
    Active => "active"
    Archived => "archived"
  }
}

///|
pub impl Show for ChangeState with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Parses `active` or `archived`.
pub fn ChangeState::parse(text : String) -> ChangeState? {
  match text {
    "active" => Some(Active)
    "archived" => Some(Archived)
    _ => None
  }
}

///|
pub extend Baseline with Eq::{not_equal, equal}

///|
pub extend Baseline with Hash::{hash, hash_combine}

///|
pub extend Baseline with @debug.Debug::{to_repr}

///|
pub extend Baseline with Show::{output}

///|
pub extend NameError with Eq::{not_equal, equal}

///|
pub extend NameError with @debug.Debug::{to_repr}

///|
pub extend CapabilityPath with Eq::{not_equal, equal}

///|
pub extend CapabilityPath with Hash::{hash, hash_combine}

///|
pub extend CapabilityPath with @debug.Debug::{to_repr}

///|
pub extend CapabilityPath with Show::{output}

///|
pub extend CapabilityPath with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ChangeName with Eq::{not_equal, equal}

///|
pub extend ChangeName with Hash::{hash, hash_combine}

///|
pub extend ChangeName with @debug.Debug::{to_repr}

///|
pub extend ChangeName with Show::{output}

///|
pub extend ChangeName with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend RequirementName with Eq::{not_equal, equal}

///|
pub extend RequirementName with Hash::{hash, hash_combine}

///|
pub extend RequirementName with @debug.Debug::{to_repr}

///|
pub extend RequirementName with Show::{output}

///|
pub extend TaskNumber with Eq::{not_equal, equal}

///|
pub extend TaskNumber with Hash::{hash, hash_combine}

///|
pub extend TaskNumber with @debug.Debug::{to_repr}

///|
pub extend TaskNumber with Show::{output}

///|
pub extend TaskNumber with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend OpenSpecType with Eq::{not_equal, equal}

///|
pub extend OpenSpecType with Hash::{hash, hash_combine}

///|
pub extend OpenSpecType with @debug.Debug::{to_repr}

///|
pub extend OpenSpecType with Show::{output}

///|
pub extend ChangeState with Eq::{not_equal, equal}

///|
pub extend ChangeState with Hash::{hash, hash_combine}

///|
pub extend ChangeState with @debug.Debug::{to_repr}

///|
pub extend ChangeState with Show::{output}
