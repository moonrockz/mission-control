// Wire DTOs, JSON codecs, and server RPC commands for workflow ledger local
// reports and rebuildable index (`add-workflow-ledger` Group 4, IDX-1):
// handoff backlog & delivery report, overlapping effort progress report,
// release & effort outcome report, full historical provenance report, and
// explicit index rebuild/status.
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.

///|
/// Access scope isolating private outside-Git report rows from strictly
/// verified published Git journal rows (`IDX-1`).
#derive(Eq, Hash, Debug)
pub(all) enum WireReportScope {
  Private
  Published
}

///|
/// Returns the canonical wire label for a `WireReportScope`.
pub fn WireReportScope::label(self : WireReportScope) -> String {
  match self {
    Private => "Private"
    Published => "Published"
  }
}

///|
pub impl ToJson for WireReportScope with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireReportScope with fn from_json(json, path) {
  case_of_name(json, path, [Private, Published], WireReportScope::label)
}

///|
/// Backend that materialized a workflow ledger report (`IDX-1`).
#derive(Eq, Hash, Debug)
pub(all) enum WireReportIndexBackend {
  Sqlite
  PortableFold
}

///|
/// Returns the canonical wire label for a `WireReportIndexBackend`.
pub fn WireReportIndexBackend::label(self : WireReportIndexBackend) -> String {
  match self {
    Sqlite => "Sqlite"
    PortableFold => "PortableFold"
  }
}

///|
pub impl ToJson for WireReportIndexBackend with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireReportIndexBackend with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Sqlite, PortableFold],
    WireReportIndexBackend::label,
  )
}

///|
/// Source coverage and freshness status of a report (`IDX-1` & `workflow-history`).
#derive(Eq, Debug)
pub(all) enum WireCoverageStatus {
  Complete
  Incomplete(missing~ : ReadOnlyArray[String])
  Stale(reason~ : String)
}

///|
/// Returns the canonical wire label for a `WireCoverageStatus`.
pub fn WireCoverageStatus::label(self : WireCoverageStatus) -> String {
  match self {
    Complete => "Complete"
    Incomplete(..) => "Incomplete"
    Stale(..) => "Stale"
  }
}

///|
pub impl ToJson for WireCoverageStatus with fn to_json(self) {
  match self {
    Complete => Json::string("Complete")
    Incomplete(missing~) =>
      union_variant(
        "Incomplete",
        Json::object({
          "missing": Json::array(missing.iter().map(Json::string).collect()),
        }),
      )
    Stale(reason~) =>
      union_variant("Stale", Json::object({ "reason": Json::string(reason) }))
  }
}

///|
pub impl @json.FromJson for WireCoverageStatus with fn from_json(json, path) {
  match json {
    String("Complete") => Complete
    String(other) => raise path.error("\"\{other}\" is not Complete")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Incomplete" => {
          let missing : Array[String] = required_field(
            payload, inner, "missing",
          )
          guard !missing.is_empty() else {
            raise inner.add_key("missing").error("missing must not be empty")
          }
          Incomplete(missing=ReadOnlyArray::from_array(missing))
        }
        "Stale" => {
          let reason : String = required_field(payload, inner, "reason")
          guard !reason.trim().is_empty() else {
            raise inner.add_key("reason").error("reason must not be empty")
          }
          Stale(reason~)
        }
        other => raise inner.error("\"\{other}\" is not Incomplete or Stale")
      }
    }
    _ => raise path.error("expected a WireCoverageStatus string or object")
  }
}

///|
/// Validated non-empty stream key identifying a local or published ledger stream.
#derive(Eq, Compare, Hash, Debug)
pub struct WireStreamKey {
  priv text : String
}

///|
/// Parses a `WireStreamKey` (`1..256` non-blank printable characters).
pub fn WireStreamKey::WireStreamKey(
  text : String,
) -> WireStreamKey raise WorkflowLedgerWireError {
  if validate_ledger_text(text, 256, false) is Some(reason) {
    raise InvalidStreamKey(text~, reason~)
  }
  { text: text.trim().to_owned(), }
}

///|
/// Returns the validated stream key string.
pub fn WireStreamKey::to_string(self : WireStreamKey) -> String {
  self.text
}

///|
pub impl Show for WireStreamKey with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireStreamKey with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireStreamKey with fn from_json(json, path) {
  match json {
    String(text) =>
      WireStreamKey(text) catch {
        err => raise path.error(err.message())
      }
    _ => raise path.error("expected a string for WireStreamKey")
  }
}

///|
/// Validated non-negative stream sequence or version position (`>= 0`).
#derive(Eq, Compare, Hash, Debug)
pub struct WireStreamPosition {
  priv value : Int64
}

///|
/// Parses a `WireStreamPosition` (`>= 0`).
pub fn WireStreamPosition::WireStreamPosition(
  value : Int64,
) -> WireStreamPosition raise WorkflowLedgerWireError {
  guard value >= 0L else {
    raise InvalidStreamPosition(value~, reason="must be >= 0")
  }
  { value, }
}

///|
/// Returns the non-negative `Int64` value of this `WireStreamPosition`.
pub fn WireStreamPosition::to_int64(self : WireStreamPosition) -> Int64 {
  self.value
}

///|
pub impl Show for WireStreamPosition with fn output(self, logger) {
  logger.write_string(self.value.to_string())
}

///|
pub impl ToJson for WireStreamPosition with fn to_json(self) {
  @json.to_json(self.value)
}

///|
pub impl @json.FromJson for WireStreamPosition with fn from_json(json, path) {
  let raw : Int64 = @json.from_json(json, path~)
  WireStreamPosition(raw) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Validated non-empty stream tail digest for a published ledger stream.
#derive(Eq, Compare, Hash, Debug)
pub struct WireStreamDigest {
  priv text : String
}

///|
/// Parses a `WireStreamDigest` (`1..256` non-blank printable characters).
pub fn WireStreamDigest::WireStreamDigest(
  text : String,
) -> WireStreamDigest raise WorkflowLedgerWireError {
  if validate_ledger_text(text, 256, false) is Some(reason) {
    raise InvalidStreamDigest(text~, reason~)
  }
  { text: text.trim().to_owned(), }
}

///|
/// Returns the validated stream digest string.
pub fn WireStreamDigest::to_string(self : WireStreamDigest) -> String {
  self.text
}

///|
pub impl Show for WireStreamDigest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireStreamDigest with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireStreamDigest with fn from_json(json, path) {
  match json {
    String(text) =>
      WireStreamDigest(text) catch {
        err => raise path.error(err.message())
      }
    _ => raise path.error("expected a string for WireStreamDigest")
  }
}

///|
/// Distinct source progress clocks (`IDX-1`): local store sequences and
/// published Git stream `(version, digest)` prefixes are never compared
/// numerically.
#derive(Eq, Debug)
pub(all) enum WireStreamSourceProgress {
  LocalStream(stream~ : WireStreamKey, sequence~ : WireStreamPosition)
  PublishedStream(
    stream_id~ : WireStreamKey,
    version~ : WireStreamPosition,
    digest~ : WireStreamDigest,
  )
}

///|
pub impl ToJson for WireStreamSourceProgress with fn to_json(self) {
  match self {
    LocalStream(stream~, sequence~) =>
      union_variant(
        "LocalStream",
        Json::object({
          "stream": stream.to_json(),
          "sequence": sequence.to_json(),
        }),
      )
    PublishedStream(stream_id~, version~, digest~) =>
      union_variant(
        "PublishedStream",
        Json::object({
          "stream_id": stream_id.to_json(),
          "version": version.to_json(),
          "digest": digest.to_json(),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireStreamSourceProgress with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "LocalStream" =>
      LocalStream(
        stream=required_field(payload, inner, "stream"),
        sequence=required_field(payload, inner, "sequence"),
      )
    "PublishedStream" =>
      PublishedStream(
        stream_id=required_field(payload, inner, "stream_id"),
        version=required_field(payload, inner, "version"),
        digest=required_field(payload, inner, "digest"),
      )
    other =>
      raise inner.error("\"\{other}\" is not LocalStream or PublishedStream")
  }
}

///|
/// Source freshness, coverage, schema version, and pending conflicts reported
/// on every workflow ledger report (`IDX-1`).
#derive(Eq, Debug)
pub(all) struct WireReportFreshness {
  scope : WireReportScope
  index_backend : WireReportIndexBackend
  projection_schema_version : Int32
  coverage : WireCoverageStatus
  published_commit_id : WireGitCommitId?
  stream_progress : ReadOnlyArray[WireStreamSourceProgress]
  pending_conflicts : ReadOnlyArray[WirePublicationConflict]
  set_aside_records : Int32
  set_aside_discoveries : Int32
  verified_at : UnixMillis
}

///|
pub impl ToJson for WireReportFreshness with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("scope", self.scope.to_json()),
    ("index_backend", self.index_backend.to_json()),
    ("projection_schema_version", @json.to_json(self.projection_schema_version)),
    ("coverage", self.coverage.to_json()),
    (
      "stream_progress",
      Json::array(self.stream_progress.iter().map(p => p.to_json()).collect()),
    ),
    (
      "pending_conflicts",
      Json::array(self.pending_conflicts.iter().map(c => c.to_json()).collect()),
    ),
    ("set_aside_records", @json.to_json(self.set_aside_records)),
    ("set_aside_discoveries", @json.to_json(self.set_aside_discoveries)),
    ("verified_at", self.verified_at.to_json()),
  ])
  if self.published_commit_id is Some(cid) {
    obj["published_commit_id"] = cid.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireReportFreshness with fn from_json(json, path) {
  let schema_v : Int32 = required_field(json, path, "projection_schema_version")
  guard schema_v >= 1 else {
    raise path
      .add_key("projection_schema_version")
      .error("projection_schema_version must be >= 1")
  }
  let stream_progress : Array[WireStreamSourceProgress] = required_field(
    json, path, "stream_progress",
  )
  let pending_conflicts : Array[WirePublicationConflict] = required_field(
    json, path, "pending_conflicts",
  )
  let set_aside_records : Int32 = optional_field(
    json, path, "set_aside_records",
  ).unwrap_or(0)
  guard set_aside_records >= 0 else {
    raise path
      .add_key("set_aside_records")
      .error("set_aside_records must not be negative")
  }
  let set_aside_discoveries : Int32 = optional_field(
    json, path, "set_aside_discoveries",
  ).unwrap_or(0)
  guard set_aside_discoveries >= 0 else {
    raise path
      .add_key("set_aside_discoveries")
      .error("set_aside_discoveries must not be negative")
  }
  {
    scope: required_field(json, path, "scope"),
    index_backend: required_field(json, path, "index_backend"),
    projection_schema_version: schema_v,
    coverage: required_field(json, path, "coverage"),
    published_commit_id: optional_field(json, path, "published_commit_id"),
    stream_progress: ReadOnlyArray::from_array(stream_progress),
    pending_conflicts: ReadOnlyArray::from_array(pending_conflicts),
    set_aside_records,
    set_aside_discoveries,
    verified_at: required_field(json, path, "verified_at"),
  }
}

///|
/// One Ready intent revision waiting in the backlog without a delivery link yet.
#derive(Eq, Debug)
pub(all) struct WireReadyBacklogItem {
  discovery_id : WireDiscoveryId
  title : WireDiscoveryTitle
  revision : WireRevisionNumber
  supersedes : WireRevisionNumber?
  intent_uri : WirePortableIntentUri?
  source_ref : WireSourceRef
  source_digest : WireSourceDigest
  producer : WireProducerRef
  rationale : WireRationale
  recorded_at : UnixMillis
  handed_off : Bool
}

///|
pub impl ToJson for WireReadyBacklogItem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("discovery_id", self.discovery_id.to_json()),
    ("title", self.title.to_json()),
    ("revision", self.revision.to_json()),
    ("source_ref", self.source_ref.to_json()),
    ("source_digest", self.source_digest.to_json()),
    ("producer", self.producer.to_json()),
    ("rationale", self.rationale.to_json()),
    ("recorded_at", self.recorded_at.to_json()),
    ("handed_off", Json::boolean(self.handed_off)),
  ])
  if self.supersedes is Some(s) {
    obj["supersedes"] = s.to_json()
  }
  if self.intent_uri is Some(u) {
    obj["intent_uri"] = u.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireReadyBacklogItem with fn from_json(json, path) {
  {
    discovery_id: required_field(json, path, "discovery_id"),
    title: required_field(json, path, "title"),
    revision: required_field(json, path, "revision"),
    supersedes: optional_field(json, path, "supersedes"),
    intent_uri: optional_field(json, path, "intent_uri"),
    source_ref: required_field(json, path, "source_ref"),
    source_digest: required_field(json, path, "source_digest"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
    recorded_at: required_field(json, path, "recorded_at"),
    handed_off: required_field(json, path, "handed_off"),
  }
}

///|
/// One verified intent handoff paired with its delivery links and any newer
/// superseding revision.
#derive(Eq, Debug)
pub(all) struct WireHandedOffRevisionItem {
  discovery_id : WireDiscoveryId
  title : WireDiscoveryTitle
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
  delivered_by_efforts : ReadOnlyArray[WireEffortId]
  delivered_in_releases : ReadOnlyArray[WireReleaseRef]
  superseded_by_revision : WireRevisionNumber?
  blockers : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireHandedOffRevisionItem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("discovery_id", self.discovery_id.to_json()),
    ("title", self.title.to_json()),
    ("revision", self.revision.to_json()),
    ("intent_uri", self.intent_uri.to_json()),
    ("source_digest", self.source_digest.to_json()),
    ("workflow", self.workflow.to_json()),
    ("workflow_digest", self.workflow_digest.to_json()),
    ("gate", self.gate.to_json()),
    (
      "evidence_refs",
      Json::array(self.evidence_refs.iter().map(e => e.to_json()).collect()),
    ),
    ("producer", self.producer.to_json()),
    ("rationale", self.rationale.to_json()),
    ("recorded_at", self.recorded_at.to_json()),
    (
      "delivered_by_efforts",
      Json::array(
        self.delivered_by_efforts.iter().map(e => e.to_json()).collect(),
      ),
    ),
    (
      "delivered_in_releases",
      Json::array(
        self.delivered_in_releases.iter().map(r => r.to_json()).collect(),
      ),
    ),
    ("blockers", Json::array(self.blockers.iter().map(Json::string).collect())),
  ])
  if self.superseded_by_revision is Some(r) {
    obj["superseded_by_revision"] = r.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireHandedOffRevisionItem with fn from_json(
  json,
  path,
) {
  let evidence_refs : Array[WireEvidenceRef] = required_field(
    json, path, "evidence_refs",
  )
  let delivered_by_efforts : Array[WireEffortId] = required_field(
    json, path, "delivered_by_efforts",
  )
  let delivered_in_releases : Array[WireReleaseRef] = required_field(
    json, path, "delivered_in_releases",
  )
  let blockers : Array[String] = required_field(json, path, "blockers")
  {
    discovery_id: required_field(json, path, "discovery_id"),
    title: required_field(json, path, "title"),
    revision: required_field(json, path, "revision"),
    intent_uri: required_field(json, path, "intent_uri"),
    source_digest: required_field(json, path, "source_digest"),
    workflow: required_field(json, path, "workflow"),
    workflow_digest: required_field(json, path, "workflow_digest"),
    gate: required_field(json, path, "gate"),
    evidence_refs: ReadOnlyArray::from_array(evidence_refs),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
    recorded_at: required_field(json, path, "recorded_at"),
    delivered_by_efforts: ReadOnlyArray::from_array(delivered_by_efforts),
    delivered_in_releases: ReadOnlyArray::from_array(delivered_in_releases),
    superseded_by_revision: optional_field(json, path, "superseded_by_revision"),
    blockers: ReadOnlyArray::from_array(blockers),
  }
}

///|
/// Non-blank, bounded (`1..160`) release substring filter for outcome reports.
#derive(Eq, Hash, Debug)
struct WireReleaseFilter {
  text : String
}

///|
/// Parses a trimmed non-blank release filter (`1..160` chars, no control chars).
pub fn WireReleaseFilter::WireReleaseFilter(
  text : String,
) -> WireReleaseFilter raise WorkflowLedgerWireError {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    raise InvalidReleaseFilter(text~, reason="release filter must not be blank")
  }
  let mut count = 0
  for c in trimmed {
    if c.to_int() < 0x20 || c.to_int() == 0x7f {
      raise InvalidReleaseFilter(
        text~,
        reason="release filter must not contain control characters",
      )
    }
    count += 1
  }
  if count > 160 {
    raise InvalidReleaseFilter(
      text~,
      reason="release filter must have at most 160 characters",
    )
  }
  { text: trimmed, }
}

///|
/// Returns the normalized release filter text.
pub fn WireReleaseFilter::to_string(self : WireReleaseFilter) -> String {
  self.text
}

///|
pub impl Show for WireReleaseFilter with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireReleaseFilter with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireReleaseFilter with fn from_json(json, path) {
  let raw : String = @json.from_json(json, path~)
  WireReleaseFilter::WireReleaseFilter(raw) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Closed classification of unresolved decisions surfaced in handoff and
/// history reports.
#derive(Eq, Hash, Debug)
pub(all) enum WireUnresolvedDecisionKind {
  DiscoveryWithoutRevision
  PendingReadinessDecision
  PublicationConflict
}

///|
/// Returns the canonical wire label for a `WireUnresolvedDecisionKind`.
pub fn WireUnresolvedDecisionKind::label(
  self : WireUnresolvedDecisionKind,
) -> String {
  match self {
    DiscoveryWithoutRevision => "DiscoveryWithoutRevision"
    PendingReadinessDecision => "PendingReadinessDecision"
    PublicationConflict => "PublicationConflict"
  }
}

///|
pub impl ToJson for WireUnresolvedDecisionKind with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireUnresolvedDecisionKind with fn from_json(
  json,
  path,
) {
  case_of_name(
    json,
    path,
    [DiscoveryWithoutRevision, PendingReadinessDecision, PublicationConflict],
    WireUnresolvedDecisionKind::label,
  )
}

///|
/// Unresolved product or publication decision surfaced in handoff and history
/// reports.
#derive(Eq, Debug)
pub(all) struct WireUnresolvedDecisionItem {
  subject : String
  kind : WireUnresolvedDecisionKind
  reason : String
}

///|
pub impl ToJson for WireUnresolvedDecisionItem with fn to_json(self) {
  Json::object({
    "subject": Json::string(self.subject),
    "kind": self.kind.to_json(),
    "reason": Json::string(self.reason),
  })
}

///|
pub impl @json.FromJson for WireUnresolvedDecisionItem with fn from_json(
  json,
  path,
) {
  let subject : String = required_field(json, path, "subject")
  let reason : String = required_field(json, path, "reason")
  guard !subject.trim().is_empty() else {
    raise path.add_key("subject").error("subject must not be empty")
  }
  guard !reason.trim().is_empty() else {
    raise path.add_key("reason").error("reason must not be empty")
  }
  { subject, kind: required_field(json, path, "kind"), reason, }
}

///|
/// Handoff & Ready backlog report (`ledger report handoffs`).
#derive(Eq, Debug)
pub(all) struct WireHandoffReportView {
  project : ProjectId
  filter_discovery : WireDiscoveryId?
  ready_backlog : ReadOnlyArray[WireReadyBacklogItem]
  handed_off : ReadOnlyArray[WireHandedOffRevisionItem]
  unresolved_decisions : ReadOnlyArray[WireUnresolvedDecisionItem]
  freshness : WireReportFreshness
}

///|
pub impl ToJson for WireHandoffReportView with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    (
      "ready_backlog",
      Json::array(self.ready_backlog.iter().map(i => i.to_json()).collect()),
    ),
    (
      "handed_off",
      Json::array(self.handed_off.iter().map(i => i.to_json()).collect()),
    ),
    (
      "unresolved_decisions",
      Json::array(
        self.unresolved_decisions.iter().map(i => i.to_json()).collect(),
      ),
    ),
    ("freshness", self.freshness.to_json()),
  ])
  if self.filter_discovery is Some(d) {
    obj["filter_discovery"] = d.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireHandoffReportView with fn from_json(json, path) {
  let ready_backlog : Array[WireReadyBacklogItem] = required_field(
    json, path, "ready_backlog",
  )
  let handed_off : Array[WireHandedOffRevisionItem] = required_field(
    json, path, "handed_off",
  )
  let unresolved_decisions : Array[WireUnresolvedDecisionItem] = required_field(
    json, path, "unresolved_decisions",
  )
  {
    project: required_field(json, path, "project"),
    filter_discovery: optional_field(json, path, "filter_discovery"),
    ready_backlog: ReadOnlyArray::from_array(ready_backlog),
    handed_off: ReadOnlyArray::from_array(handed_off),
    unresolved_decisions: ReadOnlyArray::from_array(unresolved_decisions),
    freshness: required_field(json, path, "freshness"),
  }
}

///|
/// One distinct pull request reached by an effort along with every distinct
/// membership path connecting the effort to that PR (`workflow-history`
/// Scenario: Overlapping effort).
#derive(Eq, Debug)
pub(all) struct WirePullRequestPathItem {
  pr : WirePullRequestRef
  state : WirePullRequestObservedState?
  authoritative : Bool
  paths : ReadOnlyArray[ReadOnlyArray[String]]
}

///|
pub impl ToJson for WirePullRequestPathItem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("pr", self.pr.to_json()),
    ("authoritative", Json::boolean(self.authoritative)),
    (
      "paths",
      Json::array(
        self.paths
        .iter()
        .map(p => Json::array(p.iter().map(Json::string).collect()))
        .collect(),
      ),
    ),
  ])
  if self.state is Some(st) {
    obj["state"] = st.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePullRequestPathItem with fn from_json(
  json,
  path,
) {
  let raw_paths : Array[Array[String]] = required_field(json, path, "paths")
  let paths = raw_paths.map(p => ReadOnlyArray::from_array(p))
  {
    pr: required_field(json, path, "pr"),
    state: optional_field(json, path, "state"),
    authoritative: required_field(json, path, "authoritative"),
    paths: ReadOnlyArray::from_array(paths),
  }
}

///|
/// One discovery revision delivered by an effort along with its connecting paths.
#derive(Eq, Debug)
pub(all) struct WireDeliveredRevisionPathItem {
  discovery_id : WireDiscoveryId
  revision : WireRevisionNumber
  paths : ReadOnlyArray[ReadOnlyArray[String]]
}

///|
pub impl ToJson for WireDeliveredRevisionPathItem with fn to_json(self) {
  Json::object({
    "discovery_id": self.discovery_id.to_json(),
    "revision": self.revision.to_json(),
    "paths": Json::array(
      self.paths
      .iter()
      .map(p => Json::array(p.iter().map(Json::string).collect()))
      .collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireDeliveredRevisionPathItem with fn from_json(
  json,
  path,
) {
  let raw_paths : Array[Array[String]] = required_field(json, path, "paths")
  let paths = raw_paths.map(p => ReadOnlyArray::from_array(p))
  {
    discovery_id: required_field(json, path, "discovery_id"),
    revision: required_field(json, path, "revision"),
    paths: ReadOnlyArray::from_array(paths),
  }
}

///|
/// Effort progress rollup with deduplicated distinct identities, overlapping
/// paths, revision links, blockers, and discrepancies.
#derive(Eq, Debug)
pub(all) struct WireEffortProgressItem {
  effort_id : WireEffortId
  kind : WireEffortKind
  title : WireDiscoveryTitle
  contributing_efforts : ReadOnlyArray[WireEffortId]
  delivered_revisions : ReadOnlyArray[WireDeliveredRevisionPathItem]
  distinct_work_items : ReadOnlyArray[WireWorkItemKey]
  distinct_runs : ReadOnlyArray[LiveRunId]
  distinct_prs : ReadOnlyArray[WirePullRequestPathItem]
  distinct_artifacts : ReadOnlyArray[String]
  distinct_work_count : Int32
  distinct_run_count : Int32
  distinct_pr_count : Int32
  distinct_artifact_count : Int32
  blockers : ReadOnlyArray[String]
  discrepancies : ReadOnlyArray[WireLedgerDiscrepancyRecord]
}

///|
pub impl ToJson for WireEffortProgressItem with fn to_json(self) {
  Json::object({
    "effort_id": self.effort_id.to_json(),
    "kind": self.kind.to_json(),
    "title": self.title.to_json(),
    "contributing_efforts": Json::array(
      self.contributing_efforts.iter().map(e => e.to_json()).collect(),
    ),
    "delivered_revisions": Json::array(
      self.delivered_revisions.iter().map(r => r.to_json()).collect(),
    ),
    "distinct_work_items": Json::array(
      self.distinct_work_items.iter().map(w => w.to_json()).collect(),
    ),
    "distinct_runs": Json::array(
      self.distinct_runs.iter().map(r => r.to_json()).collect(),
    ),
    "distinct_prs": Json::array(
      self.distinct_prs.iter().map(p => p.to_json()).collect(),
    ),
    "distinct_artifacts": Json::array(
      self.distinct_artifacts.iter().map(Json::string).collect(),
    ),
    "distinct_work_count": @json.to_json(self.distinct_work_count),
    "distinct_run_count": @json.to_json(self.distinct_run_count),
    "distinct_pr_count": @json.to_json(self.distinct_pr_count),
    "distinct_artifact_count": @json.to_json(self.distinct_artifact_count),
    "blockers": Json::array(self.blockers.iter().map(Json::string).collect()),
    "discrepancies": Json::array(
      self.discrepancies.iter().map(d => d.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireEffortProgressItem with fn from_json(json, path) {
  let contributing_efforts : Array[WireEffortId] = required_field(
    json, path, "contributing_efforts",
  )
  let delivered_revisions : Array[WireDeliveredRevisionPathItem] = required_field(
    json, path, "delivered_revisions",
  )
  let distinct_work_items : Array[WireWorkItemKey] = required_field(
    json, path, "distinct_work_items",
  )
  let distinct_runs : Array[LiveRunId] = required_field(
    json, path, "distinct_runs",
  )
  let distinct_prs : Array[WirePullRequestPathItem] = required_field(
    json, path, "distinct_prs",
  )
  let distinct_artifacts : Array[String] = required_field(
    json, path, "distinct_artifacts",
  )
  let distinct_work_count : Int32 = required_field(
    json, path, "distinct_work_count",
  )
  let distinct_run_count : Int32 = required_field(
    json, path, "distinct_run_count",
  )
  let distinct_pr_count : Int32 = required_field(
    json, path, "distinct_pr_count",
  )
  let distinct_artifact_count : Int32 = required_field(
    json, path, "distinct_artifact_count",
  )
  guard distinct_work_count == distinct_work_items.length() &&
    distinct_run_count == distinct_runs.length() &&
    distinct_pr_count == distinct_prs.length() &&
    distinct_artifact_count == distinct_artifacts.length() else {
    raise path.error("distinct counts must match distinct item array lengths")
  }
  let blockers : Array[String] = required_field(json, path, "blockers")
  let discrepancies : Array[WireLedgerDiscrepancyRecord] = required_field(
    json, path, "discrepancies",
  )
  {
    effort_id: required_field(json, path, "effort_id"),
    kind: required_field(json, path, "kind"),
    title: required_field(json, path, "title"),
    contributing_efforts: ReadOnlyArray::from_array(contributing_efforts),
    delivered_revisions: ReadOnlyArray::from_array(delivered_revisions),
    distinct_work_items: ReadOnlyArray::from_array(distinct_work_items),
    distinct_runs: ReadOnlyArray::from_array(distinct_runs),
    distinct_prs: ReadOnlyArray::from_array(distinct_prs),
    distinct_artifacts: ReadOnlyArray::from_array(distinct_artifacts),
    distinct_work_count,
    distinct_run_count,
    distinct_pr_count,
    distinct_artifact_count,
    blockers: ReadOnlyArray::from_array(blockers),
    discrepancies: ReadOnlyArray::from_array(discrepancies),
  }
}

///|
/// Progress-by-group report (`ledger report progress`).
#derive(Eq, Debug)
pub(all) struct WireProgressReportView {
  project : ProjectId
  filter_effort : WireEffortId?
  efforts : ReadOnlyArray[WireEffortProgressItem]
  freshness : WireReportFreshness
}

///|
pub impl ToJson for WireProgressReportView with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    (
      "efforts",
      Json::array(self.efforts.iter().map(e => e.to_json()).collect()),
    ),
    ("freshness", self.freshness.to_json()),
  ])
  if self.filter_effort is Some(e) {
    obj["filter_effort"] = e.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireProgressReportView with fn from_json(json, path) {
  let efforts : Array[WireEffortProgressItem] = required_field(
    json, path, "efforts",
  )
  {
    project: required_field(json, path, "project"),
    filter_effort: optional_field(json, path, "filter_effort"),
    efforts: ReadOnlyArray::from_array(efforts),
    freshness: required_field(json, path, "freshness"),
  }
}

///|
/// One recorded outcome assessment summary.
#derive(Eq, Debug)
pub(all) struct WireOutcomeAssessmentItem {
  fact_id : WireFactId
  status : WireGoalOutcomeStatus
  summary : WireRationale
  producer : WireProducerRef
  observed_at : UnixMillis
}

///|
pub impl ToJson for WireOutcomeAssessmentItem with fn to_json(self) {
  Json::object({
    "fact_id": self.fact_id.to_json(),
    "status": self.status.to_json(),
    "summary": self.summary.to_json(),
    "producer": self.producer.to_json(),
    "observed_at": self.observed_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireOutcomeAssessmentItem with fn from_json(
  json,
  path,
) {
  {
    fact_id: required_field(json, path, "fact_id"),
    status: required_field(json, path, "status"),
    summary: required_field(json, path, "summary"),
    producer: required_field(json, path, "producer"),
    observed_at: required_field(json, path, "observed_at"),
  }
}

///|
/// One recorded post-release feedback item linking a release back to its
/// originating discovery revision and any follow-up discovery.
#derive(Eq, Debug)
pub(all) struct WireReleaseFeedbackItem {
  fact_id : WireFactId
  origin_discovery : WireDiscoveryId
  origin_revision : WireRevisionNumber
  followup_discovery : WireDiscoveryId
  summary : WireRationale
  producer : WireProducerRef
  observed_at : UnixMillis
}

///|
pub impl ToJson for WireReleaseFeedbackItem with fn to_json(self) {
  Json::object({
    "fact_id": self.fact_id.to_json(),
    "origin_discovery": self.origin_discovery.to_json(),
    "origin_revision": self.origin_revision.to_json(),
    "followup_discovery": self.followup_discovery.to_json(),
    "summary": self.summary.to_json(),
    "producer": self.producer.to_json(),
    "observed_at": self.observed_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireReleaseFeedbackItem with fn from_json(
  json,
  path,
) {
  {
    fact_id: required_field(json, path, "fact_id"),
    origin_discovery: required_field(json, path, "origin_discovery"),
    origin_revision: required_field(json, path, "origin_revision"),
    followup_discovery: required_field(json, path, "followup_discovery"),
    summary: required_field(json, path, "summary"),
    producer: required_field(json, path, "producer"),
    observed_at: required_field(json, path, "observed_at"),
  }
}

///|
/// One release outcome rollup keeping unknown outcomes explicitly `Unknown`
/// with named missing evidence.
#derive(Eq, Debug)
pub(all) struct WireReleaseOutcomeItem {
  release : WireReleaseRef
  delivered_revision : WireDiscoveryRevisionRef?
  goal_status : WireGoalOutcomeStatus
  assessments : ReadOnlyArray[WireOutcomeAssessmentItem]
  missing_evidence : ReadOnlyArray[String]
  feedback : ReadOnlyArray[WireReleaseFeedbackItem]
}

///|
pub impl ToJson for WireReleaseOutcomeItem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("release", self.release.to_json()),
    ("goal_status", self.goal_status.to_json()),
    (
      "assessments",
      Json::array(self.assessments.iter().map(a => a.to_json()).collect()),
    ),
    (
      "missing_evidence",
      Json::array(self.missing_evidence.iter().map(Json::string).collect()),
    ),
    (
      "feedback",
      Json::array(self.feedback.iter().map(f => f.to_json()).collect()),
    ),
  ])
  if self.delivered_revision is Some(dr) {
    obj["delivered_revision"] = dr.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireReleaseOutcomeItem with fn from_json(json, path) {
  let assessments : Array[WireOutcomeAssessmentItem] = required_field(
    json, path, "assessments",
  )
  let missing_evidence : Array[String] = required_field(
    json, path, "missing_evidence",
  )
  let feedback : Array[WireReleaseFeedbackItem] = required_field(
    json, path, "feedback",
  )
  {
    release: required_field(json, path, "release"),
    delivered_revision: optional_field(json, path, "delivered_revision"),
    goal_status: required_field(json, path, "goal_status"),
    assessments: ReadOnlyArray::from_array(assessments),
    missing_evidence: ReadOnlyArray::from_array(missing_evidence),
    feedback: ReadOnlyArray::from_array(feedback),
  }
}

///|
/// One effort goal outcome rollup.
#derive(Eq, Debug)
pub(all) struct WireEffortOutcomeItem {
  effort_id : WireEffortId
  kind : WireEffortKind
  title : WireDiscoveryTitle
  goal_status : WireGoalOutcomeStatus
  assessments : ReadOnlyArray[WireOutcomeAssessmentItem]
  missing_evidence : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireEffortOutcomeItem with fn to_json(self) {
  Json::object({
    "effort_id": self.effort_id.to_json(),
    "kind": self.kind.to_json(),
    "title": self.title.to_json(),
    "goal_status": self.goal_status.to_json(),
    "assessments": Json::array(
      self.assessments.iter().map(a => a.to_json()).collect(),
    ),
    "missing_evidence": Json::array(
      self.missing_evidence.iter().map(Json::string).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireEffortOutcomeItem with fn from_json(json, path) {
  let assessments : Array[WireOutcomeAssessmentItem] = required_field(
    json, path, "assessments",
  )
  let missing_evidence : Array[String] = required_field(
    json, path, "missing_evidence",
  )
  {
    effort_id: required_field(json, path, "effort_id"),
    kind: required_field(json, path, "kind"),
    title: required_field(json, path, "title"),
    goal_status: required_field(json, path, "goal_status"),
    assessments: ReadOnlyArray::from_array(assessments),
    missing_evidence: ReadOnlyArray::from_array(missing_evidence),
  }
}

///|
/// Release and effort outcomes report (`ledger report outcomes`).
#derive(Eq, Debug)
pub(all) struct WireOutcomeReportView {
  project : ProjectId
  filter_release : WireReleaseFilter?
  filter_effort : WireEffortId?
  releases : ReadOnlyArray[WireReleaseOutcomeItem]
  efforts : ReadOnlyArray[WireEffortOutcomeItem]
  freshness : WireReportFreshness
}

///|
pub impl ToJson for WireOutcomeReportView with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    (
      "releases",
      Json::array(self.releases.iter().map(r => r.to_json()).collect()),
    ),
    (
      "efforts",
      Json::array(self.efforts.iter().map(e => e.to_json()).collect()),
    ),
    ("freshness", self.freshness.to_json()),
  ])
  if self.filter_release is Some(r) {
    obj["filter_release"] = r.to_json()
  }
  if self.filter_effort is Some(e) {
    obj["filter_effort"] = e.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireOutcomeReportView with fn from_json(json, path) {
  let releases : Array[WireReleaseOutcomeItem] = required_field(
    json, path, "releases",
  )
  let efforts : Array[WireEffortOutcomeItem] = required_field(
    json, path, "efforts",
  )
  {
    project: required_field(json, path, "project"),
    filter_release: optional_field(json, path, "filter_release"),
    filter_effort: optional_field(json, path, "filter_effort"),
    releases: ReadOnlyArray::from_array(releases),
    efforts: ReadOnlyArray::from_array(efforts),
    freshness: required_field(json, path, "freshness"),
  }
}

///|
/// Historical summary of one discovery with its revisions, handoffs, releases,
/// and follow-up discoveries.
#derive(Eq, Debug)
pub(all) struct WireHistoricalDiscoveryItem {
  discovery_id : WireDiscoveryId
  title : WireDiscoveryTitle
  lifecycle : WireDiscoveryLifecycle
  source_ref : WireSourceRef
  producer : WireProducerRef
  rationale : WireRationale
  revisions : ReadOnlyArray[WireLedgerRevision]
  handoffs : ReadOnlyArray[WireIntentHandoff]
  delivered_in_releases : ReadOnlyArray[WireReleaseRef]
  followup_discoveries : ReadOnlyArray[WireDiscoveryId]
}

///|
pub impl ToJson for WireHistoricalDiscoveryItem with fn to_json(self) {
  Json::object({
    "discovery_id": self.discovery_id.to_json(),
    "title": self.title.to_json(),
    "lifecycle": self.lifecycle.to_json(),
    "source_ref": self.source_ref.to_json(),
    "producer": self.producer.to_json(),
    "rationale": self.rationale.to_json(),
    "revisions": Json::array(
      self.revisions.iter().map(r => r.to_json()).collect(),
    ),
    "handoffs": Json::array(
      self.handoffs.iter().map(h => h.to_json()).collect(),
    ),
    "delivered_in_releases": Json::array(
      self.delivered_in_releases.iter().map(r => r.to_json()).collect(),
    ),
    "followup_discoveries": Json::array(
      self.followup_discoveries.iter().map(d => d.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireHistoricalDiscoveryItem with fn from_json(
  json,
  path,
) {
  let revisions : Array[WireLedgerRevision] = required_field(
    json, path, "revisions",
  )
  let handoffs : Array[WireIntentHandoff] = required_field(
    json, path, "handoffs",
  )
  let delivered_in_releases : Array[WireReleaseRef] = required_field(
    json, path, "delivered_in_releases",
  )
  let followup_discoveries : Array[WireDiscoveryId] = required_field(
    json, path, "followup_discoveries",
  )
  {
    discovery_id: required_field(json, path, "discovery_id"),
    title: required_field(json, path, "title"),
    lifecycle: required_field(json, path, "lifecycle"),
    source_ref: required_field(json, path, "source_ref"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
    revisions: ReadOnlyArray::from_array(revisions),
    handoffs: ReadOnlyArray::from_array(handoffs),
    delivered_in_releases: ReadOnlyArray::from_array(delivered_in_releases),
    followup_discoveries: ReadOnlyArray::from_array(followup_discoveries),
  }
}

///|
/// Closed classification of workflow ledger fact kinds recorded in the
/// chronological history timeline.
#derive(Eq, Hash, Debug)
pub(all) enum WireLedgerFactKind {
  DiscoveryRecorded
  RevisionRecorded
  DiscoveryDeferred
  DiscoveryWithdrawn
  IntentHandoffRecorded
  EffortRegistered
  LinkAdded
  LinkRemoved
  ObservationRecorded
  FactCorrected
  RecordSetAside
}

///|
/// Returns the canonical wire label for a `WireLedgerFactKind`.
pub fn WireLedgerFactKind::label(self : WireLedgerFactKind) -> String {
  match self {
    DiscoveryRecorded => "DiscoveryRecorded"
    RevisionRecorded => "RevisionRecorded"
    DiscoveryDeferred => "DiscoveryDeferred"
    DiscoveryWithdrawn => "DiscoveryWithdrawn"
    IntentHandoffRecorded => "IntentHandoffRecorded"
    EffortRegistered => "EffortRegistered"
    LinkAdded => "LinkAdded"
    LinkRemoved => "LinkRemoved"
    ObservationRecorded => "ObservationRecorded"
    FactCorrected => "FactCorrected"
    RecordSetAside => "RecordSetAside"
  }
}

///|
pub impl ToJson for WireLedgerFactKind with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireLedgerFactKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      DiscoveryRecorded,
      RevisionRecorded,
      DiscoveryDeferred,
      DiscoveryWithdrawn,
      IntentHandoffRecorded,
      EffortRegistered,
      LinkAdded,
      LinkRemoved,
      ObservationRecorded,
      FactCorrected,
      RecordSetAside,
    ],
    WireLedgerFactKind::label,
  )
}

///|
/// One ordered provenance entry in the historical timeline.
#derive(Eq, Debug)
pub(all) struct WireHistoryTimelineEntry {
  source_stream : String
  sequence : Int64
  fact_id : WireFactId
  fact_kind : WireLedgerFactKind
  summary : String
  producer : WireProducerRef
  recorded_at : UnixMillis
  corrected_by : ReadOnlyArray[WireFactId]
}

///|
pub impl ToJson for WireHistoryTimelineEntry with fn to_json(self) {
  Json::object({
    "source_stream": Json::string(self.source_stream),
    "sequence": @json.to_json(self.sequence),
    "fact_id": self.fact_id.to_json(),
    "fact_kind": self.fact_kind.to_json(),
    "summary": Json::string(self.summary),
    "producer": self.producer.to_json(),
    "recorded_at": self.recorded_at.to_json(),
    "corrected_by": Json::array(
      self.corrected_by.iter().map(f => f.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireHistoryTimelineEntry with fn from_json(
  json,
  path,
) {
  let source_stream : String = required_field(json, path, "source_stream")
  guard !source_stream.trim().is_empty() else {
    raise path.add_key("source_stream").error("source_stream must not be empty")
  }
  let sequence : Int64 = required_field(json, path, "sequence")
  guard sequence >= 1L else {
    raise path.add_key("sequence").error("sequence must be >= 1")
  }
  let corrected_by : Array[WireFactId] = required_field(
    json, path, "corrected_by",
  )
  {
    source_stream,
    sequence,
    fact_id: required_field(json, path, "fact_id"),
    fact_kind: required_field(json, path, "fact_kind"),
    summary: required_field(json, path, "summary"),
    producer: required_field(json, path, "producer"),
    recorded_at: required_field(json, path, "recorded_at"),
    corrected_by: ReadOnlyArray::from_array(corrected_by),
  }
}

///|
/// Full historical provenance report (`ledger report history`).
#derive(Eq, Debug)
pub(all) struct WireHistoryReportView {
  project : ProjectId
  filter_discovery : WireDiscoveryId?
  filter_effort : WireEffortId?
  discoveries : ReadOnlyArray[WireHistoricalDiscoveryItem]
  efforts : ReadOnlyArray[WireEffortProgressItem]
  timeline : ReadOnlyArray[WireHistoryTimelineEntry]
  unresolved_decisions : ReadOnlyArray[WireUnresolvedDecisionItem]
  freshness : WireReportFreshness
}

///|
pub impl ToJson for WireHistoryReportView with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    (
      "discoveries",
      Json::array(self.discoveries.iter().map(d => d.to_json()).collect()),
    ),
    (
      "efforts",
      Json::array(self.efforts.iter().map(e => e.to_json()).collect()),
    ),
    (
      "timeline",
      Json::array(self.timeline.iter().map(t => t.to_json()).collect()),
    ),
    (
      "unresolved_decisions",
      Json::array(
        self.unresolved_decisions.iter().map(u => u.to_json()).collect(),
      ),
    ),
    ("freshness", self.freshness.to_json()),
  ])
  if self.filter_discovery is Some(d) {
    obj["filter_discovery"] = d.to_json()
  }
  if self.filter_effort is Some(e) {
    obj["filter_effort"] = e.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireHistoryReportView with fn from_json(json, path) {
  let discoveries : Array[WireHistoricalDiscoveryItem] = required_field(
    json, path, "discoveries",
  )
  let efforts : Array[WireEffortProgressItem] = required_field(
    json, path, "efforts",
  )
  let timeline : Array[WireHistoryTimelineEntry] = required_field(
    json, path, "timeline",
  )
  let unresolved_decisions : Array[WireUnresolvedDecisionItem] = required_field(
    json, path, "unresolved_decisions",
  )
  {
    project: required_field(json, path, "project"),
    filter_discovery: optional_field(json, path, "filter_discovery"),
    filter_effort: optional_field(json, path, "filter_effort"),
    discoveries: ReadOnlyArray::from_array(discoveries),
    efforts: ReadOnlyArray::from_array(efforts),
    timeline: ReadOnlyArray::from_array(timeline),
    unresolved_decisions: ReadOnlyArray::from_array(unresolved_decisions),
    freshness: required_field(json, path, "freshness"),
  }
}

///|
/// Result of an explicit SQLite report index rebuild (`ledger report rebuild-index`).
#derive(Eq, Debug)
pub(all) struct WireReportIndexStatusView {
  project : ProjectId
  scope : WireReportScope
  index_backend : WireReportIndexBackend
  projection_schema_version : Int32
  rebuilt : Bool
  processed_fact_count : Int32
  indexed_entity_count : Int32
  indexed_link_count : Int32
  elapsed_ms : Int64
  freshness : WireReportFreshness
}

///|
pub impl ToJson for WireReportIndexStatusView with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "scope": self.scope.to_json(),
    "index_backend": self.index_backend.to_json(),
    "projection_schema_version": @json.to_json(self.projection_schema_version),
    "rebuilt": Json::boolean(self.rebuilt),
    "processed_fact_count": @json.to_json(self.processed_fact_count),
    "indexed_entity_count": @json.to_json(self.indexed_entity_count),
    "indexed_link_count": @json.to_json(self.indexed_link_count),
    "elapsed_ms": @json.to_json(self.elapsed_ms),
    "freshness": self.freshness.to_json(),
  })
}

///|
pub impl @json.FromJson for WireReportIndexStatusView with fn from_json(
  json,
  path,
) {
  let schema_v : Int32 = required_field(json, path, "projection_schema_version")
  let processed_fact_count : Int32 = required_field(
    json, path, "processed_fact_count",
  )
  let indexed_entity_count : Int32 = required_field(
    json, path, "indexed_entity_count",
  )
  let indexed_link_count : Int32 = required_field(
    json, path, "indexed_link_count",
  )
  let elapsed_ms : Int64 = required_field(json, path, "elapsed_ms")
  guard schema_v >= 1 &&
    processed_fact_count >= 0 &&
    indexed_entity_count >= 0 &&
    indexed_link_count >= 0 &&
    elapsed_ms >= 0L else {
    raise path.error("index status counts and schema version must be valid")
  }
  {
    project: required_field(json, path, "project"),
    scope: required_field(json, path, "scope"),
    index_backend: required_field(json, path, "index_backend"),
    projection_schema_version: schema_v,
    rebuilt: required_field(json, path, "rebuilt"),
    processed_fact_count,
    indexed_entity_count,
    indexed_link_count,
    elapsed_ms,
    freshness: required_field(json, path, "freshness"),
  }
}

///|
/// Request for `query_ledger_handoffs_report`.
#derive(Eq, Debug)
pub(all) struct QueryLedgerHandoffsReportRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  scope : WireReportScope
  discovery_id : WireDiscoveryId?
}

///|
pub impl ToJson for QueryLedgerHandoffsReportRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("scope", self.scope.to_json()),
  ])
  if self.workspace is Some(w) {
    obj["workspace"] = w.to_json()
  }
  if self.discovery_id is Some(d) {
    obj["discovery_id"] = d.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for QueryLedgerHandoffsReportRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    scope: optional_field(json, path, "scope").unwrap_or(Private),
    discovery_id: optional_field(json, path, "discovery_id"),
  }
}

///|
/// Request for `query_ledger_progress_report`.
#derive(Eq, Debug)
pub(all) struct QueryLedgerProgressReportRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  scope : WireReportScope
  effort_id : WireEffortId?
}

///|
pub impl ToJson for QueryLedgerProgressReportRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("scope", self.scope.to_json()),
  ])
  if self.workspace is Some(w) {
    obj["workspace"] = w.to_json()
  }
  if self.effort_id is Some(e) {
    obj["effort_id"] = e.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for QueryLedgerProgressReportRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    scope: optional_field(json, path, "scope").unwrap_or(Private),
    effort_id: optional_field(json, path, "effort_id"),
  }
}

///|
/// Request for `query_ledger_outcomes_report`.
#derive(Eq, Debug)
pub(all) struct QueryLedgerOutcomesReportRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  scope : WireReportScope
  release : WireReleaseFilter?
  effort_id : WireEffortId?
}

///|
pub impl ToJson for QueryLedgerOutcomesReportRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("scope", self.scope.to_json()),
  ])
  if self.workspace is Some(w) {
    obj["workspace"] = w.to_json()
  }
  if self.release is Some(r) {
    obj["release"] = r.to_json()
  }
  if self.effort_id is Some(e) {
    obj["effort_id"] = e.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for QueryLedgerOutcomesReportRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    scope: optional_field(json, path, "scope").unwrap_or(Private),
    release: optional_field(json, path, "release"),
    effort_id: optional_field(json, path, "effort_id"),
  }
}

///|
/// Request for `query_ledger_history_report`.
#derive(Eq, Debug)
pub(all) struct QueryLedgerHistoryReportRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  scope : WireReportScope
  discovery_id : WireDiscoveryId?
  effort_id : WireEffortId?
}

///|
pub impl ToJson for QueryLedgerHistoryReportRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("scope", self.scope.to_json()),
  ])
  if self.workspace is Some(w) {
    obj["workspace"] = w.to_json()
  }
  if self.discovery_id is Some(d) {
    obj["discovery_id"] = d.to_json()
  }
  if self.effort_id is Some(e) {
    obj["effort_id"] = e.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for QueryLedgerHistoryReportRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    scope: optional_field(json, path, "scope").unwrap_or(Private),
    discovery_id: optional_field(json, path, "discovery_id"),
    effort_id: optional_field(json, path, "effort_id"),
  }
}

///|
/// Request for `rebuild_ledger_report_index`.
#derive(Eq, Debug)
pub(all) struct RebuildLedgerReportIndexRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  scope : WireReportScope
}

///|
pub impl ToJson for RebuildLedgerReportIndexRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("scope", self.scope.to_json()),
  ])
  if self.workspace is Some(w) {
    obj["workspace"] = w.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RebuildLedgerReportIndexRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    scope: optional_field(json, path, "scope").unwrap_or(Private),
  }
}

///|
/// Reply from `query_ledger_handoffs_report`.
#derive(Eq, Debug)
pub(all) enum LedgerHandoffsReportReply {
  Ready(report~ : WireHandoffReportView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerHandoffsReportReply with fn to_json(self) {
  match self {
    Ready(report~) =>
      union_variant("Ready", Json::object({ "report": report.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerHandoffsReportReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => Ready(report=required_field(payload, inner, "report"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Reply from `query_ledger_progress_report`.
#derive(Eq, Debug)
pub(all) enum LedgerProgressReportReply {
  Ready(report~ : WireProgressReportView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerProgressReportReply with fn to_json(self) {
  match self {
    Ready(report~) =>
      union_variant("Ready", Json::object({ "report": report.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerProgressReportReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => Ready(report=required_field(payload, inner, "report"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Reply from `query_ledger_outcomes_report`.
#derive(Eq, Debug)
pub(all) enum LedgerOutcomesReportReply {
  Ready(report~ : WireOutcomeReportView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerOutcomesReportReply with fn to_json(self) {
  match self {
    Ready(report~) =>
      union_variant("Ready", Json::object({ "report": report.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerOutcomesReportReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => Ready(report=required_field(payload, inner, "report"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Reply from `query_ledger_history_report`.
#derive(Eq, Debug)
pub(all) enum LedgerHistoryReportReply {
  Ready(report~ : WireHistoryReportView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerHistoryReportReply with fn to_json(self) {
  match self {
    Ready(report~) =>
      union_variant("Ready", Json::object({ "report": report.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerHistoryReportReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => Ready(report=required_field(payload, inner, "report"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Reply from `rebuild_ledger_report_index`.
#derive(Eq, Debug)
pub(all) enum LedgerReportIndexStatusReply {
  Ready(status~ : WireReportIndexStatusView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerReportIndexStatusReply with fn to_json(self) {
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
pub impl @json.FromJson for LedgerReportIndexStatusReply with fn from_json(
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
/// Server RPC command for `query_ledger_handoffs_report`.
pub let query_ledger_handoffs_report : @proton_contract.Command[
  QueryLedgerHandoffsReportRequest,
  LedgerHandoffsReportReply,
] = @proton_contract.command("query_ledger_handoffs_report")

///|
/// Server RPC command for `query_ledger_progress_report`.
pub let query_ledger_progress_report : @proton_contract.Command[
  QueryLedgerProgressReportRequest,
  LedgerProgressReportReply,
] = @proton_contract.command("query_ledger_progress_report")

///|
/// Server RPC command for `query_ledger_outcomes_report`.
pub let query_ledger_outcomes_report : @proton_contract.Command[
  QueryLedgerOutcomesReportRequest,
  LedgerOutcomesReportReply,
] = @proton_contract.command("query_ledger_outcomes_report")

///|
/// Server RPC command for `query_ledger_history_report`.
pub let query_ledger_history_report : @proton_contract.Command[
  QueryLedgerHistoryReportRequest,
  LedgerHistoryReportReply,
] = @proton_contract.command("query_ledger_history_report")

///|
/// Server RPC command for `rebuild_ledger_report_index`.
pub let rebuild_ledger_report_index : @proton_contract.Command[
  RebuildLedgerReportIndexRequest,
  LedgerReportIndexStatusReply,
] = @proton_contract.command("rebuild_ledger_report_index")

///|
pub extend WireReportScope with ToJson::{to_json}

///|
pub extend WireReportIndexBackend with ToJson::{to_json}

///|
pub extend WireCoverageStatus with ToJson::{to_json}

///|
pub extend WireStreamKey with ToJson::{to_json}

///|
pub extend WireStreamPosition with ToJson::{to_json}

///|
pub extend WireStreamDigest with ToJson::{to_json}

///|
pub extend WireStreamSourceProgress with ToJson::{to_json}

///|
pub extend WireReportFreshness with ToJson::{to_json}

///|
pub extend WireReadyBacklogItem with ToJson::{to_json}

///|
pub extend WireHandedOffRevisionItem with ToJson::{to_json}

///|
pub extend WireReleaseFilter with ToJson::{to_json}

///|
pub extend WireUnresolvedDecisionKind with ToJson::{to_json}

///|
pub extend WireLedgerFactKind with ToJson::{to_json}

///|
pub extend WireUnresolvedDecisionItem with ToJson::{to_json}

///|
pub extend WireHandoffReportView with ToJson::{to_json}

///|
pub extend WirePullRequestPathItem with ToJson::{to_json}

///|
pub extend WireDeliveredRevisionPathItem with ToJson::{to_json}

///|
pub extend WireEffortProgressItem with ToJson::{to_json}

///|
pub extend WireProgressReportView with ToJson::{to_json}

///|
pub extend WireOutcomeAssessmentItem with ToJson::{to_json}

///|
pub extend WireReleaseFeedbackItem with ToJson::{to_json}

///|
pub extend WireReleaseOutcomeItem with ToJson::{to_json}

///|
pub extend WireEffortOutcomeItem with ToJson::{to_json}

///|
pub extend WireOutcomeReportView with ToJson::{to_json}

///|
pub extend WireHistoricalDiscoveryItem with ToJson::{to_json}

///|
pub extend WireHistoryTimelineEntry with ToJson::{to_json}

///|
pub extend WireHistoryReportView with ToJson::{to_json}

///|
pub extend WireReportIndexStatusView with ToJson::{to_json}

///|
pub extend QueryLedgerHandoffsReportRequest with ToJson::{to_json}

///|
pub extend QueryLedgerProgressReportRequest with ToJson::{to_json}

///|
pub extend QueryLedgerOutcomesReportRequest with ToJson::{to_json}

///|
pub extend QueryLedgerHistoryReportRequest with ToJson::{to_json}

///|
pub extend RebuildLedgerReportIndexRequest with ToJson::{to_json}

///|
pub extend LedgerHandoffsReportReply with ToJson::{to_json}

///|
pub extend LedgerProgressReportReply with ToJson::{to_json}

///|
pub extend LedgerOutcomesReportReply with ToJson::{to_json}

///|
pub extend LedgerHistoryReportReply with ToJson::{to_json}

///|
pub extend LedgerReportIndexStatusReply with ToJson::{to_json}
