// Wire DTOs, smart-constructed identifiers, JSON codecs, and server commands
// for workflow ledger explicit publication (`add-workflow-ledger` Group 3:
// selection preview, digest-bound confirmation, synchronization, conflict
// reporting, and read-only status inspection).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.

///|
/// Reserved branch name belonging exclusively to the software factory situation
/// ledger. The workflow ledger refuses to bind to this branch (PUB-1).
pub let factory_ledger_reserved_branch : String = "factory-ledger"

///|
/// Default opt-in orphan branch name for workflow ledger publication (PUB-1).
pub let default_workflow_ledger_branch : String = "workflow-ledger"

///|
/// Default consolidated orphan branch name for Mission Control's out-of-band
/// state store (`STORE-1`).
pub let default_state_store_branch : String = "__mission-control__"

///|
/// Reserved branch names that must never be targeted by the workflow ledger
/// Git journal (case-insensitive to prevent loose-ref collisions on APFS/NTFS).
let reserved_journal_branches : ReadOnlyArray[String] = [
  factory_ledger_reserved_branch, "main", "master", "head", "develop", "trunk",
]

///|
fn validate_journal_branch_name(text : String) -> String? {
  let lower = text.to_lower()
  if lower == factory_ledger_reserved_branch {
    return Some(
      "must not reuse the reserved 'factory-ledger' branch (case-insensitive); choose a dedicated workflow ledger branch such as 'workflow-ledger'",
    )
  }
  for reserved in reserved_journal_branches {
    if lower == reserved {
      return Some(
        "must not target reserved primary branch '\{reserved}'; choose a dedicated orphan workflow ledger branch such as 'workflow-ledger'",
      )
    }
  }
  let mut count = 0
  for c in text {
    let is_letter = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
    let is_allowed = is_letter || (c >= '0' && c <= '9') || c == '-' || c == '_'
    if count == 0 {
      if !(is_letter || c == '_') {
        return Some("must start with an ASCII letter or '_'")
      }
    } else if !is_allowed {
      return Some("may contain only ASCII letters, digits, '-' and '_'")
    }
    count += 1
  }
  if count == 0 {
    return Some("must not be empty")
  }
  if count > 128 {
    return Some("must have at most 128 characters")
  }
  None
}

///|
fn validate_sha256_prefixed_digest(text : String) -> String? {
  if !text.has_prefix("sha256:") {
    return Some("must have format 'sha256:<64 lowercase hex>'")
  }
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
    return Some("must have exactly 64 lowercase hex characters after 'sha256:'")
  }
  None
}

///|
fn validate_git_commit_id(text : String) -> String? {
  let mut count = 0
  for c in text {
    let ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
    if !ok {
      return Some("must contain only lowercase hexadecimal characters")
    }
    count += 1
  }
  if count != 40 && count != 64 {
    return Some("must be a 40- or 64-character lowercase Git object ID")
  }
  None
}

///|
/// Dedicated Git journal branch name (`1..128` ASCII `[A-Za-z0-9_-]`, starting
/// with an ASCII letter or `'_'`, never `"factory-ledger"` or a primary branch).
#derive(Eq, Hash, Debug)
struct WireJournalBranchName {
  text : String
}

///|
/// Parses a `WireJournalBranchName`.
pub fn WireJournalBranchName::WireJournalBranchName(
  text : String,
) -> WireJournalBranchName raise WorkflowLedgerWireError {
  if validate_journal_branch_name(text) is Some(reason) {
    raise InvalidJournalBranchName(text~, reason~)
  }
  { text, }
}

///|
/// Returns the legacy default opt-in workflow ledger branch (`"workflow-ledger"`).
pub fn WireJournalBranchName::default_branch() -> WireJournalBranchName {
  { text: default_workflow_ledger_branch, }
}

///|
/// Returns the default consolidated state store branch (`"__mission-control__"`).
pub fn WireJournalBranchName::default_state_store_branch() -> WireJournalBranchName {
  { text: default_state_store_branch, }
}

///|
pub fn WireJournalBranchName::to_string(self : WireJournalBranchName) -> String {
  self.text
}

///|
pub impl Show for WireJournalBranchName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireJournalBranchName with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireJournalBranchName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireJournalBranchName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireJournalBranchName::WireJournalBranchName(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Stable export batch identifier (`1..96` ASCII `[A-Za-z0-9_.:-]`, starting
/// with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct WireExportId {
  text : String
}

///|
/// Parses a `WireExportId`.
pub fn WireExportId::WireExportId(
  text : String,
) -> WireExportId raise WorkflowLedgerWireError {
  if validate_ledger_fact_id(text, 96) is Some(reason) {
    raise InvalidExportId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireExportId::to_string(self : WireExportId) -> String {
  self.text
}

///|
pub impl Show for WireExportId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireExportId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireExportId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireExportId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireExportId::WireExportId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// SHA-256 digest binding a publication preview to its exact selection,
/// destination, observed state, and permission scope (`sha256:<64 hex>`).
#derive(Eq, Hash, Debug)
struct WirePreviewDigest {
  text : String
}

///|
/// Parses a `WirePreviewDigest`.
pub fn WirePreviewDigest::WirePreviewDigest(
  text : String,
) -> WirePreviewDigest raise WorkflowLedgerWireError {
  if validate_sha256_prefixed_digest(text) is Some(reason) {
    raise InvalidPreviewDigest(text~, reason~)
  }
  { text, }
}

///|
pub fn WirePreviewDigest::to_string(self : WirePreviewDigest) -> String {
  self.text
}

///|
pub impl Show for WirePreviewDigest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WirePreviewDigest with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WirePreviewDigest with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WirePreviewDigest with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WirePreviewDigest::WirePreviewDigest(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Full lowercase Git commit object ID (40- or 64-character hex).
#derive(Eq, Hash, Debug)
struct WireGitCommitId {
  text : String
}

///|
/// Parses a `WireGitCommitId`.
pub fn WireGitCommitId::WireGitCommitId(
  text : String,
) -> WireGitCommitId raise WorkflowLedgerWireError {
  if validate_git_commit_id(text) is Some(reason) {
    raise InvalidGitCommitId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireGitCommitId::to_string(self : WireGitCommitId) -> String {
  self.text
}

///|
pub impl Show for WireGitCommitId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireGitCommitId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireGitCommitId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireGitCommitId::WireGitCommitId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Bounded sync attempt count (`1..16`, matching `moonrockz/eventing-git`).
#derive(Eq, Compare, Hash, Debug)
struct WireSyncAttempts {
  value : Int32
}

///|
/// Parses a `WireSyncAttempts` (`1..16`).
pub fn WireSyncAttempts::WireSyncAttempts(
  value : Int32,
) -> WireSyncAttempts raise WorkflowLedgerWireError {
  guard value >= 1 && value <= 16 else {
    raise InvalidSyncAttempts(value~, reason="must be between 1 and 16")
  }
  { value, }
}

///|
/// Default sync attempt count (`3`).
pub fn WireSyncAttempts::default_attempts() -> WireSyncAttempts {
  { value: 3, }
}

///|
pub fn WireSyncAttempts::to_int(self : WireSyncAttempts) -> Int32 {
  self.value
}

///|
pub impl ToJson for WireSyncAttempts with fn to_json(self) {
  @json.to_json(self.value)
}

///|
pub impl @json.FromJson for WireSyncAttempts with fn from_json(json, path) {
  let value : Int32 = @json.from_json(json, path~)
  WireSyncAttempts::WireSyncAttempts(value) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Non-empty list of discovery identifiers for scoped publication selection.
#derive(Eq, Debug)
pub struct WireNonEmptyDiscoveryIds {
  priv items : ReadOnlyArray[WireDiscoveryId]
}

///|
pub fn WireNonEmptyDiscoveryIds::WireNonEmptyDiscoveryIds(
  items : ArrayView[WireDiscoveryId],
) -> WireNonEmptyDiscoveryIds raise WorkflowLedgerWireError {
  guard !items.is_empty() else { raise EmptySelection(field="discovery_ids") }
  { items: ReadOnlyArray::from_iter(items.iter()), }
}

///|
pub fn WireNonEmptyDiscoveryIds::items(
  self : WireNonEmptyDiscoveryIds,
) -> ReadOnlyArray[WireDiscoveryId] {
  self.items
}

///|
pub impl ToJson for WireNonEmptyDiscoveryIds with fn to_json(self) {
  Json::array(self.items.iter().map(d => d.to_json()).collect())
}

///|
pub impl @json.FromJson for WireNonEmptyDiscoveryIds with fn from_json(
  json,
  path,
) {
  let ids : Array[WireDiscoveryId] = @json.from_json(json, path~)
  WireNonEmptyDiscoveryIds::WireNonEmptyDiscoveryIds(ids[:]) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Non-empty list of fact identifiers for scoped publication selection.
#derive(Eq, Debug)
pub struct WireNonEmptyFactIds {
  priv items : ReadOnlyArray[WireFactId]
}

///|
pub fn WireNonEmptyFactIds::WireNonEmptyFactIds(
  items : ArrayView[WireFactId],
) -> WireNonEmptyFactIds raise WorkflowLedgerWireError {
  guard !items.is_empty() else { raise EmptySelection(field="fact_ids") }
  { items: ReadOnlyArray::from_iter(items.iter()), }
}

///|
pub fn WireNonEmptyFactIds::items(
  self : WireNonEmptyFactIds,
) -> ReadOnlyArray[WireFactId] {
  self.items
}

///|
pub impl ToJson for WireNonEmptyFactIds with fn to_json(self) {
  Json::array(self.items.iter().map(f => f.to_json()).collect())
}

///|
pub impl @json.FromJson for WireNonEmptyFactIds with fn from_json(json, path) {
  let ids : Array[WireFactId] = @json.from_json(json, path~)
  WireNonEmptyFactIds::WireNonEmptyFactIds(ids[:]) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Explicit caller-supplied selection filter for workflow ledger publication.
/// Invalid empty discovery or fact selections are structurally unrepresentable.
#derive(Eq, Debug)
pub(all) enum WirePublicationSelection {
  AllEligible
  Discoveries(discovery_ids~ : WireNonEmptyDiscoveryIds)
  LinksOnly
  Facts(fact_ids~ : WireNonEmptyFactIds)
}

///|
pub fn WirePublicationSelection::label(
  self : WirePublicationSelection,
) -> String {
  match self {
    AllEligible => "AllEligible"
    Discoveries(..) => "Discoveries"
    LinksOnly => "LinksOnly"
    Facts(..) => "Facts"
  }
}

///|
pub impl ToJson for WirePublicationSelection with fn to_json(self) {
  match self {
    AllEligible => Json::string("AllEligible")
    LinksOnly => Json::string("LinksOnly")
    Discoveries(discovery_ids~) =>
      union_variant(
        "Discoveries",
        Json::object({ "discovery_ids": discovery_ids.to_json() }),
      )
    Facts(fact_ids~) =>
      union_variant("Facts", Json::object({ "fact_ids": fact_ids.to_json() }))
  }
}

///|
pub impl @json.FromJson for WirePublicationSelection with fn from_json(
  json,
  path,
) {
  match json {
    String("AllEligible") => AllEligible
    String("LinksOnly") => LinksOnly
    String(other) =>
      raise path.error("\"\{other}\" is not AllEligible or LinksOnly")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Discoveries" =>
          Discoveries(
            discovery_ids=required_field(payload, inner, "discovery_ids"),
          )
        "Facts" => Facts(fact_ids=required_field(payload, inner, "fact_ids"))
        other => raise inner.error("\"\{other}\" is not Discoveries or Facts")
      }
    }
    _ =>
      raise path.error("expected a WirePublicationSelection string or object")
  }
}

///|
/// Reason why a local ledger fact was excluded from a publication batch.
#derive(Eq, Debug)
pub(all) enum WireExclusionReason {
  LocalDraft
  PrivatePath
  AlreadyPublished
  AlreadyQueued
  NotSelected
  StreamConflicted
}

///|
pub fn WireExclusionReason::label(self : WireExclusionReason) -> String {
  match self {
    LocalDraft => "LocalDraft"
    PrivatePath => "PrivatePath"
    AlreadyPublished => "AlreadyPublished"
    AlreadyQueued => "AlreadyQueued"
    NotSelected => "NotSelected"
    StreamConflicted => "StreamConflicted"
  }
}

///|
pub impl ToJson for WireExclusionReason with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireExclusionReason with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      LocalDraft,
      PrivatePath,
      AlreadyPublished,
      AlreadyQueued,
      NotSelected,
      StreamConflicted,
    ],
    WireExclusionReason::label,
  )
}

///|
/// Lifecycle state of one export receipt mapping a batch export ID to its
/// local source facts.
#derive(Eq, Debug)
pub(all) enum WireExportReceiptState {
  Queued
  Published(
    commit_id~ : WireGitCommitId?,
    tail_version~ : Int64,
    tail_digest~ : String,
  )
  Conflicted(reason~ : String)
}

///|
pub fn WireExportReceiptState::label(self : WireExportReceiptState) -> String {
  match self {
    Queued => "Queued"
    Published(..) => "Published"
    Conflicted(..) => "Conflicted"
  }
}

///|
pub impl ToJson for WireExportReceiptState with fn to_json(self) {
  match self {
    Queued => Json::string("Queued")
    Published(commit_id~, tail_version~, tail_digest~) => {
      let obj : Map[String, Json] = Map([
        ("tail_version", @json.to_json(tail_version)),
        ("tail_digest", Json::string(tail_digest)),
      ])
      if commit_id is Some(cid) {
        obj["commit_id"] = cid.to_json()
      }
      union_variant("Published", Json::object(obj))
    }
    Conflicted(reason~) =>
      union_variant(
        "Conflicted",
        Json::object({ "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for WireExportReceiptState with fn from_json(json, path) {
  match json {
    String("Queued") => Queued
    String(other) => raise path.error("\"\{other}\" is not Queued")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Published" => {
          let tail_version : Int64 = required_field(
            payload, inner, "tail_version",
          )
          guard tail_version >= 1L else {
            raise inner
              .add_key("tail_version")
              .error("tail_version must be at least 1")
          }
          let tail_digest : String = required_field(
            payload, inner, "tail_digest",
          )
          guard !tail_digest.trim().is_empty() else {
            raise inner
              .add_key("tail_digest")
              .error("tail_digest must not be empty")
          }
          Published(
            commit_id=optional_field(payload, inner, "commit_id"),
            tail_version~,
            tail_digest~,
          )
        }
        "Conflicted" =>
          Conflicted(reason=required_field(payload, inner, "reason"))
        other =>
          raise inner.error("\"\{other}\" is not Published or Conflicted")
      }
    }
    _ => raise path.error("expected a WireExportReceiptState string or object")
  }
}

///|
/// Typed reason a queued batch conflicted with the remote journal branch.
#derive(Eq, Debug)
pub(all) enum WirePublicationConflictReason {
  Incompatible
  Capacity
  Identity(key~ : String)
  Dependency(export_id~ : WireExportId)
}

///|
pub fn WirePublicationConflictReason::label(
  self : WirePublicationConflictReason,
) -> String {
  match self {
    Incompatible => "Incompatible"
    Capacity => "Capacity"
    Identity(..) => "Identity"
    Dependency(..) => "Dependency"
  }
}

///|
pub impl ToJson for WirePublicationConflictReason with fn to_json(self) {
  match self {
    Incompatible => Json::string("Incompatible")
    Capacity => Json::string("Capacity")
    Identity(key~) =>
      union_variant("Identity", Json::object({ "key": Json::string(key) }))
    Dependency(export_id~) =>
      union_variant(
        "Dependency",
        Json::object({ "export_id": export_id.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for WirePublicationConflictReason with fn from_json(
  json,
  path,
) {
  match json {
    String("Incompatible") => Incompatible
    String("Capacity") => Capacity
    String(other) =>
      raise path.error("\"\{other}\" is not Incompatible or Capacity")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Identity" => Identity(key=required_field(payload, inner, "key"))
        "Dependency" =>
          Dependency(export_id=required_field(payload, inner, "export_id"))
        other => raise inner.error("\"\{other}\" is not Identity or Dependency")
      }
    }
    _ =>
      raise path.error(
        "expected a WirePublicationConflictReason string or object",
      )
  }
}

///|
/// Allowlisted summary of one local fact included in a publication preview.
#derive(Eq, Debug)
pub(all) struct WireShareableFactSummary {
  export_event_id : String
  local_fact_id : WireFactId
  local_stream : String
  local_sequence : Int64
  fact_kind : String
  summary : String
}

///|
pub impl ToJson for WireShareableFactSummary with fn to_json(self) {
  Json::object({
    "export_event_id": Json::string(self.export_event_id),
    "local_fact_id": self.local_fact_id.to_json(),
    "local_stream": Json::string(self.local_stream),
    "local_sequence": @json.to_json(self.local_sequence),
    "fact_kind": Json::string(self.fact_kind),
    "summary": Json::string(self.summary),
  })
}

///|
pub impl @json.FromJson for WireShareableFactSummary with fn from_json(
  json,
  path,
) {
  let local_sequence : Int64 = required_field(json, path, "local_sequence")
  guard local_sequence >= 1L else {
    raise path.add_key("local_sequence").error("local_sequence must be >= 1")
  }
  {
    export_event_id: required_field(json, path, "export_event_id"),
    local_fact_id: required_field(json, path, "local_fact_id"),
    local_stream: required_field(json, path, "local_stream"),
    local_sequence,
    fact_kind: required_field(json, path, "fact_kind"),
    summary: required_field(json, path, "summary"),
  }
}

///|
/// Preview of one self-contained publication batch targeting one published
/// journal stream.
#derive(Eq, Debug)
pub(all) struct WireExportBatchPreview {
  export_id : WireExportId
  stream_id : String
  base_version : Int64?
  base_digest : String
  facts : ReadOnlyArray[WireShareableFactSummary]
  payload_bytes : Int32
}

///|
pub impl ToJson for WireExportBatchPreview with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("export_id", self.export_id.to_json()),
    ("stream_id", Json::string(self.stream_id)),
    ("base_digest", Json::string(self.base_digest)),
    ("facts", Json::array(self.facts.iter().map(f => f.to_json()).collect())),
    ("payload_bytes", @json.to_json(self.payload_bytes)),
  ])
  if self.base_version is Some(v) {
    obj["base_version"] = @json.to_json(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireExportBatchPreview with fn from_json(json, path) {
  let facts : Array[WireShareableFactSummary] = required_field(
    json, path, "facts",
  )
  let payload_bytes : Int32 = required_field(json, path, "payload_bytes")
  guard payload_bytes >= 0 else {
    raise path.add_key("payload_bytes").error("payload_bytes must be >= 0")
  }
  {
    export_id: required_field(json, path, "export_id"),
    stream_id: required_field(json, path, "stream_id"),
    base_version: optional_field(json, path, "base_version"),
    base_digest: required_field(json, path, "base_digest"),
    facts: ReadOnlyArray::from_array(facts),
    payload_bytes,
  }
}

///|
/// Notice explaining why a local fact was excluded by the publication
/// allowlist or selection filter.
#derive(Eq, Debug)
pub(all) struct WireExcludedFactNotice {
  local_stream : String
  local_sequence : Int64
  fact_id : WireFactId
  reason : WireExclusionReason
  detail : String
}

///|
pub impl ToJson for WireExcludedFactNotice with fn to_json(self) {
  Json::object({
    "local_stream": Json::string(self.local_stream),
    "local_sequence": @json.to_json(self.local_sequence),
    "fact_id": self.fact_id.to_json(),
    "reason": self.reason.to_json(),
    "detail": Json::string(self.detail),
  })
}

///|
pub impl @json.FromJson for WireExcludedFactNotice with fn from_json(json, path) {
  let local_sequence : Int64 = required_field(json, path, "local_sequence")
  guard local_sequence >= 1L else {
    raise path.add_key("local_sequence").error("local_sequence must be >= 1")
  }
  {
    local_stream: required_field(json, path, "local_stream"),
    local_sequence,
    fact_id: required_field(json, path, "fact_id"),
    reason: required_field(json, path, "reason"),
    detail: required_field(json, path, "detail"),
  }
}

///|
/// Read-only preview of selected shareable workflow ledger facts and the exact
/// digest required for confirmation.
#derive(Eq, Debug)
pub(all) struct WirePublicationPreview {
  project : ProjectId
  branch : WireJournalBranchName
  workspace : WorkspaceId
  selection : WirePublicationSelection
  selection_digest : WirePreviewDigest
  batches : ReadOnlyArray[WireExportBatchPreview]
  excluded : ReadOnlyArray[WireExcludedFactNotice]
  already_published_count : Int32
  already_pending_count : Int32
  verified_at : UnixMillis
}

///|
pub impl ToJson for WirePublicationPreview with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "branch": self.branch.to_json(),
    "workspace": self.workspace.to_json(),
    "selection": self.selection.to_json(),
    "selection_digest": self.selection_digest.to_json(),
    "batches": Json::array(self.batches.iter().map(b => b.to_json()).collect()),
    "excluded": Json::array(
      self.excluded.iter().map(e => e.to_json()).collect(),
    ),
    "already_published_count": @json.to_json(self.already_published_count),
    "already_pending_count": @json.to_json(self.already_pending_count),
    "verified_at": self.verified_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WirePublicationPreview with fn from_json(json, path) {
  let batches : Array[WireExportBatchPreview] = required_field(
    json, path, "batches",
  )
  let excluded : Array[WireExcludedFactNotice] = required_field(
    json, path, "excluded",
  )
  let already_published_count : Int32 = required_field(
    json, path, "already_published_count",
  )
  let already_pending_count : Int32 = required_field(
    json, path, "already_pending_count",
  )
  guard already_published_count >= 0 else {
    raise path
      .add_key("already_published_count")
      .error("already_published_count must be >= 0")
  }
  guard already_pending_count >= 0 else {
    raise path
      .add_key("already_pending_count")
      .error("already_pending_count must be >= 0")
  }
  {
    project: required_field(json, path, "project"),
    branch: required_field(json, path, "branch"),
    workspace: required_field(json, path, "workspace"),
    selection: required_field(json, path, "selection"),
    selection_digest: required_field(json, path, "selection_digest"),
    batches: ReadOnlyArray::from_array(batches),
    excluded: ReadOnlyArray::from_array(excluded),
    already_published_count,
    already_pending_count,
    verified_at: required_field(json, path, "verified_at"),
  }
}

///|
/// One conflicting batch preserved in the local queue while kept out of the
/// shared published branch.
#derive(Eq, Debug)
pub(all) struct WirePublicationConflict {
  export_id : WireExportId
  stream_id : String
  observed_version : Int64?
  observed_digest : String
  reason : WirePublicationConflictReason
  local_fact_ids : ReadOnlyArray[WireFactId]
}

///|
pub impl ToJson for WirePublicationConflict with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("export_id", self.export_id.to_json()),
    ("stream_id", Json::string(self.stream_id)),
    ("observed_digest", Json::string(self.observed_digest)),
    ("reason", self.reason.to_json()),
    (
      "local_fact_ids",
      Json::array(self.local_fact_ids.iter().map(f => f.to_json()).collect()),
    ),
  ])
  if self.observed_version is Some(v) {
    obj["observed_version"] = @json.to_json(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePublicationConflict with fn from_json(
  json,
  path,
) {
  let local_fact_ids : Array[WireFactId] = required_field(
    json, path, "local_fact_ids",
  )
  {
    export_id: required_field(json, path, "export_id"),
    stream_id: required_field(json, path, "stream_id"),
    observed_version: optional_field(json, path, "observed_version"),
    observed_digest: required_field(json, path, "observed_digest"),
    reason: required_field(json, path, "reason"),
    local_fact_ids: ReadOnlyArray::from_array(local_fact_ids),
  }
}

///|
/// Explicit mapping from one export batch ID to its local source fact IDs and
/// current receipt state.
#derive(Eq, Debug)
pub(all) struct WirePublicationReceipt {
  export_id : WireExportId
  stream_id : String
  state : WireExportReceiptState
  local_fact_ids : ReadOnlyArray[WireFactId]
}

///|
pub impl ToJson for WirePublicationReceipt with fn to_json(self) {
  Json::object({
    "export_id": self.export_id.to_json(),
    "stream_id": Json::string(self.stream_id),
    "state": self.state.to_json(),
    "local_fact_ids": Json::array(
      self.local_fact_ids.iter().map(f => f.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WirePublicationReceipt with fn from_json(json, path) {
  let local_fact_ids : Array[WireFactId] = required_field(
    json, path, "local_fact_ids",
  )
  {
    export_id: required_field(json, path, "export_id"),
    stream_id: required_field(json, path, "stream_id"),
    state: required_field(json, path, "state"),
    local_fact_ids: ReadOnlyArray::from_array(local_fact_ids),
  }
}

///|
/// Discriminated opt-in Git journal configuration state (prevents contradictory
/// `journal_configured: false` with a `Some(branch)`).
#derive(Eq, Debug)
pub(all) enum WireJournalConfigState {
  Disabled
  Configured(branch~ : WireJournalBranchName)
}

///|
pub impl ToJson for WireJournalConfigState with fn to_json(self) {
  match self {
    Disabled => Json::string("Disabled")
    Configured(branch~) =>
      union_variant("Configured", Json::object({ "branch": branch.to_json() }))
  }
}

///|
pub impl @json.FromJson for WireJournalConfigState with fn from_json(json, path) {
  match json {
    String("Disabled") => Disabled
    String(other) => raise path.error("\"\{other}\" is not Disabled")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Configured" =>
          Configured(branch=required_field(payload, inner, "branch"))
        other => raise inner.error("\"\{other}\" is not Configured")
      }
    }
    _ => raise path.error("expected a WireJournalConfigState string or object")
  }
}

///|
/// Discriminated host target adapter availability state (prevents contradictory
/// `adapter_available: true` with an unavailability reason).
#derive(Eq, Debug)
pub(all) enum WireJournalAdapterState {
  Available
  Unavailable(reason~ : String)
}

///|
pub impl ToJson for WireJournalAdapterState with fn to_json(self) {
  match self {
    Available => Json::string("Available")
    Unavailable(reason~) =>
      union_variant(
        "Unavailable",
        Json::object({ "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for WireJournalAdapterState with fn from_json(
  json,
  path,
) {
  match json {
    String("Available") => Available
    String(other) => raise path.error("\"\{other}\" is not Available")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Unavailable" =>
          Unavailable(reason=required_field(payload, inner, "reason"))
        other => raise inner.error("\"\{other}\" is not Unavailable")
      }
    }
    _ => raise path.error("expected a WireJournalAdapterState string or object")
  }
}

///|
/// Full publication status of a project's workflow ledger, distinguishing
/// local-only, pending, published, and conflicted work.
#derive(Eq, Debug)
pub(all) struct WirePublicationStatusView {
  project : ProjectId
  journal : WireJournalConfigState
  adapter : WireJournalAdapterState
  publication_state : WirePublicationState
  published_commit_id : WireGitCommitId?
  published_stream_count : Int32
  published_fact_count : Int32
  pending_export_ids : ReadOnlyArray[WireExportId]
  conflicts : ReadOnlyArray[WirePublicationConflict]
  receipts : ReadOnlyArray[WirePublicationReceipt]
  verified_at : UnixMillis
}

///|
pub fn WirePublicationStatusView::journal_configured(
  self : WirePublicationStatusView,
) -> Bool {
  self.journal is Configured(..)
}

///|
pub fn WirePublicationStatusView::branch(
  self : WirePublicationStatusView,
) -> WireJournalBranchName? {
  match self.journal {
    Configured(branch~) => Some(branch)
    Disabled => None
  }
}

///|
pub fn WirePublicationStatusView::adapter_available(
  self : WirePublicationStatusView,
) -> Bool {
  self.adapter is Available
}

///|
pub fn WirePublicationStatusView::adapter_unavailable_reason(
  self : WirePublicationStatusView,
) -> String? {
  match self.adapter {
    Unavailable(reason~) => Some(reason)
    Available => None
  }
}

///|
pub impl ToJson for WirePublicationStatusView with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("journal", self.journal.to_json()),
    ("adapter", self.adapter.to_json()),
    ("publication_state", self.publication_state.to_json()),
    ("published_stream_count", @json.to_json(self.published_stream_count)),
    ("published_fact_count", @json.to_json(self.published_fact_count)),
    (
      "pending_export_ids",
      Json::array(
        self.pending_export_ids.iter().map(id => id.to_json()).collect(),
      ),
    ),
    (
      "conflicts",
      Json::array(self.conflicts.iter().map(c => c.to_json()).collect()),
    ),
    (
      "receipts",
      Json::array(self.receipts.iter().map(r => r.to_json()).collect()),
    ),
    ("verified_at", self.verified_at.to_json()),
  ])
  if self.published_commit_id is Some(cid) {
    obj["published_commit_id"] = cid.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePublicationStatusView with fn from_json(
  json,
  path,
) {
  let pending_export_ids : Array[WireExportId] = required_field(
    json, path, "pending_export_ids",
  )
  let conflicts : Array[WirePublicationConflict] = required_field(
    json, path, "conflicts",
  )
  let receipts : Array[WirePublicationReceipt] = required_field(
    json, path, "receipts",
  )
  let published_stream_count : Int32 = required_field(
    json, path, "published_stream_count",
  )
  let published_fact_count : Int32 = required_field(
    json, path, "published_fact_count",
  )
  guard published_stream_count >= 0 else {
    raise path
      .add_key("published_stream_count")
      .error("published_stream_count must be >= 0")
  }
  guard published_fact_count >= 0 else {
    raise path
      .add_key("published_fact_count")
      .error("published_fact_count must be >= 0")
  }
  {
    project: required_field(json, path, "project"),
    journal: required_field(json, path, "journal"),
    adapter: required_field(json, path, "adapter"),
    publication_state: required_field(json, path, "publication_state"),
    published_commit_id: optional_field(json, path, "published_commit_id"),
    published_stream_count,
    published_fact_count,
    pending_export_ids: ReadOnlyArray::from_array(pending_export_ids),
    conflicts: ReadOnlyArray::from_array(conflicts),
    receipts: ReadOnlyArray::from_array(receipts),
    verified_at: required_field(json, path, "verified_at"),
  }
}

///|
/// Request for `preview_ledger_publication` (read-only).
#derive(Eq, Debug)
pub(all) struct PreviewLedgerPublicationRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  selection : WirePublicationSelection
}

///|
pub impl ToJson for PreviewLedgerPublicationRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("selection", self.selection.to_json()),
  ])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for PreviewLedgerPublicationRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    selection: required_field(json, path, "selection"),
  }
}

///|
/// Request for `confirm_ledger_publication` bound to the preview digest and
/// permission scope.
#derive(Eq, Debug)
pub(all) struct ConfirmLedgerPublicationRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  branch : WireJournalBranchName
  selection : WirePublicationSelection
  expected_digest : WirePreviewDigest
  queue_only : Bool
  attempts : WireSyncAttempts?
}

///|
pub impl ToJson for ConfirmLedgerPublicationRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("branch", self.branch.to_json()),
    ("selection", self.selection.to_json()),
    ("expected_digest", self.expected_digest.to_json()),
    ("queue_only", Json::boolean(self.queue_only)),
  ])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  if self.attempts is Some(a) {
    obj["attempts"] = a.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ConfirmLedgerPublicationRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    branch: required_field(json, path, "branch"),
    selection: required_field(json, path, "selection"),
    expected_digest: required_field(json, path, "expected_digest"),
    queue_only: optional_field(json, path, "queue_only").unwrap_or(false),
    attempts: optional_field(json, path, "attempts"),
  }
}

///|
/// Request for `sync_ledger_publication`.
#derive(Eq, Debug)
pub(all) struct SyncLedgerPublicationRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  attempts : WireSyncAttempts?
}

///|
pub impl ToJson for SyncLedgerPublicationRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([("project", self.project.to_json())])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  if self.attempts is Some(a) {
    obj["attempts"] = a.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for SyncLedgerPublicationRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    attempts: optional_field(json, path, "attempts"),
  }
}

///|
/// Request for `show_ledger_publication_status` (read-only).
#derive(Eq, Debug)
pub(all) struct ShowLedgerPublicationStatusRequest {
  project : ProjectId
  workspace : WorkspaceRef?
}

///|
pub impl ToJson for ShowLedgerPublicationStatusRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([("project", self.project.to_json())])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ShowLedgerPublicationStatusRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
  }
}

///|
/// Reply from `preview_ledger_publication`.
#derive(Eq, Debug)
pub(all) enum LedgerPublicationPreviewReply {
  Ready(preview~ : WirePublicationPreview)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerPublicationPreviewReply with fn to_json(self) {
  match self {
    Ready(preview~) =>
      union_variant("Ready", Json::object({ "preview": preview.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerPublicationPreviewReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => Ready(preview=required_field(payload, inner, "preview"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Reply from `confirm_ledger_publication`, `sync_ledger_publication`, and
/// `show_ledger_publication_status`.
#derive(Eq, Debug)
pub(all) enum LedgerPublicationStatusReply {
  Ready(status~ : WirePublicationStatusView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerPublicationStatusReply with fn to_json(self) {
  match self {
    Ready(status~) =>
      union_variant("Ready", Json::object({ "status": status.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerPublicationStatusReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => Ready(status=required_field(payload, inner, "status"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Computes a read-only preview of shareable workflow ledger facts, exclusions,
/// target branch, and confirmation digest without mutating Git or local state.
pub let preview_ledger_publication : @proton_contract.Command[
  PreviewLedgerPublicationRequest,
  LedgerPublicationPreviewReply,
] = @proton_contract.command("preview_ledger_publication")

///|
/// Confirms a digest-bound workflow ledger publication preview, queueing the
/// exact selected batches and optionally synchronizing them to the configured
/// journal branch.
pub let confirm_ledger_publication : @proton_contract.Command[
  ConfirmLedgerPublicationRequest,
  LedgerPublicationStatusReply,
] = @proton_contract.command("confirm_ledger_publication")

///|
/// Synchronizes queued workflow ledger batches with the configured remote
/// journal branch, reconciling by export ID and preserving conflicts.
pub let sync_ledger_publication : @proton_contract.Command[
  SyncLedgerPublicationRequest,
  LedgerPublicationStatusReply,
] = @proton_contract.command("sync_ledger_publication")

///|
/// Reads workflow ledger publication status (configuration, published tip,
/// pending queue, export receipts, and conflicts) without implicit publication.
pub let show_ledger_publication_status : @proton_contract.Command[
  ShowLedgerPublicationStatusRequest,
  LedgerPublicationStatusReply,
] = @proton_contract.command("show_ledger_publication_status")

///|
pub extend WireJournalBranchName with ToJson::{to_json}

///|
pub extend WireExportId with ToJson::{to_json}

///|
pub extend WirePreviewDigest with ToJson::{to_json}

///|
pub extend WireGitCommitId with ToJson::{to_json}

///|
pub extend WireSyncAttempts with ToJson::{to_json}

///|
pub extend WirePublicationSelection with ToJson::{to_json}

///|

///|
pub extend WireNonEmptyDiscoveryIds with ToJson::{to_json}

///|
pub extend WireNonEmptyFactIds with ToJson::{to_json}

///|
pub extend WireJournalConfigState with ToJson::{to_json}

///|
pub extend WireJournalAdapterState with ToJson::{to_json}

///|
pub extend WireExclusionReason with ToJson::{to_json}

///|
pub extend WireExportReceiptState with ToJson::{to_json}

///|
pub extend WirePublicationConflictReason with ToJson::{to_json}

///|
pub extend WireShareableFactSummary with ToJson::{to_json}

///|
pub extend WireExportBatchPreview with ToJson::{to_json}

///|
pub extend WireExcludedFactNotice with ToJson::{to_json}

///|
pub extend WirePublicationPreview with ToJson::{to_json}

///|
pub extend WirePublicationConflict with ToJson::{to_json}

///|
pub extend WirePublicationReceipt with ToJson::{to_json}

///|
pub extend WirePublicationStatusView with ToJson::{to_json}

///|
pub extend PreviewLedgerPublicationRequest with ToJson::{to_json}

///|
pub extend ConfirmLedgerPublicationRequest with ToJson::{to_json}

///|
pub extend SyncLedgerPublicationRequest with ToJson::{to_json}

///|
pub extend ShowLedgerPublicationStatusRequest with ToJson::{to_json}

///|
pub extend LedgerPublicationPreviewReply with ToJson::{to_json}

///|
pub extend LedgerPublicationStatusReply with ToJson::{to_json}
