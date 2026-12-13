///|
/// Raised when a validated agent identifier fails parsing.
#derive(Eq, Debug)
pub(all) suberror IdentifierError {
  Empty(field~ : String)
  TooLong(field~ : String, max_length~ : Int32, actual_length~ : Int32)
  SurroundingWhitespace(field~ : String, input~ : String)
  ControlCharacter(field~ : String, input~ : String)
  InvalidCharacter(field~ : String, input~ : String)
  ValueOutOfRange(field~ : String, value~ : Int64)
}

///|
fn is_control_char(ch : Char) -> Bool {
  let code = ch.to_int()
  code < 0x20 || (code >= 0x7F && code <= 0x9F)
}

///|
fn has_control_char(text : String) -> Bool {
  for ch in text {
    if is_control_char(ch) {
      return true
    }
  }
  false
}

///|
fn is_slug_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '-'
}

///|
fn is_safe_id_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '-' ||
  ch == '_' ||
  ch == '.' ||
  ch == ':'
}

///|
fn validate_slug(
  field : String,
  input : String,
  max_length : Int32,
) -> String raise IdentifierError {
  if input.is_empty() {
    raise Empty(field~)
  }
  if input.trim().length() != input.length() {
    raise SurroundingWhitespace(field~, input~)
  }
  if has_control_char(input) {
    raise ControlCharacter(field~, input~)
  }
  if input.length() > max_length {
    raise TooLong(field~, max_length~, actual_length=input.length())
  }
  for ch in input {
    if !is_slug_char(ch) {
      raise InvalidCharacter(field~, input~)
    }
  }
  input
}

///|
fn validate_safe_id(
  field : String,
  input : String,
  max_length : Int32,
) -> String raise IdentifierError {
  if input.is_empty() {
    raise Empty(field~)
  }
  if input.trim().length() != input.length() {
    raise SurroundingWhitespace(field~, input~)
  }
  if has_control_char(input) {
    raise ControlCharacter(field~, input~)
  }
  if input.length() > max_length {
    raise TooLong(field~, max_length~, actual_length=input.length())
  }
  for ch in input {
    if !is_safe_id_char(ch) {
      raise InvalidCharacter(field~, input~)
    }
  }
  input
}

///|
fn validate_non_empty_token(
  field : String,
  input : String,
  max_length : Int32,
) -> String raise IdentifierError {
  if input.is_empty() {
    raise Empty(field~)
  }
  if input.trim().length() != input.length() {
    raise SurroundingWhitespace(field~, input~)
  }
  if has_control_char(input) {
    raise ControlCharacter(field~, input~)
  }
  if input.length() > max_length {
    raise TooLong(field~, max_length~, actual_length=input.length())
  }
  input
}

///|
/// Validated agent provider slug (lowercase ASCII letters, digits, hyphens,
/// length 1..=64).
#derive(Compare, Eq, Hash, Debug)
pub struct ProviderId {
  priv value : String
}

///|
/// Parses a `ProviderId`.
pub fn ProviderId::ProviderId(
  input : String,
) -> ProviderId raise IdentifierError {
  { value: validate_slug("provider_id", input, 64), }
}

///|
/// Built-in provider identifier for Claude Code.
pub fn ProviderId::claude() -> ProviderId {
  { value: "claude", }
}

///|
/// Built-in provider identifier for Codex.
pub fn ProviderId::codex() -> ProviderId {
  { value: "codex", }
}

///|
/// Returns the canonical provider identifier text.
pub fn ProviderId::as_string(self : ProviderId) -> String {
  self.value
}

///|
pub impl Show for ProviderId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated agent session identifier.
#derive(Compare, Eq, Hash, Debug)
pub struct SessionId {
  priv value : String
}

///|
/// Parses a `SessionId`.
pub fn SessionId::SessionId(input : String) -> SessionId raise IdentifierError {
  { value: validate_safe_id("session_id", input, 128), }
}

///|
/// Returns the canonical session identifier text.
pub fn SessionId::as_string(self : SessionId) -> String {
  self.value
}

///|
pub impl Show for SessionId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated turn identifier within an agent session.
#derive(Compare, Eq, Hash, Debug)
pub struct TurnId {
  priv value : String
}

///|
/// Parses a `TurnId`.
pub fn TurnId::TurnId(input : String) -> TurnId raise IdentifierError {
  { value: validate_safe_id("turn_id", input, 128), }
}

///|
/// Returns the canonical turn identifier text.
pub fn TurnId::as_string(self : TurnId) -> String {
  self.value
}

///|
pub impl Show for TurnId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated proposal identifier within a turn.
#derive(Compare, Eq, Hash, Debug)
pub struct ProposalId {
  priv value : String
}

///|
/// Parses a `ProposalId`.
pub fn ProposalId::ProposalId(
  input : String,
) -> ProposalId raise IdentifierError {
  { value: validate_safe_id("proposal_id", input, 128), }
}

///|
/// Returns the canonical proposal identifier text.
pub fn ProposalId::as_string(self : ProposalId) -> String {
  self.value
}

///|
pub impl Show for ProposalId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated agent action slug.
#derive(Compare, Eq, Hash, Debug)
pub struct ActionId {
  priv value : String
}

///|
/// Parses an `ActionId`.
pub fn ActionId::ActionId(input : String) -> ActionId raise IdentifierError {
  { value: validate_slug("action_id", input, 64), }
}

///|
/// Built-in identifier for free-form general sessions.
pub fn ActionId::general() -> ActionId {
  { value: "general", }
}

///|
/// Returns the canonical action identifier text.
pub fn ActionId::as_string(self : ActionId) -> String {
  self.value
}

///|
pub impl Show for ActionId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated idempotency key supplied by a caller for `StartSession` or
/// `SubmitTurn`.
#derive(Compare, Eq, Hash, Debug)
pub struct ClientRequestId {
  priv value : String
}

///|
/// Parses a `ClientRequestId`.
pub fn ClientRequestId::ClientRequestId(
  input : String,
) -> ClientRequestId raise IdentifierError {
  { value: validate_safe_id("client_request_id", input, 128), }
}

///|
/// Returns the canonical client request identifier text.
pub fn ClientRequestId::as_string(self : ClientRequestId) -> String {
  self.value
}

///|
pub impl Show for ClientRequestId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Opaque validated session or thread handle returned by an external provider
/// (for example Claude `session_id` or Codex `thread_id`).
#derive(Compare, Eq, Hash, Debug)
pub struct ExternalSessionHandle {
  priv value : String
}

///|
/// Parses an `ExternalSessionHandle`.
pub fn ExternalSessionHandle::ExternalSessionHandle(
  input : String,
) -> ExternalSessionHandle raise IdentifierError {
  { value: validate_non_empty_token("external_session_handle", input, 256), }
}

///|
/// Returns the opaque handle text.
pub fn ExternalSessionHandle::as_string(self : ExternalSessionHandle) -> String {
  self.value
}

///|
pub impl Show for ExternalSessionHandle with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Identifies the Mission Control server instance and process run that owns an
/// active turn for cross-instance arbitration and crash recovery.
#derive(Eq, Hash, Debug)
pub struct TurnOwner {
  priv instance_id : String
  priv run_nonce : String
}

///|
/// Constructs a validated `TurnOwner`.
pub fn TurnOwner::TurnOwner(
  instance_id~ : String,
  run_nonce~ : String,
) -> TurnOwner raise IdentifierError {
  {
    instance_id: validate_safe_id("instance_id", instance_id, 64),
    run_nonce: validate_safe_id("run_nonce", run_nonce, 128),
  }
}

///|
/// Returns the owning instance identifier.
pub fn TurnOwner::instance_id(self : TurnOwner) -> String {
  self.instance_id
}

///|
/// Returns the owning server process run nonce.
pub fn TurnOwner::run_nonce(self : TurnOwner) -> String {
  self.run_nonce
}

///|
/// Binds an `IsolatedWorktree` session to the concrete checkout directory
/// created on the initial turn so resumed turns reuse the same checkout.
#derive(Eq, Hash, Debug)
pub struct WorktreeBinding {
  priv checkout_root : String
  priv base_workspace : String
}

///|
/// Constructs a validated `WorktreeBinding`.
pub fn WorktreeBinding::WorktreeBinding(
  checkout_root~ : String,
  base_workspace~ : String,
) -> WorktreeBinding raise IdentifierError {
  {
    checkout_root: validate_non_empty_token(
      "checkout_root", checkout_root, 1024,
    ),
    base_workspace: validate_non_empty_token(
      "base_workspace", base_workspace, 1024,
    ),
  }
}

///|
/// Returns the isolated worktree checkout root path.
pub fn WorktreeBinding::checkout_root(self : WorktreeBinding) -> String {
  self.checkout_root
}

///|
/// Returns the original base workspace root path.
pub fn WorktreeBinding::base_workspace(self : WorktreeBinding) -> String {
  self.base_workspace
}

///|
/// Validated non-empty prompt text preserving exact raw characters (including
/// leading spaces, hyphens, and newlines).
#derive(Eq, Hash, Debug)
pub struct PromptText {
  priv value : String
}

///|
/// Parses a `PromptText`, rejecting empty or whitespace-only prompts.
pub fn PromptText::PromptText(
  input : String,
) -> PromptText raise IdentifierError {
  if input.trim().is_empty() {
    raise Empty(field="prompt")
  }
  { value: input, }
}

///|
/// Returns the verbatim prompt text.
pub fn PromptText::as_string(self : PromptText) -> String {
  self.value
}

///|
pub impl Show for PromptText with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated provider model name override.
#derive(Compare, Eq, Hash, Debug)
pub struct ModelName {
  priv value : String
}

///|
/// Parses a `ModelName`, rejecting empty, whitespace-padded, control, or
/// overly long inputs.
pub fn ModelName::ModelName(input : String) -> ModelName raise IdentifierError {
  { value: validate_non_empty_token("model", input, 128), }
}

///|
/// Returns the validated model name text.
pub fn ModelName::as_string(self : ModelName) -> String {
  self.value
}

///|
pub impl Show for ModelName with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated working directory path passed to an agent provider turn.
#derive(Compare, Eq, Hash, Debug)
pub struct WorkingDir {
  priv value : String
}

///|
/// Parses a `WorkingDir`, rejecting empty, whitespace-padded, control, or
/// overly long paths.
pub fn WorkingDir::WorkingDir(
  input : String,
) -> WorkingDir raise IdentifierError {
  { value: validate_non_empty_token("working_dir", input, 1024), }
}

///|
/// Returns the validated working directory path text.
pub fn WorkingDir::as_string(self : WorkingDir) -> String {
  self.value
}

///|
pub impl Show for WorkingDir with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Positive context serialization byte budget (`>= 1`).
#derive(Compare, Eq, Hash, Debug)
pub struct ByteBudget {
  priv value : Int32
}

///|
/// Constructs a `ByteBudget`, rejecting non-positive values.
pub fn ByteBudget::ByteBudget(
  value : Int32,
) -> ByteBudget raise IdentifierError {
  if value <= 0 {
    raise ValueOutOfRange(field="byte_budget", value=value.to_int64())
  }
  { value, }
}

///|
/// Returns the default context byte budget (65536 bytes).
pub fn ByteBudget::default() -> ByteBudget {
  { value: 65536, }
}

///|
/// Returns the positive byte limit as an `Int32`.
pub fn ByteBudget::to_int(self : ByteBudget) -> Int32 {
  self.value
}

///|
/// Non-negative integer count (`>= 0`).
#derive(Compare, Eq, Hash, Debug)
pub struct NonNegCount {
  priv value : Int32
}

///|
/// Constructs a `NonNegCount`, rejecting negative integers.
pub fn NonNegCount::NonNegCount(
  value : Int32,
) -> NonNegCount raise IdentifierError {
  if value < 0 {
    raise ValueOutOfRange(field="count", value=value.to_int64())
  }
  { value, }
}

///|
/// Returns a zero `NonNegCount`.
pub fn NonNegCount::zero() -> NonNegCount {
  { value: 0, }
}

///|
/// Returns the non-negative count as an `Int32`.
pub fn NonNegCount::to_int(self : NonNegCount) -> Int32 {
  self.value
}

///|
/// Strictly positive monotonically increasing session event sequence number
/// (`>= 1L`).
#derive(Compare, Eq, Hash, Debug)
pub struct SessionSequence {
  priv value : Int64
}

///|
/// Constructs a `SessionSequence`, rejecting values less than `1L`.
pub fn SessionSequence::SessionSequence(
  value : Int64,
) -> SessionSequence raise IdentifierError {
  if value <= 0L {
    raise ValueOutOfRange(field="session_sequence", value~)
  }
  { value, }
}

///|
/// Returns the positive sequence number as an `Int64`.
pub fn SessionSequence::to_int64(self : SessionSequence) -> Int64 {
  self.value
}

///|
fn unicode_scalar_count(text : String) -> Int32 {
  let mut count = 0
  for _ in text {
    count += 1
  }
  count
}

///|
/// Validated bounded short label for a session's target (1..=80 Unicode scalar
/// values, no surrounding whitespace, no control characters).
#derive(Compare, Eq, Hash, Debug)
pub struct SessionTargetLabel {
  priv value : String
}

///|
/// Parses a `SessionTargetLabel`, rejecting empty strings, surrounding
/// whitespace, control characters, or more than 80 Unicode scalar values.
pub fn SessionTargetLabel::SessionTargetLabel(
  input : String,
) -> SessionTargetLabel raise IdentifierError {
  if input.is_empty() {
    raise Empty(field="target_label")
  }
  if input.trim().length() != input.length() {
    raise SurroundingWhitespace(field="target_label", input~)
  }
  if has_control_char(input) {
    raise ControlCharacter(field="target_label", input~)
  }
  let count = unicode_scalar_count(input)
  if count > 80 {
    raise TooLong(field="target_label", max_length=80, actual_length=count)
  }
  { value: input, }
}

///|
/// Strips control characters, trims surrounding whitespace, and truncates
/// safely on a Unicode scalar value boundary to at most 80 characters.
/// Returns `None` if nothing remains after sanitization.
pub fn SessionTargetLabel::from_sanitized(
  input : String,
) -> SessionTargetLabel? {
  let cleaned = StringBuilder()
  for ch in input {
    if !is_control_char(ch) {
      cleaned.write_char(ch)
    }
  }
  let trimmed = cleaned.to_string().trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  let bounded = StringBuilder()
  let mut count = 0
  for ch in trimmed {
    if count >= 80 {
      break
    }
    bounded.write_char(ch)
    count += 1
  }
  let final_str = bounded.to_string().trim().to_owned()
  if final_str.is_empty() {
    None
  } else {
    Some(SessionTargetLabel(final_str) catch { _ => return None })
  }
}

///|
/// Returns the validated target label text.
pub fn SessionTargetLabel::as_string(self : SessionTargetLabel) -> String {
  self.value
}

///|
pub impl Show for SessionTargetLabel with fn output(self, logger) {
  logger.write_string(self.value)
}
