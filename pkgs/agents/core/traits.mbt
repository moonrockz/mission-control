///|
/// Raised when pure context packing cannot construct a valid `ContextPacket`.
#derive(Eq, Debug)
pub(all) suberror ContextPackError {
  UnsupportedTarget(String)
  ContextBudgetExceeded(required_bytes~ : Int32, budget_bytes~ : Int32)
}

///|
/// Pure assembled context handed to an `AgentProvider` turn. `system_context`
/// and `omitted_sections` are free-text human-readable fields.
#derive(Eq, Debug)
pub struct ContextPacket {
  priv action_id : ActionId
  priv target : SubjectRef
  priv prompt : PromptText
  priv system_context : String
  priv output_schema : @json.Json?
  priv omitted_sections : ReadOnlyArray[String]
  priv serialized_bytes : Int32
}

///|
/// Constructs a `ContextPacket`.
pub fn ContextPacket::ContextPacket(
  action_id~ : ActionId,
  target~ : SubjectRef,
  prompt~ : PromptText,
  system_context~ : String = "",
  output_schema~ : @json.Json? = None,
  omitted_sections~ : ReadOnlyArray[String] = [],
  serialized_bytes~ : Int32 = 0,
) -> ContextPacket {
  let bytes = if serialized_bytes > 0 {
    serialized_bytes
  } else {
    prompt.as_string().length() + system_context.length()
  }
  {
    action_id,
    target,
    prompt,
    system_context,
    output_schema,
    omitted_sections,
    serialized_bytes: bytes,
  }
}

///|
/// Returns the action identifier that packed this context.
pub fn ContextPacket::action_id(self : ContextPacket) -> ActionId {
  self.action_id
}

///|
/// Returns the Mission Control entity reference bound to this turn.
pub fn ContextPacket::target(self : ContextPacket) -> SubjectRef {
  self.target
}

///|
/// Returns the validated non-empty prompt text.
pub fn ContextPacket::prompt(self : ContextPacket) -> PromptText {
  self.prompt
}

///|
/// Returns the optional system context appended for the provider.
pub fn ContextPacket::system_context(self : ContextPacket) -> String {
  self.system_context
}

///|
/// Returns the optional JSON schema for structured provider output.
pub fn ContextPacket::output_schema(self : ContextPacket) -> @json.Json? {
  self.output_schema
}

///|
/// Returns section labels omitted to fit inside the context byte budget.
pub fn ContextPacket::omitted_sections(
  self : ContextPacket,
) -> ReadOnlyArray[String] {
  self.omitted_sections
}

///|
/// Returns the serialized byte size of the packed context.
pub fn ContextPacket::serialized_bytes(self : ContextPacket) -> Int32 {
  self.serialized_bytes
}

///|
/// Pure inputs given to an `AgentAction` to construct a `ContextPacket`.
#derive(Eq, Debug)
pub struct ActionInput {
  priv target : SubjectRef
  priv prompt : PromptText
  priv max_bytes : ByteBudget
}

///|
/// Constructs an `ActionInput` with a positive `ByteBudget` (default 65536).
pub fn ActionInput::ActionInput(
  target~ : SubjectRef,
  prompt~ : PromptText,
  max_bytes~ : ByteBudget = ByteBudget::default(),
) -> ActionInput {
  { target, prompt, max_bytes, }
}

///|
/// Returns the target `SubjectRef` for the action.
pub fn ActionInput::target(self : ActionInput) -> SubjectRef {
  self.target
}

///|
/// Returns the validated non-empty prompt text for the action.
pub fn ActionInput::prompt(self : ActionInput) -> PromptText {
  self.prompt
}

///|
/// Returns the positive context serialization byte budget.
pub fn ActionInput::max_bytes(self : ActionInput) -> ByteBudget {
  self.max_bytes
}

///|
/// Open-closed extension point for typed Mission Control authoring actions.
pub(open) trait AgentAction {
  fn id(Self) -> ActionId
  fn title(Self) -> String
  fn default_mutation_policy(Self) -> MutationPolicy
  fn build_context(Self, ActionInput) -> ContextPacket raise ContextPackError
}

///|
/// Built-in free-form general session action accepting any `SubjectRef`.
#derive(Eq, Debug)
pub struct GeneralAction {
  priv tag : Unit
}

///|
/// Constructs a `GeneralAction`.
pub fn GeneralAction::GeneralAction() -> GeneralAction {
  { tag: (), }
}

///|
pub impl AgentAction for GeneralAction with fn id(_self) {
  ActionId::general()
}

///|
pub impl AgentAction for GeneralAction with fn title(_self) {
  "General Session"
}

///|
pub impl AgentAction for GeneralAction with fn default_mutation_policy(_self) {
  MutationPolicy::default()
}

///|
pub impl AgentAction for GeneralAction with fn build_context(_self, input) {
  let bytes = input.prompt.as_string().length()
  let limit = input.max_bytes.to_int()
  if bytes > limit {
    raise ContextBudgetExceeded(required_bytes=bytes, budget_bytes=limit)
  }
  ContextPacket(
    action_id=ActionId::general(),
    target=input.target,
    prompt=input.prompt,
    serialized_bytes=bytes,
  )
}

///|
/// Normalized live stream event emitted by a provider dialect during a turn.
/// `detail` and diagnostic notice text are unconstrained human-readable text.
#derive(Eq, Debug)
pub(all) enum AgentStreamItem {
  TextDelta(String)
  ReasoningDelta(String)
  ToolActivity(name~ : String, status~ : ToolActivityStatus, detail~ : String)
  ExternalHandleObserved(ExternalSessionHandle)
  WorktreeObserved(WorktreeBinding)
  /// Observed MCP server attachment statuses from a provider init frame
  /// (e.g., Claude `system` init `mcp_servers`, including empty `[]`).
  McpServerStatusObserved(servers~ : ReadOnlyArray[(String, String)])
  DiagnosticNotice(String)
}

///|
/// Immutable parameters for executing one provider turn.
#derive(Eq, Debug)
pub struct TurnRequest {
  priv turn_id : TurnId
  priv context : ContextPacket
  priv mutation_policy : MutationPolicy
  priv working_dir : WorkingDir
  priv effort : Effort?
  priv model : ModelName?
  priv external_handle : ExternalSessionHandle?
  priv worktree_binding : WorktreeBinding?
  priv mcp_config_path : WorkingDir?
  priv allowed_mcp_tools : ReadOnlyArray[String]
  priv stdin_prompt : Bool
  priv isolate_ambient_mcp : Bool
  priv extra_env : ReadOnlyArray[(String, String)]
}

///|
/// Constructs a `TurnRequest`.
pub fn TurnRequest::TurnRequest(
  turn_id~ : TurnId,
  context~ : ContextPacket,
  mutation_policy~ : MutationPolicy,
  working_dir~ : WorkingDir,
  effort~ : Effort? = None,
  model~ : ModelName? = None,
  external_handle~ : ExternalSessionHandle? = None,
  worktree_binding~ : WorktreeBinding? = None,
  mcp_config_path~ : WorkingDir? = None,
  allowed_mcp_tools~ : ReadOnlyArray[String] = [],
  stdin_prompt~ : Bool = false,
  isolate_ambient_mcp~ : Bool = false,
  extra_env~ : ReadOnlyArray[(String, String)] = [],
) -> TurnRequest {
  {
    turn_id,
    context,
    mutation_policy,
    working_dir,
    effort,
    model,
    external_handle,
    worktree_binding,
    mcp_config_path,
    allowed_mcp_tools,
    stdin_prompt,
    isolate_ambient_mcp,
    extra_env,
  }
}

///|
/// Returns the identifier of the turn being executed.
pub fn TurnRequest::turn_id(self : TurnRequest) -> TurnId {
  self.turn_id
}

///|
/// Returns the packed context for this turn.
pub fn TurnRequest::context(self : TurnRequest) -> ContextPacket {
  self.context
}

///|
/// Returns the session's active mutation policy.
pub fn TurnRequest::mutation_policy(self : TurnRequest) -> MutationPolicy {
  self.mutation_policy
}

///|
/// Returns the validated working directory for this turn.
pub fn TurnRequest::working_dir(self : TurnRequest) -> WorkingDir {
  self.working_dir
}

///|
/// Returns the optional validated model override.
pub fn TurnRequest::model(self : TurnRequest) -> ModelName? {
  self.model
}

///|
/// Returns the optional external provider handle for resumption.
pub fn TurnRequest::external_handle(
  self : TurnRequest,
) -> ExternalSessionHandle? {
  self.external_handle
}

///|
/// Returns the optional recorded worktree binding for `IsolatedWorktree`
/// resumption.
pub fn TurnRequest::worktree_binding(self : TurnRequest) -> WorktreeBinding? {
  self.worktree_binding
}

///|
/// Returns the optional ephemeral isolated MCP config file path.
pub fn TurnRequest::mcp_config_path(self : TurnRequest) -> WorkingDir? {
  self.mcp_config_path
}

///|
/// Returns the exact permitted MCP tool names (`mcp__mission-control__*`)
/// paired with `mcp_config_path`.
pub fn TurnRequest::allowed_mcp_tools(
  self : TurnRequest,
) -> ReadOnlyArray[String] {
  self.allowed_mcp_tools
}

///|
/// Returns whether the turn prompt should be piped over child stdin instead of
/// passed as a single positional CLI argument.
pub fn TurnRequest::stdin_prompt(self : TurnRequest) -> Bool {
  self.stdin_prompt
}

///|
/// Returns whether ambient user MCP servers and connectors should be isolated
/// (e.g., Codex `--ignore-user-config --disable apps`).
pub fn TurnRequest::isolate_ambient_mcp(self : TurnRequest) -> Bool {
  self.isolate_ambient_mcp
}

///|
/// Returns per-turn extra environment variables (such as a turn-scoped tool
/// token) injected exclusively into this turn's child process.
pub fn TurnRequest::extra_env(
  self : TurnRequest,
) -> ReadOnlyArray[(String, String)] {
  self.extra_env
}

///|
/// Terminal outcome status of a provider turn execution. Error and interrupt
/// reasons are free-text human-readable diagnostics.
#derive(Eq, Debug)
pub(all) enum TurnTerminalStatus {
  Completed
  Failed(String)
  Cancelled
  Interrupted(String)
}

///|
/// Normalized result returned by an `AgentProvider` when a turn settles.
/// `answer` is unconstrained assistant response text.
#derive(Eq, Debug)
pub struct TurnOutcome {
  priv status : TurnTerminalStatus
  priv answer : String
  priv structured_output : @json.Json?
  priv external_handle : ExternalSessionHandle?
  priv worktree_binding : WorktreeBinding?
  priv effective_working_dir : WorkingDir?
  priv usage : Usage?
  priv proposal : Proposal?
}

///|
/// Constructs a `TurnOutcome`.
pub fn TurnOutcome::TurnOutcome(
  status~ : TurnTerminalStatus,
  answer~ : String = "",
  structured_output~ : @json.Json? = None,
  external_handle~ : ExternalSessionHandle? = None,
  worktree_binding~ : WorktreeBinding? = None,
  effective_working_dir~ : WorkingDir? = None,
  usage~ : Usage? = None,
  proposal~ : Proposal? = None,
) -> TurnOutcome {
  {
    status,
    answer,
    structured_output,
    external_handle,
    worktree_binding,
    effective_working_dir,
    usage,
    proposal,
  }
}

///|
/// Returns the terminal turn status.
pub fn TurnOutcome::status(self : TurnOutcome) -> TurnTerminalStatus {
  self.status
}

///|
/// Returns the final assistant answer text.
pub fn TurnOutcome::answer(self : TurnOutcome) -> String {
  self.answer
}

///|
/// Returns the optional validated structured JSON output.
pub fn TurnOutcome::structured_output(self : TurnOutcome) -> @json.Json? {
  self.structured_output
}

///|
/// Returns the external provider handle observed during the turn.
pub fn TurnOutcome::external_handle(
  self : TurnOutcome,
) -> ExternalSessionHandle? {
  self.external_handle
}

///|
/// Returns the worktree binding observed during the turn.
pub fn TurnOutcome::worktree_binding(self : TurnOutcome) -> WorktreeBinding? {
  self.worktree_binding
}

///|
/// Returns the effective working directory reported by the provider.
pub fn TurnOutcome::effective_working_dir(self : TurnOutcome) -> WorkingDir? {
  self.effective_working_dir
}

///|
/// Returns the token and cost usage reported for the turn.
pub fn TurnOutcome::usage(self : TurnOutcome) -> Usage? {
  self.usage
}

///|
/// Returns any draft proposal extracted from the turn.
pub fn TurnOutcome::proposal(self : TurnOutcome) -> Proposal? {
  self.proposal
}

///|
/// Open-closed provider seam for pluggable streaming agent backends.
/// Cancellation uses MoonBit structured async task cancellation.
pub(open) trait AgentProvider {
  fn descriptor(Self) -> ProviderDescriptor
  async fn run_turn(Self, TurnRequest, (AgentStreamItem) -> Unit) -> TurnOutcome
}

///|
/// A reasoning level supported by a specific provider and model.
#derive(Eq, Debug)
pub(all) enum Effort {
  Low
  Medium
  High
}

///|
/// Returns the level in CLI spelling.
pub fn Effort::as_string(self : Effort) -> String {
  match self {
    Low => "low"
    Medium => "medium"
    High => "high"
  }
}

///|
/// Returns the optional override for this turn only.
pub fn TurnRequest::effort(self : TurnRequest) -> Effort? {
  self.effort
}

///|
/// Replaces the provider context without changing transport or session options.
pub fn TurnRequest::with_context(
  self : TurnRequest,
  context : ContextPacket,
) -> TurnRequest {
  { ..self, context, }
}
