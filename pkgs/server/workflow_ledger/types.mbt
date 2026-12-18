// Pure four-target domain types and smart constructors for the workflow ledger
// (`add-workflow-ledger` Group 1: discovery, intent revision, deferral,
// withdrawal, and verified Ready intent handoff).
//
// Core domain types carry no wire or persistence serialization concerns; JSON
// event codecs and wire DTO mappers live in `codec.mbt`.

///|
/// Raised when constructing a workflow ledger domain value violates a rule.
#derive(Eq, Debug)
pub(all) suberror WorkflowLedgerError {
  InvalidDiscoveryId(input~ : String, rule~ : String)
  InvalidFactId(input~ : String, rule~ : String)
  InvalidRevisionNumber(input~ : Int32, rule~ : String)
  InvalidProducerRef(input~ : String, rule~ : String)
  InvalidSourceRef(input~ : String, rule~ : String)
  InvalidSourceDigest(input~ : String, rule~ : String)
  InvalidEvidenceRef(input~ : String, rule~ : String)
  InvalidGateName(input~ : String, rule~ : String)
  InvalidDiscoveryTitle(input~ : String, rule~ : String)
  InvalidRationale(input~ : String, rule~ : String)
  InvalidSequence(input~ : Int64, rule~ : String)
  InvalidEventOrder(sequence~ : Int64, reason~ : String)
  InvalidEffortId(input~ : String, rule~ : String)
  InvalidMilestoneId(input~ : String, rule~ : String)
  InvalidWorkItemKey(input~ : String, rule~ : String)
  InvalidForgeHost(input~ : String, rule~ : String)
  InvalidRepositorySlug(input~ : String, rule~ : String)
  InvalidPullRequestNumber(input~ : Int32, rule~ : String)
  InvalidReleaseTag(input~ : String, rule~ : String)
  InvalidSourceAuthorityId(input~ : String, rule~ : String)
  InvalidSourceRevision(input~ : String, rule~ : String)
  InvalidLinkId(input~ : String, rule~ : String)
  InvalidJournalBranchName(input~ : String, rule~ : String)
  InvalidExportId(input~ : String, rule~ : String)
  InvalidPreviewDigest(input~ : String, rule~ : String)
  InvalidRepairId(input~ : String, rule~ : String)
}

///|
/// Human-readable message describing a `WorkflowLedgerError`.
pub fn WorkflowLedgerError::message(self : WorkflowLedgerError) -> String {
  match self {
    InvalidDiscoveryId(input~, rule~) =>
      "Invalid discovery id '\{input}': \{rule}"
    InvalidFactId(input~, rule~) => "Invalid fact id '\{input}': \{rule}"
    InvalidRevisionNumber(input~, rule~) =>
      "Invalid revision number \{input}: \{rule}"
    InvalidProducerRef(input~, rule~) =>
      "Invalid producer reference '\{input}': \{rule}"
    InvalidSourceRef(input~, rule~) =>
      "Invalid source reference '\{input}': \{rule}"
    InvalidSourceDigest(input~, rule~) =>
      "Invalid source digest '\{input}': \{rule}"
    InvalidEvidenceRef(input~, rule~) =>
      "Invalid evidence reference '\{input}': \{rule}"
    InvalidGateName(input~, rule~) => "Invalid gate name '\{input}': \{rule}"
    InvalidDiscoveryTitle(input~, rule~) =>
      "Invalid discovery title '\{input}': \{rule}"
    InvalidRationale(input~, rule~) => "Invalid rationale '\{input}': \{rule}"
    InvalidSequence(input~, rule~) => "Invalid event sequence \{input}: \{rule}"
    InvalidEventOrder(sequence~, reason~) =>
      "Invalid workflow ledger event order at sequence \{sequence}: \{reason}"
    InvalidEffortId(input~, rule~) => "Invalid effort id '\{input}': \{rule}"
    InvalidMilestoneId(input~, rule~) =>
      "Invalid milestone id '\{input}': \{rule}"
    InvalidWorkItemKey(input~, rule~) =>
      "Invalid work item key '\{input}': \{rule}"
    InvalidForgeHost(input~, rule~) => "Invalid forge host '\{input}': \{rule}"
    InvalidRepositorySlug(input~, rule~) =>
      "Invalid repository slug '\{input}': \{rule}"
    InvalidPullRequestNumber(input~, rule~) =>
      "Invalid pull request number \{input}: \{rule}"
    InvalidReleaseTag(input~, rule~) =>
      "Invalid release tag '\{input}': \{rule}"
    InvalidSourceAuthorityId(input~, rule~) =>
      "Invalid source authority '\{input}': \{rule}"
    InvalidSourceRevision(input~, rule~) =>
      "Invalid source revision '\{input}': \{rule}"
    InvalidLinkId(input~, rule~) => "Invalid link id '\{input}': \{rule}"
    InvalidJournalBranchName(input~, rule~) =>
      "Invalid journal branch name '\{input}': \{rule}"
    InvalidExportId(input~, rule~) => "Invalid export id '\{input}': \{rule}"
    InvalidPreviewDigest(input~, rule~) =>
      "Invalid preview digest '\{input}': \{rule}"
    InvalidRepairId(input~, rule~) => "Invalid repair id '\{input}': \{rule}"
  }
}

///|
fn is_ascii_alnum(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

///|
fn check_compact_slug(text : String, max_len : Int32) -> String? {
  let mut count = 0
  for c in text {
    if count == 0 {
      if !is_ascii_alnum(c) {
        return Some("must start with an ASCII letter or digit")
      }
    } else if !(is_ascii_alnum(c) || c == '-' || c == '_') {
      return Some("may contain only ASCII letters, digits, '-' and '_'")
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
fn check_fact_id(text : String, max_len : Int32) -> String? {
  let mut count = 0
  for c in text {
    if count == 0 {
      if !is_ascii_alnum(c) {
        return Some("must start with an ASCII letter or digit")
      }
    } else if !(is_ascii_alnum(c) ||
      c == '-' ||
      c == '_' ||
      c == '.' ||
      c == ':') {
      return Some(
        "may contain only ASCII letters, digits, '-', '_', '.', and ':'",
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
fn check_non_blank_token(text : String, max_len : Int32) -> String? {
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
fn check_bounded_text(
  text : String,
  max_len : Int32,
  allow_newlines : Bool,
) -> String? {
  if text.trim().is_empty() {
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
fn check_gate_name(text : String) -> String? {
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
fn check_source_digest(text : String) -> String? {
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
        "must contain exactly 64 lowercase hex digits after 'sha256:'",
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
/// Stable identity for a product discovery before any branch, change, or
/// document exists (`1..64` ASCII `[A-Za-z0-9_-]`, starting with `[A-Za-z0-9]`).
#derive(Eq, Compare, Hash, Debug)
pub struct DiscoveryId {
  priv text : String
}

///|
/// Parses a `DiscoveryId`.
pub fn DiscoveryId::DiscoveryId(
  text : String,
) -> DiscoveryId raise WorkflowLedgerError {
  if check_compact_slug(text, 64) is Some(rule) {
    raise InvalidDiscoveryId(input=text, rule~)
  }
  { text, }
}

///|
pub fn DiscoveryId::as_str(self : DiscoveryId) -> String {
  self.text
}

///|
pub impl Show for DiscoveryId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Stable identity for one recorded workflow ledger fact.
#derive(Eq, Compare, Hash, Debug)
pub struct FactId {
  priv text : String
}

///|
/// Parses a `FactId`.
pub fn FactId::FactId(text : String) -> FactId raise WorkflowLedgerError {
  if check_fact_id(text, 96) is Some(rule) {
    raise InvalidFactId(input=text, rule~)
  }
  { text, }
}

///|
pub fn FactId::as_str(self : FactId) -> String {
  self.text
}

///|
pub impl Show for FactId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Positive revision number (`>= 1`) of a workflow ledger intent revision.
#derive(Eq, Compare, Hash, Debug)
pub struct RevisionNumber {
  priv value : Int32
}

///|
/// Parses a `RevisionNumber` (`>= 1`).
pub fn RevisionNumber::RevisionNumber(
  value : Int32,
) -> RevisionNumber raise WorkflowLedgerError {
  guard value >= 1 else {
    raise InvalidRevisionNumber(input=value, rule="must be at least 1")
  }
  { value, }
}

///|
/// First revision (`1`), valid by construction.
pub fn RevisionNumber::first() -> RevisionNumber {
  { value: 1, }
}

///|
/// Maximum representable `RevisionNumber` (`2_147_483_647`).
pub let max_revision_number : Int32 = 2_147_483_647

///|
/// Next sequential revision (`self + 1`), rejecting `Int32` overflow.
pub fn RevisionNumber::next(
  self : RevisionNumber,
) -> RevisionNumber raise WorkflowLedgerError {
  guard self.value < max_revision_number else {
    raise InvalidRevisionNumber(
      input=self.value,
      rule="cannot increment past maximum revision number",
    )
  }
  { value: self.value + 1, }
}

///|
pub fn RevisionNumber::to_int(self : RevisionNumber) -> Int32 {
  self.value
}

///|
pub impl Show for RevisionNumber with fn output(self, logger) {
  logger.write_string(self.value.to_string())
}

///|
/// Actor reference for the producer of a workflow ledger fact.
#derive(Eq, Compare, Hash, Debug)
pub struct ProducerRef {
  priv text : String
}

///|
/// Parses a `ProducerRef`.
pub fn ProducerRef::ProducerRef(
  text : String,
) -> ProducerRef raise WorkflowLedgerError {
  if check_non_blank_token(text, 128) is Some(rule) {
    raise InvalidProducerRef(input=text, rule~)
  }
  { text, }
}

///|
pub fn ProducerRef::as_str(self : ProducerRef) -> String {
  self.text
}

///|
pub impl Show for ProducerRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Reference to a source note, intent document path, or URI.
#derive(Eq, Compare, Hash, Debug)
pub struct SourceRef {
  priv text : String
}

///|
/// Parses a `SourceRef`.
pub fn SourceRef::SourceRef(
  text : String,
) -> SourceRef raise WorkflowLedgerError {
  if check_bounded_text(text, 256, false) is Some(rule) {
    raise InvalidSourceRef(input=text, rule~)
  }
  { text: text.trim().to_owned(), }
}

///|
pub fn SourceRef::as_str(self : SourceRef) -> String {
  self.text
}

///|
pub impl Show for SourceRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Declared hash algorithm of a `SourceDigest`.
#derive(Eq, Debug)
pub(all) enum SourceDigestAlgorithm {
  Fnv1a64
  Sha256
}

///|
/// Exact-byte digest (`fnv1a64:<16 lowercase hex>:<bytes>` or
/// `sha256:<64 lowercase hex>`) of a source revision.
#derive(Eq, Compare, Hash, Debug)
pub struct SourceDigest {
  priv text : String
}

///|
/// Parses a `SourceDigest`.
pub fn SourceDigest::SourceDigest(
  text : String,
) -> SourceDigest raise WorkflowLedgerError {
  if check_source_digest(text) is Some(rule) {
    raise InvalidSourceDigest(input=text, rule~)
  }
  { text, }
}

///|
/// Derives a `SourceDigest` from an `@intent.ExactByteDigest`.
pub fn SourceDigest::from_exact_byte_digest(
  digest : @intent.ExactByteDigest,
) -> SourceDigest raise WorkflowLedgerError {
  SourceDigest::SourceDigest(digest.as_str())
}

///|
/// Returns the declared algorithm of this `SourceDigest`.
pub fn SourceDigest::algorithm(self : SourceDigest) -> SourceDigestAlgorithm {
  if self.text.has_prefix("sha256:") {
    Sha256
  } else {
    Fnv1a64
  }
}

///|
pub fn SourceDigest::as_str(self : SourceDigest) -> String {
  self.text
}

///|
pub impl Show for SourceDigest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Live exact-byte digests of a workspace source document computed under both
/// supported algorithms (`fnv1a64` and `sha256`) from the same raw bytes.
#derive(Eq, Debug)
pub struct LiveSourceDigests {
  priv fnv1a64 : SourceDigest
  priv sha256 : SourceDigest
}

///|
/// Constructs a `LiveSourceDigests` pair, enforcing that each digest matches
/// its declared algorithm.
pub fn LiveSourceDigests::LiveSourceDigests(
  fnv1a64~ : SourceDigest,
  sha256~ : SourceDigest,
) -> LiveSourceDigests raise WorkflowLedgerError {
  guard fnv1a64.algorithm() is Fnv1a64 else {
    raise InvalidSourceDigest(
      input=fnv1a64.as_str(),
      rule="expected an fnv1a64 digest",
    )
  }
  guard sha256.algorithm() is Sha256 else {
    raise InvalidSourceDigest(
      input=sha256.as_str(),
      rule="expected a sha256 digest",
    )
  }
  { fnv1a64, sha256, }
}

///|
/// Returns the live digest corresponding to `algorithm`.
pub fn LiveSourceDigests::for_algorithm(
  self : LiveSourceDigests,
  algorithm : SourceDigestAlgorithm,
) -> SourceDigest {
  match algorithm {
    Fnv1a64 => self.fnv1a64
    Sha256 => self.sha256
  }
}

///|
/// Reference to gate evidence verifying a Ready intent handoff.
#derive(Eq, Compare, Hash, Debug)
pub struct EvidenceRef {
  priv text : String
}

///|
/// Parses an `EvidenceRef`.
pub fn EvidenceRef::EvidenceRef(
  text : String,
) -> EvidenceRef raise WorkflowLedgerError {
  if check_bounded_text(text, 256, false) is Some(rule) {
    raise InvalidEvidenceRef(input=text, rule~)
  }
  { text: text.trim().to_owned(), }
}

///|
pub fn EvidenceRef::as_str(self : EvidenceRef) -> String {
  self.text
}

///|
pub impl Show for EvidenceRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Identifier of a workflow gate verified during intent handoff.
#derive(Eq, Compare, Hash, Debug)
pub struct GateName {
  priv text : String
}

///|
/// Parses a `GateName`.
pub fn GateName::GateName(text : String) -> GateName raise WorkflowLedgerError {
  if check_gate_name(text) is Some(rule) {
    raise InvalidGateName(input=text, rule~)
  }
  { text, }
}

///|
/// The standard `ready` workflow exit gate, valid by construction.
pub fn GateName::ready() -> GateName {
  { text: "ready", }
}

///|
pub fn GateName::as_str(self : GateName) -> String {
  self.text
}

///|
pub impl Show for GateName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Human-readable discovery title (`1..160` non-blank characters).
#derive(Eq, Hash, Debug)
pub struct DiscoveryTitle {
  priv text : String
}

///|
/// Parses a `DiscoveryTitle`.
pub fn DiscoveryTitle::DiscoveryTitle(
  text : String,
) -> DiscoveryTitle raise WorkflowLedgerError {
  if check_bounded_text(text, 160, false) is Some(rule) {
    raise InvalidDiscoveryTitle(input=text, rule~)
  }
  { text: text.trim().to_owned(), }
}

///|
pub fn DiscoveryTitle::as_str(self : DiscoveryTitle) -> String {
  self.text
}

///|
pub impl Show for DiscoveryTitle with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Approved rationale recorded with a discovery, revision, deferral,
/// withdrawal, or handoff (`1..1024` non-blank characters).
#derive(Eq, Hash, Debug)
pub struct Rationale {
  priv text : String
}

///|
/// Parses a `Rationale`.
pub fn Rationale::Rationale(
  text : String,
) -> Rationale raise WorkflowLedgerError {
  if check_bounded_text(text, 1024, true) is Some(rule) {
    raise InvalidRationale(input=text, rule~)
  }
  { text: text.trim().to_owned(), }
}

///|
pub fn Rationale::as_str(self : Rationale) -> String {
  self.text
}

///|
pub impl Show for Rationale with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Readiness state of an intent revision recorded in the workflow ledger.
#derive(Eq, Debug)
pub(all) enum RevisionStatus {
  Draft
  Ready
}

///|
/// Lifecycle state of a discovery in the workflow ledger.
#derive(Eq, Debug)
pub(all) enum DiscoveryLifecycle {
  Active
  Deferred(
    rationale~ : Rationale,
    producer~ : ProducerRef,
    deferred_at~ : @app.UnixMillis,
  )
  Withdrawn(
    rationale~ : Rationale,
    producer~ : ProducerRef,
    withdrawn_at~ : @app.UnixMillis,
  )
}

///|
/// Result of verifying the applicable workflow gate before recording an intent
/// handoff.
#derive(Eq, Debug)
pub(all) enum GateEvidenceStatus {
  Satisfied(gate~ : GateName, evidence_refs~ : ReadOnlyArray[EvidenceRef])
  Unsatisfied(gate~ : GateName, unmet_condition~ : String)
}
