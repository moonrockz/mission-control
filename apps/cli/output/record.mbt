///|
/// What a finding is about, as the output names it.
#derive(Eq, Debug)
pub(all) enum Subject {
  /// A document of a bundle.
  Document(@okf.BundleLabel, @okf.BundlePath)
  /// A Markdown file outside every bundle.
  Stray(@okf.StorePath)
  /// A profile, by name.
  Profile(String)
  /// A rule pack, by the path that the user or the configuration gave. The
  /// path is display text: it can be relative and can point outside a store.
  Pack(String)
  /// The configuration.
  Config
}

///|
/// One validation result.
#derive(Eq, Debug)
pub(all) struct FindingRecord {
  severity : @okf.Severity
  rule : @okf.RuleName
  subject : Subject
  line : Int32?
  /// Free text for people.
  message : String
  /// Free text for people.
  hint : String?
}

///|
/// The counts and the result of one validation run.
#derive(Eq, Debug)
pub(all) struct SummaryRecord {
  errors : Int32
  warnings : Int32
  info : Int32
  /// True when the run fails for its strictness.
  fails : Bool
  /// The number of documents in the target set.
  checked : Int32
}

///|
/// One active rule.
#derive(Eq, Debug)
pub(all) struct RuleRecord {
  name : @okf.RuleName
  severity : @okf.Severity
  default_severity : @okf.Severity
  /// Where the rule comes from, such as `advisory`, `openspec` or a pack path.
  /// Display text.
  source : String
  /// The layer that set the effective severity, such as `config`. Display text.
  layer : String
  overridable : Bool
  replaces : @okf.RuleName?
  /// Free text for people.
  description : String?
}

///|
/// One profile.
#derive(Eq, Debug)
pub(all) struct ProfileRecord {
  name : String
  /// Free text for people.
  description : String
  keys : ReadOnlyArray[String]
  rules : ReadOnlyArray[@okf.RuleName]
}

///|
/// A finding that a rule pack test case expects or gets.
#derive(Eq, Debug)
pub(all) struct ExpectedFinding {
  rule : @okf.RuleName
  path : @okf.BundlePath
  line : Int32?
}

///|
/// The result of one rule pack test case. The case passes when no finding is
/// missing and no finding is unexpected.
#derive(Eq, Debug)
pub(all) struct TestRecord {
  /// The pack path. Display text.
  pack : String
  /// The fixture path. Display text.
  fixture : String
  missing : ReadOnlyArray[ExpectedFinding]
  unexpected : ReadOnlyArray[ExpectedFinding]
  /// Why the test case could not run, such as a fixture that cannot be read.
  /// Free text for people.
  error : String?
}

///|
/// True when the test case ran, no finding is missing and no finding is
/// unexpected.
pub fn TestRecord::passed(self : TestRecord) -> Bool {
  self.error is None &&
  self.missing.length() == 0 &&
  self.unexpected.length() == 0
}

///|
/// One setting of the merged configuration.
#derive(Eq, Debug)
pub(all) struct SettingRecord {
  /// The key path, such as `kb.use`.
  key : String
  value : Json
  /// The file or the environment variable that set the value. Display text.
  origin : String
}

///|
/// A failure that stopped a command.
#derive(Eq, Debug)
pub(all) struct ErrorRecord {
  /// Free text for people.
  message : String
  /// The file that caused the failure, when there is one. Display text.
  path : String?
}

///|
/// One record of the JSONL output.
#derive(Eq, Debug)
pub(all) enum Record {
  Finding(FindingRecord)
  Summary(SummaryRecord)
  Rule(RuleRecord)
  Profile(ProfileRecord)
  Test(TestRecord)
  Setting(SettingRecord)
  Error(ErrorRecord)
}

///|
/// The type of a record: the key that holds it on a line.
#derive(Eq, Debug)
pub(all) enum RecordType {
  FindingType
  SummaryType
  RuleType
  ProfileType
  TestType
  SettingType
  ErrorType
}

///|
/// Every record type, in a fixed order.
pub let record_types : ReadOnlyArray[RecordType] = [
  FindingType,
  SummaryType,
  RuleType,
  ProfileType,
  TestType,
  SettingType,
  ErrorType,
]

///|
/// The key of the record type on a line, such as `finding`.
pub fn RecordType::key(self : RecordType) -> String {
  match self {
    FindingType => "finding"
    SummaryType => "summary"
    RuleType => "rule"
    ProfileType => "profile"
    TestType => "test"
    SettingType => "setting"
    ErrorType => "error"
  }
}

///|
/// The record type with that key.
pub fn RecordType::of_key(key : String) -> RecordType? {
  record_types.iter().find_first(t => t.key() == key)
}

///|
/// The version that this command writes and reads for the record type.
pub fn RecordType::version(self : RecordType) -> RecordVersion {
  match self {
    FindingType
    | SummaryType
    | RuleType
    | ProfileType
    | TestType
    | SettingType
    | ErrorType => RecordVersion::initial()
  }
}

///|
pub fn Record::record_type(self : Record) -> RecordType {
  match self {
    Finding(_) => FindingType
    Summary(_) => SummaryType
    Rule(_) => RuleType
    Profile(_) => ProfileType
    Test(_) => TestType
    Setting(_) => SettingType
    Error(_) => ErrorType
  }
}

///|
/// The document that the record names, when it names one: the subject of a
/// document finding.
pub fn Record::document(self : Record) -> (@okf.BundleLabel, @okf.BundlePath)? {
  match self {
    Finding({ subject: Document(label, path), .. }) => Some((label, path))
    _ => None
  }
}

///|
/// The top-level keys that the output reserves. No record type uses one.
pub let reserved_keys : ReadOnlyArray[String] = ["v", "seq", "ts", "run", "src"]

///|
/// One line of JSONL output: a record and the version of its type.
#derive(Eq, Debug)
struct Line {
  version : RecordVersion
  record : Record
}

///|
/// A line with the version that this command writes for the record type.
pub fn Line::Line(record : Record) -> Line {
  { version: record.record_type().version(), record, }
}

///|
pub fn Line::version(self : Line) -> RecordVersion {
  self.version
}

///|
pub fn Line::record(self : Line) -> Record {
  self.record
}

///|
pub extend Subject with Eq::{not_equal, equal}

///|
pub extend Subject with @debug.Debug::{to_repr}

///|
pub extend FindingRecord with Eq::{not_equal, equal}

///|
pub extend FindingRecord with @debug.Debug::{to_repr}

///|
pub extend SummaryRecord with Eq::{not_equal, equal}

///|
pub extend SummaryRecord with @debug.Debug::{to_repr}

///|
pub extend RuleRecord with Eq::{not_equal, equal}

///|
pub extend RuleRecord with @debug.Debug::{to_repr}

///|
pub extend ProfileRecord with Eq::{not_equal, equal}

///|
pub extend ProfileRecord with @debug.Debug::{to_repr}

///|
pub extend ExpectedFinding with Eq::{not_equal, equal}

///|
pub extend ExpectedFinding with @debug.Debug::{to_repr}

///|
pub extend TestRecord with Eq::{not_equal, equal}

///|
pub extend TestRecord with @debug.Debug::{to_repr}

///|
pub extend SettingRecord with Eq::{not_equal, equal}

///|
pub extend SettingRecord with @debug.Debug::{to_repr}

///|
pub extend ErrorRecord with Eq::{not_equal, equal}

///|
pub extend ErrorRecord with @debug.Debug::{to_repr}

///|
pub extend Record with Eq::{not_equal, equal}

///|
pub extend Record with @debug.Debug::{to_repr}

///|
pub extend RecordType with Eq::{not_equal, equal}

///|
pub extend RecordType with @debug.Debug::{to_repr}

///|
pub extend Line with Eq::{not_equal, equal}

///|
pub extend Line with @debug.Debug::{to_repr}
