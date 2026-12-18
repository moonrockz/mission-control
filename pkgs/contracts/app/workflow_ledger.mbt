// Wire DTOs, smart-constructed identifiers, JSON codecs, and server commands
// for the workflow ledger (`add-workflow-ledger` Group 1: discovery, revision,
// deferral, withdrawal, ready intent handoff, and project-scoped query).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.

///|
/// Raised when constructing a workflow ledger wire identifier or bounded value
/// breaks its domain rules.
#derive(Eq, Debug)
pub(all) suberror WorkflowLedgerWireError {
  InvalidDiscoveryId(text~ : String, reason~ : String)
  InvalidFactId(text~ : String, reason~ : String)
  InvalidRevisionNumber(value~ : Int32, reason~ : String)
  InvalidProducerRef(text~ : String, reason~ : String)
  InvalidSourceRef(text~ : String, reason~ : String)
  InvalidSourceDigest(text~ : String, reason~ : String)
  InvalidEvidenceRef(text~ : String, reason~ : String)
  InvalidGateName(text~ : String, reason~ : String)
  InvalidDiscoveryTitle(text~ : String, reason~ : String)
  InvalidRationale(text~ : String, reason~ : String)
  InvalidPortableIntentUri(text~ : String, reason~ : String)
  InvalidEffortId(text~ : String, reason~ : String)
  InvalidMilestoneId(text~ : String, reason~ : String)
  InvalidEffortKind(text~ : String, reason~ : String)
  InvalidWorkItemKey(text~ : String, reason~ : String)
  InvalidForgeHost(text~ : String, reason~ : String)
  InvalidRepositorySlug(text~ : String, reason~ : String)
  InvalidPullRequestNumber(value~ : Int32, reason~ : String)
  InvalidReleaseTag(text~ : String, reason~ : String)
  InvalidSourceAuthorityId(text~ : String, reason~ : String)
  InvalidSourceRevision(text~ : String, reason~ : String)
  InvalidLinkId(text~ : String, reason~ : String)
  InvalidJournalBranchName(text~ : String, reason~ : String)
  InvalidExportId(text~ : String, reason~ : String)
  InvalidPreviewDigest(text~ : String, reason~ : String)
  InvalidGitCommitId(text~ : String, reason~ : String)
  InvalidSyncAttempts(value~ : Int32, reason~ : String)
  InvalidReleaseFilter(text~ : String, reason~ : String)
  InvalidStreamKey(text~ : String, reason~ : String)
  InvalidStreamPosition(value~ : Int64, reason~ : String)
  InvalidStreamDigest(text~ : String, reason~ : String)
  InvalidArchiveId(text~ : String, reason~ : String)
  InvalidRetentionHoldId(text~ : String, reason~ : String)
  InvalidRepairId(text~ : String, reason~ : String)
  EmptySelection(field~ : String)
}

///|
/// Human-readable description of a `WorkflowLedgerWireError`.
pub fn WorkflowLedgerWireError::message(
  self : WorkflowLedgerWireError,
) -> String {
  match self {
    InvalidDiscoveryId(text~, reason~) =>
      "the discovery id \"\{text}\" is invalid: \{reason}"
    InvalidFactId(text~, reason~) =>
      "the fact id \"\{text}\" is invalid: \{reason}"
    InvalidRevisionNumber(value~, reason~) =>
      "the revision number \{value} is invalid: \{reason}"
    InvalidProducerRef(text~, reason~) =>
      "the producer reference \"\{text}\" is invalid: \{reason}"
    InvalidSourceRef(text~, reason~) =>
      "the source reference \"\{text}\" is invalid: \{reason}"
    InvalidSourceDigest(text~, reason~) =>
      "the source digest \"\{text}\" is invalid: \{reason}"
    InvalidEvidenceRef(text~, reason~) =>
      "the evidence reference \"\{text}\" is invalid: \{reason}"
    InvalidGateName(text~, reason~) =>
      "the gate name \"\{text}\" is invalid: \{reason}"
    InvalidDiscoveryTitle(text~, reason~) =>
      "the discovery title \"\{text}\" is invalid: \{reason}"
    InvalidRationale(text~, reason~) =>
      "the rationale \"\{text}\" is invalid: \{reason}"
    InvalidPortableIntentUri(text~, reason~) =>
      "the portable intent URI \"\{text}\" is invalid: \{reason}"
    InvalidEffortId(text~, reason~) =>
      "the effort id \"\{text}\" is invalid: \{reason}"
    InvalidMilestoneId(text~, reason~) =>
      "the milestone id \"\{text}\" is invalid: \{reason}"
    InvalidEffortKind(text~, reason~) =>
      "the kind of effort \"\{text}\" is invalid: \{reason}"
    InvalidWorkItemKey(text~, reason~) =>
      "the work item key \"\{text}\" is invalid: \{reason}"
    InvalidForgeHost(text~, reason~) =>
      "the forge host \"\{text}\" is invalid: \{reason}"
    InvalidRepositorySlug(text~, reason~) =>
      "the repository slug \"\{text}\" is invalid: \{reason}"
    InvalidPullRequestNumber(value~, reason~) =>
      "the pull request number \{value} is invalid: \{reason}"
    InvalidReleaseTag(text~, reason~) =>
      "the release tag \"\{text}\" is invalid: \{reason}"
    InvalidSourceAuthorityId(text~, reason~) =>
      "the source authority \"\{text}\" is invalid: \{reason}"
    InvalidSourceRevision(text~, reason~) =>
      "the source revision \"\{text}\" is invalid: \{reason}"
    InvalidLinkId(text~, reason~) =>
      "the link id \"\{text}\" is invalid: \{reason}"
    InvalidJournalBranchName(text~, reason~) =>
      "the journal branch name \"\{text}\" is invalid: \{reason}"
    InvalidExportId(text~, reason~) =>
      "the export id \"\{text}\" is invalid: \{reason}"
    InvalidPreviewDigest(text~, reason~) =>
      "the preview digest \"\{text}\" is invalid: \{reason}"
    InvalidGitCommitId(text~, reason~) =>
      "the git commit id \"\{text}\" is invalid: \{reason}"
    InvalidSyncAttempts(value~, reason~) =>
      "the sync attempts value \{value} is invalid: \{reason}"
    InvalidReleaseFilter(text~, reason~) =>
      "the release filter \"\{text}\" is invalid: \{reason}"
    InvalidStreamKey(text~, reason~) =>
      "the stream key \"\{text}\" is invalid: \{reason}"
    InvalidStreamPosition(value~, reason~) =>
      "the stream position \{value} is invalid: \{reason}"
    InvalidStreamDigest(text~, reason~) =>
      "the stream digest \"\{text}\" is invalid: \{reason}"
    InvalidArchiveId(text~, reason~) =>
      "the archive id \"\{text}\" is invalid: \{reason}"
    InvalidRetentionHoldId(text~, reason~) =>
      "the retention hold id \"\{text}\" is invalid: \{reason}"
    InvalidRepairId(text~, reason~) =>
      "the repair id \"\{text}\" is invalid: \{reason}"
    EmptySelection(field~) => "\{field} must not be empty"
  }
}

///|
fn validate_ledger_fact_id(text : String, max_len : Int32) -> String? {
  let mut count = 0
  for c in text {
    if count == 0 {
      if !is_ascii_alnum(c) {
        return Some("must start with an ASCII letter or digit")
      }
    } else if !(is_live_run_id_char(c) || c == '.' || c == ':') {
      return Some(
        "may contain only ASCII letters, digits, '_', '-', '.', and ':'",
      )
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
fn validate_ledger_gate_name(text : String) -> String? {
  let mut count = 0
  for c in text {
    let lower_alnum = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
    if count == 0 {
      if !lower_alnum {
        return Some("must start with a lowercase ASCII letter or digit")
      }
    } else if !(lower_alnum || c == '-' || c == '_') {
      return Some(
        "may contain only lowercase ASCII letters, digits, '-' and '_'",
      )
    }
    count += 1
  }
  if count == 0 {
    return Some("must not be empty")
  }
  if count > 64 {
    return Some("must have at most 64 characters")
  }
  None
}

///|
fn validate_ledger_text(
  text : String,
  max_len : Int32,
  allow_newlines : Bool,
) -> String? {
  let trimmed = text.trim()
  if trimmed.is_empty() {
    return Some("must not be empty or blank")
  }
  let mut count = 0
  for c in text {
    let code = c.to_int()
    if code == 0x7f ||
      (code < 0x20 && !(allow_newlines && (c == '\n' || c == '\t'))) {
      return Some("must not contain control characters")
    }
    count += 1
  }
  if count > max_len {
    return Some("must have at most \{max_len} characters")
  }
  None
}

///|
fn validate_source_digest(text : String) -> String? {
  if text.has_prefix("sha256:") {
    let mut count = 0
    for c in text[7:] {
      let ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
      if !ok {
        return Some(
          "must contain only lowercase hexadecimal characters after 'sha256:'",
        )
      }
      count += 1
    }
    if count != 64 {
      return Some(
        "must have exactly 64 lowercase hex characters after 'sha256:'",
      )
    }
    return None
  }
  if text.has_prefix("fnv1a64:") {
    let rest = text[8:].to_owned()
    guard rest.find(":") is Some(colon) else {
      return Some("must have format 'fnv1a64:<16 lowercase hex>:<byte-length>'")
    }
    let hex = rest[:colon]
    let len_part = rest[colon + 1:]
    let mut hex_count = 0
    for c in hex {
      let ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
      if !ok {
        return Some(
          "must contain only lowercase hexadecimal characters in 'fnv1a64:' hash",
        )
      }
      hex_count += 1
    }
    if hex_count != 16 {
      return Some("must have exactly 16 lowercase hex characters in 'fnv1a64:'")
    }
    let mut len_count = 0
    for c in len_part {
      if !(c >= '0' && c <= '9') {
        return Some("byte length after 'fnv1a64:<hex>:' must be digits")
      }
      len_count += 1
    }
    if len_count == 0 || len_count > 12 {
      return Some("byte length after 'fnv1a64:<hex>:' must be 1..12 digits")
    }
    return None
  }
  Some(
    "must be 'fnv1a64:<16 lowercase hex>:<bytes>' or 'sha256:<64 lowercase hex>'",
  )
}

///|
/// Stable identifier of a workflow ledger discovery (`1..64` ASCII `[A-Za-z0-9_-]`,
/// starting with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct WireDiscoveryId {
  text : String
}

///|
/// Parses a `WireDiscoveryId`.
pub fn WireDiscoveryId::WireDiscoveryId(
  text : String,
) -> WireDiscoveryId raise WorkflowLedgerWireError {
  if validate_compact_id(text, 64) is Some(reason) {
    raise InvalidDiscoveryId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireDiscoveryId::to_string(self : WireDiscoveryId) -> String {
  self.text
}

///|
pub impl Show for WireDiscoveryId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireDiscoveryId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireDiscoveryId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireDiscoveryId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireDiscoveryId::WireDiscoveryId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Stable identifier of one recorded workflow ledger fact (`1..96` ASCII
/// `[A-Za-z0-9_.:-]`, starting with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct WireFactId {
  text : String
}

///|
/// Parses a `WireFactId`.
pub fn WireFactId::WireFactId(
  text : String,
) -> WireFactId raise WorkflowLedgerWireError {
  if validate_ledger_fact_id(text, 96) is Some(reason) {
    raise InvalidFactId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireFactId::to_string(self : WireFactId) -> String {
  self.text
}

///|
pub impl Show for WireFactId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireFactId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireFactId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireFactId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireFactId::WireFactId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Positive revision number (`>= 1`) of a workflow ledger intent revision.
#derive(Eq, Compare, Hash, Debug)
struct WireRevisionNumber {
  value : Int32
}

///|
/// Parses a `WireRevisionNumber` (`>= 1`).
pub fn WireRevisionNumber::WireRevisionNumber(
  value : Int32,
) -> WireRevisionNumber raise WorkflowLedgerWireError {
  guard value >= 1 else {
    raise InvalidRevisionNumber(value~, reason="must be at least 1")
  }
  { value, }
}

///|
pub fn WireRevisionNumber::to_int(self : WireRevisionNumber) -> Int32 {
  self.value
}

///|
pub impl Show for WireRevisionNumber with fn output(self, logger) {
  logger.write_string(self.value.to_string())
}

///|
pub impl ToJson for WireRevisionNumber with fn to_json(self) {
  @json.to_json(self.value)
}

///|
pub impl @json.FromJson for WireRevisionNumber with fn from_json(json, path) {
  let value : Int32 = @json.from_json(json, path~)
  WireRevisionNumber::WireRevisionNumber(value) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Producer reference naming the person, team, agent, or CI that recorded a
/// ledger fact (`1..128` characters, no whitespace or control characters).
#derive(Eq, Hash, Debug)
struct WireProducerRef {
  text : String
}

///|
/// Parses a `WireProducerRef`.
pub fn WireProducerRef::WireProducerRef(
  text : String,
) -> WireProducerRef raise WorkflowLedgerWireError {
  if validate_non_blank_token(text, 128) is Some(reason) {
    raise InvalidProducerRef(text~, reason~)
  }
  { text, }
}

///|
pub fn WireProducerRef::to_string(self : WireProducerRef) -> String {
  self.text
}

///|
pub impl Show for WireProducerRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireProducerRef with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireProducerRef with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireProducerRef with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireProducerRef::WireProducerRef(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Reference to the source document, note, or URI backing a discovery or
/// revision (`1..256` non-blank characters, no control characters).
#derive(Eq, Hash, Debug)
struct WireSourceRef {
  text : String
}

///|
/// Parses a `WireSourceRef`.
pub fn WireSourceRef::WireSourceRef(
  text : String,
) -> WireSourceRef raise WorkflowLedgerWireError {
  if validate_ledger_text(text, 256, false) is Some(reason) {
    raise InvalidSourceRef(text~, reason~)
  }
  { text: text.trim().to_owned(), }
}

///|
pub fn WireSourceRef::to_string(self : WireSourceRef) -> String {
  self.text
}

///|
pub impl Show for WireSourceRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireSourceRef with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireSourceRef with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireSourceRef with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireSourceRef::WireSourceRef(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Exact-byte source digest (`fnv1a64:<16 lowercase hex>:<bytes>` or
/// `sha256:<64 lowercase hex>`).
#derive(Eq, Hash, Debug)
struct WireSourceDigest {
  text : String
}

///|
/// Parses a `WireSourceDigest`.
pub fn WireSourceDigest::WireSourceDigest(
  text : String,
) -> WireSourceDigest raise WorkflowLedgerWireError {
  if validate_source_digest(text) is Some(reason) {
    raise InvalidSourceDigest(text~, reason~)
  }
  { text, }
}

///|
pub fn WireSourceDigest::to_string(self : WireSourceDigest) -> String {
  self.text
}

///|
pub impl Show for WireSourceDigest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireSourceDigest with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireSourceDigest with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireSourceDigest with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireSourceDigest::WireSourceDigest(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Reference to gate evidence recorded with an intent handoff (`1..256`
/// non-blank characters, no control characters).
#derive(Eq, Hash, Debug)
struct WireEvidenceRef {
  text : String
}

///|
/// Parses a `WireEvidenceRef`.
pub fn WireEvidenceRef::WireEvidenceRef(
  text : String,
) -> WireEvidenceRef raise WorkflowLedgerWireError {
  if validate_ledger_text(text, 256, false) is Some(reason) {
    raise InvalidEvidenceRef(text~, reason~)
  }
  { text: text.trim().to_owned(), }
}

///|
pub fn WireEvidenceRef::to_string(self : WireEvidenceRef) -> String {
  self.text
}

///|
pub impl Show for WireEvidenceRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireEvidenceRef with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireEvidenceRef with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireEvidenceRef with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireEvidenceRef::WireEvidenceRef(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Workflow gate identifier (`1..64` lowercase ASCII `[a-z0-9_-]`, starting
/// with `[a-z0-9]`).
#derive(Eq, Hash, Debug)
struct WireGateName {
  text : String
}

///|
/// Parses a `WireGateName`.
pub fn WireGateName::WireGateName(
  text : String,
) -> WireGateName raise WorkflowLedgerWireError {
  if validate_ledger_gate_name(text) is Some(reason) {
    raise InvalidGateName(text~, reason~)
  }
  { text, }
}

///|
pub fn WireGateName::to_string(self : WireGateName) -> String {
  self.text
}

///|
pub impl Show for WireGateName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireGateName with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireGateName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireGateName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireGateName::WireGateName(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Non-blank human title of a discovery (`1..160` characters, no control chars).
#derive(Eq, Hash, Debug)
struct WireDiscoveryTitle {
  text : String
}

///|
/// Parses a `WireDiscoveryTitle`.
pub fn WireDiscoveryTitle::WireDiscoveryTitle(
  text : String,
) -> WireDiscoveryTitle raise WorkflowLedgerWireError {
  if validate_ledger_text(text, 160, false) is Some(reason) {
    raise InvalidDiscoveryTitle(text~, reason~)
  }
  { text: text.trim().to_owned(), }
}

///|
pub fn WireDiscoveryTitle::to_string(self : WireDiscoveryTitle) -> String {
  self.text
}

///|
pub impl Show for WireDiscoveryTitle with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireDiscoveryTitle with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireDiscoveryTitle with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireDiscoveryTitle::WireDiscoveryTitle(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Non-blank approved rationale (`1..1024` characters).
#derive(Eq, Hash, Debug)
struct WireRationale {
  text : String
}

///|
/// Parses a `WireRationale`.
pub fn WireRationale::WireRationale(
  text : String,
) -> WireRationale raise WorkflowLedgerWireError {
  if validate_ledger_text(text, 1024, true) is Some(reason) {
    raise InvalidRationale(text~, reason~)
  }
  { text: text.trim().to_owned(), }
}

///|
pub fn WireRationale::to_string(self : WireRationale) -> String {
  self.text
}

///|
pub impl Show for WireRationale with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireRationale with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireRationale with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireRationale::WireRationale(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Portable intent URI wire wrapper (`mc-intent:...`, `1..4096` non-blank chars).
#derive(Eq, Hash, Debug)
struct WirePortableIntentUri {
  text : String
}

///|
/// Parses a `WirePortableIntentUri`.
pub fn WirePortableIntentUri::WirePortableIntentUri(
  text : String,
) -> WirePortableIntentUri raise WorkflowLedgerWireError {
  if !text.has_prefix("mc-intent:") {
    raise InvalidPortableIntentUri(text~, reason="must start with 'mc-intent:'")
  }
  if validate_non_blank_token(text, 4096) is Some(reason) {
    raise InvalidPortableIntentUri(text~, reason~)
  }
  { text, }
}

///|
pub fn WirePortableIntentUri::to_string(self : WirePortableIntentUri) -> String {
  self.text
}

///|
pub impl Show for WirePortableIntentUri with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WirePortableIntentUri with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WirePortableIntentUri with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WirePortableIntentUri::WirePortableIntentUri(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Readiness status of an intent revision recorded in the workflow ledger.
#derive(Eq, Debug)
pub(all) enum WireRevisionStatus {
  Draft
  Ready
}

///|
pub fn WireRevisionStatus::label(self : WireRevisionStatus) -> String {
  match self {
    Draft => "Draft"
    Ready => "Ready"
  }
}

///|
pub impl ToJson for WireRevisionStatus with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireRevisionStatus with fn from_json(json, path) {
  case_of_name(json, path, [Draft, Ready], WireRevisionStatus::label)
}

///|
/// Lifecycle state of a workflow ledger discovery.
#derive(Eq, Debug)
pub(all) enum WireDiscoveryLifecycle {
  Active
  Deferred(
    rationale~ : WireRationale,
    producer~ : WireProducerRef,
    deferred_at~ : UnixMillis,
  )
  Withdrawn(
    rationale~ : WireRationale,
    producer~ : WireProducerRef,
    withdrawn_at~ : UnixMillis,
  )
}

///|
pub fn WireDiscoveryLifecycle::label(self : WireDiscoveryLifecycle) -> String {
  match self {
    Active => "Active"
    Deferred(..) => "Deferred"
    Withdrawn(..) => "Withdrawn"
  }
}

///|
pub impl ToJson for WireDiscoveryLifecycle with fn to_json(self) {
  match self {
    Active => Json::string("Active")
    Deferred(rationale~, producer~, deferred_at~) =>
      union_variant(
        "Deferred",
        Json::object({
          "rationale": rationale.to_json(),
          "producer": producer.to_json(),
          "deferred_at": deferred_at.to_json(),
        }),
      )
    Withdrawn(rationale~, producer~, withdrawn_at~) =>
      union_variant(
        "Withdrawn",
        Json::object({
          "rationale": rationale.to_json(),
          "producer": producer.to_json(),
          "withdrawn_at": withdrawn_at.to_json(),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireDiscoveryLifecycle with fn from_json(json, path) {
  match json {
    String("Active") => Active
    String(other) => raise path.error("\"\{other}\" is not Active")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Deferred" =>
          Deferred(
            rationale=required_field(payload, inner, "rationale"),
            producer=required_field(payload, inner, "producer"),
            deferred_at=required_field(payload, inner, "deferred_at"),
          )
        "Withdrawn" =>
          Withdrawn(
            rationale=required_field(payload, inner, "rationale"),
            producer=required_field(payload, inner, "producer"),
            withdrawn_at=required_field(payload, inner, "withdrawn_at"),
          )
        other => raise inner.error("\"\{other}\" is not Deferred or Withdrawn")
      }
    }
    _ => raise path.error("expected a WireDiscoveryLifecycle string or object")
  }
}

///|
/// Publication visibility state reported alongside workflow ledger queries.
#derive(Eq, Debug)
pub(all) enum WirePublicationState {
  LocalOnly
  Pending
  Published
  Conflict
}

///|
pub fn WirePublicationState::label(self : WirePublicationState) -> String {
  match self {
    LocalOnly => "LocalOnly"
    Pending => "Pending"
    Published => "Published"
    Conflict => "Conflict"
  }
}

///|
pub impl ToJson for WirePublicationState with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WirePublicationState with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [LocalOnly, Pending, Published, Conflict],
    WirePublicationState::label,
  )
}

///|
/// Source freshness metadata attached to every workflow ledger read.
#derive(Eq, Debug)
pub(all) struct WireLedgerFreshness {
  local_sequence : Int64
  journal_configured : Bool
  publication_state : WirePublicationState
  verified_at : UnixMillis
}

///|
pub impl ToJson for WireLedgerFreshness with fn to_json(self) {
  Json::object({
    "local_sequence": @json.to_json(self.local_sequence),
    "journal_configured": Json::boolean(self.journal_configured),
    "publication_state": self.publication_state.to_json(),
    "verified_at": self.verified_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLedgerFreshness with fn from_json(json, path) {
  let local_sequence : Int64 = required_field(json, path, "local_sequence")
  guard local_sequence >= 0L else {
    raise path
      .add_key("local_sequence")
      .error("local_sequence must be non-negative")
  }
  {
    local_sequence,
    journal_configured: required_field(json, path, "journal_configured"),
    publication_state: required_field(json, path, "publication_state"),
    verified_at: required_field(json, path, "verified_at"),
  }
}

///|
/// Wire DTO of one recorded Ready intent handoff bound to an exact revision,
/// source digest, workflow digest, and verified gate evidence.
#derive(Eq, Debug)
pub(all) struct WireIntentHandoff {
  workspace : WorkspaceRef?
  fact_id : WireFactId
  revision : WireRevisionNumber
  intent_uri : WirePortableIntentUri
  source_digest : WireSourceDigest
  workflow : WireWorkflowName
  workflow_digest : WorkflowDigest
  gate : WireGateName
  evidence_refs : ReadOnlyArray[WireEvidenceRef]
  producer : WireProducerRef
  rationale : WireRationale
  recorded_at : UnixMillis
}

///|
pub impl ToJson for WireIntentHandoff with fn to_json(self) {
  Json::object({
    "workspace": match self.workspace {
      Some(w) => w.to_json()
      None => Json::null()
    },
    "fact_id": self.fact_id.to_json(),
    "revision": self.revision.to_json(),
    "intent_uri": self.intent_uri.to_json(),
    "source_digest": self.source_digest.to_json(),
    "workflow": self.workflow.to_json(),
    "workflow_digest": self.workflow_digest.to_json(),
    "gate": self.gate.to_json(),
    "evidence_refs": Json::array(
      self.evidence_refs.iter().map(e => e.to_json()).collect(),
    ),
    "producer": self.producer.to_json(),
    "rationale": self.rationale.to_json(),
    "recorded_at": self.recorded_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireIntentHandoff with fn from_json(json, path) {
  let evidence_arr : Array[WireEvidenceRef] = required_field(
    json, path, "evidence_refs",
  )
  {
    workspace: optional_field(json, path, "workspace"),
    fact_id: required_field(json, path, "fact_id"),
    revision: required_field(json, path, "revision"),
    intent_uri: required_field(json, path, "intent_uri"),
    source_digest: required_field(json, path, "source_digest"),
    workflow: required_field(json, path, "workflow"),
    workflow_digest: required_field(json, path, "workflow_digest"),
    gate: required_field(json, path, "gate"),
    evidence_refs: ReadOnlyArray::from_array(evidence_arr),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
    recorded_at: required_field(json, path, "recorded_at"),
  }
}

///|
/// Wire DTO of one addressable intent revision inside a discovery's history.
#derive(Eq, Debug)
pub(all) struct WireLedgerRevision {
  fact_id : WireFactId
  revision : WireRevisionNumber
  supersedes : WireRevisionNumber?
  intent_uri : WirePortableIntentUri?
  source_ref : WireSourceRef
  source_digest : WireSourceDigest
  status : WireRevisionStatus
  producer : WireProducerRef
  rationale : WireRationale
  recorded_at : UnixMillis
  handoff : WireIntentHandoff?
}

///|
pub impl ToJson for WireLedgerRevision with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("fact_id", self.fact_id.to_json()),
    ("revision", self.revision.to_json()),
    ("source_ref", self.source_ref.to_json()),
    ("source_digest", self.source_digest.to_json()),
    ("status", self.status.to_json()),
    ("producer", self.producer.to_json()),
    ("rationale", self.rationale.to_json()),
    ("recorded_at", self.recorded_at.to_json()),
  ])
  if self.supersedes is Some(prev) {
    obj["supersedes"] = prev.to_json()
  }
  if self.intent_uri is Some(uri) {
    obj["intent_uri"] = uri.to_json()
  }
  if self.handoff is Some(h) {
    obj["handoff"] = h.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireLedgerRevision with fn from_json(json, path) {
  {
    fact_id: required_field(json, path, "fact_id"),
    revision: required_field(json, path, "revision"),
    supersedes: optional_field(json, path, "supersedes"),
    intent_uri: optional_field(json, path, "intent_uri"),
    source_ref: required_field(json, path, "source_ref"),
    source_digest: required_field(json, path, "source_digest"),
    status: required_field(json, path, "status"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
    recorded_at: required_field(json, path, "recorded_at"),
    handoff: optional_field(json, path, "handoff"),
  }
}

///|
/// Category of one chronological decision fact in a discovery's ledger stream.
#derive(Eq, Debug)
pub(all) enum WireLedgerDecisionKind {
  DiscoveryRecorded
  RevisionRecorded
  DiscoveryDeferred
  DiscoveryWithdrawn
  IntentHandoffRecorded
}

///|
pub fn WireLedgerDecisionKind::label(self : WireLedgerDecisionKind) -> String {
  match self {
    DiscoveryRecorded => "DiscoveryRecorded"
    RevisionRecorded => "RevisionRecorded"
    DiscoveryDeferred => "DiscoveryDeferred"
    DiscoveryWithdrawn => "DiscoveryWithdrawn"
    IntentHandoffRecorded => "IntentHandoffRecorded"
  }
}

///|
pub impl ToJson for WireLedgerDecisionKind with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireLedgerDecisionKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      DiscoveryRecorded,
      RevisionRecorded,
      DiscoveryDeferred,
      DiscoveryWithdrawn,
      IntentHandoffRecorded,
    ],
    WireLedgerDecisionKind::label,
  )
}

///|
/// One chronological decision fact in a discovery's audit trail.
#derive(Eq, Debug)
pub(all) struct WireLedgerDecision {
  sequence : Int64
  fact_id : WireFactId
  decision : WireLedgerDecisionKind
  revision : WireRevisionNumber?
  producer : WireProducerRef
  rationale : WireRationale
  source_ref : WireSourceRef?
  recorded_at : UnixMillis
}

///|
pub impl ToJson for WireLedgerDecision with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("sequence", @json.to_json(self.sequence)),
    ("fact_id", self.fact_id.to_json()),
    ("decision", self.decision.to_json()),
    ("producer", self.producer.to_json()),
    ("rationale", self.rationale.to_json()),
    ("recorded_at", self.recorded_at.to_json()),
  ])
  if self.revision is Some(rev) {
    obj["revision"] = rev.to_json()
  }
  if self.source_ref is Some(src) {
    obj["source_ref"] = src.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireLedgerDecision with fn from_json(json, path) {
  let sequence : Int64 = required_field(json, path, "sequence")
  guard sequence >= 1L else {
    raise path.add_key("sequence").error("sequence must be at least 1")
  }
  {
    sequence,
    fact_id: required_field(json, path, "fact_id"),
    decision: required_field(json, path, "decision"),
    revision: optional_field(json, path, "revision"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
    source_ref: optional_field(json, path, "source_ref"),
    recorded_at: required_field(json, path, "recorded_at"),
  }
}

///|
/// Summary projection of one workflow ledger discovery for `ledger list`.
#derive(Eq, Debug)
pub(all) struct WireLedgerDiscoverySummary {
  project : ProjectId
  discovery_id : WireDiscoveryId
  title : WireDiscoveryTitle
  lifecycle : WireDiscoveryLifecycle
  current_revision : WireRevisionNumber?
  latest_handoff_revision : WireRevisionNumber?
  revision_count : Int32
  handoff_count : Int32
  freshness : WireLedgerFreshness
  created_at : UnixMillis
  updated_at : UnixMillis
}

///|
pub impl ToJson for WireLedgerDiscoverySummary with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("discovery_id", self.discovery_id.to_json()),
    ("title", self.title.to_json()),
    ("lifecycle", self.lifecycle.to_json()),
    ("revision_count", @json.to_json(self.revision_count)),
    ("handoff_count", @json.to_json(self.handoff_count)),
    ("freshness", self.freshness.to_json()),
    ("created_at", self.created_at.to_json()),
    ("updated_at", self.updated_at.to_json()),
  ])
  if self.current_revision is Some(rev) {
    obj["current_revision"] = rev.to_json()
  }
  if self.latest_handoff_revision is Some(hrev) {
    obj["latest_handoff_revision"] = hrev.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireLedgerDiscoverySummary with fn from_json(
  json,
  path,
) {
  let revision_count : Int32 = required_field(json, path, "revision_count")
  guard revision_count >= 0 else {
    raise path
      .add_key("revision_count")
      .error("revision_count must be non-negative")
  }
  let handoff_count : Int32 = required_field(json, path, "handoff_count")
  guard handoff_count >= 0 else {
    raise path
      .add_key("handoff_count")
      .error("handoff_count must be non-negative")
  }
  {
    project: required_field(json, path, "project"),
    discovery_id: required_field(json, path, "discovery_id"),
    title: required_field(json, path, "title"),
    lifecycle: required_field(json, path, "lifecycle"),
    current_revision: optional_field(json, path, "current_revision"),
    latest_handoff_revision: optional_field(
      json, path, "latest_handoff_revision",
    ),
    revision_count,
    handoff_count,
    freshness: required_field(json, path, "freshness"),
    created_at: required_field(json, path, "created_at"),
    updated_at: required_field(json, path, "updated_at"),
  }
}

///|
/// Detailed projection of one workflow ledger discovery for `ledger show` and
/// mutation replies.
#derive(Eq, Debug)
pub(all) struct WireLedgerDiscoveryDetail {
  project : ProjectId
  discovery_id : WireDiscoveryId
  title : WireDiscoveryTitle
  producer : WireProducerRef
  source_ref : WireSourceRef
  rationale : WireRationale
  lifecycle : WireDiscoveryLifecycle
  revisions : ReadOnlyArray[WireLedgerRevision]
  handoffs : ReadOnlyArray[WireIntentHandoff]
  decisions : ReadOnlyArray[WireLedgerDecision]
  freshness : WireLedgerFreshness
  created_at : UnixMillis
  updated_at : UnixMillis
}

///|
pub impl ToJson for WireLedgerDiscoveryDetail with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "discovery_id": self.discovery_id.to_json(),
    "title": self.title.to_json(),
    "producer": self.producer.to_json(),
    "source_ref": self.source_ref.to_json(),
    "rationale": self.rationale.to_json(),
    "lifecycle": self.lifecycle.to_json(),
    "revisions": Json::array(
      self.revisions.iter().map(r => r.to_json()).collect(),
    ),
    "handoffs": Json::array(
      self.handoffs.iter().map(h => h.to_json()).collect(),
    ),
    "decisions": Json::array(
      self.decisions.iter().map(d => d.to_json()).collect(),
    ),
    "freshness": self.freshness.to_json(),
    "created_at": self.created_at.to_json(),
    "updated_at": self.updated_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLedgerDiscoveryDetail with fn from_json(
  json,
  path,
) {
  let revisions : Array[WireLedgerRevision] = required_field(
    json, path, "revisions",
  )
  let handoffs : Array[WireIntentHandoff] = required_field(
    json, path, "handoffs",
  )
  let decisions : Array[WireLedgerDecision] = required_field(
    json, path, "decisions",
  )
  {
    project: required_field(json, path, "project"),
    discovery_id: required_field(json, path, "discovery_id"),
    title: required_field(json, path, "title"),
    producer: required_field(json, path, "producer"),
    source_ref: required_field(json, path, "source_ref"),
    rationale: required_field(json, path, "rationale"),
    lifecycle: required_field(json, path, "lifecycle"),
    revisions: ReadOnlyArray::from_array(revisions),
    handoffs: ReadOnlyArray::from_array(handoffs),
    decisions: ReadOnlyArray::from_array(decisions),
    freshness: required_field(json, path, "freshness"),
    created_at: required_field(json, path, "created_at"),
    updated_at: required_field(json, path, "updated_at"),
  }
}

///|
/// Typed refusal code returned by workflow ledger RPC commands.
#derive(Eq, Debug)
pub(all) enum WireLedgerRefusalCode {
  DiscoveryAlreadyExists
  DiscoveryNotFound
  DiscoveryNotActive
  RevisionNotFound
  StaleRevision
  StaleSourceDigest
  IntentNotReady
  GateNotSatisfied
  MissingGateEvidence
  HandoffAlreadyRecorded
  CrossProjectBoundary
  EffortAlreadyExists
  LinkAlreadyExists
  LinkNotFound
  LinkAlreadyRemoved
  FactNotFound
  JournalNotConfigured
  AdapterUnavailable
  SelectionDigestMismatch
  PermissionScopeMismatch
  PublicationConflict
  HistoryReplaced
  JournalLimitExceeded
  RetentionPolicyMissing
  RetentionBlocked
  ArchiveNotFound
  ArchiveAlreadyExists
  HoldAlreadyActive
  HoldNotFound
  UnrecoverableInput
  TrialRebuildDiverged
  InvalidInput
  WorkspaceUnavailable
  StorageFailure
}

///|
pub fn WireLedgerRefusalCode::label(self : WireLedgerRefusalCode) -> String {
  match self {
    DiscoveryAlreadyExists => "DiscoveryAlreadyExists"
    DiscoveryNotFound => "DiscoveryNotFound"
    DiscoveryNotActive => "DiscoveryNotActive"
    RevisionNotFound => "RevisionNotFound"
    StaleRevision => "StaleRevision"
    StaleSourceDigest => "StaleSourceDigest"
    IntentNotReady => "IntentNotReady"
    GateNotSatisfied => "GateNotSatisfied"
    MissingGateEvidence => "MissingGateEvidence"
    HandoffAlreadyRecorded => "HandoffAlreadyRecorded"
    CrossProjectBoundary => "CrossProjectBoundary"
    EffortAlreadyExists => "EffortAlreadyExists"
    LinkAlreadyExists => "LinkAlreadyExists"
    LinkNotFound => "LinkNotFound"
    LinkAlreadyRemoved => "LinkAlreadyRemoved"
    FactNotFound => "FactNotFound"
    JournalNotConfigured => "JournalNotConfigured"
    AdapterUnavailable => "AdapterUnavailable"
    SelectionDigestMismatch => "SelectionDigestMismatch"
    PermissionScopeMismatch => "PermissionScopeMismatch"
    PublicationConflict => "PublicationConflict"
    HistoryReplaced => "HistoryReplaced"
    JournalLimitExceeded => "JournalLimitExceeded"
    RetentionPolicyMissing => "RetentionPolicyMissing"
    RetentionBlocked => "RetentionBlocked"
    ArchiveNotFound => "ArchiveNotFound"
    ArchiveAlreadyExists => "ArchiveAlreadyExists"
    HoldAlreadyActive => "HoldAlreadyActive"
    HoldNotFound => "HoldNotFound"
    UnrecoverableInput => "UnrecoverableInput"
    TrialRebuildDiverged => "TrialRebuildDiverged"
    InvalidInput => "InvalidInput"
    WorkspaceUnavailable => "WorkspaceUnavailable"
    StorageFailure => "StorageFailure"
  }
}

///|
pub impl ToJson for WireLedgerRefusalCode with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireLedgerRefusalCode with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      DiscoveryAlreadyExists,
      DiscoveryNotFound,
      DiscoveryNotActive,
      RevisionNotFound,
      StaleRevision,
      StaleSourceDigest,
      IntentNotReady,
      GateNotSatisfied,
      MissingGateEvidence,
      HandoffAlreadyRecorded,
      CrossProjectBoundary,
      EffortAlreadyExists,
      LinkAlreadyExists,
      LinkNotFound,
      LinkAlreadyRemoved,
      FactNotFound,
      JournalNotConfigured,
      AdapterUnavailable,
      SelectionDigestMismatch,
      PermissionScopeMismatch,
      PublicationConflict,
      HistoryReplaced,
      JournalLimitExceeded,
      RetentionPolicyMissing,
      RetentionBlocked,
      ArchiveNotFound,
      ArchiveAlreadyExists,
      HoldAlreadyActive,
      HoldNotFound,
      UnrecoverableInput,
      TrialRebuildDiverged,
      InvalidInput,
      WorkspaceUnavailable,
      StorageFailure,
    ],
    WireLedgerRefusalCode::label,
  )
}

///|
/// Request to record a new discovery in a project's private workflow ledger.
#derive(Eq, Debug)
pub(all) struct RecordLedgerDiscoveryRequest {
  project : ProjectId
  discovery_id : WireDiscoveryId
  title : WireDiscoveryTitle
  producer : WireProducerRef
  source_ref : WireSourceRef
  rationale : WireRationale
}

///|
pub impl ToJson for RecordLedgerDiscoveryRequest with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "discovery_id": self.discovery_id.to_json(),
    "title": self.title.to_json(),
    "producer": self.producer.to_json(),
    "source_ref": self.source_ref.to_json(),
    "rationale": self.rationale.to_json(),
  })
}

///|
pub impl @json.FromJson for RecordLedgerDiscoveryRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    discovery_id: required_field(json, path, "discovery_id"),
    title: required_field(json, path, "title"),
    producer: required_field(json, path, "producer"),
    source_ref: required_field(json, path, "source_ref"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to record a new intent revision for an existing discovery.
/// When `source_digest` is omitted, the server reads `source_ref` from the
/// resolved workspace (or `workspace`) to compute the live exact-byte digest,
/// portable intent URI, and readiness status.
#derive(Eq, Debug)
pub(all) struct RecordLedgerRevisionRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  discovery_id : WireDiscoveryId
  source_ref : WireSourceRef
  source_digest : WireSourceDigest?
  intent_uri : WirePortableIntentUri?
  status : WireRevisionStatus?
  producer : WireProducerRef
  rationale : WireRationale
}

///|
pub impl ToJson for RecordLedgerRevisionRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("discovery_id", self.discovery_id.to_json()),
    ("source_ref", self.source_ref.to_json()),
    ("producer", self.producer.to_json()),
    ("rationale", self.rationale.to_json()),
  ])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  if self.source_digest is Some(d) {
    obj["source_digest"] = d.to_json()
  }
  if self.intent_uri is Some(uri) {
    obj["intent_uri"] = uri.to_json()
  }
  if self.status is Some(st) {
    obj["status"] = st.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RecordLedgerRevisionRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    discovery_id: required_field(json, path, "discovery_id"),
    source_ref: required_field(json, path, "source_ref"),
    source_digest: optional_field(json, path, "source_digest"),
    intent_uri: optional_field(json, path, "intent_uri"),
    status: optional_field(json, path, "status"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to defer or withdraw a discovery with a rationale.
#derive(Eq, Debug)
pub(all) struct DispositionLedgerDiscoveryRequest {
  project : ProjectId
  discovery_id : WireDiscoveryId
  producer : WireProducerRef
  rationale : WireRationale
}

///|
pub impl ToJson for DispositionLedgerDiscoveryRequest with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "discovery_id": self.discovery_id.to_json(),
    "producer": self.producer.to_json(),
    "rationale": self.rationale.to_json(),
  })
}

///|
pub impl @json.FromJson for DispositionLedgerDiscoveryRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    discovery_id: required_field(json, path, "discovery_id"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to offer a Ready intent revision for delivery. The server rechecks
/// the live workspace document digest, Ready status, effective workflow digest,
/// and active workflow ready gate before recording the handoff.
#derive(Eq, Debug)
pub(all) struct RecordLedgerHandoffRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  discovery_id : WireDiscoveryId
  revision : WireRevisionNumber
  expected_source_digest : WireSourceDigest?
  evidence_refs : ReadOnlyArray[WireEvidenceRef]
  producer : WireProducerRef
  rationale : WireRationale
}

///|
pub impl ToJson for RecordLedgerHandoffRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("discovery_id", self.discovery_id.to_json()),
    ("revision", self.revision.to_json()),
    (
      "evidence_refs",
      Json::array(self.evidence_refs.iter().map(e => e.to_json()).collect()),
    ),
    ("producer", self.producer.to_json()),
    ("rationale", self.rationale.to_json()),
  ])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  if self.expected_source_digest is Some(d) {
    obj["expected_source_digest"] = d.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RecordLedgerHandoffRequest with fn from_json(
  json,
  path,
) {
  let evidence_arr : Array[WireEvidenceRef] = required_field(
    json, path, "evidence_refs",
  )
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    discovery_id: required_field(json, path, "discovery_id"),
    revision: required_field(json, path, "revision"),
    expected_source_digest: optional_field(json, path, "expected_source_digest"),
    evidence_refs: ReadOnlyArray::from_array(evidence_arr),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to inspect one discovery and its revisions, decisions, and handoffs.
#derive(Eq, Debug)
pub(all) struct ShowLedgerDiscoveryRequest {
  project : ProjectId
  discovery_id : WireDiscoveryId
}

///|
pub impl ToJson for ShowLedgerDiscoveryRequest with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "discovery_id": self.discovery_id.to_json(),
  })
}

///|
pub impl @json.FromJson for ShowLedgerDiscoveryRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    discovery_id: required_field(json, path, "discovery_id"),
  }
}

///|
/// Reply from single-discovery workflow ledger commands.
#derive(Eq, Debug)
pub(all) enum LedgerDiscoveryReply {
  Ready(detail~ : WireLedgerDiscoveryDetail)
  NotFound(discovery_id~ : WireDiscoveryId)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerDiscoveryReply with fn to_json(self) {
  match self {
    Ready(detail~) =>
      union_variant("Ready", Json::object({ "detail": detail.to_json() }))
    NotFound(discovery_id~) =>
      union_variant(
        "NotFound",
        Json::object({ "discovery_id": discovery_id.to_json() }),
      )
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerDiscoveryReply with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => Ready(detail=required_field(payload, inner, "detail"))
    "NotFound" =>
      NotFound(discovery_id=required_field(payload, inner, "discovery_id"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other =>
      raise inner.error("\"\{other}\" is not Ready, NotFound, or Refused")
  }
}

///|
/// Reply from `list_ledger_discoveries`.
#derive(Eq, Debug)
pub(all) enum ListLedgerDiscoveriesReply {
  Ready(
    project~ : ProjectId,
    discoveries~ : ReadOnlyArray[WireLedgerDiscoverySummary],
    freshness~ : WireLedgerFreshness,
  )
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for ListLedgerDiscoveriesReply with fn to_json(self) {
  match self {
    Ready(project~, discoveries~, freshness~) =>
      union_variant(
        "Ready",
        Json::object({
          "project": project.to_json(),
          "discoveries": Json::array(
            discoveries.iter().map(d => d.to_json()).collect(),
          ),
          "freshness": freshness.to_json(),
        }),
      )
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for ListLedgerDiscoveriesReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => {
      let discoveries : Array[WireLedgerDiscoverySummary] = required_field(
        payload, inner, "discoveries",
      )
      Ready(
        project=required_field(payload, inner, "project"),
        discoveries=ReadOnlyArray::from_array(discoveries),
        freshness=required_field(payload, inner, "freshness"),
      )
    }
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Records a new discovery in the private workflow ledger.
pub let record_ledger_discovery : @proton_contract.Command[
  RecordLedgerDiscoveryRequest,
  LedgerDiscoveryReply,
] = @proton_contract.command("record_ledger_discovery")

///|
/// Records a new intent revision linked to its preceding revision.
pub let record_ledger_revision : @proton_contract.Command[
  RecordLedgerRevisionRequest,
  LedgerDiscoveryReply,
] = @proton_contract.command("record_ledger_revision")

///|
/// Records deferral of a workflow ledger discovery with a rationale.
pub let defer_ledger_discovery : @proton_contract.Command[
  DispositionLedgerDiscoveryRequest,
  LedgerDiscoveryReply,
] = @proton_contract.command("defer_ledger_discovery")

///|
/// Records withdrawal of a workflow ledger discovery with a rationale.
pub let withdraw_ledger_discovery : @proton_contract.Command[
  DispositionLedgerDiscoveryRequest,
  LedgerDiscoveryReply,
] = @proton_contract.command("withdraw_ledger_discovery")

///|
/// Records a verified Ready intent handoff bound to exact source and workflow
/// digests and satisfied gate evidence.
pub let record_ledger_handoff : @proton_contract.Command[
  RecordLedgerHandoffRequest,
  LedgerDiscoveryReply,
] = @proton_contract.command("record_ledger_handoff")

///|
/// Reads one workflow ledger discovery, its revisions, decisions, handoffs,
/// and source freshness without implicit publication.
pub let show_ledger_discovery : @proton_contract.Command[
  ShowLedgerDiscoveryRequest,
  LedgerDiscoveryReply,
] = @proton_contract.command("show_ledger_discovery")

///|
/// Lists workflow ledger discoveries for a project with source freshness and
/// no implicit publication.
pub let list_ledger_discoveries : @proton_contract.Command[
  ProjectId,
  ListLedgerDiscoveriesReply,
] = @proton_contract.command("list_ledger_discoveries")

///|
pub extend WireDiscoveryId with ToJson::{to_json}

///|
pub extend WireFactId with ToJson::{to_json}

///|
pub extend WireRevisionNumber with ToJson::{to_json}

///|
pub extend WireProducerRef with ToJson::{to_json}

///|
pub extend WireSourceRef with ToJson::{to_json}

///|
pub extend WireSourceDigest with ToJson::{to_json}

///|
pub extend WireEvidenceRef with ToJson::{to_json}

///|
pub extend WireGateName with ToJson::{to_json}

///|
pub extend WireDiscoveryTitle with ToJson::{to_json}

///|
pub extend WireRationale with ToJson::{to_json}

///|
pub extend WirePortableIntentUri with ToJson::{to_json}

///|
pub extend WireRevisionStatus with ToJson::{to_json}

///|
pub extend WireDiscoveryLifecycle with ToJson::{to_json}

///|
pub extend WirePublicationState with ToJson::{to_json}

///|
pub extend WireLedgerFreshness with ToJson::{to_json}

///|
pub extend WireIntentHandoff with ToJson::{to_json}

///|
pub extend WireLedgerRevision with ToJson::{to_json}

///|
pub extend WireLedgerDecisionKind with ToJson::{to_json}

///|
pub extend WireLedgerDecision with ToJson::{to_json}

///|
pub extend WireLedgerDiscoverySummary with ToJson::{to_json}

///|
pub extend WireLedgerDiscoveryDetail with ToJson::{to_json}

///|
pub extend WireLedgerRefusalCode with ToJson::{to_json}

///|
pub extend RecordLedgerDiscoveryRequest with ToJson::{to_json}

///|
pub extend RecordLedgerRevisionRequest with ToJson::{to_json}

///|
pub extend DispositionLedgerDiscoveryRequest with ToJson::{to_json}

///|
pub extend RecordLedgerHandoffRequest with ToJson::{to_json}

///|
pub extend ShowLedgerDiscoveryRequest with ToJson::{to_json}

///|
pub extend LedgerDiscoveryReply with ToJson::{to_json}

///|
/// Stable identifier of one ledger repair (`1..64` ASCII `[A-Za-z0-9_-]`,
/// starting with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct WireRepairId {
  text : String
}

///|
/// Parses a `WireRepairId`.
pub fn WireRepairId::WireRepairId(
  text : String,
) -> WireRepairId raise WorkflowLedgerWireError {
  if validate_compact_id(text, 64) is Some(reason) {
    raise InvalidRepairId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireRepairId::to_string(self : WireRepairId) -> String {
  self.text
}

///|
pub impl Show for WireRepairId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireRepairId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireRepairId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireRepairId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireRepairId::WireRepairId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
pub extend WireRepairId with ToJson::{to_json}

///|
pub extend ListLedgerDiscoveriesReply with ToJson::{to_json}
