// Wire DTOs and three-axis classification types for the Mission Control Tool
// Registry and `/api/tools/*` JSON HTTP endpoints (REG-1, SRV-1).

///|
/// Effect class of a registered Mission Control tool.
#derive(Eq, Debug)
pub(all) enum ToolEffect {
  /// Modifies no workspace files or user-authored workspace data.
  ReadOnly
  /// Creates or edits governed workspace files or state.
  WorkspaceMutation
  /// Resets or deletes Git worktrees or removes files irreversibly.
  DestructiveMutation
  /// Server lifecycle, UI chrome, project registration, global config, or
  /// agent session execution/approval control.
  AdminOrControl
}

///|
/// Canonical wire name of a `ToolEffect`.
pub fn ToolEffect::wire_name(self : ToolEffect) -> String {
  match self {
    ReadOnly => "ReadOnly"
    WorkspaceMutation => "WorkspaceMutation"
    DestructiveMutation => "DestructiveMutation"
    AdminOrControl => "AdminOrControl"
  }
}

///|
pub impl ToJson for ToolEffect with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ToolEffect with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [ReadOnly, WorkspaceMutation, DestructiveMutation, AdminOrControl],
    ToolEffect::wire_name,
  )
}

///|
pub extend ToolEffect with Eq::{equal, not_equal}

///|
pub extend ToolEffect with @debug.Debug::{to_repr}

///|
pub extend ToolEffect with ToJson::{to_json}

///|
pub extend ToolEffect with @json.FromJson::{from_json}

///|
/// Target scope required to invoke a registered Mission Control tool.
#derive(Eq, Debug)
pub(all) enum ToolScope {
  /// Requires a `WorkspaceRef` (`{ project, workspace }`).
  WorkspaceScoped
  /// Requires a `ProjectId`.
  ProjectScoped
  /// Server-wide or plain optional `workspace_id` filter.
  InstanceScoped
}

///|
/// Canonical wire name of a `ToolScope`.
pub fn ToolScope::wire_name(self : ToolScope) -> String {
  match self {
    WorkspaceScoped => "WorkspaceScoped"
    ProjectScoped => "ProjectScoped"
    InstanceScoped => "InstanceScoped"
  }
}

///|
pub impl ToJson for ToolScope with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ToolScope with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [WorkspaceScoped, ProjectScoped, InstanceScoped],
    ToolScope::wire_name,
  )
}

///|
pub extend ToolScope with Eq::{equal, not_equal}

///|
pub extend ToolScope with @debug.Debug::{to_repr}

///|
pub extend ToolScope with ToJson::{to_json}

///|
pub extend ToolScope with @json.FromJson::{from_json}

///|
/// Fail-closed caller exposure class for a registered Mission Control tool.
#derive(Eq, Debug)
pub(all) enum ToolExposure {
  /// Callable by both hosted agents and external CLI/MCP callers.
  HostedAndExternal
  /// Callable only by external CLI/MCP callers (never hosted agents).
  ExternalOnly
  /// Internal RPC only (never exposed over `/api/tools/*`, CLI tool, or MCP).
  InternalRpcOnly
}

///|
/// Canonical wire name of a `ToolExposure`.
pub fn ToolExposure::wire_name(self : ToolExposure) -> String {
  match self {
    HostedAndExternal => "HostedAndExternal"
    ExternalOnly => "ExternalOnly"
    InternalRpcOnly => "InternalRpcOnly"
  }
}

///|
pub impl ToJson for ToolExposure with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ToolExposure with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [HostedAndExternal, ExternalOnly, InternalRpcOnly],
    ToolExposure::wire_name,
  )
}

///|
pub extend ToolExposure with Eq::{equal, not_equal}

///|
pub extend ToolExposure with @debug.Debug::{to_repr}

///|
pub extend ToolExposure with ToJson::{to_json}

///|
pub extend ToolExposure with @json.FromJson::{from_json}

///|
/// Structured machine-readable error code returned by `/api/tools/*`.
#derive(Eq, Debug)
pub(all) enum ToolErrorCode {
  UnknownTool
  ValidationError
  WorkspaceRequired
  PayloadTooLarge
  ToolNotExposed
  PolicyDenied
  WorkspaceMismatch
  Refusal
  InternalError
}

///|
/// Canonical wire name of a `ToolErrorCode`.
pub fn ToolErrorCode::wire_name(self : ToolErrorCode) -> String {
  match self {
    UnknownTool => "UnknownTool"
    ValidationError => "ValidationError"
    WorkspaceRequired => "WorkspaceRequired"
    PayloadTooLarge => "PayloadTooLarge"
    ToolNotExposed => "ToolNotExposed"
    PolicyDenied => "PolicyDenied"
    WorkspaceMismatch => "WorkspaceMismatch"
    Refusal => "Refusal"
    InternalError => "InternalError"
  }
}

///|
/// Canonical HTTP status code mapped from a `ToolErrorCode` (SRV-1).
///
/// Note: HTTP 403 is reserved strictly for authentication and same-site origin
/// failures, never for policy refusals.
pub fn ToolErrorCode::http_status(self : ToolErrorCode) -> Int32 {
  match self {
    UnknownTool => 404
    ValidationError | WorkspaceRequired => 400
    PayloadTooLarge => 413
    ToolNotExposed | PolicyDenied | WorkspaceMismatch | Refusal => 422
    InternalError => 500
  }
}

///|
/// Canonical CLI exit code mapped from a `ToolErrorCode` (SRV-1).
pub fn ToolErrorCode::cli_exit_code(self : ToolErrorCode) -> Int32 {
  match self {
    ValidationError | WorkspaceRequired => 2
    UnknownTool
    | PayloadTooLarge
    | ToolNotExposed
    | PolicyDenied
    | WorkspaceMismatch
    | Refusal
    | InternalError => 1
  }
}

///|
pub impl ToJson for ToolErrorCode with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ToolErrorCode with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      UnknownTool,
      ValidationError,
      WorkspaceRequired,
      PayloadTooLarge,
      ToolNotExposed,
      PolicyDenied,
      WorkspaceMismatch,
      Refusal,
      InternalError,
    ],
    ToolErrorCode::wire_name,
  )
}

///|
pub extend ToolErrorCode with Eq::{equal, not_equal}

///|
pub extend ToolErrorCode with @debug.Debug::{to_repr}

///|
pub extend ToolErrorCode with ToJson::{to_json}

///|
pub extend ToolErrorCode with @json.FromJson::{from_json}

///|
/// Structured error payload returned inside an unsuccessful `ToolCallReply` or
/// `/api/tools/*` error envelope.
#derive(Eq, Debug)
pub(all) struct ToolError {
  code : ToolErrorCode
  message : String
  field : String?
}

///|
/// Creates a `ToolError` with an optional field path.
pub fn ToolError::ToolError(
  code : ToolErrorCode,
  message : String,
  field~ : String? = None,
) -> ToolError {
  { code, message, field, }
}

///|
pub impl ToJson for ToolError with fn to_json(self) {
  let obj : Map[String, Json] = {
    "code": self.code.to_json(),
    "message": Json::string(self.message),
  }
  if self.field is Some(f) {
    obj["field"] = Json::string(f)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ToolError with fn from_json(json, path) {
  {
    code: required_field(json, path, "code"),
    message: required_field(json, path, "message"),
    field: optional_field(json, path, "field"),
  }
}

///|
pub extend ToolError with Eq::{equal, not_equal}

///|
pub extend ToolError with @debug.Debug::{to_repr}

///|
pub extend ToolError with ToJson::{to_json}

///|
pub extend ToolError with @json.FromJson::{from_json}

///|
/// Requested schema output format for `POST /api/tools/describe` and
/// `mission-control tool describe --schema json|ts`.
#derive(Eq, Debug)
pub(all) enum ToolSchemaFormat {
  JsonSchema
  TypeScript
}

///|
/// Canonical wire name of a `ToolSchemaFormat`.
pub fn ToolSchemaFormat::wire_name(self : ToolSchemaFormat) -> String {
  match self {
    JsonSchema => "JsonSchema"
    TypeScript => "TypeScript"
  }
}

///|
pub impl ToJson for ToolSchemaFormat with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ToolSchemaFormat with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [JsonSchema, TypeScript],
    ToolSchemaFormat::wire_name,
  )
}

///|
pub extend ToolSchemaFormat with Eq::{equal, not_equal}

///|
pub extend ToolSchemaFormat with @debug.Debug::{to_repr}

///|
pub extend ToolSchemaFormat with ToJson::{to_json}

///|
pub extend ToolSchemaFormat with @json.FromJson::{from_json}

///|
/// Wire request for `POST /api/tools/list`.
#derive(Eq, Debug)
pub(all) struct ToolListRequest {
  allow_writes : Bool
  namespace_filter : String?
  tag : String?
}

///|
pub impl ToJson for ToolListRequest with fn to_json(self) {
  let obj : Map[String, Json] = {
    "allow_writes": Json::boolean(self.allow_writes),
  }
  if self.namespace_filter is Some(ns) {
    obj["namespace"] = Json::string(ns)
  }
  if self.tag is Some(t) {
    obj["tag"] = Json::string(t)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ToolListRequest with fn from_json(json, path) {
  {
    allow_writes: optional_field(json, path, "allow_writes").unwrap_or(false),
    namespace_filter: optional_field(json, path, "namespace"),
    tag: optional_field(json, path, "tag"),
  }
}

///|
pub extend ToolListRequest with Eq::{equal, not_equal}

///|
pub extend ToolListRequest with @debug.Debug::{to_repr}

///|
pub extend ToolListRequest with ToJson::{to_json}

///|
pub extend ToolListRequest with @json.FromJson::{from_json}

///|
/// Summary of one exposed tool returned by `POST /api/tools/list`.
#derive(Eq, Debug)
pub(all) struct ToolSummary {
  id : String
  description : String
  effect : ToolEffect
  scope : ToolScope
  exposure : ToolExposure
  namespace_name : String
  tags : ReadOnlyArray[String]
}

///|
pub impl ToJson for ToolSummary with fn to_json(self) {
  Json::object({
    "id": Json::string(self.id),
    "description": Json::string(self.description),
    "effect": self.effect.to_json(),
    "scope": self.scope.to_json(),
    "exposure": self.exposure.to_json(),
    "namespace": Json::string(self.namespace_name),
    "tags": Json::array(self.tags.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for ToolSummary with fn from_json(json, path) {
  let tags : Array[String] = required_field(json, path, "tags")
  {
    id: required_field(json, path, "id"),
    description: required_field(json, path, "description"),
    effect: required_field(json, path, "effect"),
    scope: required_field(json, path, "scope"),
    exposure: required_field(json, path, "exposure"),
    namespace_name: required_field(json, path, "namespace"),
    tags: ReadOnlyArray::from_array(tags),
  }
}

///|
pub extend ToolSummary with Eq::{equal, not_equal}

///|
pub extend ToolSummary with @debug.Debug::{to_repr}

///|
pub extend ToolSummary with ToJson::{to_json}

///|
pub extend ToolSummary with @json.FromJson::{from_json}

///|
/// Wire reply for `POST /api/tools/list`.
#derive(Eq, Debug)
pub(all) struct ToolListReply {
  tools : ReadOnlyArray[ToolSummary]
}

///|
pub impl ToJson for ToolListReply with fn to_json(self) {
  Json::object({
    "tools": Json::array(self.tools.iter().map(t => t.to_json()).collect()),
  })
}

///|
pub impl @json.FromJson for ToolListReply with fn from_json(json, path) {
  let tools : Array[ToolSummary] = required_field(json, path, "tools")
  { tools: ReadOnlyArray::from_array(tools), }
}

///|
pub extend ToolListReply with Eq::{equal, not_equal}

///|
pub extend ToolListReply with @debug.Debug::{to_repr}

///|
pub extend ToolListReply with ToJson::{to_json}

///|
pub extend ToolListReply with @json.FromJson::{from_json}

///|
/// Wire request for `POST /api/tools/describe`.
#derive(Eq, Debug)
pub(all) struct ToolDescribeRequest {
  tool : String
  format : ToolSchemaFormat
  workspace : WorkspaceRef?
}

///|
pub impl ToJson for ToolDescribeRequest with fn to_json(self) {
  let obj : Map[String, Json] = {
    "tool": Json::string(self.tool),
    "format": self.format.to_json(),
  }
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ToolDescribeRequest with fn from_json(json, path) {
  {
    tool: required_field(json, path, "tool"),
    format: optional_field(json, path, "format").unwrap_or(JsonSchema),
    workspace: optional_field(json, path, "workspace"),
  }
}

///|
pub extend ToolDescribeRequest with Eq::{equal, not_equal}

///|
pub extend ToolDescribeRequest with @debug.Debug::{to_repr}

///|
pub extend ToolDescribeRequest with ToJson::{to_json}

///|
pub extend ToolDescribeRequest with @json.FromJson::{from_json}

///|
/// Detailed description and schema projection returned by
/// `POST /api/tools/describe`.
#derive(Eq, Debug)
pub(all) struct ToolDescription {
  id : String
  description : String
  effect : ToolEffect
  scope : ToolScope
  exposure : ToolExposure
  namespace_name : String
  tags : ReadOnlyArray[String]
  format : ToolSchemaFormat
  json_schema : Json?
  typescript_decl : String?
}

///|
pub impl ToJson for ToolDescription with fn to_json(self) {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "description": Json::string(self.description),
    "effect": self.effect.to_json(),
    "scope": self.scope.to_json(),
    "exposure": self.exposure.to_json(),
    "namespace": Json::string(self.namespace_name),
    "tags": Json::array(self.tags.iter().map(Json::string).collect()),
    "format": self.format.to_json(),
  }
  if self.json_schema is Some(schema) {
    obj["json_schema"] = schema
  }
  if self.typescript_decl is Some(decl) {
    obj["typescript_decl"] = Json::string(decl)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ToolDescription with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected ToolDescription object")
  }
  let tags : Array[String] = required_field(json, path, "tags")
  let json_schema : Json? = match obj.get("json_schema") {
    None | Some(Null) => None
    Some(v) => Some(v)
  }
  {
    id: required_field(json, path, "id"),
    description: required_field(json, path, "description"),
    effect: required_field(json, path, "effect"),
    scope: required_field(json, path, "scope"),
    exposure: required_field(json, path, "exposure"),
    namespace_name: required_field(json, path, "namespace"),
    tags: ReadOnlyArray::from_array(tags),
    format: required_field(json, path, "format"),
    json_schema,
    typescript_decl: optional_field(json, path, "typescript_decl"),
  }
}

///|
pub extend ToolDescription with Eq::{equal, not_equal}

///|
pub extend ToolDescription with @debug.Debug::{to_repr}

///|
pub extend ToolDescription with ToJson::{to_json}

///|
pub extend ToolDescription with @json.FromJson::{from_json}

///|
/// Wire request for `POST /api/tools/call`.
#derive(Eq, Debug)
pub(all) struct ToolCallRequest {
  tool : String
  arguments : Json
  allow_writes : Bool
  workspace : WorkspaceRef?
}

///|
pub impl ToJson for ToolCallRequest with fn to_json(self) {
  let obj : Map[String, Json] = {
    "tool": Json::string(self.tool),
    "arguments": self.arguments,
    "allow_writes": Json::boolean(self.allow_writes),
  }
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ToolCallRequest with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected ToolCallRequest object")
  }
  let arguments : Json = match obj.get("arguments") {
    None | Some(Null) => Json::object({})
    Some(v) => v
  }
  {
    tool: required_field(json, path, "tool"),
    arguments,
    allow_writes: optional_field(json, path, "allow_writes").unwrap_or(false),
    workspace: optional_field(json, path, "workspace"),
  }
}

///|
pub extend ToolCallRequest with Eq::{equal, not_equal}

///|
pub extend ToolCallRequest with @debug.Debug::{to_repr}

///|
pub extend ToolCallRequest with ToJson::{to_json}

///|
pub extend ToolCallRequest with @json.FromJson::{from_json}

///|
/// Structured envelope returned by `POST /api/tools/call` (and by error
/// responses from `/api/tools/list` and `/api/tools/describe`). Uses the
/// SRV-1 `{"ok": true|false, ...}` wire format.
#derive(Eq, Debug)
pub(all) enum ToolCallReply {
  Ok(tool~ : String, result~ : Json)
  Err(tool~ : String, error~ : ToolError)
}

///|
pub impl ToJson for ToolCallReply with fn to_json(self) {
  match self {
    Ok(tool~, result~) =>
      Json::object({
        "ok": Json::boolean(true),
        "tool": Json::string(tool),
        "result": result,
      })
    Err(tool~, error~) =>
      Json::object({
        "ok": Json::boolean(false),
        "tool": Json::string(tool),
        "error": error.to_json(),
      })
  }
}

///|
pub impl @json.FromJson for ToolCallReply with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected ToolCallReply object")
  }
  let ok : Bool = required_field(json, path, "ok")
  let tool : String = optional_field(json, path, "tool").unwrap_or("")
  if ok {
    let result : Json = match obj.get("result") {
      Some(v) => v
      None => raise path.add_key("result").error("missing result field")
    }
    Ok(tool~, result~)
  } else {
    let error : ToolError = required_field(json, path, "error")
    Err(tool~, error~)
  }
}

///|
pub extend ToolCallReply with Eq::{equal, not_equal}

///|
pub extend ToolCallReply with @debug.Debug::{to_repr}

///|
pub extend ToolCallReply with ToJson::{to_json}

///|
pub extend ToolCallReply with @json.FromJson::{from_json}

///|
/// Raised when a hosted MCP server URL does not target a strict loopback HTTP
/// origin (`http://127.0.0.1:<port>` or `http://[::1]:<port>`).
#derive(Eq, Debug)
pub(all) suberror LoopbackUrlError {
  InvalidLoopbackUrl(String)
}

///|
/// Validated local loopback HTTP server URL (`http://127.0.0.1:<port>` or
/// `http://[::1]:<port>` with port `1..=65535` and no path or query; MCP-1, SEC-1).
#derive(Eq, Debug)
pub struct LoopbackServerUrl {
  priv host : String
  priv port : Int32
}

///|
/// Parses a raw URL into a validated `LoopbackServerUrl` once at the boundary.
pub fn LoopbackServerUrl::LoopbackServerUrl(
  raw : String,
) -> LoopbackServerUrl raise LoopbackUrlError {
  let trimmed = raw.trim().to_owned()
  let (host, rest) = if trimmed.has_prefix("http://127.0.0.1:") {
    ("127.0.0.1", trimmed["http://127.0.0.1:".length():].to_owned())
  } else if trimmed.has_prefix("http://[::1]:") {
    ("[::1]", trimmed["http://[::1]:".length():].to_owned())
  } else {
    raise InvalidLoopbackUrl(raw)
  }
  let clean = if rest.has_suffix("/") {
    rest[:rest.length() - 1].to_owned()
  } else {
    rest
  }
  guard !clean.is_empty() && clean.length() <= 5 else {
    raise InvalidLoopbackUrl(raw)
  }
  let mut port = 0
  for ch in clean {
    guard ch >= '0' && ch <= '9' else { raise InvalidLoopbackUrl(raw) }
    port = port * 10 + (ch.to_int() - '0'.to_int())
  }
  guard port >= 1 && port <= 65535 else { raise InvalidLoopbackUrl(raw) }
  { host, port, }
}

///|
/// Returns the canonical normalized loopback origin URL without trailing slash.
pub fn LoopbackServerUrl::to_string(self : LoopbackServerUrl) -> String {
  "http://\{self.host}:\{self.port}"
}

///|
/// Returns the validated TCP port (`1..=65535`).
pub fn LoopbackServerUrl::port(self : LoopbackServerUrl) -> Int32 {
  self.port
}

///|
pub impl Show for LoopbackServerUrl with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
pub impl ToJson for LoopbackServerUrl with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub impl @json.FromJson for LoopbackServerUrl with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  LoopbackServerUrl::LoopbackServerUrl(text) catch {
    InvalidLoopbackUrl(bad) =>
      raise path.error("expected loopback HTTP URL, got '\{bad}'")
  }
}

///|
pub extend LoopbackUrlError with Eq::{equal, not_equal}

///|
pub extend LoopbackUrlError with @debug.Debug::{to_repr}

///|
pub extend LoopbackServerUrl with Eq::{equal, not_equal}

///|
pub extend LoopbackServerUrl with @debug.Debug::{to_repr}

///|
pub extend LoopbackServerUrl with Show::{output}

///|
pub extend LoopbackServerUrl with ToJson::{to_json}

///|
pub extend LoopbackServerUrl with @json.FromJson::{from_json}
