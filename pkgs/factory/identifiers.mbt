///|
/// Errors raised when parsing a portable `ChangeId`.
#derive(Eq, @debug.Debug)
pub suberror ChangeIdError {
  Empty(input~ : String)
  TooLong(input~ : String, max_length~ : Int32, actual_length~ : Int32)
  InvalidCharacter(input~ : String, position~ : Int32)
  MustStartWithLowerAsciiLetter(input~ : String)
  TrailingHyphen(input~ : String)
  ConsecutiveHyphens(input~ : String)
  ReservedDeviceName(input~ : String)
}

///|
/// Errors raised when parsing a general factory identifier or non-empty token.
#derive(Eq, @debug.Debug)
pub suberror IdentifierError {
  Empty(field~ : String, input~ : String)
  SurroundingWhitespace(field~ : String, input~ : String)
  ControlCharacter(field~ : String, input~ : String)
  TooLong(
    field~ : String,
    input~ : String,
    max_length~ : Int32,
    actual_length~ : Int32,
  )
  InvalidFormat(field~ : String, input~ : String, reason~ : String)
}

///|
/// Errors raised when parsing a `LoopThreshold`.
#derive(Eq, @debug.Debug)
pub suberror LoopThresholdError {
  NonPositive(value~ : Int32)
}

///|
/// Errors raised when parsing required non-blank text.
#derive(Eq, @debug.Debug)
pub suberror NonEmptyTextError {
  Blank(field~ : String, input~ : String)
}

///|
pub impl Show for ChangeIdError with fn output(self, logger) {
  let msg = match self {
    Empty(..) => "change id must not be empty"
    TooLong(max_length~, actual_length~, ..) =>
      "change id exceeds \{max_length} characters (got \{actual_length})"
    InvalidCharacter(input~, position~) =>
      "change id '\{input}' contains invalid character at index \{position}"
    MustStartWithLowerAsciiLetter(input~) =>
      "change id '\{input}' must start with a lowercase ASCII letter"
    TrailingHyphen(input~) => "change id '\{input}' must not end with '-'"
    ConsecutiveHyphens(input~) => "change id '\{input}' must not contain '--'"
    ReservedDeviceName(input~) =>
      "change id '\{input}' is a reserved Windows device name"
  }
  logger.write_string(msg)
}

///|
pub impl Show for IdentifierError with fn output(self, logger) {
  let msg = match self {
    Empty(field~, ..) => "\{field} must not be empty"
    SurroundingWhitespace(field~, ..) =>
      "\{field} must not have leading or trailing whitespace"
    ControlCharacter(field~, ..) =>
      "\{field} must not contain control characters"
    TooLong(field~, max_length~, actual_length~, ..) =>
      "\{field} exceeds \{max_length} characters (got \{actual_length})"
    InvalidFormat(field~, input~, reason~) =>
      "\{field} '\{input}' is invalid: \{reason}"
  }
  logger.write_string(msg)
}

///|
pub impl Show for LoopThresholdError with fn output(self, logger) {
  match self {
    NonPositive(value~) =>
      logger.write_string(
        "loop threshold must be a positive integer (got \{value})",
      )
  }
}

///|
pub impl Show for NonEmptyTextError with fn output(self, logger) {
  match self {
    Blank(field~, ..) => logger.write_string("\{field} must not be blank")
  }
}

///|
/// Parsed non-blank human-readable text (such as a closure condition, summary,
/// or owner attestation reason).
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct NonEmptyText {
  priv value : String
}

///|
/// Parse required non-blank text, rejecting empty or whitespace-only input.
pub fn NonEmptyText::NonEmptyText(
  input : String,
  field~ : String = "NonEmptyText",
) -> NonEmptyText raise NonEmptyTextError {
  if input.trim().length() == 0 {
    raise NonEmptyTextError::Blank(field~, input~)
  }
  { value: input, }
}

///|
/// Return the underlying non-blank text value.
pub fn NonEmptyText::as_string(self : NonEmptyText) -> String {
  self.value
}

///|
pub impl Show for NonEmptyText with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
let change_id_max_length : Int32 = 64

///|
let exception_id_max_length : Int32 = 64

///|
let identifier_max_length : Int32 = 128

///|
fn is_windows_reserved_device_name(text : String) -> Bool {
  match text {
    "con"
    | "prn"
    | "aux"
    | "nul"
    | "com1"
    | "com2"
    | "com3"
    | "com4"
    | "com5"
    | "com6"
    | "com7"
    | "com8"
    | "com9"
    | "lpt1"
    | "lpt2"
    | "lpt3"
    | "lpt4"
    | "lpt5"
    | "lpt6"
    | "lpt7"
    | "lpt8"
    | "lpt9" => true
    _ => false
  }
}

///|
fn parse_identifier(
  field : String,
  input : String,
) -> String raise IdentifierError {
  if input.length() == 0 {
    raise IdentifierError::Empty(field~, input~)
  }
  for c in input {
    let code = c.to_int()
    if code < 0x20 || code == 0x7F {
      raise IdentifierError::ControlCharacter(field~, input~)
    }
  }
  if input.trim() != input {
    raise IdentifierError::SurroundingWhitespace(field~, input~)
  }
  if input.length() > identifier_max_length {
    raise IdentifierError::TooLong(
      field~,
      input~,
      max_length=identifier_max_length,
      actual_length=input.length(),
    )
  }
  input
}

///|
/// Portable lowercase ASCII kebab-case identifier for one tracked change.
///
/// Restricted to `[a-z][a-z0-9-]*` (maximum 64 characters, no consecutive or
/// trailing hyphens, no dot components, no path separators, and no Windows
/// reserved device names) so every change maps to one portable directory path
/// across Linux, macOS, and Windows.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct ChangeId {
  priv value : String
}

///|
/// Parse a canonical lowercase kebab-case `ChangeId`.
pub fn ChangeId::ChangeId(input : String) -> ChangeId raise ChangeIdError {
  let len = input.length()
  if len == 0 {
    raise ChangeIdError::Empty(input~)
  }
  if len > change_id_max_length {
    raise ChangeIdError::TooLong(
      input~,
      max_length=change_id_max_length,
      actual_length=len,
    )
  }
  let mut idx = 0
  let mut prev_hyphen = false
  let mut last_hyphen = false
  for c in input {
    let is_lower = c >= 'a' && c <= 'z'
    let is_digit = c >= '0' && c <= '9'
    let is_hyphen = c == '-'
    if idx == 0 && !is_lower {
      if is_digit || is_hyphen {
        raise ChangeIdError::MustStartWithLowerAsciiLetter(input~)
      }
      raise ChangeIdError::InvalidCharacter(input~, position=idx)
    }
    if !is_lower && !is_digit && !is_hyphen {
      raise ChangeIdError::InvalidCharacter(input~, position=idx)
    }
    if is_hyphen && prev_hyphen {
      raise ChangeIdError::ConsecutiveHyphens(input~)
    }
    prev_hyphen = is_hyphen
    last_hyphen = is_hyphen
    idx += 1
  }
  if last_hyphen {
    raise ChangeIdError::TrailingHyphen(input~)
  }
  if is_windows_reserved_device_name(input) {
    raise ChangeIdError::ReservedDeviceName(input~)
  }
  { value: input, }
}

///|
/// Return the canonical string representation of this `ChangeId`.
pub fn ChangeId::as_string(self : ChangeId) -> String {
  self.value
}

///|
/// Derive the `@eventing.StreamId` for this change.
///
/// Every valid `ChangeId` satisfies `@eventing.StreamId`'s non-empty,
/// trimmed, printable ASCII constraints.
pub fn ChangeId::to_stream_id(self : ChangeId) -> @eventing.StreamId {
  @eventing.StreamId("change:" + self.value) catch {
    _ => panic()
  }
}

///|
pub impl Show for ChangeId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Identifier of a recorded review.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct ReviewId {
  priv value : String
}

///|
/// Parse a `ReviewId`.
pub fn ReviewId::ReviewId(input : String) -> ReviewId raise IdentifierError {
  { value: parse_identifier("ReviewId", input), }
}

///|
/// Return the string value of this `ReviewId`.
pub fn ReviewId::as_string(self : ReviewId) -> String {
  self.value
}

///|
pub impl Show for ReviewId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Logical scope identifier for a review, independent of revision SHA.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct ReviewScopeId {
  priv value : String
}

///|
/// Parse a `ReviewScopeId`.
pub fn ReviewScopeId::ReviewScopeId(
  input : String,
) -> ReviewScopeId raise IdentifierError {
  { value: parse_identifier("ReviewScopeId", input), }
}

///|
/// Return the string value of this `ReviewScopeId`.
pub fn ReviewScopeId::as_string(self : ReviewScopeId) -> String {
  self.value
}

///|
pub impl Show for ReviewScopeId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Identifier of a review finding.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct FindingId {
  priv value : String
}

///|
/// Parse a `FindingId`.
pub fn FindingId::FindingId(input : String) -> FindingId raise IdentifierError {
  { value: parse_identifier("FindingId", input), }
}

///|
/// Return the string value of this `FindingId`.
pub fn FindingId::as_string(self : FindingId) -> String {
  self.value
}

///|
pub impl Show for FindingId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Portable lowercase ASCII identifier for a finding exception (`[a-z0-9][a-z0-9-_]*`, max 64 chars).
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct ExceptionId {
  priv value : String
}

///|
/// Parse an `ExceptionId`.
pub fn ExceptionId::ExceptionId(
  input : String,
) -> ExceptionId raise IdentifierError {
  let clean = parse_identifier("ExceptionId", input)
  if clean.length() > exception_id_max_length {
    raise IdentifierError::TooLong(
      field="ExceptionId",
      input~,
      max_length=exception_id_max_length,
      actual_length=clean.length(),
    )
  }
  let mut idx = 0
  for ch in clean {
    let is_lower = ch >= 'a' && ch <= 'z'
    let is_digit = ch >= '0' && ch <= '9'
    let is_sep = ch == '-' || ch == '_'
    if idx == 0 && !is_lower && !is_digit {
      raise IdentifierError::InvalidFormat(
        field="ExceptionId",
        input~,
        reason="must start with a lowercase ASCII letter or digit",
      )
    }
    if !is_lower && !is_digit && !is_sep {
      raise IdentifierError::InvalidFormat(
        field="ExceptionId",
        input~,
        reason="contains invalid character '\{ch}' (allowed: a-z, 0-9, '-', '_')",
      )
    }
    idx += 1
  }
  { value: clean, }
}

///|
/// Return the string value of this `ExceptionId`.
pub fn ExceptionId::as_string(self : ExceptionId) -> String {
  self.value
}

///|
pub impl Show for ExceptionId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Identifier of a delivery situation.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct SituationId {
  priv value : String
}

///|
/// Parse a `SituationId`.
pub fn SituationId::SituationId(
  input : String,
) -> SituationId raise IdentifierError {
  { value: parse_identifier("SituationId", input), }
}

///|
/// Return the string value of this `SituationId`.
pub fn SituationId::as_string(self : SituationId) -> String {
  self.value
}

///|
pub impl Show for SituationId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Identifier of a recorded evidence item.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct EvidenceId {
  priv value : String
}

///|
/// Parse an `EvidenceId`.
pub fn EvidenceId::EvidenceId(
  input : String,
) -> EvidenceId raise IdentifierError {
  { value: parse_identifier("EvidenceId", input), }
}

///|
/// Return the string value of this `EvidenceId`.
pub fn EvidenceId::as_string(self : EvidenceId) -> String {
  self.value
}

///|
pub impl Show for EvidenceId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Identifier of a formal proof obligation.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct ObligationId {
  priv value : String
}

///|
/// Parse an `ObligationId`.
pub fn ObligationId::ObligationId(
  input : String,
) -> ObligationId raise IdentifierError {
  { value: parse_identifier("ObligationId", input), }
}

///|
/// Return the string value of this `ObligationId`.
pub fn ObligationId::as_string(self : ObligationId) -> String {
  self.value
}

///|
pub impl Show for ObligationId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Identity of an owner attesting to a review override or blocker waiver.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct OwnerIdentity {
  priv value : String
}

///|
/// Parse an `OwnerIdentity`.
pub fn OwnerIdentity::OwnerIdentity(
  input : String,
) -> OwnerIdentity raise IdentifierError {
  { value: parse_identifier("OwnerIdentity", input), }
}

///|
/// Return the string value of this `OwnerIdentity`.
pub fn OwnerIdentity::as_string(self : OwnerIdentity) -> String {
  self.value
}

///|
pub impl Show for OwnerIdentity with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Identity of a reviewer recording an adversarial or code review.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct ReviewerIdentity {
  priv value : String
}

///|
/// Parse a `ReviewerIdentity`.
pub fn ReviewerIdentity::ReviewerIdentity(
  input : String,
) -> ReviewerIdentity raise IdentifierError {
  { value: parse_identifier("ReviewerIdentity", input), }
}

///|
/// Return the string value of this `ReviewerIdentity`.
pub fn ReviewerIdentity::as_string(self : ReviewerIdentity) -> String {
  self.value
}

///|
pub impl Show for ReviewerIdentity with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Source control revision string (such as a Git commit SHA).
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct Revision {
  priv value : String
}

///|
/// Parse a `Revision`.
pub fn Revision::Revision(input : String) -> Revision raise IdentifierError {
  { value: parse_identifier("Revision", input), }
}

///|
/// Return the string value of this `Revision`.
pub fn Revision::as_string(self : Revision) -> String {
  self.value
}

///|
pub impl Show for Revision with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Content-addressed digest representing the relevant inputs of a check or situation.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct InputDigest {
  priv value : String
}

///|
/// Parse an `InputDigest`.
pub fn InputDigest::InputDigest(
  input : String,
) -> InputDigest raise IdentifierError {
  { value: parse_identifier("InputDigest", input), }
}

///|
/// Return the string value of this `InputDigest`.
pub fn InputDigest::as_string(self : InputDigest) -> String {
  self.value
}

///|
pub impl Show for InputDigest with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Name of a verification check (such as `lint`, `validate:openspec`, or `test:wasm`).
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct CheckName {
  priv value : String
}

///|
/// Parse a `CheckName`.
pub fn CheckName::CheckName(input : String) -> CheckName raise IdentifierError {
  { value: parse_identifier("CheckName", input), }
}

///|
/// Return the string value of this `CheckName`.
pub fn CheckName::as_string(self : CheckName) -> String {
  self.value
}

///|
pub impl Show for CheckName with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Name of a Git base branch (such as `main`).
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct BranchName {
  priv value : String
}

///|
/// Validate Git branch-name rules matching `git check-ref-format --branch`
/// (and `refs/heads/<name>`).
fn validate_git_branch_name(input : String) -> String raise IdentifierError {
  let clean = parse_identifier("BranchName", input)
  if clean == "@" {
    raise IdentifierError::InvalidFormat(
      field="BranchName",
      input~,
      reason="must not be '@'",
    )
  }
  if clean.has_prefix("-") {
    raise IdentifierError::InvalidFormat(
      field="BranchName",
      input~,
      reason="must not start with '-'",
    )
  }
  if clean.has_prefix("/") || clean.has_suffix("/") {
    raise IdentifierError::InvalidFormat(
      field="BranchName",
      input~,
      reason="must not start or end with '/'",
    )
  }
  if clean.has_suffix(".") {
    raise IdentifierError::InvalidFormat(
      field="BranchName",
      input~,
      reason="must not end with '.'",
    )
  }
  if clean.contains("..") {
    raise IdentifierError::InvalidFormat(
      field="BranchName",
      input~,
      reason="must not contain '..'",
    )
  }
  if clean.contains("@{") {
    raise IdentifierError::InvalidFormat(
      field="BranchName",
      input~,
      reason="must not contain '@{'",
    )
  }
  if clean.contains("//") {
    raise IdentifierError::InvalidFormat(
      field="BranchName",
      input~,
      reason="must not contain '//'",
    )
  }
  for ch in clean {
    if ch == ' ' ||
      ch == '\t' ||
      ch == '~' ||
      ch == '^' ||
      ch == ':' ||
      ch == '?' ||
      ch == '*' ||
      ch == '[' ||
      ch == '\\' {
      raise IdentifierError::InvalidFormat(
        field="BranchName",
        input~,
        reason="contains forbidden Git ref character '\{ch}'",
      )
    }
  }
  for part_view in clean.split("/") {
    let part = part_view.to_owned()
    if part.is_empty() {
      raise IdentifierError::InvalidFormat(
        field="BranchName",
        input~,
        reason="contains empty path component",
      )
    }
    if part.has_prefix(".") {
      raise IdentifierError::InvalidFormat(
        field="BranchName",
        input~,
        reason="path component must not start with '.'",
      )
    }
    if part.has_suffix(".lock") {
      raise IdentifierError::InvalidFormat(
        field="BranchName",
        input~,
        reason="path component must not end with '.lock'",
      )
    }
  }
  clean
}

///|
/// Parse a `BranchName` following Git branch reference format rules.
pub fn BranchName::BranchName(
  input : String,
) -> BranchName raise IdentifierError {
  { value: validate_git_branch_name(input), }
}

///|
/// Return the string value of this `BranchName`.
pub fn BranchName::as_string(self : BranchName) -> String {
  self.value
}

///|
pub impl Show for BranchName with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Positive failure count threshold for automatic `NonConvergingLoop` escalation.
#derive(Compare, Eq, Hash, @debug.Debug)
pub struct LoopThreshold {
  priv value : Int32
}

///|
/// Parse a positive `LoopThreshold`.
pub fn LoopThreshold::LoopThreshold(
  value : Int32,
) -> LoopThreshold raise LoopThresholdError {
  if value <= 0 {
    raise LoopThresholdError::NonPositive(value~)
  }
  { value, }
}

///|
/// Return the default loop-breaker threshold (`2`).
pub fn LoopThreshold::default() -> LoopThreshold {
  { value: 2, }
}

///|
/// Return the integer value of this `LoopThreshold`.
pub fn LoopThreshold::to_int(self : LoopThreshold) -> Int32 {
  self.value
}

///|
/// Immutable deduplicated sorted set of checks required before landing a change.
#derive(Eq, @debug.Debug)
pub struct RequiredCheckSet {
  priv checks : ReadOnlyArray[CheckName]
}

///|
/// Build a canonical deduplicated sorted `RequiredCheckSet`.
pub fn RequiredCheckSet::RequiredCheckSet(
  checks : ReadOnlyArray[CheckName],
) -> RequiredCheckSet {
  let sorted = checks.iter().collect()
  sorted.sort()
  let deduped : Array[CheckName] = []
  for check in sorted {
    if deduped.length() == 0 || deduped[deduped.length() - 1] != check {
      deduped.push(check)
    }
  }
  { checks: ReadOnlyArray::from_array(deduped), }
}

///|
/// Return an empty `RequiredCheckSet`.
pub fn RequiredCheckSet::empty() -> RequiredCheckSet {
  { checks: [], }
}

///|
/// Return the canonical sorted list of required checks.
pub fn RequiredCheckSet::checks(
  self : RequiredCheckSet,
) -> ReadOnlyArray[CheckName] {
  self.checks
}

///|
/// Return whether this set contains `check`.
pub fn RequiredCheckSet::contains(
  self : RequiredCheckSet,
  check : CheckName,
) -> Bool {
  for existing in self.checks {
    if existing == check {
      return true
    }
  }
  false
}

///|
/// Immutable snapshot of current input digests keyed by `CheckName`.
///
/// Later duplicate entries for the same `CheckName` win during construction.
#derive(Eq, @debug.Debug)
pub struct CurrentInputs {
  priv entries : ReadOnlyArray[(CheckName, InputDigest)]
}

///|
/// Construct an immutable `CurrentInputs` snapshot from check-digest pairs.
pub fn CurrentInputs::CurrentInputs(
  entries : ReadOnlyArray[(CheckName, InputDigest)],
) -> CurrentInputs {
  let map : Map[CheckName, InputDigest] = Map([])
  for entry in entries {
    map[entry.0] = entry.1
  }
  let keys : Array[CheckName] = []
  for k, _ in map {
    keys.push(k)
  }
  keys.sort()
  let canonical : Array[(CheckName, InputDigest)] = []
  for k in keys {
    match map.get(k) {
      Some(v) => canonical.push((k, v))
      None => ()
    }
  }
  { entries: ReadOnlyArray::from_array(canonical), }
}

///|
/// Return an empty `CurrentInputs` snapshot.
pub fn CurrentInputs::empty() -> CurrentInputs {
  { entries: [], }
}

///|
/// Look up the current `InputDigest` for `check`.
pub fn CurrentInputs::get(
  self : CurrentInputs,
  check : CheckName,
) -> InputDigest? {
  for entry in self.entries {
    if entry.0 == check {
      return Some(entry.1)
    }
  }
  None
}

///|
/// Return the canonical sorted check-digest entries.
pub fn CurrentInputs::entries(
  self : CurrentInputs,
) -> ReadOnlyArray[(CheckName, InputDigest)] {
  self.entries
}
