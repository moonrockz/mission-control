// Wire DTOs, smart-constructed identifiers, and JSON codecs for durable live
// workflow runs (`start_live_run`, `advance_live_run`, `record_run_step`,
// `show_live_run`, `list_run_audit`, `live_run_changed`, and `Run.live` /
// `RunsReport.live_runs`; design LRUN-2, LRUN-3, LRUN-4, LRUN-5).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.

///|
/// Raised when constructing a live-run wire identifier, matcher, selector, or
/// binding breaks its domain rules.
#derive(Eq, Debug)
pub(all) suberror LiveRunWireError {
  InvalidLiveRunId(text~ : String, reason~ : String)
  InvalidWorkItemRef(text~ : String, reason~ : String)
  InvalidRunProductRef(text~ : String, reason~ : String)
  InvalidActionItemId(text~ : String, reason~ : String)
  InvalidActorRef(text~ : String, reason~ : String)
  InvalidWorkflowDigest(text~ : String, reason~ : String)
  InvalidModelSelector(text~ : String, reason~ : String)
  InvalidModelMatcher(reason~ : String)
  InvalidLiveRunBinding(reason~ : String)
}

///|
/// Human-readable description of a `LiveRunWireError`.
pub fn LiveRunWireError::message(self : LiveRunWireError) -> String {
  match self {
    InvalidLiveRunId(text~, reason~) =>
      "the live run id \"\{text}\" is invalid: \{reason}"
    InvalidWorkItemRef(text~, reason~) =>
      "the work item reference \"\{text}\" is invalid: \{reason}"
    InvalidRunProductRef(text~, reason~) =>
      "the product reference \"\{text}\" is invalid: \{reason}"
    InvalidActionItemId(text~, reason~) =>
      "the action item id \"\{text}\" is invalid: \{reason}"
    InvalidActorRef(text~, reason~) =>
      "the actor reference \"\{text}\" is invalid: \{reason}"
    InvalidWorkflowDigest(text~, reason~) =>
      "the workflow digest \"\{text}\" is invalid: \{reason}"
    InvalidModelSelector(text~, reason~) =>
      "the model selector \"\{text}\" is invalid: \{reason}"
    InvalidModelMatcher(reason~) => "the model matcher is invalid: \{reason}"
    InvalidLiveRunBinding(reason~) =>
      "the live run binding is invalid: \{reason}"
  }
}

///|
fn is_ascii_alnum(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

///|
fn is_live_run_id_char(c : Char) -> Bool {
  is_ascii_alnum(c) || c == '_' || c == '-'
}

///|
fn validate_compact_id(text : String, max_len : Int32) -> String? {
  let mut count = 0
  for c in text {
    if count == 0 {
      if !is_ascii_alnum(c) {
        return Some("must start with an ASCII letter or digit")
      }
    } else if !is_live_run_id_char(c) {
      return Some("may contain only ASCII letters, digits, '_' and '-'")
    }
    count += 1
  }
  if count == 0 {
    return Some("must not be empty")
  }
  if count > max_len {
    return Some("must have at most \{max_len} characters")
  }
  None
}

///|
fn validate_non_blank_token(text : String, max_len : Int32) -> String? {
  let mut count = 0
  for c in text {
    let code = c.to_int()
    if code <= 0x20 || code == 0x7f {
      return Some("must not contain whitespace or control characters")
    }
    count += 1
  }
  if count == 0 {
    return Some("must not be empty")
  }
  if count > max_len {
    return Some("must have at most \{max_len} characters")
  }
  None
}

///|
/// Identifier of a durable live workflow run (`1..64` ASCII `[A-Za-z0-9_-]`,
/// starting with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct LiveRunId {
  text : String
}

///|
/// Parses a `LiveRunId`.
pub fn LiveRunId::LiveRunId(text : String) -> LiveRunId raise LiveRunWireError {
  if validate_compact_id(text, 64) is Some(reason) {
    raise InvalidLiveRunId(text~, reason~)
  }
  { text, }
}

///|
/// Returns the raw identifier text.
pub fn LiveRunId::to_string(self : LiveRunId) -> String {
  self.text
}

///|
pub impl Show for LiveRunId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for LiveRunId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for LiveRunId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for LiveRunId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  LiveRunId::LiveRunId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Reference to an external or canonical work item (for example `issue#117` or
/// `mc-abc`).
#derive(Eq, Hash, Debug)
struct WorkItemRef {
  text : String
}

///|
/// Parses a `WorkItemRef` (1..128 characters, no whitespace or control chars).
pub fn WorkItemRef::WorkItemRef(
  text : String,
) -> WorkItemRef raise LiveRunWireError {
  if validate_non_blank_token(text, 128) is Some(reason) {
    raise InvalidWorkItemRef(text~, reason~)
  }
  { text, }
}

///|
pub fn WorkItemRef::to_string(self : WorkItemRef) -> String {
  self.text
}

///|
pub impl Show for WorkItemRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WorkItemRef with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WorkItemRef with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WorkItemRef with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WorkItemRef::WorkItemRef(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Reference to a declared product or suite for live-run binding.
#derive(Eq, Hash, Debug)
struct RunProductRef {
  text : String
}

///|
/// Parses a `RunProductRef` (1..128 characters, no whitespace or control chars).
pub fn RunProductRef::RunProductRef(
  text : String,
) -> RunProductRef raise LiveRunWireError {
  if validate_non_blank_token(text, 128) is Some(reason) {
    raise InvalidRunProductRef(text~, reason~)
  }
  { text, }
}

///|
pub fn RunProductRef::to_string(self : RunProductRef) -> String {
  self.text
}

///|
pub impl Show for RunProductRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for RunProductRef with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for RunProductRef with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for RunProductRef with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  RunProductRef::RunProductRef(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Identifier of a fail-closed blocked action item (`1..64` `[A-Za-z0-9_-]`,
/// starting with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct ActionItemId {
  text : String
}

///|
/// Parses an `ActionItemId`.
pub fn ActionItemId::ActionItemId(
  text : String,
) -> ActionItemId raise LiveRunWireError {
  if validate_compact_id(text, 64) is Some(reason) {
    raise InvalidActionItemId(text~, reason~)
  }
  { text, }
}

///|
pub fn ActionItemId::to_string(self : ActionItemId) -> String {
  self.text
}

///|
pub impl Show for ActionItemId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for ActionItemId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for ActionItemId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for ActionItemId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ActionItemId::ActionItemId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Actor reference recorded on step executions (for example `role:architect` or
/// `user:alice`).
#derive(Eq, Hash, Debug)
struct ActorRef {
  text : String
}

///|
/// Parses an `ActorRef` (1..128 characters, no whitespace or control chars).
pub fn ActorRef::ActorRef(text : String) -> ActorRef raise LiveRunWireError {
  if validate_non_blank_token(text, 128) is Some(reason) {
    raise InvalidActorRef(text~, reason~)
  }
  { text, }
}

///|
pub fn ActorRef::to_string(self : ActorRef) -> String {
  self.text
}

///|
pub impl Show for ActorRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for ActorRef with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for ActorRef with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for ActorRef with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ActorRef::ActorRef(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Deterministic digest pinning the resolved `EffectiveWorkflow` when a live
/// run starts (for example `sha256:<64-lowercase-hex>`).
#derive(Eq, Hash, Debug)
struct WorkflowDigest {
  text : String
}

///|
fn is_lower_hex(c : Char) -> Bool {
  (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
}

///|
/// Parses a `WorkflowDigest` of the form `<algo>:<hex>` where `<algo>` is
/// lowercase ASCII `[a-z0-9]{2,16}` and `<hex>` is `16..128` lowercase hex
/// characters.
pub fn WorkflowDigest::WorkflowDigest(
  text : String,
) -> WorkflowDigest raise LiveRunWireError {
  match text.find(":") {
    None =>
      raise InvalidWorkflowDigest(
        text~,
        reason="must have the form <algo>:<hex>",
      )
    Some(colon) => {
      let algo = text[:colon].to_owned()
      let hex = text[colon + 1:].to_owned()
      if algo.length() < 2 || algo.length() > 16 {
        raise InvalidWorkflowDigest(
          text~,
          reason="algorithm prefix must have 2 to 16 characters",
        )
      }
      for c in algo {
        if !((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')) {
          raise InvalidWorkflowDigest(
            text~,
            reason="algorithm prefix must be lowercase alphanumeric",
          )
        }
      }
      if hex.length() < 16 || hex.length() > 128 {
        raise InvalidWorkflowDigest(
          text~,
          reason="hex digest must have 16 to 128 characters",
        )
      }
      for c in hex {
        if !is_lower_hex(c) {
          raise InvalidWorkflowDigest(
            text~,
            reason="digest must be lowercase hexadecimal",
          )
        }
      }
      { text, }
    }
  }
}

///|
pub fn WorkflowDigest::to_string(self : WorkflowDigest) -> String {
  self.text
}

///|
pub impl Show for WorkflowDigest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WorkflowDigest with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WorkflowDigest with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WorkflowDigest with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WorkflowDigest::WorkflowDigest(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Hierarchy level of a live workflow run.
#derive(Eq, Hash, Debug)
pub(all) enum LiveRunLevel {
  Campaign
  Wave
  Change
  SubWorkflow
}

///|
fn LiveRunLevel::json_name(self : LiveRunLevel) -> String {
  match self {
    Campaign => "Campaign"
    Wave => "Wave"
    Change => "Change"
    SubWorkflow => "SubWorkflow"
  }
}

///|
/// Short kebab-case label used by CLI options and text output.
pub fn LiveRunLevel::label(self : LiveRunLevel) -> String {
  match self {
    Campaign => "campaign"
    Wave => "wave"
    Change => "change"
    SubWorkflow => "sub-workflow"
  }
}

///|
/// Parses a CLI level label (`campaign`, `wave`, `change`, `sub-workflow`).
pub fn LiveRunLevel::of_label(text : String) -> LiveRunLevel? {
  match text.to_lower() {
    "campaign" => Some(Campaign)
    "wave" => Some(Wave)
    "change" => Some(Change)
    "sub-workflow" | "subworkflow" => Some(SubWorkflow)
    _ => None
  }
}

///|
pub impl ToJson for LiveRunLevel with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for LiveRunLevel with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Campaign, Wave, Change, SubWorkflow],
    LiveRunLevel::json_name,
  )
}

///|
/// Lifecycle status of a live workflow run.
#derive(Eq, Hash, Debug)
pub(all) enum LiveRunStatus {
  Active
  Blocked
  Completed
  Cancelled
}

///|
fn LiveRunStatus::json_name(self : LiveRunStatus) -> String {
  match self {
    Active => "Active"
    Blocked => "Blocked"
    Completed => "Completed"
    Cancelled => "Cancelled"
  }
}

///|
/// Human-readable status text.
pub fn LiveRunStatus::label(self : LiveRunStatus) -> String {
  self.json_name()
}

///|
pub impl ToJson for LiveRunStatus with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for LiveRunStatus with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Active, Blocked, Completed, Cancelled],
    LiveRunStatus::json_name,
  )
}

///|
/// Execution outcome reported for a live workflow run step.
#derive(Eq, Hash, Debug)
pub(all) enum StepExecutionOutcome {
  Succeeded
  Failed
  Cancelled
}

///|
fn StepExecutionOutcome::json_name(self : StepExecutionOutcome) -> String {
  match self {
    Succeeded => "Succeeded"
    Failed => "Failed"
    Cancelled => "Cancelled"
  }
}

///|
pub fn StepExecutionOutcome::label(self : StepExecutionOutcome) -> String {
  match self {
    Succeeded => "succeeded"
    Failed => "failed"
    Cancelled => "cancelled"
  }
}

///|
pub fn StepExecutionOutcome::of_label(text : String) -> StepExecutionOutcome? {
  match text.to_lower() {
    "succeeded" => Some(Succeeded)
    "failed" => Some(Failed)
    "cancelled" | "canceled" => Some(Cancelled)
    _ => None
  }
}

///|
pub impl ToJson for StepExecutionOutcome with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for StepExecutionOutcome with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Succeeded, Failed, Cancelled],
    StepExecutionOutcome::json_name,
  )
}

///|
/// Outcome of an authoritative server-side model-policy evaluation.
#derive(Eq, Hash, Debug)
pub(all) enum WireAuditOutcome {
  Selected
  Blocked
}

///|
fn WireAuditOutcome::json_name(self : WireAuditOutcome) -> String {
  match self {
    Selected => "Selected"
    Blocked => "Blocked"
  }
}

///|
pub impl ToJson for WireAuditOutcome with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireAuditOutcome with fn from_json(json, path) {
  case_of_name(json, path, [Selected, Blocked], WireAuditOutcome::json_name)
}

///|
fn has_glob_wildcard(text : String) -> Bool {
  text.iter().any(c => c == '*' || c == '?' || c == '[')
}

///|
/// Exact `(provider, id)` model selector wire DTO with no glob wildcards.
#derive(Eq, Compare, Hash, Debug)
struct WireExactModelSelector {
  provider : String
  id : String
}

///|
/// Constructs a validated `WireExactModelSelector`.
pub fn WireExactModelSelector::WireExactModelSelector(
  provider~ : String,
  id~ : String,
) -> WireExactModelSelector raise LiveRunWireError {
  if validate_non_blank_token(provider, 64) is Some(reason) {
    raise InvalidModelSelector(text=provider, reason="provider \{reason}")
  }
  if validate_non_blank_token(id, 128) is Some(reason) {
    raise InvalidModelSelector(text=id, reason="id \{reason}")
  }
  if has_glob_wildcard(provider) || has_glob_wildcard(id) {
    raise InvalidModelSelector(
      text="\{provider}/\{id}",
      reason="exact model selector must not contain glob wildcards",
    )
  }
  { provider, id, }
}

///|
/// Parses shorthand `provider/id` syntax into a `WireExactModelSelector`.
pub fn WireExactModelSelector::parse_shorthand(
  text : String,
) -> WireExactModelSelector raise LiveRunWireError {
  match text.find("/") {
    None =>
      raise InvalidModelSelector(
        text~,
        reason="expected exact selector in provider/id form",
      )
    Some(slash) => {
      let provider = text[:slash].to_owned()
      let id = text[slash + 1:].to_owned()
      WireExactModelSelector::WireExactModelSelector(provider~, id~)
    }
  }
}

///|
pub fn WireExactModelSelector::provider(
  self : WireExactModelSelector,
) -> String {
  self.provider
}

///|
pub fn WireExactModelSelector::id(self : WireExactModelSelector) -> String {
  self.id
}

///|
pub fn WireExactModelSelector::to_string(
  self : WireExactModelSelector,
) -> String {
  "\{self.provider}/\{self.id}"
}

///|
pub impl Show for WireExactModelSelector with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
pub impl ToJson for WireExactModelSelector with fn to_json(self) {
  Json::object({
    "provider": Json::string(self.provider),
    "id": Json::string(self.id),
  })
}

///|
pub impl @json.FromJson for WireExactModelSelector with fn from_json(json, path) {
  let provider : String = required_field(json, path, "provider")
  let id : String = required_field(json, path, "id")
  WireExactModelSelector::WireExactModelSelector(provider~, id~) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Structured glob matcher wire DTO aligned with Change 2 `ModelMatcher`.
/// At least one of `provider`, `family`, `version`, or `id` must be present.
#derive(Eq, Debug)
struct WireModelMatcher {
  provider : String?
  family : String?
  version : String?
  id : String?
}

///|
/// Constructs a validated `WireModelMatcher`.
pub fn WireModelMatcher::WireModelMatcher(
  provider? : String,
  family? : String,
  version? : String,
  id? : String,
) -> WireModelMatcher raise LiveRunWireError {
  guard provider is Some(_) ||
    family is Some(_) ||
    version is Some(_) ||
    id is Some(_) else {
    raise InvalidModelMatcher(
      reason="matcher must specify at least one of provider, family, version, or id",
    )
  }
  for
    pair in [
      ("provider", provider),
      ("family", family),
      ("version", version),
      ("id", id),
    ] {
    if pair.1 is Some(text) {
      if validate_non_blank_token(text, 128) is Some(reason) {
        raise InvalidModelMatcher(reason="\{pair.0} \{reason}")
      }
    }
  }
  { provider, family, version, id, }
}

///|
pub fn WireModelMatcher::provider(self : WireModelMatcher) -> String? {
  self.provider
}

///|
pub fn WireModelMatcher::family(self : WireModelMatcher) -> String? {
  self.family
}

///|
pub fn WireModelMatcher::version(self : WireModelMatcher) -> String? {
  self.version
}

///|
pub fn WireModelMatcher::id(self : WireModelMatcher) -> String? {
  self.id
}

///|
pub impl ToJson for WireModelMatcher with fn to_json(self) {
  let obj : Map[String, Json] = Map([])
  if self.provider is Some(v) {
    obj["provider"] = Json::string(v)
  }
  if self.family is Some(v) {
    obj["family"] = Json::string(v)
  }
  if self.version is Some(v) {
    obj["version"] = Json::string(v)
  }
  if self.id is Some(v) {
    obj["id"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireModelMatcher with fn from_json(json, path) {
  let provider : String? = optional_field(json, path, "provider")
  let family : String? = optional_field(json, path, "family")
  let version : String? = optional_field(json, path, "version")
  let id : String? = optional_field(json, path, "id")
  WireModelMatcher::WireModelMatcher(provider?, family?, version?, id?) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Structured model-policy layer wire DTO aligned with Change 2 `LevelPolicy`.
#derive(Eq, Debug)
pub(all) struct WirePolicyLayer {
  default_model : WireExactModelSelector?
  allow : ReadOnlyArray[WireModelMatcher]
  exclude : ReadOnlyArray[WireModelMatcher]
  different_family_from : ReadOnlyArray[String]
  different_model_from : ReadOnlyArray[String]
  rego_source : String?
}

///|
/// Empty `WirePolicyLayer` adding no restrictions or default.
pub fn WirePolicyLayer::empty() -> WirePolicyLayer {
  {
    default_model: None,
    allow: [],
    exclude: [],
    different_family_from: [],
    different_model_from: [],
    rego_source: None,
  }
}

///|
/// True when no field of this policy layer is populated.
pub fn WirePolicyLayer::is_empty(self : WirePolicyLayer) -> Bool {
  self.default_model is None &&
  self.allow.is_empty() &&
  self.exclude.is_empty() &&
  self.different_family_from.is_empty() &&
  self.different_model_from.is_empty() &&
  self.rego_source is None
}

///|
pub impl ToJson for WirePolicyLayer with fn to_json(self) {
  let obj : Map[String, Json] = Map([])
  if self.default_model is Some(d) {
    obj["default_model"] = d.to_json()
  }
  if !self.allow.is_empty() {
    obj["allow"] = Json::array(
      self.allow.iter().map(m => m.to_json()).collect(),
    )
  }
  if !self.exclude.is_empty() {
    obj["exclude"] = Json::array(
      self.exclude.iter().map(m => m.to_json()).collect(),
    )
  }
  if !self.different_family_from.is_empty() {
    obj["different_family_from"] = Json::array(
      self.different_family_from.iter().map(Json::string).collect(),
    )
  }
  if !self.different_model_from.is_empty() {
    obj["different_model_from"] = Json::array(
      self.different_model_from.iter().map(Json::string).collect(),
    )
  }
  if self.rego_source is Some(src) {
    obj["rego_source"] = Json::string(src)
  }
  Json::object(obj)
}

///|
fn[T : @json.FromJson] optional_array_field(
  json : Json,
  path : @json.JsonPath,
  key : String,
) -> ReadOnlyArray[T] raise @json.JsonDecodeError {
  let found : Array[T]? = optional_field(json, path, key)
  match found {
    Some(items) => ReadOnlyArray::from_array(items)
    None => []
  }
}

///|
pub impl @json.FromJson for WirePolicyLayer with fn from_json(json, path) {
  guard json is Object(_) else {
    raise path.error("expected an object for WirePolicyLayer")
  }
  {
    default_model: optional_field(json, path, "default_model"),
    allow: optional_array_field(json, path, "allow"),
    exclude: optional_array_field(json, path, "exclude"),
    different_family_from: optional_array_field(
      json, path, "different_family_from",
    ),
    different_model_from: optional_array_field(
      json, path, "different_model_from",
    ),
    rego_source: optional_field(json, path, "rego_source"),
  }
}

///|
/// Immutable validated live-run target and hierarchy binding enforcing one
/// exact rule across server and CLI (design LRUN-2):
/// - `Campaign`: requires at least one explicit target (`branch`, `change`,
///   `work_item`, or `product`) and no parent (`parent_run_id = None`,
///   `parent_stage_id = None`).
/// - `Wave` or `Change`: with `parent_run_id = Some(_)`, explicit targets are
///   optional; with `parent_run_id = None`, requires at least one explicit
///   target. `parent_stage_id` must be `None`.
/// - `SubWorkflow`: requires both `parent_run_id = Some(_)` and
///   `parent_stage_id = Some(_)`; explicit targets are optional.
#derive(Eq, Debug)
struct LiveRunBinding {
  level : LiveRunLevel
  branch : LineName?
  change : ChangeName?
  work_item : WorkItemRef?
  product : RunProductRef?
  parent_run_id : LiveRunId?
  parent_stage_id : WireStageId?
}

///|
/// Smart constructor for `LiveRunBinding`.
pub fn LiveRunBinding::LiveRunBinding(
  level~ : LiveRunLevel,
  branch? : LineName,
  change? : ChangeName,
  work_item? : WorkItemRef,
  product? : RunProductRef,
  parent_run_id? : LiveRunId,
  parent_stage_id? : WireStageId,
) -> LiveRunBinding raise LiveRunWireError {
  let has_target = branch is Some(_) ||
    change is Some(_) ||
    work_item is Some(_) ||
    product is Some(_)
  match level {
    Campaign => {
      if parent_run_id is Some(_) {
        raise InvalidLiveRunBinding(
          reason="Campaign run cannot specify parent_run_id",
        )
      }
      if parent_stage_id is Some(_) {
        raise InvalidLiveRunBinding(
          reason="Campaign run cannot specify parent_stage_id",
        )
      }
      if !has_target {
        raise InvalidLiveRunBinding(
          reason="Campaign run requires at least one explicit target (branch, change, work_item, or product)",
        )
      }
    }
    Wave | Change => {
      if parent_stage_id is Some(_) {
        raise InvalidLiveRunBinding(
          reason="\{level.label()} run cannot specify parent_stage_id (only SubWorkflow uses parent_stage_id)",
        )
      }
      if parent_run_id is None && !has_target {
        raise InvalidLiveRunBinding(
          reason="\{level.label()} run without parent_run_id requires at least one explicit target",
        )
      }
    }
    SubWorkflow => {
      if parent_run_id is None {
        raise InvalidLiveRunBinding(
          reason="SubWorkflow run requires parent_run_id",
        )
      }
      if parent_stage_id is None {
        raise InvalidLiveRunBinding(
          reason="SubWorkflow run requires parent_stage_id",
        )
      }
    }
  }
  { level, branch, change, work_item, product, parent_run_id, parent_stage_id, }
}

///|
pub fn LiveRunBinding::level(self : LiveRunBinding) -> LiveRunLevel {
  self.level
}

///|
pub fn LiveRunBinding::branch(self : LiveRunBinding) -> LineName? {
  self.branch
}

///|
pub fn LiveRunBinding::change(self : LiveRunBinding) -> ChangeName? {
  self.change
}

///|
pub fn LiveRunBinding::work_item(self : LiveRunBinding) -> WorkItemRef? {
  self.work_item
}

///|
pub fn LiveRunBinding::product(self : LiveRunBinding) -> RunProductRef? {
  self.product
}

///|
pub fn LiveRunBinding::parent_run_id(self : LiveRunBinding) -> LiveRunId? {
  self.parent_run_id
}

///|
pub fn LiveRunBinding::parent_stage_id(self : LiveRunBinding) -> WireStageId? {
  self.parent_stage_id
}

///|
pub impl ToJson for LiveRunBinding with fn to_json(self) {
  let obj : Map[String, Json] = Map([("level", self.level.to_json())])
  if self.branch is Some(v) {
    obj["branch"] = v.to_json()
  }
  if self.change is Some(v) {
    obj["change"] = v.to_json()
  }
  if self.work_item is Some(v) {
    obj["work_item"] = v.to_json()
  }
  if self.product is Some(v) {
    obj["product"] = v.to_json()
  }
  if self.parent_run_id is Some(v) {
    obj["parent_run_id"] = v.to_json()
  }
  if self.parent_stage_id is Some(v) {
    obj["parent_stage_id"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for LiveRunBinding with fn from_json(json, path) {
  let level : LiveRunLevel = required_field(json, path, "level")
  let branch : LineName? = optional_field(json, path, "branch")
  let change : ChangeName? = optional_field(json, path, "change")
  let work_item : WorkItemRef? = optional_field(json, path, "work_item")
  let product : RunProductRef? = optional_field(json, path, "product")
  let parent_run_id : LiveRunId? = optional_field(json, path, "parent_run_id")
  let parent_stage_id : WireStageId? = optional_field(
    json, path, "parent_stage_id",
  )
  LiveRunBinding::LiveRunBinding(
    level~,
    branch?,
    change?,
    work_item?,
    product?,
    parent_run_id?,
    parent_stage_id?,
  ) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Compact summary of the latest authoritative server-side model-policy
/// evaluation on a live run.
#derive(Eq, Debug)
pub(all) struct WireModelAuditSummary {
  provider : String?
  model : String?
  family : String?
  version : String?
  outcome : WireAuditOutcome
  blocked_reason : String?
  recorded_at : UnixMillis
}

///|
pub impl ToJson for WireModelAuditSummary with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("outcome", self.outcome.to_json()),
    ("recorded_at", self.recorded_at.to_json()),
  ])
  if self.provider is Some(v) {
    obj["provider"] = Json::string(v)
  }
  if self.model is Some(v) {
    obj["model"] = Json::string(v)
  }
  if self.family is Some(v) {
    obj["family"] = Json::string(v)
  }
  if self.version is Some(v) {
    obj["version"] = Json::string(v)
  }
  if self.blocked_reason is Some(v) {
    obj["blocked_reason"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireModelAuditSummary with fn from_json(json, path) {
  {
    provider: optional_field(json, path, "provider"),
    model: optional_field(json, path, "model"),
    family: optional_field(json, path, "family"),
    version: optional_field(json, path, "version"),
    outcome: required_field(json, path, "outcome"),
    blocked_reason: optional_field(json, path, "blocked_reason"),
    recorded_at: required_field(json, path, "recorded_at"),
  }
}

///|
/// Live workflow overlay attached to a derived `Run` when a matching live run
/// exists (design LRUN-4).
#derive(Eq, Debug)
pub(all) struct LiveRunOverlay {
  run_id : LiveRunId
  parent_run_id : LiveRunId?
  level : LiveRunLevel
  workflow : WireWorkflowName
  stage : WireStageId
  step : WireStepId?
  status : LiveRunStatus
  open_blocked_count : Int32
  audit_count : Int32
  last_model_audit : WireModelAuditSummary?
}

///|
pub impl ToJson for LiveRunOverlay with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("run_id", self.run_id.to_json()),
    ("level", self.level.to_json()),
    ("workflow", self.workflow.to_json()),
    ("stage", self.stage.to_json()),
    ("status", self.status.to_json()),
    ("open_blocked_count", @json.to_json(self.open_blocked_count)),
    ("audit_count", @json.to_json(self.audit_count)),
  ])
  if self.parent_run_id is Some(v) {
    obj["parent_run_id"] = v.to_json()
  }
  if self.step is Some(v) {
    obj["step"] = v.to_json()
  }
  if self.last_model_audit is Some(v) {
    obj["last_model_audit"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for LiveRunOverlay with fn from_json(json, path) {
  {
    run_id: required_field(json, path, "run_id"),
    parent_run_id: optional_field(json, path, "parent_run_id"),
    level: required_field(json, path, "level"),
    workflow: required_field(json, path, "workflow"),
    stage: required_field(json, path, "stage"),
    step: optional_field(json, path, "step"),
    status: required_field(json, path, "status"),
    open_blocked_count: required_field(json, path, "open_blocked_count"),
    audit_count: required_field(json, path, "audit_count"),
    last_model_audit: optional_field(json, path, "last_model_audit"),
  }
}

///|
/// Projected summary of one durable live workflow run.
#derive(Eq, Debug)
pub(all) struct LiveRunSummary {
  project : ProjectId
  run_id : LiveRunId
  binding : LiveRunBinding
  workflow : WireWorkflowName
  workflow_digest : WorkflowDigest
  stage : WireStageId
  step : WireStepId?
  status : LiveRunStatus
  version : Int64
  open_blocked_count : Int32
  audit_count : Int32
  last_model_audit : WireModelAuditSummary?
  created_at : UnixMillis
  updated_at : UnixMillis
}

///|
pub impl ToJson for LiveRunSummary with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("run_id", self.run_id.to_json()),
    ("binding", self.binding.to_json()),
    ("workflow", self.workflow.to_json()),
    ("workflow_digest", self.workflow_digest.to_json()),
    ("stage", self.stage.to_json()),
    ("status", self.status.to_json()),
    ("version", Json::string(self.version.to_string())),
    ("open_blocked_count", @json.to_json(self.open_blocked_count)),
    ("audit_count", @json.to_json(self.audit_count)),
    ("created_at", self.created_at.to_json()),
    ("updated_at", self.updated_at.to_json()),
  ])
  if self.step is Some(v) {
    obj["step"] = v.to_json()
  }
  if self.last_model_audit is Some(v) {
    obj["last_model_audit"] = v.to_json()
  }
  Json::object(obj)
}

///|
fn parse_int64_field(
  json : Json,
  path : @json.JsonPath,
  key : String,
) -> Int64 raise @json.JsonDecodeError {
  guard json is Object(obj) else {
    raise path.error("expected an object with field \"\{key}\"")
  }
  match obj.get(key) {
    Some(String(s)) =>
      @string.parse_int64(s) catch {
        _ =>
          raise path
            .add_key(key)
            .error("expected integer string for \"\{key}\"")
      }
    Some(Number(n, ..)) => n.to_int64()
    _ => raise path.add_key(key).error("missing required field \"\{key}\"")
  }
}

///|
fn parse_opt_int64_field(
  json : Json,
  path : @json.JsonPath,
  key : String,
) -> Int64? raise @json.JsonDecodeError {
  guard json is Object(obj) else {
    raise path.error("expected an object for optional field \"\{key}\"")
  }
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => {
      let v = @string.parse_int64(s) catch {
        _ =>
          raise path
            .add_key(key)
            .error("expected integer string for \"\{key}\"")
      }
      Some(v)
    }
    Some(Number(n, ..)) => Some(n.to_int64())
    _ => raise path.add_key(key).error("invalid integer field \"\{key}\"")
  }
}

///|
pub impl @json.FromJson for LiveRunSummary with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    run_id: required_field(json, path, "run_id"),
    binding: required_field(json, path, "binding"),
    workflow: required_field(json, path, "workflow"),
    workflow_digest: required_field(json, path, "workflow_digest"),
    stage: required_field(json, path, "stage"),
    step: optional_field(json, path, "step"),
    status: required_field(json, path, "status"),
    version: parse_int64_field(json, path, "version"),
    open_blocked_count: required_field(json, path, "open_blocked_count"),
    audit_count: required_field(json, path, "audit_count"),
    last_model_audit: optional_field(json, path, "last_model_audit"),
    created_at: required_field(json, path, "created_at"),
    updated_at: required_field(json, path, "updated_at"),
  }
}

///|
/// Availability of project live runs in `RunsReport` (design LRUN-4).
#derive(Eq, Debug)
pub(all) enum LiveRunsState {
  Known(ReadOnlyArray[LiveRunSummary])
  Unavailable(String)
}

///|
pub impl ToJson for LiveRunsState with fn to_json(self) {
  match self {
    Known(items) =>
      Json::object({
        "Known": Json::array(items.iter().map(i => i.to_json()).collect()),
      })
    Unavailable(reason) => Json::object({ "Unavailable": Json::string(reason) })
  }
}

///|
pub impl @json.FromJson for LiveRunsState with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected an object with one key for LiveRunsState")
  }
  let (name, payload, at) = single_case(cases, path, "LiveRunsState")
  match name {
    "Known" => {
      let items : Array[LiveRunSummary] = @json.from_json(payload, path=at)
      Known(ReadOnlyArray::from_array(items))
    }
    "Unavailable" => Unavailable(@json.from_json(payload, path=at))
    _ => raise at.error("unknown LiveRunsState variant \"\{name}\"")
  }
}

///|
/// Fail-closed blocked action item recorded on a live workflow run.
#derive(Eq, Debug)
pub(all) struct WireBlockedActionItem {
  action_item_id : ActionItemId
  stage : WireStageId
  step : WireStepId
  actor : ActorRef?
  blocking_source : String
  reason : String
  summary : String
  suggested_actions : ReadOnlyArray[String]
  audit_json : Json
  opened_at : UnixMillis
  resolved_at : UnixMillis?
  resolution : String?
}

///|
pub impl ToJson for WireBlockedActionItem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("action_item_id", self.action_item_id.to_json()),
    ("stage", self.stage.to_json()),
    ("step", self.step.to_json()),
    ("blocking_source", Json::string(self.blocking_source)),
    ("reason", Json::string(self.reason)),
    ("summary", Json::string(self.summary)),
    (
      "suggested_actions",
      Json::array(self.suggested_actions.iter().map(Json::string).collect()),
    ),
    ("audit_json", self.audit_json),
    ("opened_at", self.opened_at.to_json()),
  ])
  if self.actor is Some(v) {
    obj["actor"] = v.to_json()
  }
  if self.resolved_at is Some(v) {
    obj["resolved_at"] = v.to_json()
  }
  if self.resolution is Some(v) {
    obj["resolution"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireBlockedActionItem with fn from_json(json, path) {
  {
    action_item_id: required_field(json, path, "action_item_id"),
    stage: required_field(json, path, "stage"),
    step: required_field(json, path, "step"),
    actor: optional_field(json, path, "actor"),
    blocking_source: required_field(json, path, "blocking_source"),
    reason: required_field(json, path, "reason"),
    summary: required_field(json, path, "summary"),
    suggested_actions: optional_array_field(json, path, "suggested_actions"),
    audit_json: required_field(json, path, "audit_json"),
    opened_at: required_field(json, path, "opened_at"),
    resolved_at: optional_field(json, path, "resolved_at"),
    resolution: optional_field(json, path, "resolution"),
  }
}

///|
/// One node in the nested child hierarchy returned by `show_live_run`.
#derive(Eq, Debug)
pub(all) struct LiveRunChildNode {
  summary : LiveRunSummary
  children : ReadOnlyArray[LiveRunChildNode]
}

///|
pub impl ToJson for LiveRunChildNode with fn to_json(self) {
  Json::object({
    "summary": self.summary.to_json(),
    "children": Json::array(
      self.children.iter().map(c => c.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for LiveRunChildNode with fn from_json(json, path) {
  {
    summary: required_field(json, path, "summary"),
    children: optional_array_field(json, path, "children"),
  }
}

///|
/// Detailed projection of a live workflow run returned by `start_live_run`,
/// `advance_live_run`, `record_run_step`, and `show_live_run`.
#derive(Eq, Debug)
pub(all) struct LiveRunDetail {
  summary : LiveRunSummary
  policy : WirePolicyLayer?
  open_blocked_items : ReadOnlyArray[WireBlockedActionItem]
  resolved_blocked_items : ReadOnlyArray[WireBlockedActionItem]
  children : ReadOnlyArray[LiveRunChildNode]
  workflow_drifted : Bool
}

///|
pub impl ToJson for LiveRunDetail with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("summary", self.summary.to_json()),
    (
      "open_blocked_items",
      Json::array(
        self.open_blocked_items.iter().map(i => i.to_json()).collect(),
      ),
    ),
    (
      "resolved_blocked_items",
      Json::array(
        self.resolved_blocked_items.iter().map(i => i.to_json()).collect(),
      ),
    ),
    (
      "children",
      Json::array(self.children.iter().map(c => c.to_json()).collect()),
    ),
    ("workflow_drifted", Json::boolean(self.workflow_drifted)),
  ])
  if self.policy is Some(p) {
    obj["policy"] = p.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for LiveRunDetail with fn from_json(json, path) {
  let workflow_drifted : Bool? = optional_field(json, path, "workflow_drifted")
  {
    summary: required_field(json, path, "summary"),
    policy: optional_field(json, path, "policy"),
    open_blocked_items: optional_array_field(json, path, "open_blocked_items"),
    resolved_blocked_items: optional_array_field(
      json, path, "resolved_blocked_items",
    ),
    children: optional_array_field(json, path, "children"),
    workflow_drifted: workflow_drifted.unwrap_or(false),
  }
}

///|
/// Request for `start_live_run`.
#derive(Eq, Debug)
pub(all) struct StartLiveRunRequest {
  project : ProjectId
  run_id : LiveRunId?
  binding : LiveRunBinding
  workflow : WireWorkflowName
  stage : WireStageId
  step : WireStepId?
  policy : WirePolicyLayer?
}

///|
pub impl ToJson for StartLiveRunRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("binding", self.binding.to_json()),
    ("workflow", self.workflow.to_json()),
    ("stage", self.stage.to_json()),
  ])
  if self.run_id is Some(v) {
    obj["run_id"] = v.to_json()
  }
  if self.step is Some(v) {
    obj["step"] = v.to_json()
  }
  if self.policy is Some(v) {
    obj["policy"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for StartLiveRunRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    run_id: optional_field(json, path, "run_id"),
    binding: required_field(json, path, "binding"),
    workflow: required_field(json, path, "workflow"),
    stage: required_field(json, path, "stage"),
    step: optional_field(json, path, "step"),
    policy: optional_field(json, path, "policy"),
  }
}

///|
/// Discriminated mutation action for `advance_live_run`.
#derive(Eq, Debug)
pub(all) enum LiveRunAdvanceAction {
  AdvanceStage(
    stage~ : WireStageId,
    step~ : WireStepId?,
    gate_satisfied~ : WireGateId?,
  )
  NarrowPolicy(policy~ : WirePolicyLayer)
  ResolveBlockedAction(action_item_id~ : ActionItemId, resolution~ : String)
  CompleteRun
  CancelRun(reason~ : String?)
}

///|
pub impl ToJson for LiveRunAdvanceAction with fn to_json(self) {
  match self {
    AdvanceStage(stage~, step~, gate_satisfied~) => {
      let obj : Map[String, Json] = Map([("stage", stage.to_json())])
      if step is Some(v) {
        obj["step"] = v.to_json()
      }
      if gate_satisfied is Some(v) {
        obj["gate_satisfied"] = v.to_json()
      }
      Json::object({ "AdvanceStage": Json::object(obj) })
    }
    NarrowPolicy(policy~) =>
      Json::object({
        "NarrowPolicy": Json::object({ "policy": policy.to_json() }),
      })
    ResolveBlockedAction(action_item_id~, resolution~) =>
      Json::object({
        "ResolveBlockedAction": Json::object({
          "action_item_id": action_item_id.to_json(),
          "resolution": Json::string(resolution),
        }),
      })
    CompleteRun => Json::string("CompleteRun")
    CancelRun(reason~) => {
      let obj : Map[String, Json] = Map([])
      if reason is Some(v) {
        obj["reason"] = Json::string(v)
      }
      Json::object({ "CancelRun": Json::object(obj) })
    }
  }
}

///|
pub impl @json.FromJson for LiveRunAdvanceAction with fn from_json(json, path) {
  match json {
    String("CompleteRun") => CompleteRun
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "LiveRunAdvanceAction")
      match name {
        "AdvanceStage" =>
          AdvanceStage(
            stage=required_field(payload, at, "stage"),
            step=optional_field(payload, at, "step"),
            gate_satisfied=optional_field(payload, at, "gate_satisfied"),
          )
        "NarrowPolicy" =>
          NarrowPolicy(policy=required_field(payload, at, "policy"))
        "ResolveBlockedAction" =>
          ResolveBlockedAction(
            action_item_id=required_field(payload, at, "action_item_id"),
            resolution=required_field(payload, at, "resolution"),
          )
        "CancelRun" => CancelRun(reason=optional_field(payload, at, "reason"))
        _ => raise at.error("unknown LiveRunAdvanceAction variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"CompleteRun\" or single-key object for LiveRunAdvanceAction",
      )
  }
}

///|
/// Request for `advance_live_run`.
#derive(Eq, Debug)
pub(all) struct AdvanceLiveRunRequest {
  project : ProjectId
  run_id : LiveRunId
  action : LiveRunAdvanceAction
  expected_version : Int64?
}

///|
pub impl ToJson for AdvanceLiveRunRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("run_id", self.run_id.to_json()),
    ("action", self.action.to_json()),
  ])
  if self.expected_version is Some(v) {
    obj["expected_version"] = Json::string(v.to_string())
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for AdvanceLiveRunRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    run_id: required_field(json, path, "run_id"),
    action: required_field(json, path, "action"),
    expected_version: parse_opt_int64_field(json, path, "expected_version"),
  }
}

///|
/// Request for `record_run_step`. Carries ONLY step and candidate context;
/// model selection, policy trace, and fail-closed blocked items are ALWAYS
/// computed authoritatively server-side (design LRUN-3).
#derive(Eq, Debug)
pub(all) struct RecordRunStepRequest {
  project : ProjectId
  run_id : LiveRunId
  stage : WireStageId
  step : WireStepId
  actor : ActorRef?
  available_models : ReadOnlyArray[WireExactModelSelector]?
  outcome : StepExecutionOutcome
  detail : String?
  expected_version : Int64?
}

///|
pub impl ToJson for RecordRunStepRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("run_id", self.run_id.to_json()),
    ("stage", self.stage.to_json()),
    ("step", self.step.to_json()),
    ("outcome", self.outcome.to_json()),
  ])
  if self.actor is Some(v) {
    obj["actor"] = v.to_json()
  }
  if self.available_models is Some(models) {
    obj["available_models"] = Json::array(
      models.iter().map(m => m.to_json()).collect(),
    )
  }
  if self.detail is Some(v) {
    obj["detail"] = Json::string(v)
  }
  if self.expected_version is Some(v) {
    obj["expected_version"] = Json::string(v.to_string())
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RecordRunStepRequest with fn from_json(json, path) {
  let available_raw : Array[WireExactModelSelector]? = optional_field(
    json, path, "available_models",
  )
  {
    project: required_field(json, path, "project"),
    run_id: required_field(json, path, "run_id"),
    stage: required_field(json, path, "stage"),
    step: required_field(json, path, "step"),
    actor: optional_field(json, path, "actor"),
    available_models: available_raw.map(xs => ReadOnlyArray::from_array(xs)),
    outcome: required_field(json, path, "outcome"),
    detail: optional_field(json, path, "detail"),
    expected_version: parse_opt_int64_field(json, path, "expected_version"),
  }
}

///|
/// Request for `show_live_run`.
#derive(Eq, Debug)
pub(all) struct ShowLiveRunRequest {
  project : ProjectId
  run_id : LiveRunId
}

///|
pub impl ToJson for ShowLiveRunRequest with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "run_id": self.run_id.to_json(),
  })
}

///|
pub impl @json.FromJson for ShowLiveRunRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    run_id: required_field(json, path, "run_id"),
  }
}

///|
/// Request for `list_run_audit`.
#derive(Eq, Debug)
pub(all) struct ListRunAuditRequest {
  project : ProjectId
  run_id : LiveRunId
}

///|
pub impl ToJson for ListRunAuditRequest with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "run_id": self.run_id.to_json(),
  })
}

///|
pub impl @json.FromJson for ListRunAuditRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    run_id: required_field(json, path, "run_id"),
  }
}

///|
/// Discriminated detail of one event in a live run's audit trail.
#derive(Eq, Debug)
pub(all) enum LiveRunAuditDetail {
  RunStarted(
    binding~ : LiveRunBinding,
    workflow~ : WireWorkflowName,
    workflow_digest~ : WorkflowDigest,
    stage~ : WireStageId,
    step~ : WireStepId?,
    policy~ : WirePolicyLayer?,
  )
  StageAdvanced(
    from_stage~ : WireStageId,
    to_stage~ : WireStageId,
    step~ : WireStepId?,
    gate_satisfied~ : WireGateId?,
  )
  PolicyNarrowed(policy~ : WirePolicyLayer)
  StepExecutionRecorded(
    stage~ : WireStageId,
    step~ : WireStepId,
    actor~ : ActorRef?,
    outcome~ : StepExecutionOutcome,
    detail~ : String?,
    audit~ : WireModelAuditSummary,
    audit_json~ : Json,
  )
  StepBlocked(
    action_item_id~ : ActionItemId,
    stage~ : WireStageId,
    step~ : WireStepId,
    actor~ : ActorRef?,
    blocking_source~ : String,
    reason~ : String,
    summary~ : String,
    suggested_actions~ : ReadOnlyArray[String],
    audit_json~ : Json,
  )
  BlockedActionResolved(action_item_id~ : ActionItemId, resolution~ : String)
  RunCompleted
  RunCancelled(reason~ : String?)
}

///|
pub impl ToJson for LiveRunAuditDetail with fn to_json(self) {
  match self {
    RunStarted(binding~, workflow~, workflow_digest~, stage~, step~, policy~) => {
      let obj : Map[String, Json] = Map([
        ("binding", binding.to_json()),
        ("workflow", workflow.to_json()),
        ("workflow_digest", workflow_digest.to_json()),
        ("stage", stage.to_json()),
      ])
      if step is Some(v) {
        obj["step"] = v.to_json()
      }
      if policy is Some(v) {
        obj["policy"] = v.to_json()
      }
      Json::object({ "RunStarted": Json::object(obj) })
    }
    StageAdvanced(from_stage~, to_stage~, step~, gate_satisfied~) => {
      let obj : Map[String, Json] = Map([
        ("from_stage", from_stage.to_json()),
        ("to_stage", to_stage.to_json()),
      ])
      if step is Some(v) {
        obj["step"] = v.to_json()
      }
      if gate_satisfied is Some(v) {
        obj["gate_satisfied"] = v.to_json()
      }
      Json::object({ "StageAdvanced": Json::object(obj) })
    }
    PolicyNarrowed(policy~) =>
      Json::object({
        "PolicyNarrowed": Json::object({ "policy": policy.to_json() }),
      })
    StepExecutionRecorded(
      stage~,
      step~,
      actor~,
      outcome~,
      detail~,
      audit~,
      audit_json~,
    ) => {
      let obj : Map[String, Json] = Map([
        ("stage", stage.to_json()),
        ("step", step.to_json()),
        ("outcome", outcome.to_json()),
        ("audit", audit.to_json()),
        ("audit_json", audit_json),
      ])
      if actor is Some(v) {
        obj["actor"] = v.to_json()
      }
      if detail is Some(v) {
        obj["detail"] = Json::string(v)
      }
      Json::object({ "StepExecutionRecorded": Json::object(obj) })
    }
    StepBlocked(
      action_item_id~,
      stage~,
      step~,
      actor~,
      blocking_source~,
      reason~,
      summary~,
      suggested_actions~,
      audit_json~,
    ) => {
      let obj : Map[String, Json] = Map([
        ("action_item_id", action_item_id.to_json()),
        ("stage", stage.to_json()),
        ("step", step.to_json()),
        ("blocking_source", Json::string(blocking_source)),
        ("reason", Json::string(reason)),
        ("summary", Json::string(summary)),
        (
          "suggested_actions",
          Json::array(suggested_actions.iter().map(Json::string).collect()),
        ),
        ("audit_json", audit_json),
      ])
      if actor is Some(v) {
        obj["actor"] = v.to_json()
      }
      Json::object({ "StepBlocked": Json::object(obj) })
    }
    BlockedActionResolved(action_item_id~, resolution~) =>
      Json::object({
        "BlockedActionResolved": Json::object({
          "action_item_id": action_item_id.to_json(),
          "resolution": Json::string(resolution),
        }),
      })
    RunCompleted => Json::string("RunCompleted")
    RunCancelled(reason~) => {
      let obj : Map[String, Json] = Map([])
      if reason is Some(v) {
        obj["reason"] = Json::string(v)
      }
      Json::object({ "RunCancelled": Json::object(obj) })
    }
  }
}

///|
pub impl @json.FromJson for LiveRunAuditDetail with fn from_json(json, path) {
  match json {
    String("RunCompleted") => RunCompleted
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "LiveRunAuditDetail")
      match name {
        "RunStarted" =>
          RunStarted(
            binding=required_field(payload, at, "binding"),
            workflow=required_field(payload, at, "workflow"),
            workflow_digest=required_field(payload, at, "workflow_digest"),
            stage=required_field(payload, at, "stage"),
            step=optional_field(payload, at, "step"),
            policy=optional_field(payload, at, "policy"),
          )
        "StageAdvanced" =>
          StageAdvanced(
            from_stage=required_field(payload, at, "from_stage"),
            to_stage=required_field(payload, at, "to_stage"),
            step=optional_field(payload, at, "step"),
            gate_satisfied=optional_field(payload, at, "gate_satisfied"),
          )
        "PolicyNarrowed" =>
          PolicyNarrowed(policy=required_field(payload, at, "policy"))
        "StepExecutionRecorded" =>
          StepExecutionRecorded(
            stage=required_field(payload, at, "stage"),
            step=required_field(payload, at, "step"),
            actor=optional_field(payload, at, "actor"),
            outcome=required_field(payload, at, "outcome"),
            detail=optional_field(payload, at, "detail"),
            audit=required_field(payload, at, "audit"),
            audit_json=required_field(payload, at, "audit_json"),
          )
        "StepBlocked" =>
          StepBlocked(
            action_item_id=required_field(payload, at, "action_item_id"),
            stage=required_field(payload, at, "stage"),
            step=required_field(payload, at, "step"),
            actor=optional_field(payload, at, "actor"),
            blocking_source=required_field(payload, at, "blocking_source"),
            reason=required_field(payload, at, "reason"),
            summary=required_field(payload, at, "summary"),
            suggested_actions=optional_array_field(
              payload, at, "suggested_actions",
            ),
            audit_json=required_field(payload, at, "audit_json"),
          )
        "BlockedActionResolved" =>
          BlockedActionResolved(
            action_item_id=required_field(payload, at, "action_item_id"),
            resolution=required_field(payload, at, "resolution"),
          )
        "RunCancelled" =>
          RunCancelled(reason=optional_field(payload, at, "reason"))
        _ => raise at.error("unknown LiveRunAuditDetail variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"RunCompleted\" or single-key object for LiveRunAuditDetail",
      )
  }
}

///|
/// One sequenced entry in the audit trail returned by `list_run_audit`.
#derive(Eq, Debug)
pub(all) struct LiveRunAuditEntry {
  sequence : Int64
  recorded_at : UnixMillis
  detail : LiveRunAuditDetail
}

///|
pub impl ToJson for LiveRunAuditEntry with fn to_json(self) {
  Json::object({
    "sequence": Json::string(self.sequence.to_string()),
    "recorded_at": self.recorded_at.to_json(),
    "detail": self.detail.to_json(),
  })
}

///|
pub impl @json.FromJson for LiveRunAuditEntry with fn from_json(json, path) {
  {
    sequence: parse_int64_field(json, path, "sequence"),
    recorded_at: required_field(json, path, "recorded_at"),
    detail: required_field(json, path, "detail"),
  }
}

///|
/// Reply of `list_run_audit`.
#derive(Eq, Debug)
pub(all) struct RunAuditReport {
  project : ProjectId
  run_id : LiveRunId
  version : Int64
  entries : ReadOnlyArray[LiveRunAuditEntry]
}

///|
pub impl ToJson for RunAuditReport with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "run_id": self.run_id.to_json(),
    "version": Json::string(self.version.to_string()),
    "entries": Json::array(self.entries.iter().map(e => e.to_json()).collect()),
  })
}

///|
pub impl @json.FromJson for RunAuditReport with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    run_id: required_field(json, path, "run_id"),
    version: parse_int64_field(json, path, "version"),
    entries: optional_array_field(json, path, "entries"),
  }
}

///|
/// Event payload broadcast via `live_run_changed` when any live run mutates.
#derive(Eq, Debug)
pub(all) struct LiveRunChanged {
  project : ProjectId
  run_id : LiveRunId
  version : Int64
  status : LiveRunStatus
}

///|
pub impl ToJson for LiveRunChanged with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "run_id": self.run_id.to_json(),
    "version": Json::string(self.version.to_string()),
    "status": self.status.to_json(),
  })
}

///|
pub impl @json.FromJson for LiveRunChanged with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    run_id: required_field(json, path, "run_id"),
    version: parse_int64_field(json, path, "version"),
    status: required_field(json, path, "status"),
  }
}

///|
pub extend LiveRunWireError with Eq::{not_equal, equal}

///|
pub extend LiveRunWireError with @debug.Debug::{to_repr}

///|
pub extend LiveRunId with Eq::{not_equal, equal}

///|
pub extend LiveRunId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend LiveRunId with Hash::{hash, hash_combine}

///|
pub extend LiveRunId with @debug.Debug::{to_repr}

///|
pub extend LiveRunId with Show::{output}

///|
pub extend LiveRunId with ToJson::{to_json}

///|
pub extend LiveRunId with @json.FromJson::{from_json}

///|
pub extend WorkItemRef with Eq::{not_equal, equal}

///|
pub extend WorkItemRef with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend WorkItemRef with Hash::{hash, hash_combine}

///|
pub extend WorkItemRef with @debug.Debug::{to_repr}

///|
pub extend WorkItemRef with Show::{output}

///|
pub extend WorkItemRef with ToJson::{to_json}

///|
pub extend WorkItemRef with @json.FromJson::{from_json}

///|
pub extend RunProductRef with Eq::{not_equal, equal}

///|
pub extend RunProductRef with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend RunProductRef with Hash::{hash, hash_combine}

///|
pub extend RunProductRef with @debug.Debug::{to_repr}

///|
pub extend RunProductRef with Show::{output}

///|
pub extend RunProductRef with ToJson::{to_json}

///|
pub extend RunProductRef with @json.FromJson::{from_json}

///|
pub extend ActionItemId with Eq::{not_equal, equal}

///|
pub extend ActionItemId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ActionItemId with Hash::{hash, hash_combine}

///|
pub extend ActionItemId with @debug.Debug::{to_repr}

///|
pub extend ActionItemId with Show::{output}

///|
pub extend ActionItemId with ToJson::{to_json}

///|
pub extend ActionItemId with @json.FromJson::{from_json}

///|
pub extend ActorRef with Eq::{not_equal, equal}

///|
pub extend ActorRef with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ActorRef with Hash::{hash, hash_combine}

///|
pub extend ActorRef with @debug.Debug::{to_repr}

///|
pub extend ActorRef with Show::{output}

///|
pub extend ActorRef with ToJson::{to_json}

///|
pub extend ActorRef with @json.FromJson::{from_json}

///|
pub extend WorkflowDigest with Eq::{not_equal, equal}

///|
pub extend WorkflowDigest with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend WorkflowDigest with Hash::{hash, hash_combine}

///|
pub extend WorkflowDigest with @debug.Debug::{to_repr}

///|
pub extend WorkflowDigest with Show::{output}

///|
pub extend WorkflowDigest with ToJson::{to_json}

///|
pub extend WorkflowDigest with @json.FromJson::{from_json}

///|
pub extend LiveRunLevel with Eq::{not_equal, equal}

///|
pub extend LiveRunLevel with Hash::{hash, hash_combine}

///|
pub extend LiveRunLevel with @debug.Debug::{to_repr}

///|
pub extend LiveRunLevel with ToJson::{to_json}

///|
pub extend LiveRunLevel with @json.FromJson::{from_json}

///|
pub extend LiveRunStatus with Eq::{not_equal, equal}

///|
pub extend LiveRunStatus with Hash::{hash, hash_combine}

///|
pub extend LiveRunStatus with @debug.Debug::{to_repr}

///|
pub extend LiveRunStatus with ToJson::{to_json}

///|
pub extend LiveRunStatus with @json.FromJson::{from_json}

///|
pub extend StepExecutionOutcome with Eq::{not_equal, equal}

///|
pub extend StepExecutionOutcome with Hash::{hash, hash_combine}

///|
pub extend StepExecutionOutcome with @debug.Debug::{to_repr}

///|
pub extend StepExecutionOutcome with ToJson::{to_json}

///|
pub extend StepExecutionOutcome with @json.FromJson::{from_json}

///|
pub extend WireAuditOutcome with Eq::{not_equal, equal}

///|
pub extend WireAuditOutcome with Hash::{hash, hash_combine}

///|
pub extend WireAuditOutcome with @debug.Debug::{to_repr}

///|
pub extend WireAuditOutcome with ToJson::{to_json}

///|
pub extend WireAuditOutcome with @json.FromJson::{from_json}

///|
pub extend WireExactModelSelector with Eq::{not_equal, equal}

///|
pub extend WireExactModelSelector with Compare::{
  op_lt,
  op_le,
  op_ge,
  compare,
  op_gt,
}

///|
pub extend WireExactModelSelector with Hash::{hash, hash_combine}

///|
pub extend WireExactModelSelector with @debug.Debug::{to_repr}

///|
pub extend WireExactModelSelector with Show::{output}

///|
pub extend WireExactModelSelector with ToJson::{to_json}

///|
pub extend WireExactModelSelector with @json.FromJson::{from_json}

///|
pub extend WireModelMatcher with Eq::{not_equal, equal}

///|
pub extend WireModelMatcher with @debug.Debug::{to_repr}

///|
pub extend WireModelMatcher with ToJson::{to_json}

///|
pub extend WireModelMatcher with @json.FromJson::{from_json}

///|
pub extend WirePolicyLayer with Eq::{not_equal, equal}

///|
pub extend WirePolicyLayer with @debug.Debug::{to_repr}

///|
pub extend WirePolicyLayer with ToJson::{to_json}

///|
pub extend WirePolicyLayer with @json.FromJson::{from_json}

///|
pub extend LiveRunBinding with Eq::{not_equal, equal}

///|
pub extend LiveRunBinding with @debug.Debug::{to_repr}

///|
pub extend LiveRunBinding with ToJson::{to_json}

///|
pub extend LiveRunBinding with @json.FromJson::{from_json}

///|
pub extend WireModelAuditSummary with Eq::{not_equal, equal}

///|
pub extend WireModelAuditSummary with @debug.Debug::{to_repr}

///|
pub extend WireModelAuditSummary with ToJson::{to_json}

///|
pub extend WireModelAuditSummary with @json.FromJson::{from_json}

///|
pub extend LiveRunOverlay with Eq::{not_equal, equal}

///|
pub extend LiveRunOverlay with @debug.Debug::{to_repr}

///|
pub extend LiveRunOverlay with ToJson::{to_json}

///|
pub extend LiveRunOverlay with @json.FromJson::{from_json}

///|
pub extend LiveRunSummary with Eq::{not_equal, equal}

///|
pub extend LiveRunSummary with @debug.Debug::{to_repr}

///|
pub extend LiveRunSummary with ToJson::{to_json}

///|
pub extend LiveRunSummary with @json.FromJson::{from_json}

///|
pub extend LiveRunsState with Eq::{not_equal, equal}

///|
pub extend LiveRunsState with @debug.Debug::{to_repr}

///|
pub extend LiveRunsState with ToJson::{to_json}

///|
pub extend LiveRunsState with @json.FromJson::{from_json}

///|
pub extend WireBlockedActionItem with Eq::{not_equal, equal}

///|
pub extend WireBlockedActionItem with @debug.Debug::{to_repr}

///|
pub extend WireBlockedActionItem with ToJson::{to_json}

///|
pub extend WireBlockedActionItem with @json.FromJson::{from_json}

///|
pub extend LiveRunChildNode with Eq::{not_equal, equal}

///|
pub extend LiveRunChildNode with @debug.Debug::{to_repr}

///|
pub extend LiveRunChildNode with ToJson::{to_json}

///|
pub extend LiveRunChildNode with @json.FromJson::{from_json}

///|
pub extend LiveRunDetail with Eq::{not_equal, equal}

///|
pub extend LiveRunDetail with @debug.Debug::{to_repr}

///|
pub extend LiveRunDetail with ToJson::{to_json}

///|
pub extend LiveRunDetail with @json.FromJson::{from_json}

///|
pub extend StartLiveRunRequest with Eq::{not_equal, equal}

///|
pub extend StartLiveRunRequest with @debug.Debug::{to_repr}

///|
pub extend StartLiveRunRequest with ToJson::{to_json}

///|
pub extend StartLiveRunRequest with @json.FromJson::{from_json}

///|
pub extend LiveRunAdvanceAction with Eq::{not_equal, equal}

///|
pub extend LiveRunAdvanceAction with @debug.Debug::{to_repr}

///|
pub extend LiveRunAdvanceAction with ToJson::{to_json}

///|
pub extend LiveRunAdvanceAction with @json.FromJson::{from_json}

///|
pub extend AdvanceLiveRunRequest with Eq::{not_equal, equal}

///|
pub extend AdvanceLiveRunRequest with @debug.Debug::{to_repr}

///|
pub extend AdvanceLiveRunRequest with ToJson::{to_json}

///|
pub extend AdvanceLiveRunRequest with @json.FromJson::{from_json}

///|
pub extend RecordRunStepRequest with Eq::{not_equal, equal}

///|
pub extend RecordRunStepRequest with @debug.Debug::{to_repr}

///|
pub extend RecordRunStepRequest with ToJson::{to_json}

///|
pub extend RecordRunStepRequest with @json.FromJson::{from_json}

///|
pub extend ShowLiveRunRequest with Eq::{not_equal, equal}

///|
pub extend ShowLiveRunRequest with @debug.Debug::{to_repr}

///|
pub extend ShowLiveRunRequest with ToJson::{to_json}

///|
pub extend ShowLiveRunRequest with @json.FromJson::{from_json}

///|
pub extend ListRunAuditRequest with Eq::{not_equal, equal}

///|
pub extend ListRunAuditRequest with @debug.Debug::{to_repr}

///|
pub extend ListRunAuditRequest with ToJson::{to_json}

///|
pub extend ListRunAuditRequest with @json.FromJson::{from_json}

///|
pub extend LiveRunAuditDetail with Eq::{not_equal, equal}

///|
pub extend LiveRunAuditDetail with @debug.Debug::{to_repr}

///|
pub extend LiveRunAuditDetail with ToJson::{to_json}

///|
pub extend LiveRunAuditDetail with @json.FromJson::{from_json}

///|
pub extend LiveRunAuditEntry with Eq::{not_equal, equal}

///|
pub extend LiveRunAuditEntry with @debug.Debug::{to_repr}

///|
pub extend LiveRunAuditEntry with ToJson::{to_json}

///|
pub extend LiveRunAuditEntry with @json.FromJson::{from_json}

///|
pub extend RunAuditReport with Eq::{not_equal, equal}

///|
pub extend RunAuditReport with @debug.Debug::{to_repr}

///|
pub extend RunAuditReport with ToJson::{to_json}

///|
pub extend RunAuditReport with @json.FromJson::{from_json}

///|
pub extend LiveRunChanged with Eq::{not_equal, equal}

///|
pub extend LiveRunChanged with @debug.Debug::{to_repr}

///|
pub extend LiveRunChanged with ToJson::{to_json}

///|
pub extend LiveRunChanged with @json.FromJson::{from_json}
