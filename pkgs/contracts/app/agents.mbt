// Typed AI agent provider, session, streaming event, and versioned CLI JSONL
// wire contracts (`v: "0.1.0"`). Every union uses constructor-wrapper JSON
// encoding (`"UnitCase"` or `{"CaseName": {...}}`) across all four targets.

///|
/// Current wire schema version for `mission-control agent --format jsonl`.
pub let agent_cli_wire_version : String = "0.1.0"

///|
fn agent_req_str(
  obj : Map[String, Json],
  path : @json.JsonPath,
  key : String,
) -> String raise @json.JsonDecodeError {
  match obj.get(key) {
    Some(String(s)) => s
    _ => raise path.add_key(key).error("expected string field \{key}")
  }
}

///|
fn agent_opt_str(
  obj : Map[String, Json],
  path : @json.JsonPath,
  key : String,
) -> String? raise @json.JsonDecodeError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ => raise path.add_key(key).error("expected string or null for \{key}")
  }
}

///|
fn agent_req_bool(
  obj : Map[String, Json],
  path : @json.JsonPath,
  key : String,
) -> Bool raise @json.JsonDecodeError {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => raise path.add_key(key).error("expected boolean field \{key}")
  }
}

///|
fn agent_req_int64(
  obj : Map[String, Json],
  path : @json.JsonPath,
  key : String,
) -> Int64 raise @json.JsonDecodeError {
  match obj.get(key) {
    Some(String(s)) =>
      @string.parse_int64(s) catch {
        _ => raise path.add_key(key).error("invalid int64 string for \{key}")
      }
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        raise path.add_key(key).error("expected integer number for \{key}")
      } else {
        n.to_int64()
      }
    _ => raise path.add_key(key).error("expected integer field \{key}")
  }
}

///|
fn agent_opt_int64(
  obj : Map[String, Json],
  path : @json.JsonPath,
  key : String,
) -> Int64? raise @json.JsonDecodeError {
  match obj.get(key) {
    None | Some(Null) => None
    _ => Some(agent_req_int64(obj, path, key))
  }
}

///|
fn agent_req_int32(
  obj : Map[String, Json],
  path : @json.JsonPath,
  key : String,
) -> Int32 raise @json.JsonDecodeError {
  match obj.get(key) {
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        raise path.add_key(key).error("expected int32 number for \{key}")
      } else {
        n.to_int()
      }
    _ => raise path.add_key(key).error("expected int32 field \{key}")
  }
}

///|
/// Wire DTO for an agent session's capability-tiered mutation policy.
#derive(Eq, Debug)
pub(all) enum AgentMutationPolicyDto {
  ReadOnly
  WorkspaceWrite
  IsolatedWorktree
}

///|
pub impl ToJson for AgentMutationPolicyDto with fn to_json(self) {
  match self {
    ReadOnly => Json::string("ReadOnly")
    WorkspaceWrite => Json::string("WorkspaceWrite")
    IsolatedWorktree => Json::string("IsolatedWorktree")
  }
}

///|
pub impl @json.FromJson for AgentMutationPolicyDto with fn from_json(json, path) {
  match json {
    String("ReadOnly") => ReadOnly
    String("WorkspaceWrite") => WorkspaceWrite
    String("IsolatedWorktree") => IsolatedWorktree
    _ => raise path.error("expected AgentMutationPolicyDto")
  }
}

///|
/// Wire DTO for an agent provider's live stream granularity.
#derive(Eq, Debug)
pub(all) enum AgentStreamGranularityDto {
  TokenDeltas
  ItemUpdates
  CompletedOnly
}

///|
pub impl ToJson for AgentStreamGranularityDto with fn to_json(self) {
  match self {
    TokenDeltas => Json::string("TokenDeltas")
    ItemUpdates => Json::string("ItemUpdates")
    CompletedOnly => Json::string("CompletedOnly")
  }
}

///|
pub impl @json.FromJson for AgentStreamGranularityDto with fn from_json(
  json,
  path,
) {
  match json {
    String("TokenDeltas") => TokenDeltas
    String("ItemUpdates") => ItemUpdates
    String("CompletedOnly") => CompletedOnly
    _ => raise path.error("expected AgentStreamGranularityDto")
  }
}

///|
/// Wire DTO for discovered CLI provider availability.
#derive(Eq, Debug)
pub(all) enum AgentProviderAvailabilityDto {
  Available(version~ : String)
  NotFound
  Disabled
  Unusable(reason~ : String)
}

///|
pub impl ToJson for AgentProviderAvailabilityDto with fn to_json(self) {
  match self {
    Available(version~) => { "Available": { "version": Json::string(version) } }
    NotFound => Json::string("NotFound")
    Disabled => Json::string("Disabled")
    Unusable(reason~) => { "Unusable": { "reason": Json::string(reason) } }
  }
}

///|
pub impl @json.FromJson for AgentProviderAvailabilityDto with fn from_json(
  json,
  path,
) {
  match json {
    String("NotFound") => NotFound
    String("Disabled") => Disabled
    Object(outer) => {
      if outer.length() != 1 {
        raise path.error("expected single-key AgentProviderAvailabilityDto")
      }
      match outer.get("Available") {
        Some(Object(body)) =>
          return Available(
            version=agent_req_str(body, path.add_key("Available"), "version"),
          )
        _ => ()
      }
      match outer.get("Unusable") {
        Some(Object(body)) =>
          return Unusable(
            reason=agent_req_str(body, path.add_key("Unusable"), "reason"),
          )
        _ => ()
      }
      raise path.error("unknown AgentProviderAvailabilityDto variant")
    }
    _ => raise path.error("expected AgentProviderAvailabilityDto")
  }
}

///|
/// Wire DTO for an agent provider's declared capability set.
#derive(Eq, Debug)
pub(all) struct AgentProviderCapabilitiesDto {
  stream_granularity : AgentStreamGranularityDto
  can_resume : Bool
  structured_output : Bool
  allowed_mutations : Array[AgentMutationPolicyDto]
}

///|
pub impl ToJson for AgentProviderCapabilitiesDto with fn to_json(self) {
  {
    "stream_granularity": self.stream_granularity.to_json(),
    "can_resume": Json::boolean(self.can_resume),
    "structured_output": Json::boolean(self.structured_output),
    "allowed_mutations": Json::array(
      self.allowed_mutations.map(p => p.to_json()),
    ),
  }
}

///|
pub impl @json.FromJson for AgentProviderCapabilitiesDto with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected AgentProviderCapabilitiesDto object")
  }
  let stream_granularity : AgentStreamGranularityDto = match
    obj.get("stream_granularity") {
    Some(v) => @json.from_json(v, path=path.add_key("stream_granularity"))
    None => raise path.add_key("stream_granularity").error("missing field")
  }
  let can_resume = agent_req_bool(obj, path, "can_resume")
  let structured_output = agent_req_bool(obj, path, "structured_output")
  let allowed_mutations : Array[AgentMutationPolicyDto] = match
    obj.get("allowed_mutations") {
    Some(v) => @json.from_json(v, path=path.add_key("allowed_mutations"))
    None => raise path.add_key("allowed_mutations").error("missing field")
  }
  { stream_granularity, can_resume, structured_output, allowed_mutations, }
}

///|
/// Optional per-turn reasoning level. Absence delegates to the provider.
#derive(Eq, Debug)
pub(all) enum AgentEffortDto {
  Low
  Medium
  High
}

///|
pub impl ToJson for AgentEffortDto with fn to_json(self) {
  Json::string(
    match self {
      Low => "Low"
      Medium => "Medium"
      High => "High"
    },
  )
}

///|
pub impl @json.FromJson for AgentEffortDto with fn from_json(json, path) {
  match json {
    String("Low") => Low
    String("Medium") => Medium
    String("High") => High
    _ => raise path.error("expected Low, Medium or High")
  }
}

///|
/// A suggested CLI model and the effort overrides supported by this installation.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct AgentModelOptionDto {
  id : String
  efforts : Array[AgentEffortDto]
}

///|
fn[T : @json.FromJson] agent_optional(
  obj : Map[String, Json],
  path : @json.JsonPath,
  key : String,
) -> T? raise @json.JsonDecodeError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(value) => Some(@json.from_json(value, path=path.add_key(key)))
  }
}

///|
/// Wire DTO describing one discovered AI agent provider, its availability, and
/// its effective allowed mutation policies after trusted ceiling intersection.
#derive(Eq, Debug)
pub(all) struct AgentProviderStatus {
  id : String
  display_name : String
  availability : AgentProviderAvailabilityDto
  declared_capabilities : AgentProviderCapabilitiesDto
  effective_allowed_mutations : Array[AgentMutationPolicyDto]
  is_default : Bool
  /// Optional suggestions for this installation. Account access is checked by the CLI.
  models : Array[AgentModelOptionDto]
  /// Supported overrides when no explicit model is selected.
  default_efforts : Array[AgentEffortDto]
  is_preferred : Bool
}

///|
pub impl ToJson for AgentProviderStatus with fn to_json(self) {
  let json = self.cli_json()
  if json is Object(fields) {
    fields["models"] = ToJson::to_json(self.models)
    fields["default_efforts"] = ToJson::to_json(self.default_efforts)
  }
  json
}

///|
fn AgentProviderStatus::cli_json(self : AgentProviderStatus) -> Json {
  {
    "id": Json::string(self.id),
    "display_name": Json::string(self.display_name),
    "availability": self.availability.to_json(),
    "declared_capabilities": self.declared_capabilities.to_json(),
    "effective_allowed_mutations": Json::array(
      self.effective_allowed_mutations.map(p => p.to_json()),
    ),
    "is_default": Json::boolean(self.is_default),
    "is_preferred": Json::boolean(self.is_preferred),
  }
}

///|
pub impl @json.FromJson for AgentProviderStatus with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentProviderStatus object")
  }
  let id = agent_req_str(obj, path, "id")
  let display_name = agent_req_str(obj, path, "display_name")
  let availability : AgentProviderAvailabilityDto = match
    obj.get("availability") {
    Some(v) => @json.from_json(v, path=path.add_key("availability"))
    None => raise path.add_key("availability").error("missing field")
  }
  let declared_capabilities : AgentProviderCapabilitiesDto = match
    obj.get("declared_capabilities") {
    Some(v) => @json.from_json(v, path=path.add_key("declared_capabilities"))
    None => raise path.add_key("declared_capabilities").error("missing field")
  }
  let effective_allowed_mutations : Array[AgentMutationPolicyDto] = match
    obj.get("effective_allowed_mutations") {
    Some(v) =>
      @json.from_json(v, path=path.add_key("effective_allowed_mutations"))
    None =>
      raise path.add_key("effective_allowed_mutations").error("missing field")
  }
  let is_default = agent_req_bool(obj, path, "is_default")
  let is_preferred = agent_req_bool(obj, path, "is_preferred")
  {
    id,
    display_name,
    availability,
    declared_capabilities,
    effective_allowed_mutations,
    is_default,
    models: agent_optional(obj, path, "models").unwrap_or([]),
    default_efforts: agent_optional(obj, path, "default_efforts").unwrap_or([]),
    is_preferred,
  }
}

///|
/// Wire DTO for typed usage accounting notices.
#derive(Eq, Debug)
pub(all) enum AgentUsageNoteDto {
  BaselineReset
  DecimalPrecisionExceeded
  ProviderNote(message~ : String)
}

///|
pub impl ToJson for AgentUsageNoteDto with fn to_json(self) {
  match self {
    BaselineReset => Json::string("BaselineReset")
    DecimalPrecisionExceeded => Json::string("DecimalPrecisionExceeded")
    ProviderNote(message~) =>
      { "ProviderNote": { "message": Json::string(message) } }
  }
}

///|
pub impl @json.FromJson for AgentUsageNoteDto with fn from_json(json, path) {
  match json {
    String("BaselineReset") => BaselineReset
    String("DecimalPrecisionExceeded") => DecimalPrecisionExceeded
    Object(outer) => {
      if outer.length() != 1 {
        raise path.error("expected single-key AgentUsageNoteDto")
      }
      match outer.get("ProviderNote") {
        Some(Object(body)) =>
          ProviderNote(
            message=agent_req_str(body, path.add_key("ProviderNote"), "message"),
          )
        _ => raise path.error("unknown AgentUsageNoteDto variant")
      }
    }
    _ => raise path.error("expected AgentUsageNoteDto")
  }
}

///|
/// Wire DTO for normalized token and exact decimal cost usage.
#derive(Eq, Debug)
pub(all) struct AgentUsageDto {
  input_tokens : Int64
  cached_input_tokens : Int64
  output_tokens : Int64
  cost_usd : @numerics.Decimal?
  note : AgentUsageNoteDto?
}

///|
/// Zero `AgentUsageDto`.
pub fn AgentUsageDto::zero() -> AgentUsageDto {
  {
    input_tokens: 0L,
    cached_input_tokens: 0L,
    output_tokens: 0L,
    cost_usd: None,
    note: None,
  }
}

///|
pub impl ToJson for AgentUsageDto with fn to_json(self) {
  {
    "input_tokens": Json::string(self.input_tokens.to_string()),
    "cached_input_tokens": Json::string(self.cached_input_tokens.to_string()),
    "output_tokens": Json::string(self.output_tokens.to_string()),
    "cost_usd": match self.cost_usd {
      Some(c) => Json::string(c.to_string())
      None => Json::null()
    },
    "note": match self.note {
      Some(n) => n.to_json()
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for AgentUsageDto with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentUsageDto object")
  }
  let input_tokens = agent_req_int64(obj, path, "input_tokens")
  let cached_input_tokens = agent_req_int64(obj, path, "cached_input_tokens")
  let output_tokens = agent_req_int64(obj, path, "output_tokens")
  let cost_usd : @numerics.Decimal? = match
    agent_opt_str(obj, path, "cost_usd") {
    Some(s) =>
      Some(
        @numerics.Decimal::Decimal(s) catch {
          _ => raise path.add_key("cost_usd").error("invalid decimal cost")
        },
      )
    None => None
  }
  let note : AgentUsageNoteDto? = match obj.get("note") {
    None | Some(Null) => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("note")))
  }
  { input_tokens, cached_input_tokens, output_tokens, cost_usd, note, }
}

///|
/// Wire DTO for an agent session's high-level lifecycle status.
#derive(Eq, Debug)
pub(all) enum AgentSessionStatusDto {
  Uninitialized
  Ready
  Running
  Cancelling
  Failed
  Closed
}

///|
pub impl ToJson for AgentSessionStatusDto with fn to_json(self) {
  match self {
    Uninitialized => Json::string("Uninitialized")
    Ready => Json::string("Ready")
    Running => Json::string("Running")
    Cancelling => Json::string("Cancelling")
    Failed => Json::string("Failed")
    Closed => Json::string("Closed")
  }
}

///|
pub impl @json.FromJson for AgentSessionStatusDto with fn from_json(json, path) {
  match json {
    String("Uninitialized") => Uninitialized
    String("Ready") => Ready
    String("Running") => Running
    String("Cancelling") => Cancelling
    String("Failed") => Failed
    String("Closed") => Closed
    _ => raise path.error("expected AgentSessionStatusDto")
  }
}

///|
/// Wire DTO for a turn's terminal outcome status.
#derive(Eq, Debug)
pub(all) enum AgentTurnTerminalStatusDto {
  Completed
  Failed(reason~ : String)
  Cancelled
  Interrupted(reason~ : String)
}

///|
/// Maps a terminal turn outcome to the canonical `mission-control agent` CLI
/// exit code (`0` on `Completed`, `1` on `Failed`/`Interrupted`, `130` on
/// `Cancelled`).
pub fn AgentTurnTerminalStatusDto::exit_code(
  self : AgentTurnTerminalStatusDto,
) -> Int32 {
  match self {
    Completed => 0
    Failed(_) | Interrupted(_) => 1
    Cancelled => 130
  }
}

///|
pub impl ToJson for AgentTurnTerminalStatusDto with fn to_json(self) {
  match self {
    Completed => Json::string("Completed")
    Failed(reason~) => { "Failed": { "reason": Json::string(reason) } }
    Cancelled => Json::string("Cancelled")
    Interrupted(reason~) =>
      { "Interrupted": { "reason": Json::string(reason) } }
  }
}

///|
pub impl @json.FromJson for AgentTurnTerminalStatusDto with fn from_json(
  json,
  path,
) {
  match json {
    String("Completed") => Completed
    String("Cancelled") => Cancelled
    Object(outer) => {
      if outer.length() != 1 {
        raise path.error("expected single-key AgentTurnTerminalStatusDto")
      }
      match outer.get("Failed") {
        Some(Object(body)) =>
          return Failed(
            reason=agent_req_str(body, path.add_key("Failed"), "reason"),
          )
        _ => ()
      }
      match outer.get("Interrupted") {
        Some(Object(body)) =>
          return Interrupted(
            reason=agent_req_str(body, path.add_key("Interrupted"), "reason"),
          )
        _ => ()
      }
      raise path.error("unknown AgentTurnTerminalStatusDto variant")
    }
    _ => raise path.error("expected AgentTurnTerminalStatusDto")
  }
}

///|
/// Wire DTO for closed tool execution activity lifecycle status.
#derive(Eq, Debug)
pub(all) enum AgentToolActivityStatusDto {
  Started
  Invoked
  InProgress
  Updated
  Completed
  Failed
}

///|
pub impl ToJson for AgentToolActivityStatusDto with fn to_json(self) {
  match self {
    Started => Json::string("Started")
    Invoked => Json::string("Invoked")
    InProgress => Json::string("InProgress")
    Updated => Json::string("Updated")
    Completed => Json::string("Completed")
    Failed => Json::string("Failed")
  }
}

///|
pub impl @json.FromJson for AgentToolActivityStatusDto with fn from_json(
  json,
  path,
) {
  match json {
    String("Started") => Started
    String("Invoked") => Invoked
    String("InProgress") => InProgress
    String("Updated") => Updated
    String("Completed") => Completed
    String("Failed") => Failed
    _ => raise path.error("expected AgentToolActivityStatusDto")
  }
}

///|
/// Wire DTO for one recorded tool activity entry inside a projected turn.
#derive(Eq, Debug)
pub(all) struct AgentToolActivityDto {
  name : String
  status : AgentToolActivityStatusDto
  detail : String
}

///|
pub impl ToJson for AgentToolActivityDto with fn to_json(self) {
  {
    "name": Json::string(self.name),
    "status": self.status.to_json(),
    "detail": Json::string(self.detail),
  }
}

///|
pub impl @json.FromJson for AgentToolActivityDto with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentToolActivityDto object")
  }
  let name = agent_req_str(obj, path, "name")
  let status : AgentToolActivityStatusDto = match obj.get("status") {
    Some(v) => @json.from_json(v, path=path.add_key("status"))
    None => raise path.add_key("status").error("missing field")
  }
  let detail = agent_req_str(obj, path, "detail")
  { name, status, detail, }
}

///|
/// Wire DTO for a single turn's projected lifecycle status.
#derive(Eq, Debug)
pub(all) enum AgentProjectedTurnStatusDto {
  Active
  Cancelling
  Completed
  Failed(reason~ : String)
  Cancelled
  Interrupted(reason~ : String)
}

///|
pub impl ToJson for AgentProjectedTurnStatusDto with fn to_json(self) {
  match self {
    Active => Json::string("Active")
    Cancelling => Json::string("Cancelling")
    Completed => Json::string("Completed")
    Failed(reason~) => { "Failed": { "reason": Json::string(reason) } }
    Cancelled => Json::string("Cancelled")
    Interrupted(reason~) =>
      { "Interrupted": { "reason": Json::string(reason) } }
  }
}

///|
pub impl @json.FromJson for AgentProjectedTurnStatusDto with fn from_json(
  json,
  path,
) {
  match json {
    String("Active") => Active
    String("Cancelling") => Cancelling
    String("Completed") => Completed
    String("Cancelled") => Cancelled
    Object(outer) => {
      if outer.length() != 1 {
        raise path.error("expected single-key AgentProjectedTurnStatusDto")
      }
      match outer.get("Failed") {
        Some(Object(body)) =>
          return Failed(
            reason=agent_req_str(body, path.add_key("Failed"), "reason"),
          )
        _ => ()
      }
      match outer.get("Interrupted") {
        Some(Object(body)) =>
          return Interrupted(
            reason=agent_req_str(body, path.add_key("Interrupted"), "reason"),
          )
        _ => ()
      }
      raise path.error("unknown AgentProjectedTurnStatusDto variant")
    }
    _ => raise path.error("expected AgentProjectedTurnStatusDto")
  }
}

///|
/// Wire DTO for one projected turn inside `AgentSessionDetailDto`.
#derive(Eq, Debug)
pub(all) struct AgentTurnViewDto {
  turn_id : String
  prompt : String
  status : AgentProjectedTurnStatusDto
  streamed_text : String
  reasoning_text : String
  answer : String
  structured_output : Json?
  tool_activities : Array[AgentToolActivityDto]
  usage : AgentUsageDto?
  proposals : Array[AgentProposalDto]
  verification : AgentVerificationReportDto?
}

///|
pub impl ToJson for AgentTurnViewDto with fn to_json(self) {
  {
    "turn_id": Json::string(self.turn_id),
    "prompt": Json::string(self.prompt),
    "status": self.status.to_json(),
    "streamed_text": Json::string(self.streamed_text),
    "reasoning_text": Json::string(self.reasoning_text),
    "answer": Json::string(self.answer),
    "structured_output": match self.structured_output {
      Some(v) => v
      None => Json::null()
    },
    "tool_activities": Json::array(self.tool_activities.map(t => t.to_json())),
    "usage": match self.usage {
      Some(u) => u.to_json()
      None => Json::null()
    },
    "proposals": Json::array(self.proposals.map(p => p.to_json())),
    "verification": match self.verification {
      Some(v) => v.to_json()
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for AgentTurnViewDto with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentTurnViewDto object")
  }
  let turn_id = agent_req_str(obj, path, "turn_id")
  let prompt = agent_req_str(obj, path, "prompt")
  let status : AgentProjectedTurnStatusDto = match obj.get("status") {
    Some(v) => @json.from_json(v, path=path.add_key("status"))
    None => raise path.add_key("status").error("missing field")
  }
  let streamed_text = agent_req_str(obj, path, "streamed_text")
  let reasoning_text = agent_req_str(obj, path, "reasoning_text")
  let answer = agent_req_str(obj, path, "answer")
  let structured_output : Json? = match obj.get("structured_output") {
    None | Some(Null) => None
    Some(v) => Some(v)
  }
  let tool_activities : Array[AgentToolActivityDto] = match
    obj.get("tool_activities") {
    Some(v) => @json.from_json(v, path=path.add_key("tool_activities"))
    None => raise path.add_key("tool_activities").error("missing field")
  }
  let usage : AgentUsageDto? = match obj.get("usage") {
    None | Some(Null) => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("usage")))
  }
  let proposals : Array[AgentProposalDto] = match obj.get("proposals") {
    None | Some(Null) => []
    Some(v) => @json.from_json(v, path=path.add_key("proposals"))
  }
  let verification : AgentVerificationReportDto? = match
    obj.get("verification") {
    None | Some(Null) => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("verification")))
  }
  {
    turn_id,
    prompt,
    status,
    streamed_text,
    reasoning_text,
    answer,
    structured_output,
    tool_activities,
    usage,
    proposals,
    verification,
  }
}

///|
fn agent_has_control_char(text : String) -> Bool {
  for ch in text {
    let code = ch.to_int()
    if code < 0x20 || code == 0x7F {
      return true
    }
  }
  false
}

///|
/// Constructor-wrapper wire union describing how an agent session's context
/// was prepared before its latest committed turn.
#derive(Eq, Debug)
pub(all) enum AgentContextPreparationDto {
  FreshContext(proof_ref~ : String)
  InheritedContext(parent_session~ : String?)
  UnknownContext
}

///|
pub impl ToJson for AgentContextPreparationDto with fn to_json(self) {
  match self {
    FreshContext(proof_ref~) =>
      { "FreshContext": { "proof_ref": Json::string(proof_ref) } }
    InheritedContext(parent_session~) =>
      {
        "InheritedContext": {
          "parent_session": match parent_session {
            Some(v) => Json::string(v)
            None => Json::null()
          },
        },
      }
    UnknownContext => Json::string("UnknownContext")
  }
}

///|
pub impl @json.FromJson for AgentContextPreparationDto with fn from_json(
  json,
  path,
) {
  match json {
    String("UnknownContext") => UnknownContext
    Object(outer) => {
      if outer.length() != 1 {
        raise path.error(
          "expected single-key AgentContextPreparationDto union object",
        )
      }
      match outer.get("FreshContext") {
        Some(Object(b)) => {
          let p = path.add_key("FreshContext")
          let proof_ref = agent_req_str(b, p, "proof_ref")
          if proof_ref.is_empty() ||
            proof_ref.trim().length() != proof_ref.length() ||
            agent_has_control_char(proof_ref) ||
            proof_ref.length() > 256 {
            raise p.add_key("proof_ref").error("invalid FreshContext proof_ref")
          }
          return FreshContext(proof_ref~)
        }
        Some(_) =>
          raise path.add_key("FreshContext").error("expected object payload")
        None => ()
      }
      match outer.get("InheritedContext") {
        Some(Object(b)) => {
          let p = path.add_key("InheritedContext")
          let parent_session = agent_opt_str(b, p, "parent_session")
          if parent_session is Some(s) &&
            (
              s.is_empty() ||
              s.trim().length() != s.length() ||
              agent_has_control_char(s) ||
              s.length() > 128
            ) {
            raise p
              .add_key("parent_session")
              .error("invalid InheritedContext parent_session")
          }
          return InheritedContext(parent_session~)
        }
        Some(_) =>
          raise path
            .add_key("InheritedContext")
            .error("expected object payload")
        None => ()
      }
      raise path.error("unknown AgentContextPreparationDto variant")
    }
    _ => raise path.error("expected AgentContextPreparationDto")
  }
}

///|
/// Reasoning-free wire summary of the latest committed `SessionProvenance`
/// recorded for an agent session.
#derive(Eq, Debug)
pub(all) struct AgentSessionProvenanceDto {
  model_id : String?
  context_preparation : AgentContextPreparationDto
  supervisor : String?
}

///|
pub impl ToJson for AgentSessionProvenanceDto with fn to_json(self) {
  {
    "model_id": match self.model_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "context_preparation": self.context_preparation.to_json(),
    "supervisor": match self.supervisor {
      Some(v) => Json::string(v)
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for AgentSessionProvenanceDto with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected AgentSessionProvenanceDto object")
  }
  let context_preparation : AgentContextPreparationDto = match
    obj.get("context_preparation") {
    Some(v) => @json.from_json(v, path=path.add_key("context_preparation"))
    None => raise path.add_key("context_preparation").error("missing field")
  }
  {
    model_id: agent_opt_str(obj, path, "model_id"),
    context_preparation,
    supervisor: agent_opt_str(obj, path, "supervisor"),
  }
}

///|
/// Wire DTO summarizing one durable AI agent session.
#derive(Eq, Debug)
pub(all) struct AgentSessionSummaryDto {
  session_id : String
  provider_id : String
  status : AgentSessionStatusDto
  mutation_policy : AgentMutationPolicyDto
  action_id : String
  workspace_id : String
  turn_count : Int32
  /// A short target name for lists, with no prompt or transcript content.
  target_label : String?
  /// Latest committed reasoning-free provenance summary, if recorded.
  provenance : AgentSessionProvenanceDto?
  active_turn_id : String?
  external_handle : String?
  total_usage : AgentUsageDto
  last_committed_sequence : Int64
}

///|
pub impl ToJson for AgentSessionSummaryDto with fn to_json(self) {
  let json = self.cli_json()
  if json is Object(fields) {
    fields["target_label"] = match self.target_label {
      None => Json::null()
      Some(value) => ToJson::to_json(value)
    }
    fields["provenance"] = match self.provenance {
      None => Json::null()
      Some(value) => value.to_json()
    }
  }
  json
}

///|
fn AgentSessionSummaryDto::cli_json(self : AgentSessionSummaryDto) -> Json {
  {
    "session_id": Json::string(self.session_id),
    "provider_id": Json::string(self.provider_id),
    "status": self.status.to_json(),
    "mutation_policy": self.mutation_policy.to_json(),
    "action_id": Json::string(self.action_id),
    "workspace_id": Json::string(self.workspace_id),
    "turn_count": Json::number(self.turn_count.to_double()),
    "active_turn_id": match self.active_turn_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "external_handle": match self.external_handle {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "total_usage": self.total_usage.to_json(),
    "last_committed_sequence": Json::string(
      self.last_committed_sequence.to_string(),
    ),
  }
}

///|
pub impl @json.FromJson for AgentSessionSummaryDto with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentSessionSummaryDto object")
  }
  let session_id = agent_req_str(obj, path, "session_id")
  let provider_id = agent_req_str(obj, path, "provider_id")
  let status : AgentSessionStatusDto = match obj.get("status") {
    Some(v) => @json.from_json(v, path=path.add_key("status"))
    None => raise path.add_key("status").error("missing field")
  }
  let mutation_policy : AgentMutationPolicyDto = match
    obj.get("mutation_policy") {
    Some(v) => @json.from_json(v, path=path.add_key("mutation_policy"))
    None => raise path.add_key("mutation_policy").error("missing field")
  }
  let action_id = agent_req_str(obj, path, "action_id")
  let workspace_id = agent_req_str(obj, path, "workspace_id")
  let turn_count = agent_req_int32(obj, path, "turn_count")
  let active_turn_id = agent_opt_str(obj, path, "active_turn_id")
  let external_handle = agent_opt_str(obj, path, "external_handle")
  let total_usage : AgentUsageDto = match obj.get("total_usage") {
    Some(v) => @json.from_json(v, path=path.add_key("total_usage"))
    None => raise path.add_key("total_usage").error("missing field")
  }
  let last_committed_sequence = agent_req_int64(
    obj, path, "last_committed_sequence",
  )
  let provenance : AgentSessionProvenanceDto? = match obj.get("provenance") {
    None | Some(Null) => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("provenance")))
  }
  {
    session_id,
    provider_id,
    status,
    mutation_policy,
    action_id,
    workspace_id,
    turn_count,
    target_label: agent_opt_str(obj, path, "target_label"),
    provenance,
    active_turn_id,
    external_handle,
    total_usage,
    last_committed_sequence,
  }
}

///|
/// Constructor-wrapper wire union for live and replayed agent session events.
#derive(Eq, Debug)
pub(all) enum AgentSessionEventPayload {
  SessionStarted(
    provider_id~ : String,
    mutation_policy~ : AgentMutationPolicyDto,
    action_id~ : String,
    workspace_id~ : String,
  )
  TurnSubmitted(turn_id~ : String, prompt~ : String)
  TextDelta(turn_id~ : String, text~ : String)
  ReasoningDelta(turn_id~ : String, text~ : String)
  ToolActivity(
    turn_id~ : String,
    name~ : String,
    status~ : AgentToolActivityStatusDto,
    detail~ : String,
  )
  ExternalHandleCaptured(turn_id~ : String, handle~ : String)
  WorktreeBound(
    turn_id~ : String,
    checkout_root~ : String,
    base_workspace~ : String,
  )
  TurnCompleted(
    turn_id~ : String,
    answer~ : String,
    structured_output~ : Json?,
    usage~ : AgentUsageDto?,
  )
  TurnFailed(turn_id~ : String, reason~ : String, usage~ : AgentUsageDto?)
  CancelRequested(turn_id~ : String)
  TurnCancelled(turn_id~ : String, usage~ : AgentUsageDto?)
  TurnInterrupted(turn_id~ : String, reason~ : String, usage~ : AgentUsageDto?)
  ProposalRecorded(turn_id~ : String, proposal~ : AgentProposalDto)
  VerificationAttached(
    turn_id~ : String,
    proposal_id~ : String?,
    report~ : AgentVerificationReportDto,
    admission~ : ProposalAdmissionStateDto?,
  )
  ProposalApplyStarted(
    turn_id~ : String,
    proposal_id~ : String,
    target_path~ : String,
    content_digest~ : String,
  )
  ProposalApplied(
    turn_id~ : String,
    proposal_id~ : String,
    applied_fingerprint~ : String,
  )
  ProvenanceRecorded(provenance~ : AgentSessionProvenanceDto)
  SessionClosed
}

///|
pub impl ToJson for AgentSessionEventPayload with fn to_json(self) {
  match self {
    SessionStarted(provider_id~, mutation_policy~, action_id~, workspace_id~) =>
      {
        "SessionStarted": {
          "provider_id": Json::string(provider_id),
          "mutation_policy": mutation_policy.to_json(),
          "action_id": Json::string(action_id),
          "workspace_id": Json::string(workspace_id),
        },
      }
    TurnSubmitted(turn_id~, prompt~) =>
      {
        "TurnSubmitted": {
          "turn_id": Json::string(turn_id),
          "prompt": Json::string(prompt),
        },
      }
    TextDelta(turn_id~, text~) =>
      {
        "TextDelta": {
          "turn_id": Json::string(turn_id),
          "text": Json::string(text),
        },
      }
    ReasoningDelta(turn_id~, text~) =>
      {
        "ReasoningDelta": {
          "turn_id": Json::string(turn_id),
          "text": Json::string(text),
        },
      }
    ToolActivity(turn_id~, name~, status~, detail~) =>
      {
        "ToolActivity": {
          "turn_id": Json::string(turn_id),
          "name": Json::string(name),
          "status": status.to_json(),
          "detail": Json::string(detail),
        },
      }
    ExternalHandleCaptured(turn_id~, handle~) =>
      {
        "ExternalHandleCaptured": {
          "turn_id": Json::string(turn_id),
          "handle": Json::string(handle),
        },
      }
    WorktreeBound(turn_id~, checkout_root~, base_workspace~) =>
      {
        "WorktreeBound": {
          "turn_id": Json::string(turn_id),
          "checkout_root": Json::string(checkout_root),
          "base_workspace": Json::string(base_workspace),
        },
      }
    TurnCompleted(turn_id~, answer~, structured_output~, usage~) =>
      {
        "TurnCompleted": {
          "turn_id": Json::string(turn_id),
          "answer": Json::string(answer),
          "structured_output": match structured_output {
            Some(v) => v
            None => Json::null()
          },
          "usage": match usage {
            Some(u) => u.to_json()
            None => Json::null()
          },
        },
      }
    TurnFailed(turn_id~, reason~, usage~) =>
      {
        "TurnFailed": {
          "turn_id": Json::string(turn_id),
          "reason": Json::string(reason),
          "usage": match usage {
            Some(u) => u.to_json()
            None => Json::null()
          },
        },
      }
    CancelRequested(turn_id~) =>
      { "CancelRequested": { "turn_id": Json::string(turn_id) } }
    TurnCancelled(turn_id~, usage~) =>
      {
        "TurnCancelled": {
          "turn_id": Json::string(turn_id),
          "usage": match usage {
            Some(u) => u.to_json()
            None => Json::null()
          },
        },
      }
    TurnInterrupted(turn_id~, reason~, usage~) =>
      {
        "TurnInterrupted": {
          "turn_id": Json::string(turn_id),
          "reason": Json::string(reason),
          "usage": match usage {
            Some(u) => u.to_json()
            None => Json::null()
          },
        },
      }
    ProposalRecorded(turn_id~, proposal~) =>
      {
        "ProposalRecorded": {
          "turn_id": Json::string(turn_id),
          "proposal": proposal.to_json(),
        },
      }
    VerificationAttached(turn_id~, proposal_id~, report~, admission~) =>
      {
        "VerificationAttached": {
          "turn_id": Json::string(turn_id),
          "proposal_id": match proposal_id {
            Some(id) => Json::string(id)
            None => Json::null()
          },
          "report": report.to_json(),
          "admission": match admission {
            Some(a) => a.to_json()
            None => Json::null()
          },
        },
      }
    ProposalApplyStarted(turn_id~, proposal_id~, target_path~, content_digest~) =>
      {
        "ProposalApplyStarted": {
          "turn_id": Json::string(turn_id),
          "proposal_id": Json::string(proposal_id),
          "target_path": Json::string(target_path),
          "content_digest": Json::string(content_digest),
        },
      }
    ProposalApplied(turn_id~, proposal_id~, applied_fingerprint~) =>
      {
        "ProposalApplied": {
          "turn_id": Json::string(turn_id),
          "proposal_id": Json::string(proposal_id),
          "applied_fingerprint": Json::string(applied_fingerprint),
        },
      }
    ProvenanceRecorded(provenance~) =>
      { "ProvenanceRecorded": { "provenance": provenance.to_json() } }
    SessionClosed => Json::string("SessionClosed")
  }
}

///|
fn opt_usage_dto(
  obj : Map[String, Json],
  path : @json.JsonPath,
) -> AgentUsageDto? raise @json.JsonDecodeError {
  match obj.get("usage") {
    None | Some(Null) => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("usage")))
  }
}

///|
pub impl @json.FromJson for AgentSessionEventPayload with fn from_json(
  json,
  path,
) {
  match json {
    String("SessionClosed") => SessionClosed
    Object(outer) => {
      if outer.length() != 1 {
        raise path.error("expected single-key AgentSessionEventPayload")
      }
      match outer.get("SessionStarted") {
        Some(Object(b)) => {
          let p = path.add_key("SessionStarted")
          let mp : AgentMutationPolicyDto = match b.get("mutation_policy") {
            Some(v) => @json.from_json(v, path=p.add_key("mutation_policy"))
            None => raise p.add_key("mutation_policy").error("missing field")
          }
          return SessionStarted(
            provider_id=agent_req_str(b, p, "provider_id"),
            mutation_policy=mp,
            action_id=agent_req_str(b, p, "action_id"),
            workspace_id=agent_req_str(b, p, "workspace_id"),
          )
        }
        _ => ()
      }
      match outer.get("TurnSubmitted") {
        Some(Object(b)) => {
          let p = path.add_key("TurnSubmitted")
          return TurnSubmitted(
            turn_id=agent_req_str(b, p, "turn_id"),
            prompt=agent_req_str(b, p, "prompt"),
          )
        }
        _ => ()
      }
      match outer.get("TextDelta") {
        Some(Object(b)) => {
          let p = path.add_key("TextDelta")
          return TextDelta(
            turn_id=agent_req_str(b, p, "turn_id"),
            text=agent_req_str(b, p, "text"),
          )
        }
        _ => ()
      }
      match outer.get("ReasoningDelta") {
        Some(Object(b)) => {
          let p = path.add_key("ReasoningDelta")
          return ReasoningDelta(
            turn_id=agent_req_str(b, p, "turn_id"),
            text=agent_req_str(b, p, "text"),
          )
        }
        _ => ()
      }
      match outer.get("ToolActivity") {
        Some(Object(b)) => {
          let p = path.add_key("ToolActivity")
          let status : AgentToolActivityStatusDto = match b.get("status") {
            Some(v) => @json.from_json(v, path=p.add_key("status"))
            None => raise p.add_key("status").error("missing field")
          }
          return ToolActivity(
            turn_id=agent_req_str(b, p, "turn_id"),
            name=agent_req_str(b, p, "name"),
            status~,
            detail=agent_req_str(b, p, "detail"),
          )
        }
        _ => ()
      }
      match outer.get("ExternalHandleCaptured") {
        Some(Object(b)) => {
          let p = path.add_key("ExternalHandleCaptured")
          return ExternalHandleCaptured(
            turn_id=agent_req_str(b, p, "turn_id"),
            handle=agent_req_str(b, p, "handle"),
          )
        }
        _ => ()
      }
      match outer.get("WorktreeBound") {
        Some(Object(b)) => {
          let p = path.add_key("WorktreeBound")
          return WorktreeBound(
            turn_id=agent_req_str(b, p, "turn_id"),
            checkout_root=agent_req_str(b, p, "checkout_root"),
            base_workspace=agent_req_str(b, p, "base_workspace"),
          )
        }
        _ => ()
      }
      match outer.get("TurnCompleted") {
        Some(Object(b)) => {
          let p = path.add_key("TurnCompleted")
          let structured_output : Json? = match b.get("structured_output") {
            None | Some(Null) => None
            Some(v) => Some(v)
          }
          return TurnCompleted(
            turn_id=agent_req_str(b, p, "turn_id"),
            answer=agent_req_str(b, p, "answer"),
            structured_output~,
            usage=opt_usage_dto(b, p),
          )
        }
        _ => ()
      }
      match outer.get("TurnFailed") {
        Some(Object(b)) => {
          let p = path.add_key("TurnFailed")
          return TurnFailed(
            turn_id=agent_req_str(b, p, "turn_id"),
            reason=agent_req_str(b, p, "reason"),
            usage=opt_usage_dto(b, p),
          )
        }
        _ => ()
      }
      match outer.get("CancelRequested") {
        Some(Object(b)) => {
          let p = path.add_key("CancelRequested")
          return CancelRequested(turn_id=agent_req_str(b, p, "turn_id"))
        }
        _ => ()
      }
      match outer.get("TurnCancelled") {
        Some(Object(b)) => {
          let p = path.add_key("TurnCancelled")
          return TurnCancelled(
            turn_id=agent_req_str(b, p, "turn_id"),
            usage=opt_usage_dto(b, p),
          )
        }
        _ => ()
      }
      match outer.get("TurnInterrupted") {
        Some(Object(b)) => {
          let p = path.add_key("TurnInterrupted")
          return TurnInterrupted(
            turn_id=agent_req_str(b, p, "turn_id"),
            reason=agent_req_str(b, p, "reason"),
            usage=opt_usage_dto(b, p),
          )
        }
        _ => ()
      }
      match outer.get("ProposalRecorded") {
        Some(Object(b)) => {
          let p = path.add_key("ProposalRecorded")
          let proposal : AgentProposalDto = match b.get("proposal") {
            Some(v) => @json.from_json(v, path=p.add_key("proposal"))
            None => raise p.add_key("proposal").error("missing field")
          }
          return ProposalRecorded(
            turn_id=agent_req_str(b, p, "turn_id"),
            proposal~,
          )
        }
        _ => ()
      }
      match outer.get("VerificationAttached") {
        Some(Object(b)) => {
          let p = path.add_key("VerificationAttached")
          let report : AgentVerificationReportDto = match b.get("report") {
            Some(v) => @json.from_json(v, path=p.add_key("report"))
            None => raise p.add_key("report").error("missing field")
          }
          let admission : ProposalAdmissionStateDto? = match
            b.get("admission") {
            None | Some(Null) => None
            Some(v) => Some(@json.from_json(v, path=p.add_key("admission")))
          }
          return VerificationAttached(
            turn_id=agent_req_str(b, p, "turn_id"),
            proposal_id=agent_opt_str(b, p, "proposal_id"),
            report~,
            admission~,
          )
        }
        _ => ()
      }
      match outer.get("ProposalApplyStarted") {
        Some(Object(b)) => {
          let p = path.add_key("ProposalApplyStarted")
          return ProposalApplyStarted(
            turn_id=agent_req_str(b, p, "turn_id"),
            proposal_id=agent_req_str(b, p, "proposal_id"),
            target_path=agent_req_str(b, p, "target_path"),
            content_digest=agent_req_str(b, p, "content_digest"),
          )
        }
        _ => ()
      }
      match outer.get("ProposalApplied") {
        Some(Object(b)) => {
          let p = path.add_key("ProposalApplied")
          return ProposalApplied(
            turn_id=agent_req_str(b, p, "turn_id"),
            proposal_id=agent_req_str(b, p, "proposal_id"),
            applied_fingerprint=agent_req_str(b, p, "applied_fingerprint"),
          )
        }
        _ => ()
      }
      match outer.get("ProvenanceRecorded") {
        Some(Object(b)) => {
          let p = path.add_key("ProvenanceRecorded")
          let provenance : AgentSessionProvenanceDto = match
            b.get("provenance") {
            Some(v) => @json.from_json(v, path=p.add_key("provenance"))
            None => raise p.add_key("provenance").error("missing field")
          }
          return ProvenanceRecorded(provenance~)
        }
        _ => ()
      }
      raise path.error("unknown AgentSessionEventPayload variant")
    }
    _ => raise path.error("expected AgentSessionEventPayload")
  }
}

///|
/// Cursor-ordered committed agent session event envelope pushed over SignalR
/// and streamed over authenticated local HTTP NDJSON.
#derive(Eq, Debug)
pub(all) struct AgentSessionEvent {
  session_id : String
  sequence : Int64
  turn_id : String?
  payload : AgentSessionEventPayload
}

///|
pub impl ToJson for AgentSessionEvent with fn to_json(self) {
  {
    "session_id": Json::string(self.session_id),
    "sequence": Json::string(self.sequence.to_string()),
    "turn_id": match self.turn_id {
      Some(t) => Json::string(t)
      None => Json::null()
    },
    "payload": self.payload.to_json(),
  }
}

///|
pub impl @json.FromJson for AgentSessionEvent with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentSessionEvent object")
  }
  let session_id = agent_req_str(obj, path, "session_id")
  let sequence = agent_req_int64(obj, path, "sequence")
  let turn_id = agent_opt_str(obj, path, "turn_id")
  let payload : AgentSessionEventPayload = match obj.get("payload") {
    Some(v) => @json.from_json(v, path=path.add_key("payload"))
    None => raise path.add_key("payload").error("missing field")
  }
  { session_id, sequence, turn_id, payload, }
}

///|
/// Detailed agent session reply carrying summary, projected turns, committed
/// cursor watermark, and optional tail events after `after_sequence`.
#derive(Eq, Debug)
pub(all) struct AgentSessionDetailDto {
  summary : AgentSessionSummaryDto
  turns : Array[AgentTurnViewDto]
  last_committed_sequence : Int64
  events : Array[AgentSessionEvent]
}

///|
pub impl ToJson for AgentSessionDetailDto with fn to_json(self) {
  {
    "summary": self.summary.to_json(),
    "turns": Json::array(self.turns.map(t => t.to_json())),
    "last_committed_sequence": Json::string(
      self.last_committed_sequence.to_string(),
    ),
    "events": Json::array(self.events.map(e => e.to_json())),
  }
}

///|
pub impl @json.FromJson for AgentSessionDetailDto with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected AgentSessionDetailDto object")
  }
  let summary : AgentSessionSummaryDto = match obj.get("summary") {
    Some(v) => @json.from_json(v, path=path.add_key("summary"))
    None => raise path.add_key("summary").error("missing field")
  }
  let turns : Array[AgentTurnViewDto] = match obj.get("turns") {
    Some(v) => @json.from_json(v, path=path.add_key("turns"))
    None => raise path.add_key("turns").error("missing field")
  }
  let last_committed_sequence = agent_req_int64(
    obj, path, "last_committed_sequence",
  )
  let events : Array[AgentSessionEvent] = match obj.get("events") {
    Some(v) => @json.from_json(v, path=path.add_key("events"))
    None => raise path.add_key("events").error("missing field")
  }
  { summary, turns, last_committed_sequence, events, }
}

///|
/// Request to list discovered AI agent providers, optionally scoped to one
/// workspace for advisory preference resolution.
#derive(Eq, Debug)
pub(all) struct ListAgentProvidersRequest {
  workspace_id : String?
}

///|
pub impl ToJson for ListAgentProvidersRequest with fn to_json(self) {
  {
    "workspace_id": match self.workspace_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for ListAgentProvidersRequest with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected ListAgentProvidersRequest object")
  }
  { workspace_id: agent_opt_str(obj, path, "workspace_id"), }
}

///|
/// Request to list durable AI agent sessions by latest committed activity first.
/// A workspace filter matches its registered path and workspace ID.
#derive(Eq, Debug)
pub(all) struct ListAgentSessionsRequest {
  workspace_id : String?
}

///|
pub impl ToJson for ListAgentSessionsRequest with fn to_json(self) {
  {
    "workspace_id": match self.workspace_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for ListAgentSessionsRequest with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected ListAgentSessionsRequest object")
  }
  { workspace_id: agent_opt_str(obj, path, "workspace_id"), }
}

///|
/// Request to inspect one durable AI agent session and optional tail events
/// committed strictly after `after_sequence`.
#derive(Eq, Debug)
pub(all) struct ReadAgentSessionRequest {
  session_id : String
  after_sequence : Int64?
}

///|
pub impl ToJson for ReadAgentSessionRequest with fn to_json(self) {
  {
    "session_id": Json::string(self.session_id),
    "after_sequence": match self.after_sequence {
      Some(v) => Json::string(v.to_string())
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for ReadAgentSessionRequest with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected ReadAgentSessionRequest object")
  }
  {
    session_id: agent_req_str(obj, path, "session_id"),
    after_sequence: agent_opt_int64(obj, path, "after_sequence"),
  }
}

///|
/// Request to start a new AI agent session and submit its initial turn.
#derive(Eq, Debug)
pub(all) struct StartAgentSessionRequest {
  /// Display context for the initial turn only. Never authorizes a target.
  view_context : String?
  provider_id : String?
  workspace_id : String
  prompt : String
  mutation_policy : AgentMutationPolicyDto?
  model : String?
  /// Optional override for this turn only. Omit for the agent's default.
  effort : AgentEffortDto?
  client_request_id : String?
  /// Optional authoring action ID; defaults to `None` (`"general"`) for Wave A payloads.
  action : String?
  /// Optional bound target; defaults to `None` (`Workspace(workspace_id)`) for Wave A payloads.
  target : AgentActionTargetDto?
}

///|
pub impl ToJson for StartAgentSessionRequest with fn to_json(self) {
  {
    "view_context": match self.view_context {
      Some(value) => Json::string(value)
      None => Json::null()
    },
    "provider_id": match self.provider_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "workspace_id": Json::string(self.workspace_id),
    "prompt": Json::string(self.prompt),
    "mutation_policy": match self.mutation_policy {
      Some(v) => v.to_json()
      None => Json::null()
    },
    "model": match self.model {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "effort": match self.effort {
      None => Json::null()
      Some(value) => ToJson::to_json(value)
    },
    "client_request_id": match self.client_request_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "action": match self.action {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "target": match self.target {
      Some(v) => v.to_json()
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for StartAgentSessionRequest with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected StartAgentSessionRequest object")
  }
  let mutation_policy : AgentMutationPolicyDto? = match
    obj.get("mutation_policy") {
    None | Some(Null) => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("mutation_policy")))
  }
  let target : AgentActionTargetDto? = match obj.get("target") {
    None | Some(Null) => None
    Some(v) => Some(@json.from_json(v, path=path.add_key("target")))
  }
  {
    provider_id: agent_opt_str(obj, path, "provider_id"),
    workspace_id: agent_req_str(obj, path, "workspace_id"),
    prompt: agent_req_str(obj, path, "prompt"),
    mutation_policy,
    model: agent_opt_str(obj, path, "model"),
    effort: agent_optional(obj, path, "effort"),
    client_request_id: agent_opt_str(obj, path, "client_request_id"),
    action: agent_opt_str(obj, path, "action"),
    view_context: agent_opt_str(obj, path, "view_context"),
    target,
  }
}

///|
/// Reply returned immediately once a new session and initial turn commit.
#derive(Eq, Debug)
pub(all) struct StartAgentSessionReply {
  session_id : String
  turn_id : String
  start_sequence : Int64
}

///|
pub impl ToJson for StartAgentSessionReply with fn to_json(self) {
  {
    "session_id": Json::string(self.session_id),
    "turn_id": Json::string(self.turn_id),
    "start_sequence": Json::string(self.start_sequence.to_string()),
  }
}

///|
pub impl @json.FromJson for StartAgentSessionReply with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected StartAgentSessionReply object")
  }
  {
    session_id: agent_req_str(obj, path, "session_id"),
    turn_id: agent_req_str(obj, path, "turn_id"),
    start_sequence: agent_req_int64(obj, path, "start_sequence"),
  }
}

///|
/// Request to submit a follow-up turn to an existing durable agent session.
#derive(Eq, Debug)
pub(all) struct SendAgentTurnRequest {
  session_id : String
  prompt : String
  model : String?
  /// Optional override for this turn only. Omit for the agent's default.
  effort : AgentEffortDto?
  client_request_id : String?
}

///|
pub impl ToJson for SendAgentTurnRequest with fn to_json(self) {
  {
    "session_id": Json::string(self.session_id),
    "prompt": Json::string(self.prompt),
    "model": match self.model {
      None => Json::null()
      Some(value) => ToJson::to_json(value)
    },
    "effort": match self.effort {
      None => Json::null()
      Some(value) => ToJson::to_json(value)
    },
    "client_request_id": match self.client_request_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
  }
}

///|
pub impl @json.FromJson for SendAgentTurnRequest with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected SendAgentTurnRequest object")
  }
  {
    session_id: agent_req_str(obj, path, "session_id"),
    prompt: agent_req_str(obj, path, "prompt"),
    model: agent_opt_str(obj, path, "model"),
    effort: agent_optional(obj, path, "effort"),
    client_request_id: agent_opt_str(obj, path, "client_request_id"),
  }
}

///|
/// Reply returned immediately once a follow-up turn commits.
#derive(Eq, Debug)
pub(all) struct SendAgentTurnReply {
  session_id : String
  turn_id : String
  start_sequence : Int64
}

///|
pub impl ToJson for SendAgentTurnReply with fn to_json(self) {
  {
    "session_id": Json::string(self.session_id),
    "turn_id": Json::string(self.turn_id),
    "start_sequence": Json::string(self.start_sequence.to_string()),
  }
}

///|
pub impl @json.FromJson for SendAgentTurnReply with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected SendAgentTurnReply object")
  }
  {
    session_id: agent_req_str(obj, path, "session_id"),
    turn_id: agent_req_str(obj, path, "turn_id"),
    start_sequence: agent_req_int64(obj, path, "start_sequence"),
  }
}

///|
/// Request to cancel the active turn of an agent session.
#derive(Eq, Debug)
pub(all) struct CancelAgentSessionRequest {
  session_id : String
}

///|
pub impl ToJson for CancelAgentSessionRequest with fn to_json(self) {
  { "session_id": Json::string(self.session_id) }
}

///|
pub impl @json.FromJson for CancelAgentSessionRequest with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected CancelAgentSessionRequest object")
  }
  { session_id: agent_req_str(obj, path, "session_id"), }
}

///|
/// Reply returned after requesting cancellation of an active agent session turn.
#derive(Eq, Debug)
pub(all) struct CancelAgentSessionReply {
  session_id : String
  turn_id : String?
  status : AgentSessionStatusDto
}

///|
pub impl ToJson for CancelAgentSessionReply with fn to_json(self) {
  {
    "session_id": Json::string(self.session_id),
    "turn_id": match self.turn_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "status": self.status.to_json(),
  }
}

///|
pub impl @json.FromJson for CancelAgentSessionReply with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected CancelAgentSessionReply object")
  }
  let status : AgentSessionStatusDto = match obj.get("status") {
    Some(v) => @json.from_json(v, path=path.add_key("status"))
    None => raise path.add_key("status").error("missing field")
  }
  {
    session_id: agent_req_str(obj, path, "session_id"),
    turn_id: agent_opt_str(obj, path, "turn_id"),
    status,
  }
}

///|
/// Lists discovered AI agent providers with availability and effective allowed
/// mutation policies.
pub let list_agent_providers : @proton_contract.Command[
  ListAgentProvidersRequest,
  Array[AgentProviderStatus],
] = @proton_contract.command("list_agent_providers")

///|
/// Lists durable AI agent sessions.
pub let list_agent_sessions : @proton_contract.Command[
  ListAgentSessionsRequest,
  Array[AgentSessionSummaryDto],
] = @proton_contract.command("list_agent_sessions")

///|
/// Reads the projected transcript, summary, and watermarked cursor of one
/// durable AI agent session.
pub let read_agent_session : @proton_contract.Command[
  ReadAgentSessionRequest,
  AgentSessionDetailDto,
] = @proton_contract.command("read_agent_session")

///|
/// Starts a new AI agent session and submits its initial turn.
pub let start_agent_session : @proton_contract.Command[
  StartAgentSessionRequest,
  StartAgentSessionReply,
] = @proton_contract.command("start_agent_session")

///|
/// Submits a follow-up turn to an existing durable AI agent session.
pub let send_agent_turn : @proton_contract.Command[
  SendAgentTurnRequest,
  SendAgentTurnReply,
] = @proton_contract.command("send_agent_turn")

///|
/// Requests cancellation of the active turn in an AI agent session.
pub let cancel_agent_session : @proton_contract.Command[
  CancelAgentSessionRequest,
  CancelAgentSessionReply,
] = @proton_contract.command("cancel_agent_session")

///|
/// Cursor-ordered live event broadcast for an AI agent session.
pub let agent_session_event : @proton_contract.Event[AgentSessionEvent] = @proton_contract.event(
  "agent_session_event",
)

///|
/// Raised when decoding a `mission-control agent --format jsonl` wire record or
/// turn stream fails.
#derive(Eq, Debug)
pub(all) suberror AgentCliStreamError {
  InvalidJsonLine(String)
  UnsupportedWireVersion(String)
  MalformedRecord(String)
  IncompleteAgentStream(records_seen~ : Int32)
}

///|
/// One versioned (`v: "0.1.0"`) JSONL record emitted by `mission-control agent
/// --format jsonl`. The external JSONL envelope uses `"v"` and `"record"` per
/// the CLI JSONL specification while all nested payload unions use
/// constructor-wrapper encoding.
#derive(Eq, Debug)
pub(all) enum AgentCliRecord {
  AgentProviderRecord(AgentProviderStatus)
  AgentActionRecord(AgentActionDescriptorDto)
  AgentSessionRecord(AgentSessionSummaryDto)
  AgentEventRecord(AgentSessionEvent)
  AgentTurnResultRecord(
    session_id~ : String,
    turn_id~ : String,
    status~ : AgentTurnTerminalStatusDto,
    usage~ : AgentUsageDto?,
  )
  AgentProposalApplyRecord(ApplyAgentProposalReply)
  AgentErrorRecord(code~ : String, message~ : String)
  UnknownAgentRecord(record_type~ : String, raw~ : Json)
}

///|
/// Encodes an `AgentCliRecord` to a single-line JSONL string (`v: "0.1.0"`).
pub fn encode_agent_cli_record(record : AgentCliRecord) -> String {
  let json : Json = match record {
    AgentProviderRecord(provider) =>
      {
        "v": Json::string(agent_cli_wire_version),
        "record": Json::string("agent.provider"),
        "provider": provider.cli_json(),
      }
    AgentActionRecord(action) =>
      {
        "v": Json::string(agent_cli_wire_version),
        "record": Json::string("agent.action"),
        "action": action.to_json(),
      }
    AgentSessionRecord(session) =>
      {
        "v": Json::string(agent_cli_wire_version),
        "record": Json::string("agent.session"),
        "session": session.cli_json(),
      }
    AgentEventRecord(ev) =>
      {
        "v": Json::string(agent_cli_wire_version),
        "record": Json::string("agent.event"),
        "session_id": Json::string(ev.session_id),
        "sequence": Json::string(ev.sequence.to_string()),
        "turn_id": match ev.turn_id {
          Some(t) => Json::string(t)
          None => Json::null()
        },
        "event": ev.payload.to_json(),
      }
    AgentTurnResultRecord(session_id~, turn_id~, status~, usage~) =>
      {
        "v": Json::string(agent_cli_wire_version),
        "record": Json::string("agent.turn.result"),
        "session_id": Json::string(session_id),
        "turn_id": Json::string(turn_id),
        "status": status.to_json(),
        "usage": match usage {
          Some(u) => u.to_json()
          None => Json::null()
        },
      }
    AgentProposalApplyRecord(reply) =>
      {
        "v": Json::string(agent_cli_wire_version),
        "record": Json::string("agent.proposal.apply"),
        "result": reply.to_json(),
      }
    AgentErrorRecord(code~, message~) =>
      {
        "v": Json::string(agent_cli_wire_version),
        "record": Json::string("agent.error"),
        "code": Json::string(code),
        "message": Json::string(message),
      }
    UnknownAgentRecord(raw~, ..) => raw
  }
  json.stringify()
}

///|
fn cli_req_str(
  obj : Map[String, Json],
  key : String,
) -> String raise AgentCliStreamError {
  match obj.get(key) {
    Some(String(s)) => s
    _ => raise MalformedRecord("missing or non-string field \{key}")
  }
}

///|
fn cli_opt_str(
  obj : Map[String, Json],
  key : String,
) -> String? raise AgentCliStreamError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ => raise MalformedRecord("expected string or null for field \{key}")
  }
}

///|
fn cli_req_int64(
  obj : Map[String, Json],
  key : String,
) -> Int64 raise AgentCliStreamError {
  match obj.get(key) {
    Some(String(s)) =>
      @string.parse_int64(s) catch {
        _ => raise MalformedRecord("invalid int64 string field \{key}")
      }
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        raise MalformedRecord("expected integer for field \{key}")
      } else {
        n.to_int64()
      }
    _ => raise MalformedRecord("missing integer field \{key}")
  }
}

///|
/// Decodes one `v: "0.1.0"` JSONL line into an `AgentCliRecord`. Unknown record
/// types decode cleanly to `UnknownAgentRecord` for forward tolerance.
pub fn decode_agent_cli_record(
  line : String,
) -> AgentCliRecord raise AgentCliStreamError {
  let parsed = @json.parse(line) catch {
    err => raise InvalidJsonLine("\{err}")
  }
  guard parsed is Object(obj) else {
    raise MalformedRecord("expected JSON object")
  }
  let version = match obj.get("v") {
    Some(String(v)) => v
    _ => raise MalformedRecord("missing wire version field v")
  }
  if version != agent_cli_wire_version {
    raise UnsupportedWireVersion(version)
  }
  let rec_type = match obj.get("record") {
    Some(String(r)) => r
    _ => raise MalformedRecord("missing record field")
  }
  match rec_type {
    "agent.provider" => {
      let provider : AgentProviderStatus = match obj.get("provider") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedRecord("\{err}")
          }
        None => raise MalformedRecord("missing provider field")
      }
      AgentProviderRecord(provider)
    }
    "agent.action" => {
      let action : AgentActionDescriptorDto = match obj.get("action") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedRecord("\{err}")
          }
        None => raise MalformedRecord("missing action field")
      }
      AgentActionRecord(action)
    }
    "agent.session" => {
      let session : AgentSessionSummaryDto = match obj.get("session") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedRecord("\{err}")
          }
        None => raise MalformedRecord("missing session field")
      }
      AgentSessionRecord(session)
    }
    "agent.event" => {
      let session_id = cli_req_str(obj, "session_id")
      let sequence = cli_req_int64(obj, "sequence")
      let turn_id = cli_opt_str(obj, "turn_id")
      let payload : AgentSessionEventPayload = match obj.get("event") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedRecord("\{err}")
          }
        None => raise MalformedRecord("missing event field")
      }
      AgentEventRecord({ session_id, sequence, turn_id, payload, })
    }
    "agent.turn.result" => {
      let session_id = cli_req_str(obj, "session_id")
      let turn_id = cli_req_str(obj, "turn_id")
      let status : AgentTurnTerminalStatusDto = match obj.get("status") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedRecord("\{err}")
          }
        None => raise MalformedRecord("missing status field")
      }
      let usage : AgentUsageDto? = match obj.get("usage") {
        None | Some(Null) => None
        Some(v) =>
          Some(
            @json.from_json(v) catch {
              err => raise MalformedRecord("\{err}")
            },
          )
      }
      AgentTurnResultRecord(session_id~, turn_id~, status~, usage~)
    }
    "agent.proposal.apply" => {
      let reply : ApplyAgentProposalReply = match obj.get("result") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise MalformedRecord("\{err}")
          }
        None => raise MalformedRecord("missing result field")
      }
      AgentProposalApplyRecord(reply)
    }
    "agent.error" => {
      let code = cli_req_str(obj, "code")
      let message = cli_req_str(obj, "message")
      AgentErrorRecord(code~, message~)
    }
    other => UnknownAgentRecord(record_type=other, raw=parsed)
  }
}

///|
/// Decodes a complete streaming turn JSONL output and enforces that the stream
/// terminates with either `AgentTurnResultRecord` or `AgentErrorRecord`,
/// raising `IncompleteAgentStream` on truncation.
pub fn decode_agent_cli_turn_stream(
  lines : ArrayView[String],
) -> Array[AgentCliRecord] raise AgentCliStreamError {
  let out : Array[AgentCliRecord] = []
  let mut saw_terminal = false
  for line in lines {
    if line.trim().is_empty() {
      continue
    }
    let rec = decode_agent_cli_record(line)
    match rec {
      AgentTurnResultRecord(..) | AgentErrorRecord(..) => saw_terminal = true
      _ => ()
    }
    out.push(rec)
  }
  if !saw_terminal {
    raise IncompleteAgentStream(records_seen=out.length())
  }
  out
}

///|
pub extend AgentMutationPolicyDto with Eq::{not_equal, equal}

///|
pub extend AgentMutationPolicyDto with @debug.Debug::{to_repr}

///|
pub extend AgentMutationPolicyDto with ToJson::{to_json}

///|
pub extend AgentMutationPolicyDto with @json.FromJson::{from_json}

///|
pub extend AgentStreamGranularityDto with Eq::{not_equal, equal}

///|
pub extend AgentStreamGranularityDto with @debug.Debug::{to_repr}

///|
pub extend AgentStreamGranularityDto with ToJson::{to_json}

///|
pub extend AgentStreamGranularityDto with @json.FromJson::{from_json}

///|
pub extend AgentProviderAvailabilityDto with Eq::{not_equal, equal}

///|
pub extend AgentProviderAvailabilityDto with @debug.Debug::{to_repr}

///|
pub extend AgentProviderAvailabilityDto with ToJson::{to_json}

///|
pub extend AgentProviderAvailabilityDto with @json.FromJson::{from_json}

///|
pub extend AgentProviderCapabilitiesDto with Eq::{not_equal, equal}

///|
pub extend AgentProviderCapabilitiesDto with @debug.Debug::{to_repr}

///|
pub extend AgentProviderCapabilitiesDto with ToJson::{to_json}

///|
pub extend AgentProviderCapabilitiesDto with @json.FromJson::{from_json}

///|
pub extend AgentProviderStatus with Eq::{not_equal, equal}

///|
pub extend AgentProviderStatus with @debug.Debug::{to_repr}

///|
pub extend AgentProviderStatus with ToJson::{to_json}

///|
pub extend AgentProviderStatus with @json.FromJson::{from_json}

///|
pub extend AgentUsageNoteDto with Eq::{not_equal, equal}

///|
pub extend AgentUsageNoteDto with @debug.Debug::{to_repr}

///|
pub extend AgentUsageNoteDto with ToJson::{to_json}

///|
pub extend AgentUsageNoteDto with @json.FromJson::{from_json}

///|
pub extend AgentUsageDto with Eq::{not_equal, equal}

///|
pub extend AgentUsageDto with @debug.Debug::{to_repr}

///|
pub extend AgentUsageDto with ToJson::{to_json}

///|
pub extend AgentUsageDto with @json.FromJson::{from_json}

///|
pub extend AgentSessionStatusDto with Eq::{not_equal, equal}

///|
pub extend AgentSessionStatusDto with @debug.Debug::{to_repr}

///|
pub extend AgentSessionStatusDto with ToJson::{to_json}

///|
pub extend AgentSessionStatusDto with @json.FromJson::{from_json}

///|
pub extend AgentTurnTerminalStatusDto with Eq::{not_equal, equal}

///|
pub extend AgentTurnTerminalStatusDto with @debug.Debug::{to_repr}

///|
pub extend AgentTurnTerminalStatusDto with ToJson::{to_json}

///|
pub extend AgentTurnTerminalStatusDto with @json.FromJson::{from_json}

///|
pub extend AgentToolActivityStatusDto with Eq::{not_equal, equal}

///|
pub extend AgentToolActivityStatusDto with @debug.Debug::{to_repr}

///|
pub extend AgentToolActivityStatusDto with ToJson::{to_json}

///|
pub extend AgentToolActivityStatusDto with @json.FromJson::{from_json}

///|
pub extend AgentToolActivityDto with Eq::{not_equal, equal}

///|
pub extend AgentToolActivityDto with @debug.Debug::{to_repr}

///|
pub extend AgentToolActivityDto with ToJson::{to_json}

///|
pub extend AgentToolActivityDto with @json.FromJson::{from_json}

///|
pub extend AgentProjectedTurnStatusDto with Eq::{not_equal, equal}

///|
pub extend AgentProjectedTurnStatusDto with @debug.Debug::{to_repr}

///|
pub extend AgentProjectedTurnStatusDto with ToJson::{to_json}

///|
pub extend AgentProjectedTurnStatusDto with @json.FromJson::{from_json}

///|
pub extend AgentTurnViewDto with Eq::{not_equal, equal}

///|
pub extend AgentTurnViewDto with @debug.Debug::{to_repr}

///|
pub extend AgentTurnViewDto with ToJson::{to_json}

///|
pub extend AgentTurnViewDto with @json.FromJson::{from_json}

///|
pub extend AgentContextPreparationDto with Eq::{not_equal, equal}

///|
pub extend AgentContextPreparationDto with @debug.Debug::{to_repr}

///|
pub extend AgentContextPreparationDto with ToJson::{to_json}

///|
pub extend AgentContextPreparationDto with @json.FromJson::{from_json}

///|
pub extend AgentSessionProvenanceDto with Eq::{not_equal, equal}

///|
pub extend AgentSessionProvenanceDto with @debug.Debug::{to_repr}

///|
pub extend AgentSessionProvenanceDto with ToJson::{to_json}

///|
pub extend AgentSessionProvenanceDto with @json.FromJson::{from_json}

///|
pub extend AgentSessionSummaryDto with Eq::{not_equal, equal}

///|
pub extend AgentSessionSummaryDto with @debug.Debug::{to_repr}

///|
pub extend AgentSessionSummaryDto with ToJson::{to_json}

///|
pub extend AgentSessionSummaryDto with @json.FromJson::{from_json}

///|
pub extend AgentSessionEventPayload with Eq::{not_equal, equal}

///|
pub extend AgentSessionEventPayload with @debug.Debug::{to_repr}

///|
pub extend AgentSessionEventPayload with ToJson::{to_json}

///|
pub extend AgentSessionEventPayload with @json.FromJson::{from_json}

///|
pub extend AgentSessionEvent with Eq::{not_equal, equal}

///|
pub extend AgentSessionEvent with @debug.Debug::{to_repr}

///|
pub extend AgentSessionEvent with ToJson::{to_json}

///|
pub extend AgentSessionEvent with @json.FromJson::{from_json}

///|
pub extend AgentSessionDetailDto with Eq::{not_equal, equal}

///|
pub extend AgentSessionDetailDto with @debug.Debug::{to_repr}

///|
pub extend AgentSessionDetailDto with ToJson::{to_json}

///|
pub extend AgentSessionDetailDto with @json.FromJson::{from_json}

///|
pub extend ListAgentProvidersRequest with Eq::{not_equal, equal}

///|
pub extend ListAgentProvidersRequest with @debug.Debug::{to_repr}

///|
pub extend ListAgentProvidersRequest with ToJson::{to_json}

///|
pub extend ListAgentProvidersRequest with @json.FromJson::{from_json}

///|
pub extend ListAgentSessionsRequest with Eq::{not_equal, equal}

///|
pub extend ListAgentSessionsRequest with @debug.Debug::{to_repr}

///|
pub extend ListAgentSessionsRequest with ToJson::{to_json}

///|
pub extend ListAgentSessionsRequest with @json.FromJson::{from_json}

///|
pub extend ReadAgentSessionRequest with Eq::{not_equal, equal}

///|
pub extend ReadAgentSessionRequest with @debug.Debug::{to_repr}

///|
pub extend ReadAgentSessionRequest with ToJson::{to_json}

///|
pub extend ReadAgentSessionRequest with @json.FromJson::{from_json}

///|
pub extend StartAgentSessionRequest with Eq::{not_equal, equal}

///|
pub extend StartAgentSessionRequest with @debug.Debug::{to_repr}

///|
pub extend StartAgentSessionRequest with ToJson::{to_json}

///|
pub extend StartAgentSessionRequest with @json.FromJson::{from_json}

///|
pub extend StartAgentSessionReply with Eq::{not_equal, equal}

///|
pub extend StartAgentSessionReply with @debug.Debug::{to_repr}

///|
pub extend StartAgentSessionReply with ToJson::{to_json}

///|
pub extend StartAgentSessionReply with @json.FromJson::{from_json}

///|
pub extend SendAgentTurnRequest with Eq::{not_equal, equal}

///|
pub extend SendAgentTurnRequest with @debug.Debug::{to_repr}

///|
pub extend SendAgentTurnRequest with ToJson::{to_json}

///|
pub extend SendAgentTurnRequest with @json.FromJson::{from_json}

///|
pub extend SendAgentTurnReply with Eq::{not_equal, equal}

///|
pub extend SendAgentTurnReply with @debug.Debug::{to_repr}

///|
pub extend SendAgentTurnReply with ToJson::{to_json}

///|
pub extend SendAgentTurnReply with @json.FromJson::{from_json}

///|
pub extend CancelAgentSessionRequest with Eq::{not_equal, equal}

///|
pub extend CancelAgentSessionRequest with @debug.Debug::{to_repr}

///|
pub extend CancelAgentSessionRequest with ToJson::{to_json}

///|
pub extend CancelAgentSessionRequest with @json.FromJson::{from_json}

///|
pub extend CancelAgentSessionReply with Eq::{not_equal, equal}

///|
pub extend CancelAgentSessionReply with @debug.Debug::{to_repr}

///|
pub extend CancelAgentSessionReply with ToJson::{to_json}

///|
pub extend CancelAgentSessionReply with @json.FromJson::{from_json}

///|
pub extend AgentCliStreamError with Eq::{not_equal, equal}

///|
pub extend AgentCliStreamError with @debug.Debug::{to_repr}

///|
pub extend AgentCliRecord with Eq::{not_equal, equal}

///|
pub extend AgentCliRecord with @debug.Debug::{to_repr}

///|
/// Trusted MCP transport policy for hosted AI agent sessions (CFG-1).
/// Uses lowercase wire names (`"off"`, `"auto"`, `"required"`) per CFG-1 TOML
/// and JSON configuration contracts.
#derive(Eq, Debug)
pub(all) enum AgentMcpMode {
  /// Never attach MCP; use Hosted Non-MCP Mode directly.
  Off
  /// Attempt isolated MCP when supported; fall back cleanly to Hosted Non-MCP
  /// Mode if managed policy or runtime prevents `mission-control` attachment.
  Auto
  /// Require `mission-control` MCP attachment (`status == "connected"`), failing
  /// closed if unavailable or blocked.
  Required
}

///|
/// Returns the default trusted MCP mode (`Auto`).
pub fn AgentMcpMode::default() -> AgentMcpMode {
  Auto
}

///|
/// Returns the canonical lowercase CFG-1 wire name (`"off"`, `"auto"`, `"required"`).
pub fn AgentMcpMode::wire_name(self : AgentMcpMode) -> String {
  match self {
    Off => "off"
    Auto => "auto"
    Required => "required"
  }
}

///|
/// Parses a CFG-1 `AgentMcpMode` string (`"off"`, `"auto"`, or `"required"`).
pub fn AgentMcpMode::of_wire_name(raw : String) -> AgentMcpMode? {
  match raw {
    "off" | "Off" => Some(Off)
    "auto" | "Auto" => Some(Auto)
    "required" | "Required" => Some(Required)
    _ => None
  }
}

///|
pub impl ToJson for AgentMcpMode with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for AgentMcpMode with fn from_json(json, path) {
  match json {
    String(raw) =>
      match AgentMcpMode::of_wire_name(raw) {
        Some(mode) => mode
        None => raise path.error("expected AgentMcpMode (off|auto|required)")
      }
    _ => raise path.error("expected AgentMcpMode string")
  }
}

///|
/// Discriminator for provider-compatible root-object Hosted Non-MCP bridge
/// responses (BRG-1). Uses lowercase wire strings `"tool_calls"` and `"final"`.
#derive(Eq, Debug)
pub(all) enum HostedBridgeKind {
  ToolCalls
  Final
}

///|
/// Returns the canonical BRG-1 JSON wire name (`"tool_calls"` or `"final"`).
pub fn HostedBridgeKind::wire_name(self : HostedBridgeKind) -> String {
  match self {
    ToolCalls => "tool_calls"
    Final => "final"
  }
}

///|
/// Parses a BRG-1 `HostedBridgeKind` wire string (`"tool_calls"` or `"final"`).
pub fn HostedBridgeKind::of_wire_name(raw : String) -> HostedBridgeKind? {
  match raw {
    "tool_calls" => Some(ToolCalls)
    "final" => Some(Final)
    _ => None
  }
}

///|
pub impl ToJson for HostedBridgeKind with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for HostedBridgeKind with fn from_json(json, path) {
  match json {
    String(raw) =>
      match HostedBridgeKind::of_wire_name(raw) {
        Some(kind) => kind
        None => raise path.error("expected HostedBridgeKind (tool_calls|final)")
      }
    _ => raise path.error("expected HostedBridgeKind string")
  }
}

///|
/// Single tool invocation emitted inside a Hosted Non-MCP bridge round.
/// `arguments_json` is a JSON-encoded object string so strict provider schemas
/// (Claude `--json-schema` and Codex `--output-schema`) never contain open objects.
#derive(Eq, Debug)
pub(all) struct HostedBridgeCall {
  tool : String
  arguments_json : String
}

///|
pub impl ToJson for HostedBridgeCall with fn to_json(self) {
  {
    "tool": Json::string(self.tool),
    "arguments_json": Json::string(self.arguments_json),
  }
}

///|
pub impl @json.FromJson for HostedBridgeCall with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected HostedBridgeCall object")
  }
  {
    tool: agent_req_str(obj, path, "tool"),
    arguments_json: agent_req_str(obj, path, "arguments_json"),
  }
}

///|
/// Provider-compatible root-object envelope emitted by a hosted agent during
/// Hosted Non-MCP Mode (BRG-1).
#derive(Eq, Debug)
pub(all) struct HostedBridgeEnvelope {
  kind : HostedBridgeKind
  calls : ReadOnlyArray[HostedBridgeCall]
  final_answer : String?
  final_structured_json : String?
}

///|
pub impl ToJson for HostedBridgeEnvelope with fn to_json(self) {
  let calls_json : Array[Json] = []
  for c in self.calls {
    calls_json.push(c.to_json())
  }
  let final_answer_json : Json = match self.final_answer {
    Some(s) => Json::string(s)
    None => Json::null()
  }
  let final_structured_json : Json = match self.final_structured_json {
    Some(s) => Json::string(s)
    None => Json::null()
  }
  {
    "kind": self.kind.to_json(),
    "calls": Json::array(calls_json),
    "final_answer": final_answer_json,
    "final_structured_json": final_structured_json,
  }
}

///|
pub impl @json.FromJson for HostedBridgeEnvelope with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected HostedBridgeEnvelope object")
  }
  let kind : HostedBridgeKind = match obj.get("kind") {
    Some(v) => @json.from_json(v, path=path.add_key("kind"))
    None => raise path.add_key("kind").error("missing required field kind")
  }
  let calls : Array[HostedBridgeCall] = match obj.get("calls") {
    Some(Array(items)) => {
      let out : Array[HostedBridgeCall] = []
      for i = 0; i < items.length(); i = i + 1 {
        let item : HostedBridgeCall = @json.from_json(
          items[i],
          path=path.add_key("calls").add_index(i),
        )
        out.push(item)
      }
      out
    }
    _ => raise path.add_key("calls").error("expected calls array")
  }
  let final_answer = agent_opt_str(obj, path, "final_answer")
  let final_structured_json = agent_opt_str(obj, path, "final_structured_json")
  {
    kind,
    calls: ReadOnlyArray::from_array(calls),
    final_answer,
    final_structured_json,
  }
}

///|
pub extend AgentMcpMode with Eq::{not_equal, equal}

///|
pub extend AgentMcpMode with @debug.Debug::{to_repr}

///|
pub extend AgentMcpMode with ToJson::{to_json}

///|
pub extend AgentMcpMode with @json.FromJson::{from_json}

///|
pub extend HostedBridgeKind with Eq::{not_equal, equal}

///|
pub extend HostedBridgeKind with @debug.Debug::{to_repr}

///|
pub extend HostedBridgeKind with ToJson::{to_json}

///|
pub extend HostedBridgeKind with @json.FromJson::{from_json}

///|
pub extend HostedBridgeCall with Eq::{not_equal, equal}

///|
pub extend HostedBridgeCall with @debug.Debug::{to_repr}

///|
pub extend HostedBridgeCall with ToJson::{to_json}

///|
pub extend HostedBridgeCall with @json.FromJson::{from_json}

///|
pub extend HostedBridgeEnvelope with Eq::{not_equal, equal}

///|
pub extend HostedBridgeEnvelope with @debug.Debug::{to_repr}

///|
pub extend HostedBridgeEnvelope with ToJson::{to_json}

///|
pub extend HostedBridgeEnvelope with @json.FromJson::{from_json}
