// Wire DTOs for `read_rule_plan` (WIRE-1).
//
// Each union uses the coding-standards union encoding: an object with the
// constructor name as its sole key for payload variants, or a plain JSON string
// with the constructor name for unit variants. Every weight and points value
// uses `@numerics.Decimal` in canonical string JSON form (plain notation with
// no exponent for values in 0..100 with at most 6 decimal places). Byte sizes
// use `Int64`, which MoonBit encodes as a JSON string so 64-bit sizes round-trip
// without precision loss on JavaScript and all other targets.

///|
/// Maximum number of findings included inline for each planned rule in a
/// `WorkspaceRulePlan` reply.
pub let max_rule_findings : Int32 = 50

///|
fn single_case(
  cases : Map[String, Json],
  path : @json.DecodeContext,
  type_name : String,
) -> (String, Json, @json.DecodeContext) raise @json.JsonDecodeError {
  guard cases.length() == 1 && cases.iter().head() is Some((name, payload)) else {
    raise path.error("expected an object with one key for \{type_name}")
  }
  (name, payload, path.add_key(name))
}

///|
fn required_non_negative_int32(
  json : Json,
  path : @json.DecodeContext,
  key : String,
) -> Int32 raise @json.JsonDecodeError {
  let value : Int32 = required_field(json, path, key)
  if value < 0 {
    raise path.add_key(key).error("the field \"\{key}\" must not be negative")
  }
  value
}

///|
fn optional_non_negative_int32(
  json : Json,
  path : @json.DecodeContext,
  key : String,
) -> Int32? raise @json.JsonDecodeError {
  let value : Int32? = optional_field(json, path, key)
  match value {
    Some(n) => {
      if n < 0 {
        raise path
          .add_key(key)
          .error("the field \"\{key}\" must not be negative")
      }
      Some(n)
    }
    None => None
  }
}

///|
fn required_positive_int32(
  json : Json,
  path : @json.DecodeContext,
  key : String,
) -> Int32 raise @json.JsonDecodeError {
  let value : Int32 = required_field(json, path, key)
  if value < 1 {
    raise path.add_key(key).error("the field \"\{key}\" must be at least 1")
  }
  value
}

///|
fn optional_positive_int32(
  json : Json,
  path : @json.DecodeContext,
  key : String,
) -> Int32? raise @json.JsonDecodeError {
  let value : Int32? = optional_field(json, path, key)
  match value {
    Some(n) => {
      if n < 1 {
        raise path.add_key(key).error("the field \"\{key}\" must be at least 1")
      }
      Some(n)
    }
    None => None
  }
}

///|
fn is_valid_policy_key_text(key : String) -> Bool {
  if key.is_empty() || key.trim().to_owned() != key {
    return false
  }
  for c in key {
    if c < ' ' || c == '\u{7f}' {
      return false
    }
  }
  true
}

///|
fn required_non_negative_int64(
  json : Json,
  path : @json.DecodeContext,
  key : String,
) -> Int64 raise @json.JsonDecodeError {
  let value : Int64 = required_field(json, path, key)
  if value < 0L {
    raise path.add_key(key).error("the field \"\{key}\" must not be negative")
  }
  value
}

///|
/// Scope of a rule plan request or finding evaluation: the policy root or one
/// bundle of the workspace tree identified by its `SourceId`.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireRuleScope {
  PolicyRoot
  Bundle(source~ : SourceId)
}

///|
pub impl ToJson for WireRuleScope with fn to_json(self) {
  match self {
    PolicyRoot => Json::string("PolicyRoot")
    Bundle(source~) =>
      Json::object({ "Bundle": Json::object({ "source": source.to_json() }) })
  }
}

///|
pub impl @json.FromJson for WireRuleScope with fn from_json(json, path) {
  match json {
    String("PolicyRoot") => PolicyRoot
    String(other) =>
      raise path.error("unknown WireRuleScope variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireRuleScope")
      match name {
        "Bundle" => Bundle(source=required_field(payload, at, "source"))
        _ => raise at.error("unknown WireRuleScope variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"PolicyRoot\" or {\"Bundle\":...} for WireRuleScope",
      )
  }
}

///|
/// Request to `read_rule_plan`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReadRulePlan {
  workspace : WorkspaceRef
  scope : WireRuleScope
}

///|
/// Layer that defines or changes a rule on the wire: `"PolicyRoot"` or
/// `{"BundleLayer":{"label":"..."}}`.
#derive(Eq, Debug)
pub(all) enum WireRuleLayer {
  PolicyRoot
  BundleLayer(label~ : String)
}

///|
pub impl ToJson for WireRuleLayer with fn to_json(self) {
  match self {
    PolicyRoot => Json::string("PolicyRoot")
    BundleLayer(label~) =>
      Json::object({
        "BundleLayer": Json::object({ "label": Json::string(label) }),
      })
  }
}

///|
pub impl @json.FromJson for WireRuleLayer with fn from_json(json, path) {
  match json {
    String("PolicyRoot") => PolicyRoot
    String(other) =>
      raise path.error("unknown WireRuleLayer variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireRuleLayer")
      match name {
        "BundleLayer" => {
          let label : String = required_field(payload, at, "label")
          if label.trim().is_empty() ||
            label.contains("\n") ||
            label.contains("\r") {
            raise at.add_key("label").error("invalid bundle layer label")
          }
          BundleLayer(label~)
        }
        _ => raise at.error("unknown WireRuleLayer variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"PolicyRoot\" or {\"BundleLayer\":...} for WireRuleLayer",
      )
  }
}

///|
/// Severity of a rule or finding in a rule plan on the wire: `"Error"`,
/// `"Warning"`, or `"Info"`.
#derive(Eq, Debug)
pub(all) enum WireRuleSeverity {
  Error
  Warning
  Info
}

///|
fn WireRuleSeverity::json_name(self : WireRuleSeverity) -> String {
  match self {
    Error => "Error"
    Warning => "Warning"
    Info => "Info"
  }
}

///|
pub impl ToJson for WireRuleSeverity with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireRuleSeverity with fn from_json(json, path) {
  case_of_name(json, path, [Error, Warning, Info], WireRuleSeverity::json_name)
}

///|
/// Summary of one bundle of the workspace tree listed in a rule plan reply.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireRuleBundle {
  source : SourceId
  location : String
  label : String
  has_layer : Bool
}

///|
/// Kind of a policy entry listed in a rule plan reply.
#derive(Eq, Debug)
pub(all) enum WirePolicyKind {
  Configuration
  Profile
  BuiltInRuleSet
  MergeRules
  RulePack
  RegoPolicy
  BundleSettings
  GatePolicy
}

///|
fn WirePolicyKind::json_name(self : WirePolicyKind) -> String {
  match self {
    Configuration => "Configuration"
    Profile => "Profile"
    BuiltInRuleSet => "BuiltInRuleSet"
    MergeRules => "MergeRules"
    RulePack => "RulePack"
    RegoPolicy => "RegoPolicy"
    BundleSettings => "BundleSettings"
    GatePolicy => "GatePolicy"
  }
}

///|
pub impl ToJson for WirePolicyKind with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WirePolicyKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      Configuration,
      Profile,
      BuiltInRuleSet,
      MergeRules,
      RulePack,
      RegoPolicy,
      BundleSettings,
      GatePolicy,
    ],
    WirePolicyKind::json_name,
  )
}

///|
/// Static check result of a rule pack or standalone Rego policy file.
#derive(Eq, Debug)
pub(all) enum WirePolicyCheck {
  Passed
  Failed(line~ : Int32, message~ : String)
}

///|
pub impl ToJson for WirePolicyCheck with fn to_json(self) {
  match self {
    Passed => Json::string("Passed")
    Failed(line~, message~) =>
      Json::object({
        "Failed": Json::object({
          "line": @json.to_json(line),
          "message": Json::string(message),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WirePolicyCheck with fn from_json(json, path) {
  match json {
    String("Passed") => Passed
    String(other) =>
      raise path.error("unknown WirePolicyCheck variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WirePolicyCheck")
      match name {
        "Failed" =>
          Failed(
            line=required_positive_int32(payload, at, "line"),
            message=required_field(payload, at, "message"),
          )
        _ => raise at.error("unknown WirePolicyCheck variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"Passed\" or {\"Failed\":...} for WirePolicyCheck",
      )
  }
}

///|
/// Reason why tests of a policy file did not run.
#derive(Eq, Debug)
pub(all) enum WireTestsNotRunReason {
  CheckFailed
  InputUnavailable
  LimitReached
}

///|
fn WireTestsNotRunReason::json_name(self : WireTestsNotRunReason) -> String {
  match self {
    CheckFailed => "CheckFailed"
    InputUnavailable => "InputUnavailable"
    LimitReached => "LimitReached"
  }
}

///|
pub impl ToJson for WireTestsNotRunReason with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireTestsNotRunReason with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [CheckFailed, InputUnavailable, LimitReached],
    WireTestsNotRunReason::json_name,
  )
}

///|
/// Count and reason for tests omitted from a partially executed suite.
#derive(Eq, Debug)
pub(all) struct WireTestsNotRun {
  count : Int32
  reason : WireTestsNotRunReason
}

///|
pub impl ToJson for WireTestsNotRun with fn to_json(self) {
  Json::object({
    "count": @json.to_json(self.count),
    "reason": self.reason.to_json(),
  })
}

///|
pub impl @json.FromJson for WireTestsNotRun with fn from_json(json, path) {
  {
    count: required_positive_int32(json, path, "count"),
    reason: required_field(json, path, "reason"),
  }
}

///|
/// Test execution summary for a rule pack or standalone Rego policy file.
#derive(Eq, Debug)
pub(all) enum WirePolicyTests {
  NoTests
  Ran(
    passed~ : Int32,
    failed~ : Int32,
    skipped~ : Int32,
    errors~ : Int32,
    not_run~ : WireTestsNotRun?,
  )
  SuiteError(message~ : String)
  NotRun(WireTestsNotRunReason)
}

///|
pub impl ToJson for WirePolicyTests with fn to_json(self) {
  match self {
    NoTests => Json::string("NoTests")
    Ran(passed~, failed~, skipped~, errors~, not_run~) => {
      let obj : Map[String, Json] = Map([
        ("passed", @json.to_json(passed)),
        ("failed", @json.to_json(failed)),
        ("skipped", @json.to_json(skipped)),
        ("errors", @json.to_json(errors)),
      ])
      if not_run is Some(nr) {
        obj["not_run"] = nr.to_json()
      }
      Json::object({ "Ran": Json::object(obj) })
    }
    SuiteError(message~) =>
      Json::object({
        "SuiteError": Json::object({ "message": Json::string(message) }),
      })
    NotRun(reason) => Json::object({ "NotRun": reason.to_json() })
  }
}

///|
pub impl @json.FromJson for WirePolicyTests with fn from_json(json, path) {
  match json {
    String("NoTests") => NoTests
    String(other) =>
      raise path.error("unknown WirePolicyTests variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WirePolicyTests")
      match name {
        "Ran" =>
          Ran(
            passed=required_non_negative_int32(payload, at, "passed"),
            failed=required_non_negative_int32(payload, at, "failed"),
            skipped=required_non_negative_int32(payload, at, "skipped"),
            errors=required_non_negative_int32(payload, at, "errors"),
            not_run=optional_field(payload, at, "not_run"),
          )
        "SuiteError" =>
          SuiteError(message=required_field(payload, at, "message"))
        "NotRun" => NotRun(@json.from_json(payload, path=at))
        _ => raise at.error("unknown WirePolicyTests variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"NoTests\" or single-key object for WirePolicyTests",
      )
  }
}

///|
/// File read status for a rule pack or standalone Rego policy.
///
/// `TooLarge` encodes `size_bytes` and `limit_bytes` as JSON strings (MoonBit's
/// standard `Int64` JSON form) so large file sizes round-trip losslessly across
/// all targets.
#derive(Eq, Debug)
pub(all) enum WirePolicyFile {
  Read(check~ : WirePolicyCheck, tests~ : WirePolicyTests, digest~ : String)
  TooLarge(path~ : String, size_bytes~ : Int64, limit_bytes~ : Int64)
  Unreadable(path~ : String, reason~ : String)
}

///|
pub impl ToJson for WirePolicyFile with fn to_json(self) {
  match self {
    Read(check~, tests~, digest~) =>
      Json::object({
        "Read": Json::object({
          "check": check.to_json(),
          "tests": tests.to_json(),
          "digest": Json::string(digest),
        }),
      })
    TooLarge(path~, size_bytes~, limit_bytes~) =>
      Json::object({
        "TooLarge": Json::object({
          "path": Json::string(path),
          "size_bytes": @json.to_json(size_bytes),
          "limit_bytes": @json.to_json(limit_bytes),
        }),
      })
    Unreadable(path~, reason~) =>
      Json::object({
        "Unreadable": Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WirePolicyFile with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for WirePolicyFile")
  }
  let (name, payload, at) = single_case(cases, path, "WirePolicyFile")
  match name {
    "Read" =>
      Read(
        check=required_field(payload, at, "check"),
        tests=required_field(payload, at, "tests"),
        digest=required_field(payload, at, "digest"),
      )
    "TooLarge" =>
      TooLarge(
        path=required_field(payload, at, "path"),
        size_bytes=required_non_negative_int64(payload, at, "size_bytes"),
        limit_bytes=required_non_negative_int64(payload, at, "limit_bytes"),
      )
    "Unreadable" =>
      Unreadable(
        path=required_field(payload, at, "path"),
        reason=required_field(payload, at, "reason"),
      )
    _ => raise at.error("unknown WirePolicyFile variant \"\{name}\"")
  }
}

///|
/// One scoring rule replaced by a bundle policy, with the replaced rule's weight.
#derive(Eq, Debug)
pub(all) struct WireReplacedScoring {
  rule : String
  weight : @numerics.Decimal
}

///|
pub impl ToJson for WireReplacedScoring with fn to_json(self) {
  Json::object({
    "rule": Json::string(self.rule),
    "weight": self.weight.to_json(),
  })
}

///|
pub impl @json.FromJson for WireReplacedScoring with fn from_json(json, path) {
  {
    rule: required_field(json, path, "rule"),
    weight: required_score_decimal(json, path, "weight"),
  }
}

///|
/// Summary of one policy entry in a workspace rule plan reply.
#derive(Eq, Debug)
pub(all) struct WirePolicy {
  key : String
  name : String
  kind : WirePolicyKind
  layer : WireRuleLayer
  declared_rule_count : Int32
  change_count : Int32?
  files : ReadOnlyArray[String]?
  rules_can_have_weight : Bool
  replaces_scoring : ReadOnlyArray[WireReplacedScoring]
  in_root_plan : Bool
  in_bundle_plans : ReadOnlyArray[SourceId]
  file : WirePolicyFile?
}

///|
pub impl ToJson for WirePolicy with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("key", Json::string(self.key)),
    ("name", Json::string(self.name)),
    ("kind", self.kind.to_json()),
    ("layer", self.layer.to_json()),
    ("declared_rule_count", @json.to_json(self.declared_rule_count)),
    ("rules_can_have_weight", Json::boolean(self.rules_can_have_weight)),
    (
      "replaces_scoring",
      Json::array(self.replaces_scoring.iter().map(r => r.to_json()).collect()),
    ),
    ("in_root_plan", Json::boolean(self.in_root_plan)),
    (
      "in_bundle_plans",
      Json::array(self.in_bundle_plans.iter().map(b => b.to_json()).collect()),
    ),
  ])
  if self.change_count is Some(c) {
    obj["change_count"] = @json.to_json(c)
  }
  if self.files is Some(fs) {
    obj["files"] = Json::array(fs.iter().map(Json::string).collect())
  }
  if self.file is Some(f) {
    obj["file"] = f.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePolicy with fn from_json(json, path) {
  let replaces_scoring : Array[WireReplacedScoring] = required_field(
    json, path, "replaces_scoring",
  )
  let in_bundle_plans : Array[SourceId] = required_field(
    json, path, "in_bundle_plans",
  )
  let files_arr : Array[String]? = optional_field(json, path, "files")
  let files : ReadOnlyArray[String]? = match files_arr {
    Some(arr) => Some(ReadOnlyArray::from_array(arr))
    None => None
  }
  {
    key: required_field(json, path, "key"),
    name: required_field(json, path, "name"),
    kind: required_field(json, path, "kind"),
    layer: required_field(json, path, "layer"),
    declared_rule_count: required_non_negative_int32(
      json, path, "declared_rule_count",
    ),
    change_count: optional_non_negative_int32(json, path, "change_count"),
    files,
    rules_can_have_weight: required_field(json, path, "rules_can_have_weight"),
    replaces_scoring: ReadOnlyArray::from_array(replaces_scoring),
    in_root_plan: required_field(json, path, "in_root_plan"),
    in_bundle_plans: ReadOnlyArray::from_array(in_bundle_plans),
    file: optional_field(json, path, "file"),
  }
}

///|
/// Effective state of a planned rule on the wire.
#derive(Eq, Debug)
pub(all) enum WireRuleState {
  Active
  TurnedOff(by~ : WireRuleLayer)
  Replaced(by~ : String)
}

///|
pub impl ToJson for WireRuleState with fn to_json(self) {
  match self {
    Active => Json::string("Active")
    TurnedOff(by~) =>
      Json::object({ "TurnedOff": Json::object({ "by": by.to_json() }) })
    Replaced(by~) =>
      Json::object({ "Replaced": Json::object({ "by": Json::string(by) }) })
  }
}

///|
pub impl @json.FromJson for WireRuleState with fn from_json(json, path) {
  match json {
    String("Active") => Active
    String(other) =>
      raise path.error("unknown WireRuleState variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireRuleState")
      match name {
        "TurnedOff" => TurnedOff(by=required_field(payload, at, "by"))
        "Replaced" => Replaced(by=required_field(payload, at, "by"))
        _ => raise at.error("unknown WireRuleState variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"Active\" or single-key object for WireRuleState",
      )
  }
}

///|
/// Facts that a planned rule counts during evaluation.
#derive(Eq, Debug)
pub(all) enum WireCountedFacts {
  TrustedBy(WireRuleLayer)
  EachFact
  ClassifierProblems
  MergeDecisions
}

///|
pub impl ToJson for WireCountedFacts with fn to_json(self) {
  match self {
    TrustedBy(layer) => Json::object({ "TrustedBy": layer.to_json() })
    EachFact => Json::string("EachFact")
    ClassifierProblems => Json::string("ClassifierProblems")
    MergeDecisions => Json::string("MergeDecisions")
  }
}

///|
pub impl @json.FromJson for WireCountedFacts with fn from_json(json, path) {
  match json {
    String("EachFact") => EachFact
    String("ClassifierProblems") => ClassifierProblems
    String("MergeDecisions") => MergeDecisions
    String(other) =>
      raise path.error("unknown WireCountedFacts variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireCountedFacts")
      match name {
        "TrustedBy" => TrustedBy(@json.from_json(payload, path=at))
        _ => raise at.error("unknown WireCountedFacts variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for WireCountedFacts",
      )
  }
}

///|
/// One rule change requested by a layer in a rule plan.
#derive(Eq, Debug)
pub(all) enum WireRuleChange {
  SetSeverity(severity~ : WireRuleSeverity)
  SetWeight(weight~ : @numerics.Decimal)
  TurnOff
  MarkOverridable
  PermitLowerFacts
  ReplacedBy(rule~ : String)
  Replaces(rule~ : String)
}

///|
pub impl ToJson for WireRuleChange with fn to_json(self) {
  match self {
    SetSeverity(severity~) =>
      Json::object({
        "SetSeverity": Json::object({ "severity": severity.to_json() }),
      })
    SetWeight(weight~) =>
      Json::object({ "SetWeight": Json::object({ "weight": weight.to_json() }) })
    TurnOff => Json::string("TurnOff")
    MarkOverridable => Json::string("MarkOverridable")
    PermitLowerFacts => Json::string("PermitLowerFacts")
    ReplacedBy(rule~) =>
      Json::object({
        "ReplacedBy": Json::object({ "rule": Json::string(rule) }),
      })
    Replaces(rule~) =>
      Json::object({ "Replaces": Json::object({ "rule": Json::string(rule) }) })
  }
}

///|
pub impl @json.FromJson for WireRuleChange with fn from_json(json, path) {
  match json {
    String("TurnOff") => TurnOff
    String("MarkOverridable") => MarkOverridable
    String("PermitLowerFacts") => PermitLowerFacts
    String(other) =>
      raise path.error("unknown WireRuleChange variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireRuleChange")
      match name {
        "SetSeverity" =>
          SetSeverity(severity=required_field(payload, at, "severity"))
        "SetWeight" =>
          SetWeight(weight=required_score_decimal(payload, at, "weight"))
        "ReplacedBy" => ReplacedBy(rule=required_field(payload, at, "rule"))
        "Replaces" => Replaces(rule=required_field(payload, at, "rule"))
        _ => raise at.error("unknown WireRuleChange variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for WireRuleChange",
      )
  }
}

///|
/// Provenance of a requested rule change on the wire.
#derive(Eq, Debug)
pub(all) enum WireChangeSource {
  Setting(file~ : String, key~ : String)
  CommandLineOption(option~ : String)
  RuleDefinition(source~ : String)
  Default(source~ : String)
}

///|
pub impl ToJson for WireChangeSource with fn to_json(self) {
  match self {
    Setting(file~, key~) =>
      Json::object({
        "Setting": Json::object({
          "file": Json::string(file),
          "key": Json::string(key),
        }),
      })
    CommandLineOption(option~) =>
      Json::object({
        "CommandLineOption": Json::object({ "option": Json::string(option) }),
      })
    RuleDefinition(source~) =>
      Json::object({
        "RuleDefinition": Json::object({ "source": Json::string(source) }),
      })
    Default(source~) =>
      Json::object({
        "Default": Json::object({ "source": Json::string(source) }),
      })
  }
}

///|
pub impl @json.FromJson for WireChangeSource with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for WireChangeSource")
  }
  let (name, payload, at) = single_case(cases, path, "WireChangeSource")
  match name {
    "Setting" =>
      Setting(
        file=required_field(payload, at, "file"),
        key=required_field(payload, at, "key"),
      )
    "CommandLineOption" =>
      CommandLineOption(option=required_field(payload, at, "option"))
    "RuleDefinition" =>
      RuleDefinition(source=required_field(payload, at, "source"))
    "Default" => Default(source=required_field(payload, at, "source"))
    _ => raise at.error("unknown WireChangeSource variant \"\{name}\"")
  }
}

///|
/// Reason why the merge refused a permitted-only rule change.
#derive(Eq, Debug)
pub(all) enum WireRefusalReason {
  NotOverridable
  RuleOfTheMerge
  NoWeightAtRoot
  MergeRuleTakesNoPoints
}

///|
fn WireRefusalReason::json_name(self : WireRefusalReason) -> String {
  match self {
    NotOverridable => "NotOverridable"
    RuleOfTheMerge => "RuleOfTheMerge"
    NoWeightAtRoot => "NoWeightAtRoot"
    MergeRuleTakesNoPoints => "MergeRuleTakesNoPoints"
  }
}

///|
pub impl ToJson for WireRefusalReason with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireRefusalReason with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [NotOverridable, RuleOfTheMerge, NoWeightAtRoot, MergeRuleTakesNoPoints],
    WireRefusalReason::json_name,
  )
}

///|
/// Reason why the merge did not apply a rule change because of its target state.
#derive(Eq, Debug)
pub(all) enum WireNotAppliedReason {
  TargetAbsent
  TargetIsSelf
  TargetLater
  TargetNotActive
  RuleNotActive
}

///|
fn WireNotAppliedReason::json_name(self : WireNotAppliedReason) -> String {
  match self {
    TargetAbsent => "TargetAbsent"
    TargetIsSelf => "TargetIsSelf"
    TargetLater => "TargetLater"
    TargetNotActive => "TargetNotActive"
    RuleNotActive => "RuleNotActive"
  }
}

///|
pub impl ToJson for WireNotAppliedReason with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireNotAppliedReason with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [TargetAbsent, TargetIsSelf, TargetLater, TargetNotActive, RuleNotActive],
    WireNotAppliedReason::json_name,
  )
}

///|
/// Decision of the merge for one requested rule change.
#derive(Eq, Debug)
pub(all) enum WireChangeResult {
  Applied
  Refused(WireRefusalReason)
  NotApplied(WireNotAppliedReason)
}

///|
pub impl ToJson for WireChangeResult with fn to_json(self) {
  match self {
    Applied => Json::string("Applied")
    Refused(reason) => Json::object({ "Refused": reason.to_json() })
    NotApplied(reason) => Json::object({ "NotApplied": reason.to_json() })
  }
}

///|
pub impl @json.FromJson for WireChangeResult with fn from_json(json, path) {
  match json {
    String("Applied") => Applied
    String(other) =>
      raise path.error("unknown WireChangeResult variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireChangeResult")
      match name {
        "Refused" => Refused(@json.from_json(payload, path=at))
        "NotApplied" => NotApplied(@json.from_json(payload, path=at))
        _ => raise at.error("unknown WireChangeResult variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"Applied\" or single-key object for WireChangeResult",
      )
  }
}

///|
/// One change record inside a layer step of a planned rule.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireStepChange {
  change : WireRuleChange
  source : WireChangeSource
  result : WireChangeResult
}

///|
/// All change records decided by one merge layer for a planned rule.
#derive(Eq, Debug)
pub(all) struct WireLayerStep {
  layer : WireRuleLayer
  changes : ReadOnlyArray[WireStepChange]
}

///|
pub impl ToJson for WireLayerStep with fn to_json(self) {
  Json::object({
    "layer": self.layer.to_json(),
    "changes": Json::array(self.changes.iter().map(c => c.to_json()).collect()),
  })
}

///|
pub impl @json.FromJson for WireLayerStep with fn from_json(json, path) {
  let changes : Array[WireStepChange] = required_field(json, path, "changes")
  {
    layer: required_field(json, path, "layer"),
    changes: ReadOnlyArray::from_array(changes),
  }
}

///|
/// Subject of a finding in a rule plan reply.
#derive(Eq, Debug)
pub(all) enum WireFindingSubject {
  Document(path~ : String)
  PolicyFile(path~ : String)
  Configuration(path~ : String)
  Other(label~ : String)
}

///|
pub impl ToJson for WireFindingSubject with fn to_json(self) {
  match self {
    Document(path~) =>
      Json::object({ "Document": Json::object({ "path": Json::string(path) }) })
    PolicyFile(path~) =>
      Json::object({
        "PolicyFile": Json::object({ "path": Json::string(path) }),
      })
    Configuration(path~) =>
      Json::object({
        "Configuration": Json::object({ "path": Json::string(path) }),
      })
    Other(label~) =>
      Json::object({ "Other": Json::object({ "label": Json::string(label) }) })
  }
}

///|
pub impl @json.FromJson for WireFindingSubject with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for WireFindingSubject")
  }
  let (name, payload, at) = single_case(cases, path, "WireFindingSubject")
  match name {
    "Document" => Document(path=required_field(payload, at, "path"))
    "PolicyFile" => PolicyFile(path=required_field(payload, at, "path"))
    "Configuration" => Configuration(path=required_field(payload, at, "path"))
    "Other" => Other(label=required_field(payload, at, "label"))
    _ => raise at.error("unknown WireFindingSubject variant \"\{name}\"")
  }
}

///|
/// One live finding reported for a planned rule in a rule plan reply.
#derive(Eq, Debug)
pub(all) struct WireRuleFinding {
  subject : WireFindingSubject
  line : Int32?
  evaluated_in : WireRuleScope
  severity : WireRuleSeverity
  message : String
  points : @numerics.Decimal
}

///|
pub impl ToJson for WireRuleFinding with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("subject", self.subject.to_json()),
    ("evaluated_in", self.evaluated_in.to_json()),
    ("severity", self.severity.to_json()),
    ("message", Json::string(self.message)),
    ("points", self.points.to_json()),
  ])
  if self.line is Some(l) {
    obj["line"] = @json.to_json(l)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireRuleFinding with fn from_json(json, path) {
  {
    subject: required_field(json, path, "subject"),
    line: optional_positive_int32(json, path, "line"),
    evaluated_in: required_field(json, path, "evaluated_in"),
    severity: required_field(json, path, "severity"),
    message: required_field(json, path, "message"),
    points: required_score_decimal(json, path, "points"),
  }
}

///|
/// Kind of declarative source backing a rule or gate definition.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireRuleDefinitionKind {
  YamlRulePack
  RegoPolicy
  BuiltInRego
}

///|
pub impl ToJson for WireRuleDefinitionKind with fn to_json(self) {
  match self {
    YamlRulePack => Json::string("YamlRulePack")
    RegoPolicy => Json::string("RegoPolicy")
    BuiltInRego => Json::string("BuiltInRego")
  }
}

///|
pub impl @json.FromJson for WireRuleDefinitionKind with fn from_json(json, path) {
  match json {
    String("YamlRulePack") => YamlRulePack
    String("RegoPolicy") => RegoPolicy
    String("BuiltInRego") => BuiltInRego
    String(other) =>
      raise path.error("unknown WireRuleDefinitionKind variant \"\{other}\"")
    _ => raise path.error("expected a string for WireRuleDefinitionKind")
  }
}

///|
/// One planned rule in a workspace rule plan reply, with its layer steps and
/// live findings.
#derive(Eq, Debug)
pub(all) struct WirePlannedRule {
  name : String
  description : String?
  policy : String
  defined_in : WireRuleLayer
  default_severity : WireRuleSeverity
  severity : WireRuleSeverity
  severity_layer : WireRuleLayer?
  default_weight : @numerics.Decimal
  weight : @numerics.Decimal
  weight_layer : WireRuleLayer?
  state : WireRuleState
  overridable : Bool
  counted : WireCountedFacts
  scope_history : ReadOnlyArray[WireScopeDecision]
  selector_text : String?
  check_text : String
  definition_kind : WireRuleDefinitionKind?
  steps : ReadOnlyArray[WireLayerStep]
  finding_count : Int32
  findings : ReadOnlyArray[WireRuleFinding]
}

///|
pub impl ToJson for WirePlannedRule with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("name", Json::string(self.name)),
    ("policy", Json::string(self.policy)),
    ("defined_in", self.defined_in.to_json()),
    ("default_severity", self.default_severity.to_json()),
    ("severity", self.severity.to_json()),
    ("default_weight", self.default_weight.to_json()),
    ("weight", self.weight.to_json()),
    ("state", self.state.to_json()),
    ("overridable", Json::boolean(self.overridable)),
    ("counted", self.counted.to_json()),
    ("check_text", Json::string(self.check_text)),
    ("steps", Json::array(self.steps.iter().map(s => s.to_json()).collect())),
    ("finding_count", @json.to_json(self.finding_count)),
    (
      "findings",
      Json::array(self.findings.iter().map(f => f.to_json()).collect()),
    ),
  ])
  if self.description is Some(desc) {
    obj["description"] = Json::string(desc)
  }
  if self.severity_layer is Some(layer) {
    obj["severity_layer"] = layer.to_json()
  }
  if self.weight_layer is Some(layer) {
    obj["weight_layer"] = layer.to_json()
  }
  if !self.scope_history.is_empty() {
    obj["scope_history"] = Json::array(
      self.scope_history.iter().map(s => s.to_json()).collect(),
    )
  }
  if self.selector_text is Some(sel) {
    obj["selector_text"] = Json::string(sel)
  }
  if self.definition_kind is Some(kind) {
    obj["definition_kind"] = kind.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePlannedRule with fn from_json(json, path) {
  let steps : Array[WireLayerStep] = required_field(json, path, "steps")
  let finding_count = required_non_negative_int32(json, path, "finding_count")
  let findings : Array[WireRuleFinding] = required_field(json, path, "findings")
  let cap = if finding_count < max_rule_findings {
    finding_count
  } else {
    max_rule_findings
  }
  if findings.length() > cap {
    raise path
      .add_key("findings")
      .error(
        "rule has \{findings.length()} findings, which exceeds cap \{cap} for finding_count \{finding_count}",
      )
  }
  {
    name: required_field(json, path, "name"),
    description: optional_field(json, path, "description"),
    policy: required_field(json, path, "policy"),
    defined_in: required_field(json, path, "defined_in"),
    default_severity: required_field(json, path, "default_severity"),
    severity: required_field(json, path, "severity"),
    severity_layer: optional_field(json, path, "severity_layer"),
    default_weight: required_score_decimal(json, path, "default_weight"),
    weight: required_score_decimal(json, path, "weight"),
    weight_layer: optional_field(json, path, "weight_layer"),
    state: required_field(json, path, "state"),
    overridable: required_field(json, path, "overridable"),
    counted: required_field(json, path, "counted"),
    scope_history: ReadOnlyArray::from_array(
      (optional_field(json, path, "scope_history") : Array[WireScopeDecision]?).unwrap_or([],
      ),
    ),
    selector_text: optional_field(json, path, "selector_text"),
    check_text: required_field(json, path, "check_text"),
    definition_kind: optional_field(json, path, "definition_kind"),
    steps: ReadOnlyArray::from_array(steps),
    finding_count,
    findings: ReadOnlyArray::from_array(findings),
  }
}

///|
/// Evaluation outcome for one gate of the gate policy.
#derive(Eq, Debug)
pub(all) enum WireGateFailures {
  Evaluated(ReadOnlyArray[String])
  Unavailable(reason~ : String)
}

///|
pub impl ToJson for WireGateFailures with fn to_json(self) {
  match self {
    Evaluated(items) =>
      Json::object({
        "Evaluated": Json::array(items.iter().map(Json::string).collect()),
      })
    Unavailable(reason~) =>
      Json::object({
        "Unavailable": Json::object({ "reason": Json::string(reason) }),
      })
  }
}

///|
pub impl @json.FromJson for WireGateFailures with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for WireGateFailures")
  }
  let (name, payload, at) = single_case(cases, path, "WireGateFailures")
  match name {
    "Evaluated" => {
      let items : Array[String] = @json.from_json(payload, path=at)
      Evaluated(ReadOnlyArray::from_array(items))
    }
    "Unavailable" => Unavailable(reason=required_field(payload, at, "reason"))
    _ => raise at.error("unknown WireGateFailures variant \"\{name}\"")
  }
}

///|
/// One gate of the gate policy in a rule plan reply.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireGateEntry {
  name : String
  description : String
  in_allow : Bool
  failing : WireGateFailures
}

///|
/// Summary of the workspace gate policy in a rule plan reply.
#derive(Eq, Debug)
pub(all) struct WireGatePolicy {
  digest : String
  gates : ReadOnlyArray[WireGateEntry]
}

///|
pub impl ToJson for WireGatePolicy with fn to_json(self) {
  Json::object({
    "digest": Json::string(self.digest),
    "gates": Json::array(self.gates.iter().map(g => g.to_json()).collect()),
  })
}

///|
pub impl @json.FromJson for WireGatePolicy with fn from_json(json, path) {
  let gates : Array[WireGateEntry] = required_field(json, path, "gates")
  {
    digest: required_field(json, path, "digest"),
    gates: ReadOnlyArray::from_array(gates),
  }
}

///|
/// One configuration, file, or merge problem reported in a rule plan reply.
#derive(Eq, Debug)
pub(all) enum WireRulePlanProblem {
  Setting(path~ : String, key~ : String, message~ : String)
  File(path~ : String, reason~ : String)
  DuplicateDefinition(rule~ : String, source~ : String, layer~ : WireRuleLayer)
  UnknownRule(
    rule~ : String,
    source~ : WireChangeSource,
    layer~ : WireRuleLayer,
  )
  Merge(rule~ : String, message~ : String)
}

///|
pub impl ToJson for WireRulePlanProblem with fn to_json(self) {
  match self {
    Setting(path~, key~, message~) =>
      Json::object({
        "Setting": Json::object({
          "path": Json::string(path),
          "key": Json::string(key),
          "message": Json::string(message),
        }),
      })
    File(path~, reason~) =>
      Json::object({
        "File": Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      })
    DuplicateDefinition(rule~, source~, layer~) =>
      Json::object({
        "DuplicateDefinition": Json::object({
          "rule": Json::string(rule),
          "source": Json::string(source),
          "layer": layer.to_json(),
        }),
      })
    UnknownRule(rule~, source~, layer~) =>
      Json::object({
        "UnknownRule": Json::object({
          "rule": Json::string(rule),
          "source": source.to_json(),
          "layer": layer.to_json(),
        }),
      })
    Merge(rule~, message~) =>
      Json::object({
        "Merge": Json::object({
          "rule": Json::string(rule),
          "message": Json::string(message),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireRulePlanProblem with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for WireRulePlanProblem")
  }
  let (name, payload, at) = single_case(cases, path, "WireRulePlanProblem")
  match name {
    "Setting" =>
      Setting(
        path=required_field(payload, at, "path"),
        key=required_field(payload, at, "key"),
        message=required_field(payload, at, "message"),
      )
    "File" =>
      File(
        path=required_field(payload, at, "path"),
        reason=required_field(payload, at, "reason"),
      )
    "DuplicateDefinition" =>
      DuplicateDefinition(
        rule=required_field(payload, at, "rule"),
        source=required_field(payload, at, "source"),
        layer=required_field(payload, at, "layer"),
      )
    "UnknownRule" =>
      UnknownRule(
        rule=required_field(payload, at, "rule"),
        source=required_field(payload, at, "source"),
        layer=required_field(payload, at, "layer"),
      )
    "Merge" =>
      Merge(
        rule=required_field(payload, at, "rule"),
        message=required_field(payload, at, "message"),
      )
    _ => raise at.error("unknown WireRulePlanProblem variant \"\{name}\"")
  }
}

///|
/// One kind of work omitted because a request limit stopped evaluation.
#derive(Eq, Debug)
pub(all) enum WireOmittedWork {
  Tests(ReadOnlyArray[String])
  Findings
}

///|
pub impl ToJson for WireOmittedWork with fn to_json(self) {
  match self {
    Tests(policy_keys) =>
      Json::object({
        "Tests": Json::array(policy_keys.iter().map(Json::string).collect()),
      })
    Findings => Json::string("Findings")
  }
}

///|
pub impl @json.FromJson for WireOmittedWork with fn from_json(json, path) {
  match json {
    String("Findings") => Findings
    String(other) =>
      raise path.error("unknown WireOmittedWork variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireOmittedWork")
      match name {
        "Tests" => {
          let keys : Array[String] = @json.from_json(payload, path=at)
          if keys.is_empty() {
            raise at.error("omitted Tests policy key list must not be empty")
          }
          Tests(ReadOnlyArray::from_array(keys))
        }
        _ => raise at.error("unknown WireOmittedWork variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"Findings\" or {\"Tests\":...} for WireOmittedWork",
      )
  }
}

///|
/// Whether a rule plan reply finished all work or stopped at a request limit.
#derive(Eq, Debug)
pub(all) enum WireCompleteness {
  Complete
  Incomplete(omitted~ : ReadOnlyArray[WireOmittedWork])
}

///|
pub impl ToJson for WireCompleteness with fn to_json(self) {
  match self {
    Complete => Json::string("Complete")
    Incomplete(omitted~) =>
      Json::object({
        "Incomplete": Json::object({
          "omitted": Json::array(omitted.iter().map(o => o.to_json()).collect()),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireCompleteness with fn from_json(json, path) {
  match json {
    String("Complete") => Complete
    String(other) =>
      raise path.error("unknown WireCompleteness variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WireCompleteness")
      match name {
        "Incomplete" => {
          let omitted : Array[WireOmittedWork] = required_field(
            payload, at, "omitted",
          )
          if omitted.is_empty() {
            raise at
              .add_key("omitted")
              .error(
                "Incomplete completeness must list at least one omitted item",
              )
          }
          Incomplete(omitted=ReadOnlyArray::from_array(omitted))
        }
        _ => raise at.error("unknown WireCompleteness variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"Complete\" or {\"Incomplete\":...} for WireCompleteness",
      )
  }
}

///|
/// Rule plan payload for one scope of a workspace.
#derive(Eq, Debug)
pub(all) struct WorkspaceRulePlan {
  scope : WireRuleScope
  bundles : ReadOnlyArray[WireRuleBundle]
  policies : ReadOnlyArray[WirePolicy]
  rules : ReadOnlyArray[WirePlannedRule]
  gates : WireGatePolicy
  problems : ReadOnlyArray[WireRulePlanProblem]
  completeness : WireCompleteness
}

///|
pub impl ToJson for WorkspaceRulePlan with fn to_json(self) {
  Json::object({
    "scope": self.scope.to_json(),
    "bundles": Json::array(self.bundles.iter().map(b => b.to_json()).collect()),
    "policies": Json::array(
      self.policies.iter().map(p => p.to_json()).collect(),
    ),
    "rules": Json::array(self.rules.iter().map(r => r.to_json()).collect()),
    "gates": self.gates.to_json(),
    "problems": Json::array(
      self.problems.iter().map(p => p.to_json()).collect(),
    ),
    "completeness": self.completeness.to_json(),
  })
}

///|
pub impl @json.FromJson for WorkspaceRulePlan with fn from_json(json, path) {
  let scope : WireRuleScope = required_field(json, path, "scope")
  let bundles : Array[WireRuleBundle] = required_field(json, path, "bundles")
  let policies : Array[WirePolicy] = required_field(json, path, "policies")
  let rules : Array[WirePlannedRule] = required_field(json, path, "rules")
  let gates : WireGatePolicy = required_field(json, path, "gates")
  let problems : Array[WireRulePlanProblem] = required_field(
    json, path, "problems",
  )
  let completeness : WireCompleteness = required_field(
    json, path, "completeness",
  )

  let bundle_ids : Map[SourceId, Bool] = Map([])
  for i, bundle in bundles {
    if bundle_ids.contains(bundle.source) {
      raise path
        .add_key("bundles")
        .add_index(i)
        .add_key("source")
        .error("duplicate bundle source \"\{bundle.source}\"")
    }
    bundle_ids[bundle.source] = true
  }

  if scope is Bundle(source~) && !bundle_ids.contains(source) {
    raise path
      .add_key("scope")
      .error("scope bundle source \"\{source}\" is not in bundles")
  }

  let policy_keys : Map[String, Bool] = Map([])
  for i, policy in policies {
    if !is_valid_policy_key_text(policy.key) {
      raise path
        .add_key("policies")
        .add_index(i)
        .add_key("key")
        .error("invalid policy key \"\{policy.key}\"")
    }
    if policy_keys.contains(policy.key) {
      raise path
        .add_key("policies")
        .add_index(i)
        .add_key("key")
        .error("duplicate policy key \"\{policy.key}\"")
    }
    policy_keys[policy.key] = true
    for j, bundle_id in policy.in_bundle_plans {
      if !bundle_ids.contains(bundle_id) {
        raise path
          .add_key("policies")
          .add_index(i)
          .add_key("in_bundle_plans")
          .add_index(j)
          .error("unknown bundle source \"\{bundle_id}\"")
      }
    }
  }

  let findings_omitted = match completeness {
    Complete => false
    Incomplete(omitted~) => {
      for i, item in omitted {
        if item is Tests(keys) {
          for j, k in keys {
            if !policy_keys.contains(k) {
              raise path
                .add_key("completeness")
                .add_key("Incomplete")
                .add_key("omitted")
                .add_index(i)
                .add_key("Tests")
                .add_index(j)
                .error("unknown policy key \"\{k}\" in omitted tests")
            }
          }
        }
      }
      omitted.iter().any(o => o is Findings)
    }
  }

  for i, rule in rules {
    if !policy_keys.contains(rule.policy) {
      raise path
        .add_key("rules")
        .add_index(i)
        .add_key("policy")
        .error("unknown policy key \"\{rule.policy}\"")
    }
    for j, finding in rule.findings {
      if finding.evaluated_in is Bundle(source~) && !bundle_ids.contains(source) {
        raise path
          .add_key("rules")
          .add_index(i)
          .add_key("findings")
          .add_index(j)
          .add_key("evaluated_in")
          .error("unknown bundle source \"\{source}\" in finding evaluated_in")
      }
    }
    let expected = if rule.finding_count < max_rule_findings {
      rule.finding_count
    } else {
      max_rule_findings
    }
    let actual = rule.findings.length()
    if findings_omitted {
      if actual > expected {
        raise path
          .add_key("rules")
          .add_index(i)
          .add_key("findings")
          .error(
            "rule \"\{rule.name}\" has \{actual} findings, exceeding limit \{expected}",
          )
      }
    } else if actual != expected {
      raise path
        .add_key("rules")
        .add_index(i)
        .add_key("findings")
        .error(
          "rule \"\{rule.name}\" has \{actual} findings, expected \{expected} for finding_count \{rule.finding_count}",
        )
    }
  }

  {
    scope,
    bundles: ReadOnlyArray::from_array(bundles),
    policies: ReadOnlyArray::from_array(policies),
    rules: ReadOnlyArray::from_array(rules),
    gates,
    problems: ReadOnlyArray::from_array(problems),
    completeness,
  }
}

///|
/// Reply from `read_rule_plan`: either a `WorkspaceRulePlan` or `TooLarge` when
/// the plan exceeds the reply byte limit even without findings or test results.
///
/// `TooLarge` encodes `limit_bytes` and `size_bytes` as JSON strings (MoonBit's
/// standard `Int64` JSON form) so large byte sizes round-trip losslessly across
/// all targets.
#derive(Eq, Debug)
pub(all) enum WireRulePlanReply {
  Plan(WorkspaceRulePlan)
  TooLarge(
    limit_bytes~ : Int64,
    size_bytes~ : Int64,
    policies~ : Int32,
    rules~ : Int32,
  )
}

///|
pub impl ToJson for WireRulePlanReply with fn to_json(self) {
  match self {
    Plan(plan) => Json::object({ "Plan": plan.to_json() })
    TooLarge(limit_bytes~, size_bytes~, policies~, rules~) =>
      Json::object({
        "TooLarge": Json::object({
          "limit_bytes": @json.to_json(limit_bytes),
          "size_bytes": @json.to_json(size_bytes),
          "policies": @json.to_json(policies),
          "rules": @json.to_json(rules),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireRulePlanReply with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for WireRulePlanReply")
  }
  let (name, payload, at) = single_case(cases, path, "WireRulePlanReply")
  match name {
    "Plan" => Plan(@json.from_json(payload, path=at))
    "TooLarge" =>
      TooLarge(
        limit_bytes=required_non_negative_int64(payload, at, "limit_bytes"),
        size_bytes=required_non_negative_int64(payload, at, "size_bytes"),
        policies=required_non_negative_int32(payload, at, "policies"),
        rules=required_non_negative_int32(payload, at, "rules"),
      )
    _ => raise at.error("unknown WireRulePlanReply variant \"\{name}\"")
  }
}

///|
pub extend WireRuleScope with Eq::{not_equal, equal}

///|
pub extend WireRuleScope with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend WireRuleScope with Hash::{hash, hash_combine}

///|
pub extend WireRuleScope with @debug.Debug::{to_repr}

///|
pub extend WireRuleScope with ToJson::{to_json}

///|
pub extend WireRuleScope with @json.FromJson::{from_json}

///|
pub extend ReadRulePlan with Eq::{not_equal, equal}

///|
pub extend ReadRulePlan with @debug.Debug::{to_repr}

///|
pub extend ReadRulePlan with ToJson::{to_json}

///|
pub extend ReadRulePlan with @json.FromJson::{from_json}

///|
pub extend WireRuleLayer with Eq::{not_equal, equal}

///|
pub extend WireRuleLayer with @debug.Debug::{to_repr}

///|
pub extend WireRuleLayer with ToJson::{to_json}

///|
pub extend WireRuleLayer with @json.FromJson::{from_json}

///|
pub extend WireRuleSeverity with Eq::{not_equal, equal}

///|
pub extend WireRuleSeverity with @debug.Debug::{to_repr}

///|
pub extend WireRuleSeverity with ToJson::{to_json}

///|
pub extend WireRuleSeverity with @json.FromJson::{from_json}

///|
pub extend WireRuleBundle with Eq::{not_equal, equal}

///|
pub extend WireRuleBundle with @debug.Debug::{to_repr}

///|
pub extend WireRuleBundle with ToJson::{to_json}

///|
pub extend WireRuleBundle with @json.FromJson::{from_json}

///|
pub extend WirePolicyKind with Eq::{not_equal, equal}

///|
pub extend WirePolicyKind with @debug.Debug::{to_repr}

///|
pub extend WirePolicyKind with ToJson::{to_json}

///|
pub extend WirePolicyKind with @json.FromJson::{from_json}

///|
pub extend WirePolicyCheck with Eq::{not_equal, equal}

///|
pub extend WirePolicyCheck with @debug.Debug::{to_repr}

///|
pub extend WirePolicyCheck with ToJson::{to_json}

///|
pub extend WirePolicyCheck with @json.FromJson::{from_json}

///|
pub extend WireTestsNotRunReason with Eq::{not_equal, equal}

///|
pub extend WireTestsNotRunReason with @debug.Debug::{to_repr}

///|
pub extend WireTestsNotRunReason with ToJson::{to_json}

///|
pub extend WireTestsNotRunReason with @json.FromJson::{from_json}

///|
pub extend WireTestsNotRun with Eq::{not_equal, equal}

///|
pub extend WireTestsNotRun with @debug.Debug::{to_repr}

///|
pub extend WireTestsNotRun with ToJson::{to_json}

///|
pub extend WireTestsNotRun with @json.FromJson::{from_json}

///|
pub extend WirePolicyTests with Eq::{not_equal, equal}

///|
pub extend WirePolicyTests with @debug.Debug::{to_repr}

///|
pub extend WirePolicyTests with ToJson::{to_json}

///|
pub extend WirePolicyTests with @json.FromJson::{from_json}

///|
pub extend WirePolicyFile with Eq::{not_equal, equal}

///|
pub extend WirePolicyFile with @debug.Debug::{to_repr}

///|
pub extend WirePolicyFile with ToJson::{to_json}

///|
pub extend WirePolicyFile with @json.FromJson::{from_json}

///|
pub extend WireReplacedScoring with Eq::{not_equal, equal}

///|
pub extend WireReplacedScoring with @debug.Debug::{to_repr}

///|
pub extend WireReplacedScoring with ToJson::{to_json}

///|
pub extend WireReplacedScoring with @json.FromJson::{from_json}

///|
pub extend WirePolicy with Eq::{not_equal, equal}

///|
pub extend WirePolicy with @debug.Debug::{to_repr}

///|
pub extend WirePolicy with ToJson::{to_json}

///|
pub extend WirePolicy with @json.FromJson::{from_json}

///|
pub extend WireRuleState with Eq::{not_equal, equal}

///|
pub extend WireRuleState with @debug.Debug::{to_repr}

///|
pub extend WireRuleState with ToJson::{to_json}

///|
pub extend WireRuleState with @json.FromJson::{from_json}

///|
pub extend WireCountedFacts with Eq::{not_equal, equal}

///|
pub extend WireCountedFacts with @debug.Debug::{to_repr}

///|
pub extend WireCountedFacts with ToJson::{to_json}

///|
pub extend WireCountedFacts with @json.FromJson::{from_json}

///|
pub extend WireRuleChange with Eq::{not_equal, equal}

///|
pub extend WireRuleChange with @debug.Debug::{to_repr}

///|
pub extend WireRuleChange with ToJson::{to_json}

///|
pub extend WireRuleChange with @json.FromJson::{from_json}

///|
pub extend WireChangeSource with Eq::{not_equal, equal}

///|
pub extend WireChangeSource with @debug.Debug::{to_repr}

///|
pub extend WireChangeSource with ToJson::{to_json}

///|
pub extend WireChangeSource with @json.FromJson::{from_json}

///|
pub extend WireRefusalReason with Eq::{not_equal, equal}

///|
pub extend WireRefusalReason with @debug.Debug::{to_repr}

///|
pub extend WireRefusalReason with ToJson::{to_json}

///|
pub extend WireRefusalReason with @json.FromJson::{from_json}

///|
pub extend WireNotAppliedReason with Eq::{not_equal, equal}

///|
pub extend WireNotAppliedReason with @debug.Debug::{to_repr}

///|
pub extend WireNotAppliedReason with ToJson::{to_json}

///|
pub extend WireNotAppliedReason with @json.FromJson::{from_json}

///|
pub extend WireChangeResult with Eq::{not_equal, equal}

///|
pub extend WireChangeResult with @debug.Debug::{to_repr}

///|
pub extend WireChangeResult with ToJson::{to_json}

///|
pub extend WireChangeResult with @json.FromJson::{from_json}

///|
pub extend WireStepChange with Eq::{not_equal, equal}

///|
pub extend WireStepChange with @debug.Debug::{to_repr}

///|
pub extend WireStepChange with ToJson::{to_json}

///|
pub extend WireStepChange with @json.FromJson::{from_json}

///|
pub extend WireLayerStep with Eq::{not_equal, equal}

///|
pub extend WireLayerStep with @debug.Debug::{to_repr}

///|
pub extend WireLayerStep with ToJson::{to_json}

///|
pub extend WireLayerStep with @json.FromJson::{from_json}

///|
pub extend WireFindingSubject with Eq::{not_equal, equal}

///|
pub extend WireFindingSubject with @debug.Debug::{to_repr}

///|
pub extend WireFindingSubject with ToJson::{to_json}

///|
pub extend WireFindingSubject with @json.FromJson::{from_json}

///|
pub extend WireRuleFinding with Eq::{not_equal, equal}

///|
pub extend WireRuleFinding with @debug.Debug::{to_repr}

///|
pub extend WireRuleFinding with ToJson::{to_json}

///|
pub extend WireRuleFinding with @json.FromJson::{from_json}

///|
pub extend WirePlannedRule with Eq::{not_equal, equal}

///|
pub extend WirePlannedRule with @debug.Debug::{to_repr}

///|
pub extend WirePlannedRule with ToJson::{to_json}

///|
pub extend WirePlannedRule with @json.FromJson::{from_json}

///|
pub extend WireGateFailures with Eq::{not_equal, equal}

///|
pub extend WireGateFailures with @debug.Debug::{to_repr}

///|
pub extend WireGateFailures with ToJson::{to_json}

///|
pub extend WireGateFailures with @json.FromJson::{from_json}

///|
pub extend WireGateEntry with Eq::{not_equal, equal}

///|
pub extend WireGateEntry with @debug.Debug::{to_repr}

///|
pub extend WireGateEntry with ToJson::{to_json}

///|
pub extend WireGateEntry with @json.FromJson::{from_json}

///|
pub extend WireGatePolicy with Eq::{not_equal, equal}

///|
pub extend WireGatePolicy with @debug.Debug::{to_repr}

///|
pub extend WireGatePolicy with ToJson::{to_json}

///|
pub extend WireGatePolicy with @json.FromJson::{from_json}

///|
pub extend WireRulePlanProblem with Eq::{not_equal, equal}

///|
pub extend WireRulePlanProblem with @debug.Debug::{to_repr}

///|
pub extend WireRulePlanProblem with ToJson::{to_json}

///|
pub extend WireRulePlanProblem with @json.FromJson::{from_json}

///|
pub extend WireOmittedWork with Eq::{not_equal, equal}

///|
pub extend WireOmittedWork with @debug.Debug::{to_repr}

///|
pub extend WireOmittedWork with ToJson::{to_json}

///|
pub extend WireOmittedWork with @json.FromJson::{from_json}

///|
pub extend WireCompleteness with Eq::{not_equal, equal}

///|
pub extend WireCompleteness with @debug.Debug::{to_repr}

///|
pub extend WireCompleteness with ToJson::{to_json}

///|
pub extend WireCompleteness with @json.FromJson::{from_json}

///|
pub extend WorkspaceRulePlan with Eq::{not_equal, equal}

///|
pub extend WorkspaceRulePlan with @debug.Debug::{to_repr}

///|
pub extend WorkspaceRulePlan with ToJson::{to_json}

///|
pub extend WorkspaceRulePlan with @json.FromJson::{from_json}

///|
/// Raised when constructing a `WirePolicyKey` or `WireRuleTargetName` with
/// blank text or control characters.
#derive(Eq, Debug)
pub(all) suberror RuleTargetError {
  BlankPolicyKey(String)
  WhitespaceAroundPolicyKey(String)
  ControlCharInPolicyKey(String)
  BlankTargetName(String)
  WhitespaceAroundTargetName(String)
  ControlCharInTargetName(String)
}

///|
fn has_control_char(text : String) -> Bool {
  for i in 0..<text.length() {
    let cu = text.code_unit_at(i)
    if cu < 0x20 || cu == 0x7F {
      return true
    }
  }
  false
}

///|
/// Validated non-blank workspace policy key from `read_rule_plan` (for example
/// `root:pack:rules/decisions.yaml`).
#derive(Eq, Compare, Hash, Debug)
pub struct WirePolicyKey {
  priv text : String
}

///|
/// Constructs a validated `WirePolicyKey`, rejecting blank strings and ASCII
/// control characters.
pub fn WirePolicyKey::WirePolicyKey(
  text : String,
) -> WirePolicyKey raise RuleTargetError {
  if text.trim().is_empty() {
    raise BlankPolicyKey(text)
  }
  if has_control_char(text) {
    raise ControlCharInPolicyKey(text)
  }
  if text.trim().to_owned() != text {
    raise WhitespaceAroundPolicyKey(text)
  }
  { text, }
}

///|
/// Returns the raw policy key text.
pub fn WirePolicyKey::as_str(self : WirePolicyKey) -> String {
  self.text
}

///|
pub impl ToJson for WirePolicyKey with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WirePolicyKey with fn from_json(json, path) {
  let raw : String = @json.from_json(json, path~)
  WirePolicyKey(raw) catch {
    BlankPolicyKey(_) | BlankTargetName(_) =>
      raise path.error("policy key must not be blank")
    WhitespaceAroundPolicyKey(_) | WhitespaceAroundTargetName(_) =>
      raise path.error(
        "policy key must not have leading or trailing whitespace",
      )
    ControlCharInPolicyKey(_) | ControlCharInTargetName(_) =>
      raise path.error("policy key must not contain control characters")
  }
}

///|
/// Validated non-blank rule or gate name for `read_rule_definition`.
#derive(Eq, Compare, Hash, Debug)
pub struct WireRuleTargetName {
  priv text : String
}

///|
/// Constructs a validated `WireRuleTargetName`, rejecting blank strings,
/// leading/trailing whitespace, and ASCII control characters.
pub fn WireRuleTargetName::WireRuleTargetName(
  text : String,
) -> WireRuleTargetName raise RuleTargetError {
  if text.trim().is_empty() {
    raise BlankTargetName(text)
  }
  if has_control_char(text) {
    raise ControlCharInTargetName(text)
  }
  if text.trim().to_owned() != text {
    raise WhitespaceAroundTargetName(text)
  }
  { text, }
}

///|
/// Returns the raw rule or gate name text.
pub fn WireRuleTargetName::as_str(self : WireRuleTargetName) -> String {
  self.text
}

///|
pub impl ToJson for WireRuleTargetName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireRuleTargetName with fn from_json(json, path) {
  let raw : String = @json.from_json(json, path~)
  WireRuleTargetName(raw) catch {
    BlankTargetName(_) | BlankPolicyKey(_) =>
      raise path.error("target name must not be blank")
    WhitespaceAroundTargetName(_) | WhitespaceAroundPolicyKey(_) =>
      raise path.error(
        "target name must not have leading or trailing whitespace",
      )
    ControlCharInTargetName(_) | ControlCharInPolicyKey(_) =>
      raise path.error("target name must not contain control characters")
  }
}

///|
/// Target rule or gate whose declarative definition should be read.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireRuleDefinitionTarget {
  /// A rule identified by its workspace policy key (for example
  /// `root:pack:rules/decisions.yaml` or `bundle:<source_id>:rego:policies/review.rego`)
  /// and rule name.
  Rule(policy~ : WirePolicyKey, name~ : WireRuleTargetName)
  /// A gate in the built-in `mc.gates` policy, identified by display name
  /// (such as `"Scorecard Floor"`) or Rego rule name (such as `"score_floor_ok"`).
  Gate(name~ : WireRuleTargetName)
}

///|
/// Constructs a validated `Rule` definition target.
pub fn WireRuleDefinitionTarget::rule(
  policy~ : String,
  name~ : String,
) -> WireRuleDefinitionTarget raise RuleTargetError {
  Rule(policy=WirePolicyKey(policy), name=WireRuleTargetName(name))
}

///|
/// Constructs a validated `Gate` definition target.
pub fn WireRuleDefinitionTarget::gate(
  name~ : String,
) -> WireRuleDefinitionTarget raise RuleTargetError {
  Gate(name=WireRuleTargetName(name))
}

///|
pub impl ToJson for WireRuleDefinitionTarget with fn to_json(self) {
  match self {
    Rule(policy~, name~) =>
      Json::object({
        "Rule": Json::object({
          "policy": policy.to_json(),
          "name": name.to_json(),
        }),
      })
    Gate(name~) =>
      Json::object({ "Gate": Json::object({ "name": name.to_json() }) })
  }
}

///|
pub impl @json.FromJson for WireRuleDefinitionTarget with fn from_json(
  json,
  path,
) {
  guard json is Object(cases) else {
    raise path.error(
      "expected a single-key object for WireRuleDefinitionTarget",
    )
  }
  let (name, payload, at) = single_case(cases, path, "WireRuleDefinitionTarget")
  match name {
    "Rule" =>
      Rule(
        policy=required_field(payload, at, "policy"),
        name=required_field(payload, at, "name"),
      )
    "Gate" => Gate(name=required_field(payload, at, "name"))
    _ => raise at.error("unknown WireRuleDefinitionTarget variant \"\{name}\"")
  }
}

///|
/// Request to `read_rule_definition`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReadRuleDefinition {
  workspace : WorkspaceRef
  target : WireRuleDefinitionTarget
}

///|
/// Declarative source language returned by `read_rule_definition`.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireDefinitionLanguage {
  Yaml
  Rego
}

///|
pub impl ToJson for WireDefinitionLanguage with fn to_json(self) {
  match self {
    Yaml => Json::string("Yaml")
    Rego => Json::string("Rego")
  }
}

///|
pub impl @json.FromJson for WireDefinitionLanguage with fn from_json(json, path) {
  match json {
    String("Yaml") => Yaml
    String("Rego") => Rego
    String(other) =>
      raise path.error("unknown WireDefinitionLanguage variant \"\{other}\"")
    _ => raise path.error("expected a string for WireDefinitionLanguage")
  }
}

///|
/// Raised when constructing a `WireLineSpan` with a non-positive start line or
/// an end line before the start line.
#derive(Eq, Debug)
pub(all) suberror LineSpanError {
  NonPositiveStart(Int32)
  EndBeforeStart(start~ : Int32, end~ : Int32)
}

///|
/// 1-based inclusive line span within a source file or built-in policy module.
#derive(Eq, Debug)
pub struct WireLineSpan {
  priv start_line : Int32
  priv end_line : Int32
}

///|
/// Constructs a validated 1-based inclusive `WireLineSpan`.
pub fn WireLineSpan::WireLineSpan(
  start_line~ : Int32,
  end_line~ : Int32,
) -> WireLineSpan raise LineSpanError {
  if start_line < 1 {
    raise NonPositiveStart(start_line)
  }
  if end_line < start_line {
    raise EndBeforeStart(start=start_line, end=end_line)
  }
  { start_line, end_line, }
}

///|
/// Returns the 1-based inclusive starting line number.
pub fn WireLineSpan::start_line(self : WireLineSpan) -> Int32 {
  self.start_line
}

///|
/// Returns the 1-based inclusive ending line number.
pub fn WireLineSpan::end_line(self : WireLineSpan) -> Int32 {
  self.end_line
}

///|
pub impl ToJson for WireLineSpan with fn to_json(self) {
  Json::object({
    "start_line": @json.to_json(self.start_line),
    "end_line": @json.to_json(self.end_line),
  })
}

///|
pub impl @json.FromJson for WireLineSpan with fn from_json(json, path) {
  let start_line = required_positive_int32(json, path, "start_line")
  let end_line = required_positive_int32(json, path, "end_line")
  WireLineSpan(start_line~, end_line~) catch {
    NonPositiveStart(n) =>
      raise path.add_key("start_line").error("start_line \{n} must be >= 1")
    EndBeforeStart(start~, end~) =>
      raise path
        .add_key("end_line")
        .error("end_line \{end} must be >= start_line \{start}")
  }
}

///|
/// Reply from `read_rule_definition`.
#derive(Eq, Debug)
pub(all) enum WireRuleDefinitionReply {
  /// Declarative YAML or Rego source extracted for the requested rule or gate.
  Source(
    kind~ : WireRuleDefinitionKind,
    language~ : WireDefinitionLanguage,
    source~ : String,
    path~ : String?,
    span~ : WireLineSpan?,
    digest~ : String?,
    note~ : String?,
  )
  /// The target rule is implemented in the built-in engine rather than a
  /// declarative YAML or Rego source.
  BuiltInEngine(policy~ : String, name~ : String, summary~ : String)
  /// The target policy, rule, or gate was not found in the workspace.
  NotFound(reason~ : String)
  /// The backing policy file could not be read or parsed (for example, too
  /// large, outside the workspace root, unreadable, or invalid syntax).
  Unavailable(path~ : String?, reason~ : String)
}

///|
pub impl ToJson for WireRuleDefinitionReply with fn to_json(self) {
  match self {
    Source(kind~, language~, source~, path~, span~, digest~, note~) => {
      let obj : Map[String, Json] = Map([
        ("kind", kind.to_json()),
        ("language", language.to_json()),
        ("source", Json::string(source)),
      ])
      if path is Some(p) {
        obj["path"] = Json::string(p)
      }
      if span is Some(s) {
        obj["span"] = s.to_json()
      }
      if digest is Some(d) {
        obj["digest"] = Json::string(d)
      }
      if note is Some(n) {
        obj["note"] = Json::string(n)
      }
      Json::object({ "Source": Json::object(obj) })
    }
    BuiltInEngine(policy~, name~, summary~) =>
      Json::object({
        "BuiltInEngine": Json::object({
          "policy": Json::string(policy),
          "name": Json::string(name),
          "summary": Json::string(summary),
        }),
      })
    NotFound(reason~) =>
      Json::object({
        "NotFound": Json::object({ "reason": Json::string(reason) }),
      })
    Unavailable(path~, reason~) => {
      let obj : Map[String, Json] = Map([("reason", Json::string(reason))])
      if path is Some(p) {
        obj["path"] = Json::string(p)
      }
      Json::object({ "Unavailable": Json::object(obj) })
    }
  }
}

///|
pub impl @json.FromJson for WireRuleDefinitionReply with fn from_json(
  json,
  path,
) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for WireRuleDefinitionReply")
  }
  let (name, payload, at) = single_case(cases, path, "WireRuleDefinitionReply")
  match name {
    "Source" => {
      let kind : WireRuleDefinitionKind = required_field(payload, at, "kind")
      let language : WireDefinitionLanguage = required_field(
        payload, at, "language",
      )
      let expected_language : WireDefinitionLanguage = match kind {
        YamlRulePack => Yaml
        RegoPolicy | BuiltInRego => Rego
      }
      if language != expected_language {
        raise at
          .add_key("language")
          .error("definition language does not match definition kind")
      }
      let source : String = required_field(payload, at, "source")
      if source.is_empty() {
        raise at.add_key("source").error("definition source must not be empty")
      }
      let file_path : String? = optional_field(payload, at, "path")
      if file_path is Some(p) && p.trim().is_empty() {
        raise at.add_key("path").error("definition path must not be blank")
      }
      let digest : String? = optional_field(payload, at, "digest")
      if digest is Some(d) && d.trim().is_empty() {
        raise at.add_key("digest").error("definition digest must not be blank")
      }
      let note : String? = optional_field(payload, at, "note")
      if note is Some(n) && n.trim().is_empty() {
        raise at.add_key("note").error("definition note must not be blank")
      }
      Source(
        kind~,
        language~,
        source~,
        path=file_path,
        span=optional_field(payload, at, "span"),
        digest~,
        note~,
      )
    }
    "BuiltInEngine" => {
      let policy : String = required_field(payload, at, "policy")
      if policy.trim().is_empty() {
        raise at.add_key("policy").error("policy must not be blank")
      }
      let rule_name : String = required_field(payload, at, "name")
      if rule_name.trim().is_empty() {
        raise at.add_key("name").error("name must not be blank")
      }
      let summary : String = required_field(payload, at, "summary")
      if summary.trim().is_empty() {
        raise at.add_key("summary").error("summary must not be blank")
      }
      BuiltInEngine(policy~, name=rule_name, summary~)
    }
    "NotFound" => {
      let reason : String = required_field(payload, at, "reason")
      if reason.trim().is_empty() {
        raise at.add_key("reason").error("reason must not be blank")
      }
      NotFound(reason~)
    }
    "Unavailable" => {
      let file_path : String? = optional_field(payload, at, "path")
      if file_path is Some(p) && p.trim().is_empty() {
        raise at.add_key("path").error("path must not be blank")
      }
      let reason : String = required_field(payload, at, "reason")
      if reason.trim().is_empty() {
        raise at.add_key("reason").error("reason must not be blank")
      }
      Unavailable(path=file_path, reason~)
    }
    _ => raise at.error("unknown WireRuleDefinitionReply variant \"\{name}\"")
  }
}

///|
pub extend WireRulePlanReply with Eq::{not_equal, equal}

///|
pub extend WireRulePlanReply with @debug.Debug::{to_repr}

///|
pub extend WireRulePlanReply with ToJson::{to_json}

///|
pub extend WireRulePlanReply with @json.FromJson::{from_json}

///|
pub extend WireRuleDefinitionKind with Eq::{not_equal, equal}

///|
pub extend WireRuleDefinitionKind with Compare::{
  op_lt,
  op_le,
  op_ge,
  compare,
  op_gt,
}

///|
pub extend WireRuleDefinitionKind with Hash::{hash, hash_combine}

///|
pub extend WireRuleDefinitionKind with @debug.Debug::{to_repr}

///|
pub extend WireRuleDefinitionKind with ToJson::{to_json}

///|
pub extend WireRuleDefinitionKind with @json.FromJson::{from_json}

///|
pub extend RuleTargetError with Eq::{not_equal, equal}

///|
pub extend RuleTargetError with @debug.Debug::{to_repr}

///|
pub extend WirePolicyKey with Eq::{not_equal, equal}

///|
pub extend WirePolicyKey with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend WirePolicyKey with Hash::{hash, hash_combine}

///|
pub extend WirePolicyKey with @debug.Debug::{to_repr}

///|
pub extend WirePolicyKey with ToJson::{to_json}

///|
pub extend WirePolicyKey with @json.FromJson::{from_json}

///|
pub extend WireRuleTargetName with Eq::{not_equal, equal}

///|
pub extend WireRuleTargetName with Compare::{
  op_lt,
  op_le,
  op_ge,
  compare,
  op_gt,
}

///|
pub extend WireRuleTargetName with Hash::{hash, hash_combine}

///|
pub extend WireRuleTargetName with @debug.Debug::{to_repr}

///|
pub extend WireRuleTargetName with ToJson::{to_json}

///|
pub extend WireRuleTargetName with @json.FromJson::{from_json}

///|
pub extend LineSpanError with Eq::{not_equal, equal}

///|
pub extend LineSpanError with @debug.Debug::{to_repr}

///|
pub extend WireRuleDefinitionTarget with Eq::{not_equal, equal}

///|
pub extend WireRuleDefinitionTarget with Compare::{
  op_lt,
  op_le,
  op_ge,
  compare,
  op_gt,
}

///|
pub extend WireRuleDefinitionTarget with Hash::{hash, hash_combine}

///|
pub extend WireRuleDefinitionTarget with @debug.Debug::{to_repr}

///|
pub extend WireRuleDefinitionTarget with ToJson::{to_json}

///|
pub extend WireRuleDefinitionTarget with @json.FromJson::{from_json}

///|
pub extend ReadRuleDefinition with Eq::{not_equal, equal}

///|
pub extend ReadRuleDefinition with @debug.Debug::{to_repr}

///|
pub extend ReadRuleDefinition with ToJson::{to_json}

///|
pub extend ReadRuleDefinition with @json.FromJson::{from_json}

///|
pub extend WireDefinitionLanguage with Eq::{not_equal, equal}

///|
pub extend WireDefinitionLanguage with Compare::{
  op_lt,
  op_le,
  op_ge,
  compare,
  op_gt,
}

///|
pub extend WireDefinitionLanguage with Hash::{hash, hash_combine}

///|
pub extend WireDefinitionLanguage with @debug.Debug::{to_repr}

///|
pub extend WireDefinitionLanguage with ToJson::{to_json}

///|
pub extend WireDefinitionLanguage with @json.FromJson::{from_json}

///|
pub extend WireLineSpan with Eq::{not_equal, equal}

///|
pub extend WireLineSpan with @debug.Debug::{to_repr}

///|
pub extend WireLineSpan with ToJson::{to_json}

///|
pub extend WireLineSpan with @json.FromJson::{from_json}

///|
pub extend WireRuleDefinitionReply with Eq::{not_equal, equal}

///|
pub extend WireRuleDefinitionReply with @debug.Debug::{to_repr}

///|
pub extend WireRuleDefinitionReply with ToJson::{to_json}

///|
pub extend WireRuleDefinitionReply with @json.FromJson::{from_json}
