// Wire types of `list_workspace_problems`: one problem of a workspace, and the
// reply with the problems, their counts and the number of omitted problems
// (design CONTR-1 and CONTR-2 of the change `add-problems-panel`).
//
// Each union uses the union encoding of the coding standards: an object with
// the constructor name as its one key for a case with a payload, and the
// constructor name in a string for a case without a payload.

///|
/// The most problems that a `WorkspaceProblems` reply has.
pub let max_workspace_problems : Int32 = 1000

///|
/// The most bytes of UTF-8 that the message of a problem has.
pub let max_problem_message_bytes : Int32 = 4096

///|
/// The mark at the end of a message that `ProblemMessage::cut` made shorter.
pub let problem_message_cut_mark : String = "\u{2026}"

///|
/// The number of bytes that one character has in UTF-8.
fn utf8_bytes_of_char(ch : Char) -> Int32 {
  let code = ch.to_int()
  if code < 0x80 {
    1
  } else if code < 0x800 {
    2
  } else if code < 0x10000 {
    3
  } else {
    4
  }
}

///|
/// The number of bytes that a text has in UTF-8. The result is a 64-bit
/// number, so a long text cannot wrap it.
fn utf8_bytes_of_text(text : String) -> Int64 {
  let mut bytes = 0L
  for ch in text {
    bytes = bytes + utf8_bytes_of_char(ch).to_int64()
  }
  bytes
}

///|
/// Raised when a text is not the message of a problem.
#derive(Eq, Debug)
pub(all) suberror ProblemMessageError {
  /// The text has more bytes of UTF-8 than `max_problem_message_bytes`.
  MessageTooLong(bytes~ : Int64)
}

///|
/// The message of a problem: a text of at most `max_problem_message_bytes`
/// bytes of UTF-8. The limit keeps a reply with `max_workspace_problems`
/// problems smaller than the frame of an analysis worker.
#derive(Eq, Hash, Debug)
struct ProblemMessage {
  text : String
}

///|
/// Parses the message of a problem. It refuses a text that is longer than
/// `max_problem_message_bytes` bytes of UTF-8.
pub fn ProblemMessage::ProblemMessage(
  text : String,
) -> ProblemMessage raise ProblemMessageError {
  let bytes = utf8_bytes_of_text(text)
  guard bytes <= max_problem_message_bytes.to_int64() else {
    raise MessageTooLong(bytes~)
  }
  { text, }
}

///|
/// Makes the message of a problem from the text of a check. A text within the
/// limit stays as it is. A longer text gives its start with
/// `problem_message_cut_mark` at its end. The cut is between two characters,
/// and the result is not longer than `max_problem_message_bytes` bytes.
pub fn ProblemMessage::cut(text : String) -> ProblemMessage {
  let limit = max_problem_message_bytes.to_int64()
  guard utf8_bytes_of_text(text) > limit else { return { text, } }
  let room = limit - utf8_bytes_of_text(problem_message_cut_mark)
  let kept = StringBuilder()
  let mut bytes = 0L
  for ch in text {
    let next = bytes + utf8_bytes_of_char(ch).to_int64()
    if next > room {
      break
    }
    kept.write_char(ch)
    bytes = next
  }
  kept.write_string(problem_message_cut_mark)
  { text: kept.to_string(), }
}

///|
/// The text of the message.
pub fn ProblemMessage::as_str(self : ProblemMessage) -> String {
  self.text
}

///|
/// The number of bytes that the message has in UTF-8.
pub fn ProblemMessage::utf8_bytes(self : ProblemMessage) -> Int32 {
  utf8_bytes_of_text(self.text).to_int()
}

///|
pub impl Show for ProblemMessage with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for ProblemMessage with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for ProblemMessage with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ProblemMessage::ProblemMessage(text) catch {
    MessageTooLong(bytes~) =>
      raise path.error(
        "the message of a problem has \{bytes} bytes, and the limit is \{max_problem_message_bytes}",
      )
  }
}

///|
/// The check that reported a problem.
#derive(Eq, Debug)
pub(all) enum WireProblemSource {
  /// A finding of the rule with this name.
  Rule(rule~ : String)
  /// The merge of the rule plan of the policy root or of a bundle.
  RulePlan
  /// The configuration of the sources, or a scan that stopped at its limit.
  Configuration
  /// The Prose Term Audit of the Data Dictionary.
  TermAudit
  /// A problem of the effective workflow of the workspace.
  Workflow(code~ : WireWorkflowProblemCode)
}

///|
/// The place of a source in the order of problems: the cases in the order of
/// the type.
fn WireProblemSource::rank(self : WireProblemSource) -> Int32 {
  match self {
    Rule(..) => 0
    RulePlan => 1
    Configuration => 2
    TermAudit => 3
    Workflow(..) => 4
  }
}

///|
/// The order of the sources of problems: the cases in the order of the type,
/// two rules by their names in code-point order, and two workflow problems by
/// their code names in code-point order. The result is less than 0 when
/// `self` is first.
pub fn WireProblemSource::compare(
  self : WireProblemSource,
  other : WireProblemSource,
) -> Int32 {
  match (self, other) {
    (Rule(rule=left), Rule(rule=right)) => compare_code_points(left, right)
    (Workflow(code=left), Workflow(code=right)) =>
      compare_code_points(left.to_string(), right.to_string())
    _ => Compare::compare(self.rank(), other.rank())
  }
}

///|
pub impl ToJson for WireProblemSource with fn to_json(self) {
  match self {
    Rule(rule~) =>
      Json::object({ "Rule": Json::object({ "rule": Json::string(rule) }) })
    RulePlan => Json::string("RulePlan")
    Configuration => Json::string("Configuration")
    TermAudit => Json::string("TermAudit")
    Workflow(code~) =>
      Json::object({ "Workflow": Json::object({ "code": code.to_json() }) })
  }
}

///|
pub impl @json.FromJson for WireProblemSource with fn from_json(json, path) {
  match json {
    String("RulePlan") => RulePlan
    String("Configuration") => Configuration
    String("TermAudit") => TermAudit
    String(other) =>
      raise path.error("unknown WireProblemSource variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireProblemSource")
      match name {
        "Rule" => Rule(rule=required_field(payload, at, "rule"))
        "Workflow" => Workflow(code=required_field(payload, at, "code"))
        _ => raise at.error("unknown WireProblemSource variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or an object with one key for WireProblemSource",
      )
  }
}

///|
/// The place of a severity in the order of problems: `Error`, `Warning`,
/// `Info`.
fn problem_severity_rank(severity : WireFindingSeverity) -> Int32 {
  match severity {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
/// The place of the kind of a subject in the order of problems:
/// `Configuration`, `PolicyFile`, `Other`, `Document`.
fn problem_subject_rank(subject : WireFindingSubject) -> Int32 {
  match subject {
    Configuration(..) => 0
    PolicyFile(..) => 1
    Other(..) => 2
    Document(..) => 3
  }
}

///|
/// The path or the label of a subject.
fn problem_subject_text(subject : WireFindingSubject) -> String {
  match subject {
    Document(path~) | PolicyFile(path~) | Configuration(path~) => path
    Other(label~) => label
  }
}

///|
/// Raised when the facts are not a problem.
#derive(Eq, Debug)
pub(all) suberror WireProblemError {
  /// The line is less than 1. Lines start at 1.
  LineBelowOne(Int32)
}

///|
/// One problem of a workspace, from one check.
#derive(Eq, Debug)
pub struct WireProblem {
  severity : WireFindingSeverity
  /// The check that reported the problem.
  source : WireProblemSource
  /// What the problem is about.
  subject : WireFindingSubject
  /// The line of the subject, from 1. `None` when the check gave no line.
  line : Int32?
  message : ProblemMessage
}

///|
/// Makes a problem. It refuses a line that is less than 1.
pub fn WireProblem::WireProblem(
  severity~ : WireFindingSeverity,
  source~ : WireProblemSource,
  subject~ : WireFindingSubject,
  line? : Int32,
  message~ : ProblemMessage,
) -> WireProblem raise WireProblemError {
  if line is Some(number) && number < 1 {
    raise LineBelowOne(number)
  }
  { severity, source, subject, line, message, }
}

///|
/// Makes a problem that has no line. Each such value is a problem, so this
/// function does not fail.
pub fn WireProblem::without_line(
  severity~ : WireFindingSeverity,
  source~ : WireProblemSource,
  subject~ : WireFindingSubject,
  message~ : ProblemMessage,
) -> WireProblem {
  { severity, source, subject, line: None, message, }
}

///|
/// The order of the problems of a reply (design SRV-3): by subject, then by
/// line with a problem without a line first, then by severity from `Error` to
/// `Info`, then by source, then by message. The subjects are in the order
/// `Configuration`, `PolicyFile`, `Other`, `Document`, and then by their path
/// or label in code-point order. The result is 0 only for equal problems.
pub fn WireProblem::compare(self : WireProblem, other : WireProblem) -> Int32 {
  let by_kind = Compare::compare(
    problem_subject_rank(self.subject),
    problem_subject_rank(other.subject),
  )
  guard by_kind == 0 else { return by_kind }
  let by_text = compare_code_points(
    problem_subject_text(self.subject),
    problem_subject_text(other.subject),
  )
  guard by_text == 0 else { return by_text }
  self.compare_in_subject(other)
}

///|
/// The order of two problems of one subject: by line with a problem without a
/// line first, then by severity, then by source, then by message.
pub fn WireProblem::compare_in_subject(
  self : WireProblem,
  other : WireProblem,
) -> Int32 {
  let by_line = match (self.line, other.line) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(left), Some(right)) => Compare::compare(left, right)
  }
  guard by_line == 0 else { return by_line }
  let by_severity = Compare::compare(
    problem_severity_rank(self.severity),
    problem_severity_rank(other.severity),
  )
  guard by_severity == 0 else { return by_severity }
  let by_source = self.source.compare(other.source)
  guard by_source == 0 else { return by_source }
  compare_code_points(self.message.text, other.message.text)
}

///|
pub impl ToJson for WireProblem with fn to_json(self) {
  let fields : Map[String, Json] = {
    "severity": self.severity.to_json(),
    "source": self.source.to_json(),
    "subject": self.subject.to_json(),
  }
  if self.line is Some(line) {
    fields["line"] = @json.to_json(line)
  }
  fields["message"] = self.message.to_json()
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireProblem with fn from_json(json, path) {
  let severity : WireFindingSeverity = required_field(json, path, "severity")
  let source : WireProblemSource = required_field(json, path, "source")
  let subject : WireFindingSubject = required_field(json, path, "subject")
  let line : Int32? = optional_field(json, path, "line")
  let message : ProblemMessage = required_field(json, path, "message")
  WireProblem::WireProblem(severity~, source~, subject~, line?, message~) catch {
    LineBelowOne(number) =>
      raise path.error("the line \{number} of a problem must be at least 1")
  }
}

///|
/// Raised when three numbers are not the counts of the problems of a
/// workspace.
#derive(Eq, Debug)
pub(all) suberror WireProblemCountsError {
  /// The count of this severity is less than 0.
  NegativeCount(severity~ : WireFindingSeverity, count~ : Int32)
}

///|
/// The numbers of the problems of a workspace for each severity. Each number
/// is 0 or more.
#derive(Eq, Debug)
pub struct WireProblemCounts {
  errors : Int32
  warnings : Int32
  infos : Int32
}

///|
/// Makes the counts. It refuses a number that is less than 0.
pub fn WireProblemCounts::WireProblemCounts(
  errors~ : Int32,
  warnings~ : Int32,
  infos~ : Int32,
) -> WireProblemCounts raise WireProblemCountsError {
  guard errors >= 0 else { raise NegativeCount(severity=Error, count=errors) }
  guard warnings >= 0 else {
    raise NegativeCount(severity=Warning, count=warnings)
  }
  guard infos >= 0 else { raise NegativeCount(severity=Info, count=infos) }
  { errors, warnings, infos, }
}

///|
/// The counts of a workspace with no problem.
pub fn WireProblemCounts::zero() -> WireProblemCounts {
  { errors: 0, warnings: 0, infos: 0, }
}

///|
/// The counts of a list of problems.
pub fn WireProblemCounts::of_problems(
  problems : ReadOnlyArray[WireProblem],
) -> WireProblemCounts {
  let mut errors = 0
  let mut warnings = 0
  let mut infos = 0
  for problem in problems {
    match problem.severity {
      Error => errors = errors + 1
      Warning => warnings = warnings + 1
      Info => infos = infos + 1
    }
  }
  { errors, warnings, infos, }
}

///|
/// The count of one severity.
pub fn WireProblemCounts::of_severity(
  self : WireProblemCounts,
  severity : WireFindingSeverity,
) -> Int32 {
  match severity {
    Error => self.errors
    Warning => self.warnings
    Info => self.infos
  }
}

///|
/// The sum of the three counts. It is a 64-bit number, so three large counts
/// cannot wrap it.
pub fn WireProblemCounts::total(self : WireProblemCounts) -> Int64 {
  self.errors.to_int64() + self.warnings.to_int64() + self.infos.to_int64()
}

///|
pub impl ToJson for WireProblemCounts with fn to_json(self) {
  Json::object({
    "errors": @json.to_json(self.errors),
    "warnings": @json.to_json(self.warnings),
    "infos": @json.to_json(self.infos),
  })
}

///|
pub impl @json.FromJson for WireProblemCounts with fn from_json(json, path) {
  let errors : Int32 = required_field(json, path, "errors")
  let warnings : Int32 = required_field(json, path, "warnings")
  let infos : Int32 = required_field(json, path, "infos")
  WireProblemCounts::WireProblemCounts(errors~, warnings~, infos~) catch {
    NegativeCount(severity~, count~) =>
      raise path.error(
        "the count \{count} of \{severity.to_json().stringify()} cannot be negative",
      )
  }
}

///|
/// Raised when the facts are not the problems of a workspace.
#derive(Eq, Debug)
pub(all) suberror WorkspaceProblemsError {
  /// The list has more problems than `max_workspace_problems`.
  TooManyProblems(length~ : Int32)
  /// The number of omitted problems is less than 0.
  NegativeOmitted(omitted~ : Int32)
  /// The reply omits problems, but its list is not full.
  OmittedBelowLimit(length~ : Int32, omitted~ : Int32)
  /// The list has more problems of this severity than the count of it.
  CountBelowKept(severity~ : WireFindingSeverity, count~ : Int32, kept~ : Int32)
  /// The sum of the counts is not the problems of the list plus the omitted
  /// problems.
  CountsDoNotAgree(total~ : Int64, length~ : Int32, omitted~ : Int32)
  /// The reply omits a problem of the severity `omitted`, and its list has a
  /// problem of the lower severity `kept`.
  HigherSeverityOmitted(
    omitted~ : WireFindingSeverity,
    kept~ : WireFindingSeverity,
  )
}

///|
/// The reply to `list_workspace_problems`: the problems of one workspace, the
/// counts of all its problems, and the number of problems that are not in the
/// list.
///
/// The list has at most `max_workspace_problems` problems. When the workspace
/// has more, the list has the problems of the highest severities, and the
/// counts are of all problems.
#derive(Eq, Debug)
pub struct WorkspaceProblems {
  workspace : WorkspaceId
  problems : ReadOnlyArray[WireProblem]
  /// The counts of all problems of the workspace, also of the omitted ones.
  counts : WireProblemCounts
  /// The number of problems of the workspace that are not in `problems`.
  omitted : Int32
}

///|
/// Makes the reply from its parts. It refuses parts that contradict each
/// other, so no reader checks them again:
///
/// - The list has at most `max_workspace_problems` problems.
/// - `omitted` is 0 or more, and is 0 when the list is not full.
/// - The list has not more problems of a severity than the count of it.
/// - The sum of the counts is the length of the list plus `omitted`. Both
///   sides are 64-bit numbers.
/// - The list has a warning only when it has all errors, and an info only when
///   it has all errors and all warnings.
pub fn WorkspaceProblems::WorkspaceProblems(
  workspace~ : WorkspaceId,
  problems~ : ReadOnlyArray[WireProblem],
  counts~ : WireProblemCounts,
  omitted~ : Int32,
) -> WorkspaceProblems raise WorkspaceProblemsError {
  let length = problems.length()
  guard length <= max_workspace_problems else { raise TooManyProblems(length~) }
  guard omitted >= 0 else { raise NegativeOmitted(omitted~) }
  guard omitted == 0 || length == max_workspace_problems else {
    raise OmittedBelowLimit(length~, omitted~)
  }
  let kept = WireProblemCounts::of_problems(problems)
  for severity in ([Error, Warning, Info] : Array[WireFindingSeverity]) {
    let count = counts.of_severity(severity)
    let kept_of = kept.of_severity(severity)
    guard kept_of <= count else {
      raise CountBelowKept(severity~, count~, kept=kept_of)
    }
  }
  let total = counts.total()
  guard total == length.to_int64() + omitted.to_int64() else {
    raise CountsDoNotAgree(total~, length~, omitted~)
  }
  if kept.warnings > 0 && kept.errors < counts.errors {
    raise HigherSeverityOmitted(omitted=Error, kept=Warning)
  }
  if kept.infos > 0 && kept.errors < counts.errors {
    raise HigherSeverityOmitted(omitted=Error, kept=Info)
  }
  if kept.infos > 0 && kept.warnings < counts.warnings {
    raise HigherSeverityOmitted(omitted=Warning, kept=Info)
  }
  { workspace, problems, counts, omitted, }
}

///|
/// The smaller of two numbers.
fn smaller_of(left : Int32, right : Int32) -> Int32 {
  if left < right {
    left
  } else {
    right
  }
}

///|
/// Makes the reply from all problems of a workspace (design SRV-3). Each list
/// gives a reply, so this function does not fail.
///
/// It puts the problems in the order of `WireProblem::compare`, and counts
/// them. When the list has more problems than `max_workspace_problems`, it
/// keeps the errors first, then the warnings, then the infos, each in that
/// order, until it has `max_workspace_problems`, and gives the number of the
/// other problems as `omitted`. The reply is equal for each order of the same
/// problems.
pub fn WorkspaceProblems::of_all(
  workspace~ : WorkspaceId,
  problems~ : ReadOnlyArray[WireProblem],
) -> WorkspaceProblems {
  let ordered = problems.iter().collect()
  ordered.sort_by(WireProblem::compare)
  let counts = WireProblemCounts::of_problems(problems)
  guard ordered.length() > max_workspace_problems else {
    return {
      workspace,
      problems: ReadOnlyArray::from_array(ordered),
      counts,
      omitted: 0,
    }
  }
  // The number of problems of each severity that the list keeps.
  let errors = smaller_of(counts.errors, max_workspace_problems)
  let warnings = smaller_of(counts.warnings, max_workspace_problems - errors)
  let infos = max_workspace_problems - errors - warnings
  let mut room_errors = errors
  let mut room_warnings = warnings
  let mut room_infos = infos
  let kept : Array[WireProblem] = []
  for problem in ordered {
    let keep = match problem.severity {
      Error =>
        if room_errors > 0 {
          room_errors = room_errors - 1
          true
        } else {
          false
        }
      Warning =>
        if room_warnings > 0 {
          room_warnings = room_warnings - 1
          true
        } else {
          false
        }
      Info =>
        if room_infos > 0 {
          room_infos = room_infos - 1
          true
        } else {
          false
        }
    }
    if keep {
      kept.push(problem)
    }
  }
  {
    workspace,
    problems: ReadOnlyArray::from_array(kept),
    counts,
    omitted: ordered.length() - kept.length(),
  }
}

///|
pub impl ToJson for WorkspaceProblems with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "problems": Json::array(
      self.problems.iter().map(problem => problem.to_json()).collect(),
    ),
    "counts": self.counts.to_json(),
    "omitted": @json.to_json(self.omitted),
  })
}

///|
pub impl @json.FromJson for WorkspaceProblems with fn from_json(json, path) {
  let workspace : WorkspaceId = required_field(json, path, "workspace")
  let problems : Array[WireProblem] = required_field(json, path, "problems")
  let counts : WireProblemCounts = required_field(json, path, "counts")
  let omitted = required_non_negative_int32(json, path, "omitted")
  WorkspaceProblems::WorkspaceProblems(
    workspace~,
    problems=ReadOnlyArray::from_array(problems),
    counts~,
    omitted~,
  ) catch {
    TooManyProblems(length~) =>
      raise path.error(
        "the reply has \{length} problems, and the limit is \{max_workspace_problems}",
      )
    NegativeOmitted(omitted~) =>
      raise path.error("the number of omitted problems \{omitted} is negative")
    OmittedBelowLimit(length~, omitted~) =>
      raise path.error(
        "the reply omits \{omitted} problems, but its list has only \{length}",
      )
    CountBelowKept(severity~, count~, kept~) =>
      raise path.error(
        "the count \{count} of \{severity.to_json().stringify()} is less than the \{kept} problems of that severity in the list",
      )
    CountsDoNotAgree(total~, length~, omitted~) =>
      raise path.error(
        "the counts have the sum \{total}, but the list has \{length} problems and \{omitted} are omitted",
      )
    HigherSeverityOmitted(omitted~, kept~) =>
      raise path.error(
        "the reply omits a problem of \{omitted.to_json().stringify()} and has a problem of \{kept.to_json().stringify()}",
      )
  }
}

///|
pub extend ProblemMessageError with Eq::{not_equal, equal}

///|
pub extend ProblemMessageError with @debug.Debug::{to_repr}

///|
pub extend ProblemMessage with Eq::{not_equal, equal}

///|
pub extend ProblemMessage with Hash::{hash, hash_combine}

///|
pub extend ProblemMessage with @debug.Debug::{to_repr}

///|
pub extend ProblemMessage with Show::{output, to_string}

///|
pub extend ProblemMessage with ToJson::{to_json}

///|
pub extend ProblemMessage with @json.FromJson::{from_json}

///|
pub extend WireProblemSource with Eq::{not_equal, equal}

///|
pub extend WireProblemSource with @debug.Debug::{to_repr}

///|
pub extend WireProblemSource with ToJson::{to_json}

///|
pub extend WireProblemSource with @json.FromJson::{from_json}

///|
pub extend WireProblemError with Eq::{not_equal, equal}

///|
pub extend WireProblemError with @debug.Debug::{to_repr}

///|
pub extend WireProblem with Eq::{not_equal, equal}

///|
pub extend WireProblem with @debug.Debug::{to_repr}

///|
pub extend WireProblem with ToJson::{to_json}

///|
pub extend WireProblem with @json.FromJson::{from_json}

///|
pub extend WireProblemCountsError with Eq::{not_equal, equal}

///|
pub extend WireProblemCountsError with @debug.Debug::{to_repr}

///|
pub extend WireProblemCounts with Eq::{not_equal, equal}

///|
pub extend WireProblemCounts with @debug.Debug::{to_repr}

///|
pub extend WireProblemCounts with ToJson::{to_json}

///|
pub extend WireProblemCounts with @json.FromJson::{from_json}

///|
pub extend WorkspaceProblemsError with Eq::{not_equal, equal}

///|
pub extend WorkspaceProblemsError with @debug.Debug::{to_repr}

///|
pub extend WorkspaceProblems with Eq::{not_equal, equal}

///|
pub extend WorkspaceProblems with @debug.Debug::{to_repr}

///|
pub extend WorkspaceProblems with ToJson::{to_json}

///|
pub extend WorkspaceProblems with @json.FromJson::{from_json}
