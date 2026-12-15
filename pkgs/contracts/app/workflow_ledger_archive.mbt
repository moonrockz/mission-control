// Wire DTOs, smart-constructed identifiers, JSON codecs, and server RPC
// commands for workflow ledger retention, verified archiving, local compaction,
// and restoration (`add-workflow-ledger` Group 5, ARC-1).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.

///|
/// Stable identifier of a sealed workflow ledger archive summary (`1..128`
/// ASCII `[A-Za-z0-9_.:-]`, starting with a letter or digit).
#derive(Eq, Compare, Hash, Debug)
pub struct WireArchiveId {
  priv text : String
}

///|
/// Parses a `WireArchiveId`.
pub fn WireArchiveId::WireArchiveId(
  text : String,
) -> WireArchiveId raise WorkflowLedgerWireError {
  if validate_ledger_fact_id(text, 128) is Some(reason) {
    raise InvalidArchiveId(text~, reason~)
  }
  { text, }
}

///|
/// Returns the underlying archive identifier text.
pub fn WireArchiveId::to_string(self : WireArchiveId) -> String {
  self.text
}

///|
pub impl Show for WireArchiveId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireArchiveId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireArchiveId with fn from_json(json, path) {
  match json {
    String(text) =>
      WireArchiveId(text) catch {
        err => raise path.error(err.message())
      }
    _ => raise path.error("expected a string for WireArchiveId")
  }
}

///|
/// Stable identifier of an explicit workflow ledger retention hold (`1..128`
/// ASCII `[A-Za-z0-9_.:-]`, starting with a letter or digit).
#derive(Eq, Compare, Hash, Debug)
pub struct WireRetentionHoldId {
  priv text : String
}

///|
/// Parses a `WireRetentionHoldId`.
pub fn WireRetentionHoldId::WireRetentionHoldId(
  text : String,
) -> WireRetentionHoldId raise WorkflowLedgerWireError {
  if validate_ledger_fact_id(text, 128) is Some(reason) {
    raise InvalidRetentionHoldId(text~, reason~)
  }
  { text, }
}

///|
/// Returns the underlying retention hold identifier text.
pub fn WireRetentionHoldId::to_string(self : WireRetentionHoldId) -> String {
  self.text
}

///|
pub impl Show for WireRetentionHoldId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WireRetentionHoldId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireRetentionHoldId with fn from_json(json, path) {
  match json {
    String(text) =>
      WireRetentionHoldId(text) catch {
        err => raise path.error(err.message())
      }
    _ => raise path.error("expected a string for WireRetentionHoldId")
  }
}

///|
/// Retention lifecycle stage of a workflow ledger discovery or effort (`ARC-1`).
#derive(Eq, Hash, Debug)
pub(all) enum WireRetentionStage {
  Active
  Completed
  Archived
  LocallyCompacted
}

///|
/// Returns the canonical wire label for a `WireRetentionStage`.
pub fn WireRetentionStage::label(self : WireRetentionStage) -> String {
  match self {
    Active => "Active"
    Completed => "Completed"
    Archived => "Archived"
    LocallyCompacted => "LocallyCompacted"
  }
}

///|
pub impl ToJson for WireRetentionStage with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireRetentionStage with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Active, Completed, Archived, LocallyCompacted],
    WireRetentionStage::label,
  )
}

///|
/// Recorded completion disposition of a workflow ledger discovery or effort.
#derive(Eq, Hash, Debug)
pub(all) enum WireDisposition {
  Delivered
  Withdrawn
  Deferred
  Cancelled
  Superseded
}

///|
/// Returns the canonical wire label for a `WireDisposition`.
pub fn WireDisposition::label(self : WireDisposition) -> String {
  match self {
    Delivered => "Delivered"
    Withdrawn => "Withdrawn"
    Deferred => "Deferred"
    Cancelled => "Cancelled"
    Superseded => "Superseded"
  }
}

///|
pub impl ToJson for WireDisposition with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireDisposition with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Delivered, Withdrawn, Deferred, Cancelled, Superseded],
    WireDisposition::label,
  )
}

///|
/// Subject targeted by completion, hold, retention preview, or archive actions.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireRetentionSubject {
  Discovery(discovery_id~ : WireDiscoveryId)
  Effort(effort_id~ : WireEffortId)
}

///|
/// Returns a canonical stable subject key for logs and deterministic sorting.
pub fn WireRetentionSubject::key(self : WireRetentionSubject) -> String {
  match self {
    Discovery(discovery_id~) => "discovery:\{discovery_id}"
    Effort(effort_id~) => "effort:\{effort_id}"
  }
}

///|
pub impl ToJson for WireRetentionSubject with fn to_json(self) {
  match self {
    Discovery(discovery_id~) =>
      union_variant(
        "Discovery",
        Json::object({ "discovery_id": discovery_id.to_json() }),
      )
    Effort(effort_id~) =>
      union_variant(
        "Effort",
        Json::object({ "effort_id": effort_id.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for WireRetentionSubject with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Discovery" =>
      Discovery(discovery_id=required_field(payload, inner, "discovery_id"))
    "Effort" => Effort(effort_id=required_field(payload, inner, "effort_id"))
    other => raise inner.error("\"\{other}\" is not Discovery or Effort")
  }
}

///|
/// Class of detail evaluated by a retention rule (`ARC-1`).
#derive(Eq, Hash, Debug)
pub(all) enum WireRetentionDetailClass {
  SummaryOnly
  LocalAttemptDetail
  LocalDetailMirror
}

///|
/// Returns the canonical wire label for a `WireRetentionDetailClass`.
pub fn WireRetentionDetailClass::label(
  self : WireRetentionDetailClass,
) -> String {
  match self {
    SummaryOnly => "SummaryOnly"
    LocalAttemptDetail => "LocalAttemptDetail"
    LocalDetailMirror => "LocalDetailMirror"
  }
}

///|
pub impl ToJson for WireRetentionDetailClass with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireRetentionDetailClass with fn from_json(
  json,
  path,
) {
  case_of_name(
    json,
    path,
    [SummaryOnly, LocalAttemptDetail, LocalDetailMirror],
    WireRetentionDetailClass::label,
  )
}

///|
/// Action performed on a retention hold.
#derive(Eq, Hash, Debug)
pub(all) enum WireRetentionHoldAction {
  Place
  Release
}

///|
/// Returns the canonical wire label for a `WireRetentionHoldAction`.
pub fn WireRetentionHoldAction::label(self : WireRetentionHoldAction) -> String {
  match self {
    Place => "Place"
    Release => "Release"
  }
}

///|
pub impl ToJson for WireRetentionHoldAction with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireRetentionHoldAction with fn from_json(
  json,
  path,
) {
  case_of_name(json, path, [Place, Release], WireRetentionHoldAction::label)
}

///|
/// Lifecycle status of an explicit retention hold (makes active vs released
/// states mutually exclusive by construction).
#derive(Eq, Debug)
pub(all) enum WireRetentionHoldStatus {
  Active
  Released(
    released_at~ : UnixMillis,
    released_by~ : WireProducerRef,
    release_rationale~ : WireRationale,
  )
}

///|
/// Returns `true` when this hold status is `Active`.
pub fn WireRetentionHoldStatus::is_active(
  self : WireRetentionHoldStatus,
) -> Bool {
  self is Active
}

///|
pub impl ToJson for WireRetentionHoldStatus with fn to_json(self) {
  match self {
    Active => Json::string("Active")
    Released(released_at~, released_by~, release_rationale~) =>
      union_variant(
        "Released",
        Json::object({
          "released_at": released_at.to_json(),
          "released_by": released_by.to_json(),
          "release_rationale": release_rationale.to_json(),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireRetentionHoldStatus with fn from_json(
  json,
  path,
) {
  match json {
    String("Active") => Active
    _ => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Released" =>
          Released(
            released_at=required_field(payload, inner, "released_at"),
            released_by=required_field(payload, inner, "released_by"),
            release_rationale=required_field(
              payload, inner, "release_rationale",
            ),
          )
        other => raise inner.error("\"\{other}\" is not Active or Released")
      }
    }
  }
}

///|
/// Explicit retention hold record attached to a discovery or effort.
#derive(Eq, Debug)
pub(all) struct WireRetentionHoldView {
  hold_id : WireRetentionHoldId
  subject : WireRetentionSubject
  status : WireRetentionHoldStatus
  producer : WireProducerRef
  rationale : WireRationale
  placed_at : UnixMillis
}

///|
pub impl ToJson for WireRetentionHoldView with fn to_json(self) {
  Json::object({
    "hold_id": self.hold_id.to_json(),
    "subject": self.subject.to_json(),
    "status": self.status.to_json(),
    "producer": self.producer.to_json(),
    "rationale": self.rationale.to_json(),
    "placed_at": self.placed_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireRetentionHoldView with fn from_json(json, path) {
  {
    hold_id: required_field(json, path, "hold_id"),
    subject: required_field(json, path, "subject"),
    status: required_field(json, path, "status"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
    placed_at: required_field(json, path, "placed_at"),
  }
}

///|
/// Typed blocker preventing a subject from archiving or local compaction.
#derive(Eq, Debug)
pub(all) enum WireRetentionBlocker {
  NoPolicy(reason~ : String)
  NotCompleted(subject~ : String, reason~ : String)
  OpenChildEffort(effort_id~ : WireEffortId, reason~ : String)
  LinkedIntentInRefinement(
    discovery_id~ : WireDiscoveryId,
    revision~ : WireRevisionNumber,
    reason~ : String,
  )
  UnresolvedEvidence(subject~ : String, reason~ : String)
  UnresolvedConflict(stream~ : String, reason~ : String)
  PendingExport(stream~ : String, export_id~ : WireExportId?, reason~ : String)
  ActiveHold(hold_id~ : WireRetentionHoldId, reason~ : String)
  MinimumAgeNotMet(required_age_ms~ : Int64, actual_age_ms~ : Int64)
  NoRetainedSource(reason~ : String)
  RetainedSourceMismatch(reason~ : String)
  TrialRebuildDiverged(report_kind~ : String, reason~ : String)
}

///|
pub impl ToJson for WireRetentionBlocker with fn to_json(self) {
  match self {
    NoPolicy(reason~) =>
      union_variant(
        "NoPolicy",
        Json::object({ "reason": Json::string(reason) }),
      )
    NotCompleted(subject~, reason~) =>
      union_variant(
        "NotCompleted",
        Json::object({
          "subject": Json::string(subject),
          "reason": Json::string(reason),
        }),
      )
    OpenChildEffort(effort_id~, reason~) =>
      union_variant(
        "OpenChildEffort",
        Json::object({
          "effort_id": effort_id.to_json(),
          "reason": Json::string(reason),
        }),
      )
    LinkedIntentInRefinement(discovery_id~, revision~, reason~) =>
      union_variant(
        "LinkedIntentInRefinement",
        Json::object({
          "discovery_id": discovery_id.to_json(),
          "revision": revision.to_json(),
          "reason": Json::string(reason),
        }),
      )
    UnresolvedEvidence(subject~, reason~) =>
      union_variant(
        "UnresolvedEvidence",
        Json::object({
          "subject": Json::string(subject),
          "reason": Json::string(reason),
        }),
      )
    UnresolvedConflict(stream~, reason~) =>
      union_variant(
        "UnresolvedConflict",
        Json::object({
          "stream": Json::string(stream),
          "reason": Json::string(reason),
        }),
      )
    PendingExport(stream~, export_id~, reason~) => {
      let obj : Map[String, Json] = Map([
        ("stream", Json::string(stream)),
        ("reason", Json::string(reason)),
      ])
      if export_id is Some(eid) {
        obj["export_id"] = eid.to_json()
      }
      union_variant("PendingExport", Json::object(obj))
    }
    ActiveHold(hold_id~, reason~) =>
      union_variant(
        "ActiveHold",
        Json::object({
          "hold_id": hold_id.to_json(),
          "reason": Json::string(reason),
        }),
      )
    MinimumAgeNotMet(required_age_ms~, actual_age_ms~) =>
      union_variant(
        "MinimumAgeNotMet",
        Json::object({
          "required_age_ms": @json.to_json(required_age_ms),
          "actual_age_ms": @json.to_json(actual_age_ms),
        }),
      )
    NoRetainedSource(reason~) =>
      union_variant(
        "NoRetainedSource",
        Json::object({ "reason": Json::string(reason) }),
      )
    RetainedSourceMismatch(reason~) =>
      union_variant(
        "RetainedSourceMismatch",
        Json::object({ "reason": Json::string(reason) }),
      )
    TrialRebuildDiverged(report_kind~, reason~) =>
      union_variant(
        "TrialRebuildDiverged",
        Json::object({
          "report_kind": Json::string(report_kind),
          "reason": Json::string(reason),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireRetentionBlocker with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  fn non_empty_str(field : String) -> String raise @json.JsonDecodeError {
    let val : String = required_field(payload, inner, field)
    guard !val.trim().is_empty() else {
      raise inner.add_key(field).error("\{field} must not be empty")
    }
    val
  }
  match ctor {
    "NoPolicy" => NoPolicy(reason=non_empty_str("reason"))
    "NotCompleted" =>
      NotCompleted(
        subject=non_empty_str("subject"),
        reason=non_empty_str("reason"),
      )
    "OpenChildEffort" =>
      OpenChildEffort(
        effort_id=required_field(payload, inner, "effort_id"),
        reason=non_empty_str("reason"),
      )
    "LinkedIntentInRefinement" =>
      LinkedIntentInRefinement(
        discovery_id=required_field(payload, inner, "discovery_id"),
        revision=required_field(payload, inner, "revision"),
        reason=non_empty_str("reason"),
      )
    "UnresolvedEvidence" =>
      UnresolvedEvidence(
        subject=non_empty_str("subject"),
        reason=non_empty_str("reason"),
      )
    "UnresolvedConflict" =>
      UnresolvedConflict(
        stream=non_empty_str("stream"),
        reason=non_empty_str("reason"),
      )
    "PendingExport" =>
      PendingExport(
        stream=non_empty_str("stream"),
        export_id=optional_field(payload, inner, "export_id"),
        reason=non_empty_str("reason"),
      )
    "ActiveHold" =>
      ActiveHold(
        hold_id=required_field(payload, inner, "hold_id"),
        reason=non_empty_str("reason"),
      )
    "MinimumAgeNotMet" => {
      let required_age_ms : Int64 = required_field(
        payload, inner, "required_age_ms",
      )
      let actual_age_ms : Int64 = required_field(
        payload, inner, "actual_age_ms",
      )
      guard required_age_ms >= 0L else {
        raise inner
          .add_key("required_age_ms")
          .error("required_age_ms must be >= 0")
      }
      guard actual_age_ms >= 0L else {
        raise inner.add_key("actual_age_ms").error("actual_age_ms must be >= 0")
      }
      MinimumAgeNotMet(required_age_ms~, actual_age_ms~)
    }
    "NoRetainedSource" => NoRetainedSource(reason=non_empty_str("reason"))
    "RetainedSourceMismatch" =>
      RetainedSourceMismatch(reason=non_empty_str("reason"))
    "TrialRebuildDiverged" =>
      TrialRebuildDiverged(
        report_kind=non_empty_str("report_kind"),
        reason=non_empty_str("reason"),
      )
    other =>
      raise inner.error("\"\{other}\" is not a valid WireRetentionBlocker")
  }
}

///|
/// Verified retained source locator outside the local eviction set (`ARC-1`).
#derive(Eq, Debug)
pub(all) enum WireRetainedSourceLocator {
  GitJournal(
    branch~ : WireJournalBranchName,
    commit_id~ : WireGitCommitId,
    stream_id~ : WireStreamKey,
    version~ : WireStreamPosition,
    digest~ : WireStreamDigest,
  )
  RetainedArchiveCopy(
    location~ : WireSourceRef,
    digest~ : WirePreviewDigest,
    verified_at~ : UnixMillis,
  )
}

///|
pub impl ToJson for WireRetainedSourceLocator with fn to_json(self) {
  match self {
    GitJournal(branch~, commit_id~, stream_id~, version~, digest~) =>
      union_variant(
        "GitJournal",
        Json::object({
          "branch": branch.to_json(),
          "commit_id": commit_id.to_json(),
          "stream_id": stream_id.to_json(),
          "version": version.to_json(),
          "digest": digest.to_json(),
        }),
      )
    RetainedArchiveCopy(location~, digest~, verified_at~) =>
      union_variant(
        "RetainedArchiveCopy",
        Json::object({
          "location": location.to_json(),
          "digest": digest.to_json(),
          "verified_at": verified_at.to_json(),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireRetainedSourceLocator with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "GitJournal" => {
      let version : WireStreamPosition = required_field(
        payload, inner, "version",
      )
      guard version.to_int64() >= 1L else {
        raise inner
          .add_key("version")
          .error("GitJournal retained source version must be >= 1")
      }
      GitJournal(
        branch=required_field(payload, inner, "branch"),
        commit_id=required_field(payload, inner, "commit_id"),
        stream_id=required_field(payload, inner, "stream_id"),
        version~,
        digest=required_field(payload, inner, "digest"),
      )
    }
    "RetainedArchiveCopy" =>
      RetainedArchiveCopy(
        location=required_field(payload, inner, "location"),
        digest=required_field(payload, inner, "digest"),
        verified_at=required_field(payload, inner, "verified_at"),
      )
    other =>
      raise inner.error("\"\{other}\" is not GitJournal or RetainedArchiveCopy")
  }
}

///|
/// Immutable, versioned verified archive summary bound to covered stream
/// prefixes, projection schema version, distinct entity identities, and
/// retained source digests (`ARC-1`).
#derive(Eq, Debug)
pub(all) struct WireArchiveSummaryRecord {
  archive_schema_version : Int32
  archive_id : WireArchiveId
  project : ProjectId
  subject : WireRetentionSubject
  scope : WireReportScope
  stage : WireRetentionStage
  disposition : WireDisposition
  title : WireDiscoveryTitle
  rationale : WireRationale
  source_refs : ReadOnlyArray[WireSourceRef]
  revision_links : ReadOnlyArray[WireDiscoveryRevisionRef]
  workflow_digests : ReadOnlyArray[WorkflowDigest]
  evidence_refs : ReadOnlyArray[WireEvidenceRef]
  decision_fact_ids : ReadOnlyArray[WireFactId]
  distinct_pull_requests : ReadOnlyArray[WirePullRequestRef]
  distinct_runs : ReadOnlyArray[WireLiveRunRef]
  distinct_work_items : ReadOnlyArray[WireWorkItemKey]
  distinct_releases : ReadOnlyArray[WireReleaseRef]
  outcomes : ReadOnlyArray[WireOutcomeAssessmentItem]
  missing_evidence : ReadOnlyArray[String]
  distinct_work_count : Int32
  distinct_artifact_count : Int32
  covered_prefixes : ReadOnlyArray[WireStreamSourceProgress]
  projection_schema_version : Int32
  retained_sources : ReadOnlyArray[WireRetainedSourceLocator]
  summary_digest : WirePreviewDigest
  sealed_at : UnixMillis
}

///|
pub impl ToJson for WireArchiveSummaryRecord with fn to_json(self) {
  Json::object({
    "archive_schema_version": @json.to_json(self.archive_schema_version),
    "archive_id": self.archive_id.to_json(),
    "project": self.project.to_json(),
    "subject": self.subject.to_json(),
    "scope": self.scope.to_json(),
    "stage": self.stage.to_json(),
    "disposition": self.disposition.to_json(),
    "title": self.title.to_json(),
    "rationale": self.rationale.to_json(),
    "source_refs": Json::array(
      self.source_refs.iter().map(x => x.to_json()).collect(),
    ),
    "revision_links": Json::array(
      self.revision_links.iter().map(x => x.to_json()).collect(),
    ),
    "workflow_digests": Json::array(
      self.workflow_digests.iter().map(x => x.to_json()).collect(),
    ),
    "evidence_refs": Json::array(
      self.evidence_refs.iter().map(x => x.to_json()).collect(),
    ),
    "decision_fact_ids": Json::array(
      self.decision_fact_ids.iter().map(x => x.to_json()).collect(),
    ),
    "distinct_pull_requests": Json::array(
      self.distinct_pull_requests.iter().map(x => x.to_json()).collect(),
    ),
    "distinct_runs": Json::array(
      self.distinct_runs.iter().map(x => x.to_json()).collect(),
    ),
    "distinct_work_items": Json::array(
      self.distinct_work_items.iter().map(x => x.to_json()).collect(),
    ),
    "distinct_releases": Json::array(
      self.distinct_releases.iter().map(x => x.to_json()).collect(),
    ),
    "outcomes": Json::array(
      self.outcomes.iter().map(x => x.to_json()).collect(),
    ),
    "missing_evidence": Json::array(
      self.missing_evidence.iter().map(Json::string).collect(),
    ),
    "distinct_work_count": @json.to_json(self.distinct_work_count),
    "distinct_artifact_count": @json.to_json(self.distinct_artifact_count),
    "covered_prefixes": Json::array(
      self.covered_prefixes.iter().map(x => x.to_json()).collect(),
    ),
    "projection_schema_version": @json.to_json(self.projection_schema_version),
    "retained_sources": Json::array(
      self.retained_sources.iter().map(x => x.to_json()).collect(),
    ),
    "summary_digest": self.summary_digest.to_json(),
    "sealed_at": self.sealed_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireArchiveSummaryRecord with fn from_json(
  json,
  path,
) {
  let archive_schema_version : Int32 = required_field(
    json, path, "archive_schema_version",
  )
  guard archive_schema_version >= 1 else {
    raise path
      .add_key("archive_schema_version")
      .error("archive_schema_version must be >= 1")
  }
  let projection_schema_version : Int32 = required_field(
    json, path, "projection_schema_version",
  )
  guard projection_schema_version >= 1 else {
    raise path
      .add_key("projection_schema_version")
      .error("projection_schema_version must be >= 1")
  }
  let source_refs : Array[WireSourceRef] = required_field(
    json, path, "source_refs",
  )
  let revision_links : Array[WireDiscoveryRevisionRef] = required_field(
    json, path, "revision_links",
  )
  let workflow_digests : Array[WorkflowDigest] = required_field(
    json, path, "workflow_digests",
  )
  let evidence_refs : Array[WireEvidenceRef] = required_field(
    json, path, "evidence_refs",
  )
  let decision_fact_ids : Array[WireFactId] = required_field(
    json, path, "decision_fact_ids",
  )
  let distinct_pull_requests : Array[WirePullRequestRef] = required_field(
    json, path, "distinct_pull_requests",
  )
  let distinct_runs : Array[WireLiveRunRef] = required_field(
    json, path, "distinct_runs",
  )
  let distinct_work_items : Array[WireWorkItemKey] = required_field(
    json, path, "distinct_work_items",
  )
  let distinct_releases : Array[WireReleaseRef] = required_field(
    json, path, "distinct_releases",
  )
  let outcomes : Array[WireOutcomeAssessmentItem] = required_field(
    json, path, "outcomes",
  )
  let missing_evidence : Array[String] = required_field(
    json, path, "missing_evidence",
  )
  for item in missing_evidence {
    guard !item.trim().is_empty() else {
      raise path
        .add_key("missing_evidence")
        .error("missing_evidence entries must not be empty")
    }
  }
  let stage : WireRetentionStage = required_field(json, path, "stage")
  guard stage is (Archived | LocallyCompacted) else {
    raise path
      .add_key("stage")
      .error("archive summary stage must be Archived or LocallyCompacted")
  }
  let seen_prs : Map[String, Unit] = Map([])
  for pr in distinct_pull_requests {
    let k = pr.to_json().stringify()
    guard !seen_prs.contains(k) else {
      raise path
        .add_key("distinct_pull_requests")
        .error("distinct_pull_requests must not contain duplicates")
    }
    seen_prs[k] = ()
  }
  let seen_runs : Map[String, Unit] = Map([])
  for r in distinct_runs {
    let k = r.to_json().stringify()
    guard !seen_runs.contains(k) else {
      raise path
        .add_key("distinct_runs")
        .error("distinct_runs must not contain duplicates")
    }
    seen_runs[k] = ()
  }
  let seen_work : Map[String, Unit] = Map([])
  for w in distinct_work_items {
    let k = w.to_json().stringify()
    guard !seen_work.contains(k) else {
      raise path
        .add_key("distinct_work_items")
        .error("distinct_work_items must not contain duplicates")
    }
    seen_work[k] = ()
  }
  let seen_rels : Map[String, Unit] = Map([])
  for rel in distinct_releases {
    let k = rel.to_json().stringify()
    guard !seen_rels.contains(k) else {
      raise path
        .add_key("distinct_releases")
        .error("distinct_releases must not contain duplicates")
    }
    seen_rels[k] = ()
  }
  let distinct_work_count : Int32 = required_field(
    json, path, "distinct_work_count",
  )
  let distinct_artifact_count : Int32 = required_field(
    json, path, "distinct_artifact_count",
  )
  guard distinct_work_count ==
    distinct_work_items.length() + distinct_runs.length() else {
    raise path
      .add_key("distinct_work_count")
      .error(
        "distinct_work_count must equal distinct_work_items.length() + distinct_runs.length()",
      )
  }
  guard distinct_artifact_count ==
    distinct_pull_requests.length() + distinct_releases.length() else {
    raise path
      .add_key("distinct_artifact_count")
      .error(
        "distinct_artifact_count must equal distinct_pull_requests.length() + distinct_releases.length()",
      )
  }
  let covered_prefixes : Array[WireStreamSourceProgress] = required_field(
    json, path, "covered_prefixes",
  )
  let retained_sources : Array[WireRetainedSourceLocator] = required_field(
    json, path, "retained_sources",
  )
  {
    archive_schema_version,
    archive_id: required_field(json, path, "archive_id"),
    project: required_field(json, path, "project"),
    subject: required_field(json, path, "subject"),
    scope: required_field(json, path, "scope"),
    stage,
    disposition: required_field(json, path, "disposition"),
    title: required_field(json, path, "title"),
    rationale: required_field(json, path, "rationale"),
    source_refs: ReadOnlyArray::from_array(source_refs),
    revision_links: ReadOnlyArray::from_array(revision_links),
    workflow_digests: ReadOnlyArray::from_array(workflow_digests),
    evidence_refs: ReadOnlyArray::from_array(evidence_refs),
    decision_fact_ids: ReadOnlyArray::from_array(decision_fact_ids),
    distinct_pull_requests: ReadOnlyArray::from_array(distinct_pull_requests),
    distinct_runs: ReadOnlyArray::from_array(distinct_runs),
    distinct_work_items: ReadOnlyArray::from_array(distinct_work_items),
    distinct_releases: ReadOnlyArray::from_array(distinct_releases),
    outcomes: ReadOnlyArray::from_array(outcomes),
    missing_evidence: ReadOnlyArray::from_array(missing_evidence),
    distinct_work_count,
    distinct_artifact_count,
    covered_prefixes: ReadOnlyArray::from_array(covered_prefixes),
    projection_schema_version,
    retained_sources: ReadOnlyArray::from_array(retained_sources),
    summary_digest: required_field(json, path, "summary_digest"),
    sealed_at: required_field(json, path, "sealed_at"),
  }
}

///|
/// One late correction overlaid on top of a sealed immutable archive summary
/// (`Late observation` scenario).
#derive(Eq, Debug)
pub(all) struct WireLateCorrectionOverlay {
  fact_id : WireFactId
  corrects_fact : WireFactId
  stream_key : WireStreamKey
  sequence : WireStreamPosition
  resolution : WireCorrectionResolution
  rationale : WireRationale
  recorded_at : UnixMillis
}

///|
pub impl ToJson for WireLateCorrectionOverlay with fn to_json(self) {
  Json::object({
    "fact_id": self.fact_id.to_json(),
    "corrects_fact": self.corrects_fact.to_json(),
    "stream_key": self.stream_key.to_json(),
    "sequence": self.sequence.to_json(),
    "resolution": self.resolution.to_json(),
    "rationale": self.rationale.to_json(),
    "recorded_at": self.recorded_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLateCorrectionOverlay with fn from_json(
  json,
  path,
) {
  let sequence : WireStreamPosition = required_field(json, path, "sequence")
  guard sequence.to_int64() >= 1L else {
    raise path.add_key("sequence").error("sequence must be >= 1")
  }
  {
    fact_id: required_field(json, path, "fact_id"),
    corrects_fact: required_field(json, path, "corrects_fact"),
    stream_key: required_field(json, path, "stream_key"),
    sequence,
    resolution: required_field(json, path, "resolution"),
    rationale: required_field(json, path, "rationale"),
    recorded_at: required_field(json, path, "recorded_at"),
  }
}

///|
/// Eligibility decision for one candidate subject in a retention preview.
#derive(Eq, Debug)
pub(all) enum WireRetentionEligibility {
  Eligible(proposed_summary~ : WireArchiveSummaryRecord)
  Blocked(blockers~ : ReadOnlyArray[WireRetentionBlocker])
}

///|
pub impl ToJson for WireRetentionEligibility with fn to_json(self) {
  match self {
    Eligible(proposed_summary~) =>
      union_variant(
        "Eligible",
        Json::object({ "proposed_summary": proposed_summary.to_json() }),
      )
    Blocked(blockers~) =>
      union_variant(
        "Blocked",
        Json::object({
          "blockers": Json::array(
            blockers.iter().map(b => b.to_json()).collect(),
          ),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireRetentionEligibility with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Eligible" =>
      Eligible(
        proposed_summary=required_field(payload, inner, "proposed_summary"),
      )
    "Blocked" => {
      let blockers : Array[WireRetentionBlocker] = required_field(
        payload, inner, "blockers",
      )
      guard !blockers.is_empty() else {
        raise inner.add_key("blockers").error("blockers must not be empty")
      }
      Blocked(blockers=ReadOnlyArray::from_array(blockers))
    }
    other => raise inner.error("\"\{other}\" is not Eligible or Blocked")
  }
}

///|
/// Local compaction eligibility decision for one candidate subject in a
/// retention preview (prevents representing eligible + non-empty blockers).
#derive(Eq, Debug)
pub(all) enum WireCompactionEligibility {
  Eligible
  Blocked(blockers~ : ReadOnlyArray[WireRetentionBlocker])
}

///|
/// Returns `true` when this compaction decision is `Eligible`.
pub fn WireCompactionEligibility::is_eligible(
  self : WireCompactionEligibility,
) -> Bool {
  self is Eligible
}

///|
pub impl ToJson for WireCompactionEligibility with fn to_json(self) {
  match self {
    Eligible => Json::string("Eligible")
    Blocked(blockers~) =>
      union_variant(
        "Blocked",
        Json::object({
          "blockers": Json::array(
            blockers.iter().map(b => b.to_json()).collect(),
          ),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireCompactionEligibility with fn from_json(
  json,
  path,
) {
  match json {
    String("Eligible") => Eligible
    _ => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Blocked" => {
          let blockers : Array[WireRetentionBlocker] = required_field(
            payload, inner, "blockers",
          )
          guard !blockers.is_empty() else {
            raise inner.add_key("blockers").error("blockers must not be empty")
          }
          Blocked(blockers=ReadOnlyArray::from_array(blockers))
        }
        other => raise inner.error("\"\{other}\" is not Eligible or Blocked")
      }
    }
  }
}

///|
/// Per-subject entry returned by `preview_ledger_retention`.
#derive(Eq, Debug)
pub(all) struct WireRetentionCandidatePreview {
  subject : WireRetentionSubject
  title : WireDiscoveryTitle
  current_stage : WireRetentionStage
  disposition : WireDisposition?
  active_holds : ReadOnlyArray[WireRetentionHoldView]
  eligibility : WireRetentionEligibility
  compaction : WireCompactionEligibility
  preview_digest : WirePreviewDigest
}

///|
pub impl ToJson for WireRetentionCandidatePreview with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("subject", self.subject.to_json()),
    ("title", self.title.to_json()),
    ("current_stage", self.current_stage.to_json()),
    (
      "active_holds",
      Json::array(self.active_holds.iter().map(h => h.to_json()).collect()),
    ),
    ("eligibility", self.eligibility.to_json()),
    ("compaction", self.compaction.to_json()),
    ("preview_digest", self.preview_digest.to_json()),
  ])
  if self.disposition is Some(d) {
    obj["disposition"] = d.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireRetentionCandidatePreview with fn from_json(
  json,
  path,
) {
  let current_stage : WireRetentionStage = required_field(
    json, path, "current_stage",
  )
  let active_holds : Array[WireRetentionHoldView] = required_field(
    json, path, "active_holds",
  )
  let compaction : WireCompactionEligibility = required_field(
    json, path, "compaction",
  )
  if compaction is Eligible {
    guard current_stage is Archived else {
      raise path
        .add_key("compaction")
        .error("compaction can only be Eligible when current_stage is Archived")
    }
  }
  {
    subject: required_field(json, path, "subject"),
    title: required_field(json, path, "title"),
    current_stage,
    disposition: optional_field(json, path, "disposition"),
    active_holds: ReadOnlyArray::from_array(active_holds),
    eligibility: required_field(json, path, "eligibility"),
    compaction,
    preview_digest: required_field(json, path, "preview_digest"),
  }
}

///|
/// Full retention preview returned by `preview_ledger_retention` (strictly
/// read-only; changes no data).
#derive(Eq, Debug)
pub(all) struct WireRetentionPreviewView {
  project : ProjectId
  scope : WireReportScope
  detail_class : WireRetentionDetailClass
  policy_configured : Bool
  candidates : ReadOnlyArray[WireRetentionCandidatePreview]
  evaluated_at : UnixMillis
}

///|
pub impl ToJson for WireRetentionPreviewView with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "scope": self.scope.to_json(),
    "detail_class": self.detail_class.to_json(),
    "policy_configured": Json::boolean(self.policy_configured),
    "candidates": Json::array(
      self.candidates.iter().map(c => c.to_json()).collect(),
    ),
    "evaluated_at": self.evaluated_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireRetentionPreviewView with fn from_json(
  json,
  path,
) {
  let candidates : Array[WireRetentionCandidatePreview] = required_field(
    json, path, "candidates",
  )
  {
    project: required_field(json, path, "project"),
    scope: required_field(json, path, "scope"),
    detail_class: required_field(json, path, "detail_class"),
    policy_configured: required_field(json, path, "policy_configured"),
    candidates: ReadOnlyArray::from_array(candidates),
    evaluated_at: required_field(json, path, "evaluated_at"),
  }
}

///|
/// Explicit local compaction scope report (`Retention limits -> Scope of
/// savings`): names local detail removed and never claims remote storage
/// reclaimed.
#derive(Eq, Debug)
pub(all) struct WireCompactionScopeReport {
  project : ProjectId
  archive_id : WireArchiveId
  subject : WireRetentionSubject
  detail_class : WireRetentionDetailClass
  local_detail_removed : ReadOnlyArray[String]
  retained_sources_verified : ReadOnlyArray[WireRetainedSourceLocator]
  trial_rebuild_verified : Bool
  remote_storage_reclaimed : Bool
  scope_note : String
  compacted_at : UnixMillis
}

///|
pub impl ToJson for WireCompactionScopeReport with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "archive_id": self.archive_id.to_json(),
    "subject": self.subject.to_json(),
    "detail_class": self.detail_class.to_json(),
    "local_detail_removed": Json::array(
      self.local_detail_removed.iter().map(Json::string).collect(),
    ),
    "retained_sources_verified": Json::array(
      self.retained_sources_verified.iter().map(x => x.to_json()).collect(),
    ),
    "trial_rebuild_verified": Json::boolean(self.trial_rebuild_verified),
    "remote_storage_reclaimed": Json::boolean(self.remote_storage_reclaimed),
    "scope_note": Json::string(self.scope_note),
    "compacted_at": self.compacted_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireCompactionScopeReport with fn from_json(
  json,
  path,
) {
  let detail_class : WireRetentionDetailClass = required_field(
    json, path, "detail_class",
  )
  guard !(detail_class is SummaryOnly) else {
    raise path
      .add_key("detail_class")
      .error("local compaction cannot target SummaryOnly")
  }
  let local_detail_removed : Array[String] = required_field(
    json, path, "local_detail_removed",
  )
  guard !local_detail_removed.is_empty() else {
    raise path
      .add_key("local_detail_removed")
      .error("local_detail_removed must not be empty")
  }
  for item in local_detail_removed {
    guard !item.trim().is_empty() else {
      raise path
        .add_key("local_detail_removed")
        .error("local_detail_removed entries must not be empty")
    }
  }
  let retained_sources_verified : Array[WireRetainedSourceLocator] = required_field(
    json, path, "retained_sources_verified",
  )
  guard !retained_sources_verified.is_empty() else {
    raise path
      .add_key("retained_sources_verified")
      .error("retained_sources_verified must not be empty")
  }
  let trial_rebuild_verified : Bool = required_field(
    json, path, "trial_rebuild_verified",
  )
  guard trial_rebuild_verified else {
    raise path
      .add_key("trial_rebuild_verified")
      .error("trial_rebuild_verified must be true for a completed compaction")
  }
  let remote_storage_reclaimed : Bool = required_field(
    json, path, "remote_storage_reclaimed",
  )
  guard !remote_storage_reclaimed else {
    raise path
      .add_key("remote_storage_reclaimed")
      .error("local compaction never reclaims remote storage")
  }
  let scope_note : String = required_field(json, path, "scope_note")
  guard !scope_note.trim().is_empty() else {
    raise path.add_key("scope_note").error("scope_note must not be empty")
  }
  {
    project: required_field(json, path, "project"),
    archive_id: required_field(json, path, "archive_id"),
    subject: required_field(json, path, "subject"),
    detail_class,
    local_detail_removed: ReadOnlyArray::from_array(local_detail_removed),
    retained_sources_verified: ReadOnlyArray::from_array(
      retained_sources_verified,
    ),
    trial_rebuild_verified,
    remote_storage_reclaimed,
    scope_note,
    compacted_at: required_field(json, path, "compacted_at"),
  }
}

///|
/// One execution-attempt detail record associated with an archived subject.
#derive(Eq, Debug)
pub(all) struct WireArchivedAttemptDetail {
  run : WireLiveRunRef
  outcome : WireRunObservedOutcome
  recorded_at : UnixMillis
  source_revision : WireSourceRevision
  rationale : WireRationale
}

///|
pub impl ToJson for WireArchivedAttemptDetail with fn to_json(self) {
  Json::object({
    "run": self.run.to_json(),
    "outcome": self.outcome.to_json(),
    "recorded_at": self.recorded_at.to_json(),
    "source_revision": self.source_revision.to_json(),
    "rationale": self.rationale.to_json(),
  })
}

///|
pub impl @json.FromJson for WireArchivedAttemptDetail with fn from_json(
  json,
  path,
) {
  {
    run: required_field(json, path, "run"),
    outcome: required_field(json, path, "outcome"),
    recorded_at: required_field(json, path, "recorded_at"),
    source_revision: required_field(json, path, "source_revision"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Availability of granular local execution-attempt detail (`Missing detail`
/// scenario).
#derive(Eq, Debug)
pub(all) enum WireArchiveDetailAvailability {
  NotRequested
  Available(attempts~ : ReadOnlyArray[WireArchivedAttemptDetail])
  DetailUnavailable(
    reason~ : String,
    archive_id~ : WireArchiveId,
    summary_digest~ : WirePreviewDigest,
    retained_sources~ : ReadOnlyArray[WireRetainedSourceLocator],
  )
}

///|
pub impl ToJson for WireArchiveDetailAvailability with fn to_json(self) {
  match self {
    NotRequested => Json::string("NotRequested")
    Available(attempts~) =>
      union_variant(
        "Available",
        Json::object({
          "attempts": Json::array(
            attempts.iter().map(a => a.to_json()).collect(),
          ),
        }),
      )
    DetailUnavailable(reason~, archive_id~, summary_digest~, retained_sources~) =>
      union_variant(
        "DetailUnavailable",
        Json::object({
          "reason": Json::string(reason),
          "archive_id": archive_id.to_json(),
          "summary_digest": summary_digest.to_json(),
          "retained_sources": Json::array(
            retained_sources.iter().map(x => x.to_json()).collect(),
          ),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireArchiveDetailAvailability with fn from_json(
  json,
  path,
) {
  match json {
    String("NotRequested") => NotRequested
    _ => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Available" => {
          let attempts : Array[WireArchivedAttemptDetail] = required_field(
            payload, inner, "attempts",
          )
          Available(attempts=ReadOnlyArray::from_array(attempts))
        }
        "DetailUnavailable" => {
          let reason : String = required_field(payload, inner, "reason")
          guard !reason.trim().is_empty() else {
            raise inner.add_key("reason").error("reason must not be empty")
          }
          let retained_sources : Array[WireRetainedSourceLocator] = required_field(
            payload, inner, "retained_sources",
          )
          DetailUnavailable(
            reason~,
            archive_id=required_field(payload, inner, "archive_id"),
            summary_digest=required_field(payload, inner, "summary_digest"),
            retained_sources=ReadOnlyArray::from_array(retained_sources),
          )
        }
        other =>
          raise inner.error(
            "\"\{other}\" is not NotRequested, Available, or DetailUnavailable",
          )
      }
    }
  }
}

///|
/// Detailed view of a sealed archive summary together with late-correction
/// overlays and attempt-detail availability.
#derive(Eq, Debug)
pub(all) struct WireArchiveDetailView {
  summary : WireArchiveSummaryRecord
  late_corrections : ReadOnlyArray[WireLateCorrectionOverlay]
  detail_availability : WireArchiveDetailAvailability
}

///|
pub impl ToJson for WireArchiveDetailView with fn to_json(self) {
  Json::object({
    "summary": self.summary.to_json(),
    "late_corrections": Json::array(
      self.late_corrections.iter().map(c => c.to_json()).collect(),
    ),
    "detail_availability": self.detail_availability.to_json(),
  })
}

///|
pub impl @json.FromJson for WireArchiveDetailView with fn from_json(json, path) {
  let summary : WireArchiveSummaryRecord = required_field(json, path, "summary")
  let late_corrections : Array[WireLateCorrectionOverlay] = required_field(
    json, path, "late_corrections",
  )
  let detail_availability : WireArchiveDetailAvailability = required_field(
    json, path, "detail_availability",
  )
  match detail_availability {
    NotRequested => ()
    Available(..) => {
      guard !(summary.stage is LocallyCompacted) else {
        raise path
          .add_key("detail_availability")
          .error("LocallyCompacted archive cannot have Available detail")
      }
    }
    DetailUnavailable(archive_id~, summary_digest~, ..) => {
      guard archive_id == summary.archive_id else {
        raise path
          .add_key("detail_availability")
          .error("DetailUnavailable archive_id must match summary.archive_id")
      }
      guard summary_digest == summary.summary_digest else {
        raise path
          .add_key("detail_availability")
          .error(
            "DetailUnavailable summary_digest must match summary.summary_digest",
          )
      }
    }
  }
  {
    summary,
    late_corrections: ReadOnlyArray::from_array(late_corrections),
    detail_availability,
  }
}

///|
/// Result of recording a subject completion disposition.
#derive(Eq, Debug)
pub(all) struct WireCompletionRecordView {
  project : ProjectId
  subject : WireRetentionSubject
  stage : WireRetentionStage
  disposition : WireDisposition
  producer : WireProducerRef
  rationale : WireRationale
  completed_at : UnixMillis
}

///|
pub impl ToJson for WireCompletionRecordView with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "subject": self.subject.to_json(),
    "stage": self.stage.to_json(),
    "disposition": self.disposition.to_json(),
    "producer": self.producer.to_json(),
    "rationale": self.rationale.to_json(),
    "completed_at": self.completed_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireCompletionRecordView with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    subject: required_field(json, path, "subject"),
    stage: required_field(json, path, "stage"),
    disposition: required_field(json, path, "disposition"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
    completed_at: required_field(json, path, "completed_at"),
  }
}

///|
/// Result of restoring compacted local detail from a verified retained source.
#derive(Eq, Debug)
pub(all) struct WireDetailRestorationView {
  project : ProjectId
  archive_id : WireArchiveId
  subject : WireRetentionSubject
  restored_attempts_count : Int32
  verified_source : WireRetainedSourceLocator
  restored_at : UnixMillis
}

///|
pub impl ToJson for WireDetailRestorationView with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "archive_id": self.archive_id.to_json(),
    "subject": self.subject.to_json(),
    "restored_attempts_count": @json.to_json(self.restored_attempts_count),
    "verified_source": self.verified_source.to_json(),
    "restored_at": self.restored_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireDetailRestorationView with fn from_json(
  json,
  path,
) {
  let restored_attempts_count : Int32 = required_field(
    json, path, "restored_attempts_count",
  )
  guard restored_attempts_count >= 0 else {
    raise path
      .add_key("restored_attempts_count")
      .error("restored_attempts_count must be >= 0")
  }
  {
    project: required_field(json, path, "project"),
    archive_id: required_field(json, path, "archive_id"),
    subject: required_field(json, path, "subject"),
    restored_attempts_count,
    verified_source: required_field(json, path, "verified_source"),
    restored_at: required_field(json, path, "restored_at"),
  }
}

// --- RPC Requests & Replies ---

///|
/// Request for `record_ledger_completion`.
#derive(Eq, Debug)
pub(all) struct RecordLedgerCompletionRequest {
  project : ProjectId
  subject : WireRetentionSubject
  disposition : WireDisposition
  producer : WireProducerRef
  rationale : WireRationale
}

///|
pub impl ToJson for RecordLedgerCompletionRequest with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "subject": self.subject.to_json(),
    "disposition": self.disposition.to_json(),
    "producer": self.producer.to_json(),
    "rationale": self.rationale.to_json(),
  })
}

///|
pub impl @json.FromJson for RecordLedgerCompletionRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    subject: required_field(json, path, "subject"),
    disposition: required_field(json, path, "disposition"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Reply for `record_ledger_completion`.
#derive(Eq, Debug)
pub(all) enum LedgerCompletionReply {
  Recorded(completion~ : WireCompletionRecordView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerCompletionReply with fn to_json(self) {
  match self {
    Recorded(completion~) =>
      union_variant(
        "Recorded",
        Json::object({ "completion": completion.to_json() }),
      )
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerCompletionReply with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Recorded" =>
      Recorded(completion=required_field(payload, inner, "completion"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Recorded or Refused")
  }
}

///|
/// Request for `manage_ledger_retention_hold`.
#derive(Eq, Debug)
pub(all) struct ManageLedgerRetentionHoldRequest {
  project : ProjectId
  action : WireRetentionHoldAction
  hold_id : WireRetentionHoldId
  subject : WireRetentionSubject
  producer : WireProducerRef
  rationale : WireRationale
}

///|
pub impl ToJson for ManageLedgerRetentionHoldRequest with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "action": self.action.to_json(),
    "hold_id": self.hold_id.to_json(),
    "subject": self.subject.to_json(),
    "producer": self.producer.to_json(),
    "rationale": self.rationale.to_json(),
  })
}

///|
pub impl @json.FromJson for ManageLedgerRetentionHoldRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    action: required_field(json, path, "action"),
    hold_id: required_field(json, path, "hold_id"),
    subject: required_field(json, path, "subject"),
    producer: required_field(json, path, "producer"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Reply for `manage_ledger_retention_hold`.
#derive(Eq, Debug)
pub(all) enum LedgerRetentionHoldReply {
  Recorded(hold~ : WireRetentionHoldView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerRetentionHoldReply with fn to_json(self) {
  match self {
    Recorded(hold~) =>
      union_variant("Recorded", Json::object({ "hold": hold.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerRetentionHoldReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Recorded" => Recorded(hold=required_field(payload, inner, "hold"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Recorded or Refused")
  }
}

///|
/// Request for `preview_ledger_retention`.
#derive(Eq, Debug)
pub(all) struct PreviewLedgerRetentionRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  scope : WireReportScope
  detail_class : WireRetentionDetailClass
  subject : WireRetentionSubject?
}

///|
pub impl ToJson for PreviewLedgerRetentionRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("scope", self.scope.to_json()),
    ("detail_class", self.detail_class.to_json()),
  ])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  if self.subject is Some(sub) {
    obj["subject"] = sub.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for PreviewLedgerRetentionRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    scope: required_field(json, path, "scope"),
    detail_class: required_field(json, path, "detail_class"),
    subject: optional_field(json, path, "subject"),
  }
}

///|
/// Reply for `preview_ledger_retention`.
#derive(Eq, Debug)
pub(all) enum LedgerRetentionPreviewReply {
  Ready(preview~ : WireRetentionPreviewView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerRetentionPreviewReply with fn to_json(self) {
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
pub impl @json.FromJson for LedgerRetentionPreviewReply with fn from_json(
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
/// Request for `confirm_ledger_archive`.
#derive(Eq, Debug)
pub(all) struct ConfirmLedgerArchiveRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  scope : WireReportScope
  subject : WireRetentionSubject
  expected_digest : WirePreviewDigest
  retain_snapshot : Bool
}

///|
pub impl ToJson for ConfirmLedgerArchiveRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("scope", self.scope.to_json()),
    ("subject", self.subject.to_json()),
    ("expected_digest", self.expected_digest.to_json()),
    ("retain_snapshot", Json::boolean(self.retain_snapshot)),
  ])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ConfirmLedgerArchiveRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    scope: required_field(json, path, "scope"),
    subject: required_field(json, path, "subject"),
    expected_digest: required_field(json, path, "expected_digest"),
    retain_snapshot: required_field(json, path, "retain_snapshot"),
  }
}

///|
/// Reply for `confirm_ledger_archive`.
#derive(Eq, Debug)
pub(all) enum LedgerArchiveConfirmReply {
  Archived(summary~ : WireArchiveSummaryRecord)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerArchiveConfirmReply with fn to_json(self) {
  match self {
    Archived(summary~) =>
      union_variant("Archived", Json::object({ "summary": summary.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerArchiveConfirmReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Archived" => Archived(summary=required_field(payload, inner, "summary"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Archived or Refused")
  }
}

///|
/// Request for `compact_ledger_detail`.
#derive(Eq, Debug)
pub(all) struct CompactLedgerDetailRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  scope : WireReportScope
  archive_id : WireArchiveId
  detail_class : WireRetentionDetailClass
  expected_digest : WirePreviewDigest
}

///|
pub impl ToJson for CompactLedgerDetailRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("scope", self.scope.to_json()),
    ("archive_id", self.archive_id.to_json()),
    ("detail_class", self.detail_class.to_json()),
    ("expected_digest", self.expected_digest.to_json()),
  ])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for CompactLedgerDetailRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    scope: required_field(json, path, "scope"),
    archive_id: required_field(json, path, "archive_id"),
    detail_class: required_field(json, path, "detail_class"),
    expected_digest: required_field(json, path, "expected_digest"),
  }
}

///|
/// Reply for `compact_ledger_detail`.
#derive(Eq, Debug)
pub(all) enum LedgerCompactionReply {
  Compacted(report~ : WireCompactionScopeReport)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerCompactionReply with fn to_json(self) {
  match self {
    Compacted(report~) =>
      union_variant("Compacted", Json::object({ "report": report.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerCompactionReply with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Compacted" => Compacted(report=required_field(payload, inner, "report"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Compacted or Refused")
  }
}

///|
/// Request for `show_ledger_archive_detail`.
#derive(Eq, Debug)
pub(all) struct ShowLedgerArchiveDetailRequest {
  project : ProjectId
  archive_id : WireArchiveId?
  subject : WireRetentionSubject?
  include_attempts : Bool
}

///|
pub impl ToJson for ShowLedgerArchiveDetailRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("include_attempts", Json::boolean(self.include_attempts)),
  ])
  if self.archive_id is Some(aid) {
    obj["archive_id"] = aid.to_json()
  }
  if self.subject is Some(sub) {
    obj["subject"] = sub.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ShowLedgerArchiveDetailRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    archive_id: optional_field(json, path, "archive_id"),
    subject: optional_field(json, path, "subject"),
    include_attempts: required_field(json, path, "include_attempts"),
  }
}

///|
/// Reply for `show_ledger_archive_detail`.
#derive(Eq, Debug)
pub(all) enum LedgerArchiveDetailReply {
  Ready(archives~ : ReadOnlyArray[WireArchiveDetailView])
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerArchiveDetailReply with fn to_json(self) {
  match self {
    Ready(archives~) =>
      union_variant(
        "Ready",
        Json::object({
          "archives": Json::array(
            archives.iter().map(a => a.to_json()).collect(),
          ),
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
pub impl @json.FromJson for LedgerArchiveDetailReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => {
      let archives : Array[WireArchiveDetailView] = required_field(
        payload, inner, "archives",
      )
      Ready(archives=ReadOnlyArray::from_array(archives))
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
/// Request for `restore_ledger_detail`.
#derive(Eq, Debug)
pub(all) struct RestoreLedgerDetailRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  archive_id : WireArchiveId
}

///|
pub impl ToJson for RestoreLedgerDetailRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("archive_id", self.archive_id.to_json()),
  ])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RestoreLedgerDetailRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    archive_id: required_field(json, path, "archive_id"),
  }
}

///|
/// Reply for `restore_ledger_detail`.
#derive(Eq, Debug)
pub(all) enum LedgerDetailRestorationReply {
  Restored(restoration~ : WireDetailRestorationView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerDetailRestorationReply with fn to_json(self) {
  match self {
    Restored(restoration~) =>
      union_variant(
        "Restored",
        Json::object({ "restoration": restoration.to_json() }),
      )
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerDetailRestorationReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Restored" =>
      Restored(restoration=required_field(payload, inner, "restoration"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Restored or Refused")
  }
}

// --- Server RPC Command Declarations ---

///|
/// Server RPC command for `record_ledger_completion`.
pub let record_ledger_completion : @proton_contract.Command[
  RecordLedgerCompletionRequest,
  LedgerCompletionReply,
] = @proton_contract.command("record_ledger_completion")

///|
/// Server RPC command for `manage_ledger_retention_hold`.
pub let manage_ledger_retention_hold : @proton_contract.Command[
  ManageLedgerRetentionHoldRequest,
  LedgerRetentionHoldReply,
] = @proton_contract.command("manage_ledger_retention_hold")

///|
/// Server RPC command for `preview_ledger_retention`.
pub let preview_ledger_retention : @proton_contract.Command[
  PreviewLedgerRetentionRequest,
  LedgerRetentionPreviewReply,
] = @proton_contract.command("preview_ledger_retention")

///|
/// Server RPC command for `confirm_ledger_archive`.
pub let confirm_ledger_archive : @proton_contract.Command[
  ConfirmLedgerArchiveRequest,
  LedgerArchiveConfirmReply,
] = @proton_contract.command("confirm_ledger_archive")

///|
/// Server RPC command for `compact_ledger_detail`.
pub let compact_ledger_detail : @proton_contract.Command[
  CompactLedgerDetailRequest,
  LedgerCompactionReply,
] = @proton_contract.command("compact_ledger_detail")

///|
/// Server RPC command for `show_ledger_archive_detail`.
pub let show_ledger_archive_detail : @proton_contract.Command[
  ShowLedgerArchiveDetailRequest,
  LedgerArchiveDetailReply,
] = @proton_contract.command("show_ledger_archive_detail")

///|
/// Server RPC command for `restore_ledger_detail`.
pub let restore_ledger_detail : @proton_contract.Command[
  RestoreLedgerDetailRequest,
  LedgerDetailRestorationReply,
] = @proton_contract.command("restore_ledger_detail")

///|
pub extend WireArchiveId with ToJson::{to_json}

///|
pub extend WireRetentionHoldId with ToJson::{to_json}

///|
pub extend WireRetentionStage with ToJson::{to_json}

///|
pub extend WireDisposition with ToJson::{to_json}

///|
pub extend WireRetentionSubject with ToJson::{to_json}

///|
pub extend WireRetentionDetailClass with ToJson::{to_json}

///|
pub extend WireRetentionHoldAction with ToJson::{to_json}

///|
pub extend WireRetentionHoldView with ToJson::{to_json}

///|
pub extend WireRetentionBlocker with ToJson::{to_json}

///|
pub extend WireRetainedSourceLocator with ToJson::{to_json}

///|
pub extend WireArchiveSummaryRecord with ToJson::{to_json}

///|
pub extend WireLateCorrectionOverlay with ToJson::{to_json}

///|
pub extend WireRetentionEligibility with ToJson::{to_json}

///|
pub extend WireRetentionCandidatePreview with ToJson::{to_json}

///|
pub extend WireRetentionPreviewView with ToJson::{to_json}

///|
pub extend WireCompactionScopeReport with ToJson::{to_json}

///|
pub extend WireArchivedAttemptDetail with ToJson::{to_json}

///|
pub extend WireArchiveDetailAvailability with ToJson::{to_json}

///|
pub extend WireArchiveDetailView with ToJson::{to_json}

///|
pub extend WireCompletionRecordView with ToJson::{to_json}

///|
pub extend WireDetailRestorationView with ToJson::{to_json}

///|
pub extend RecordLedgerCompletionRequest with ToJson::{to_json}

///|
pub extend LedgerCompletionReply with ToJson::{to_json}

///|
pub extend ManageLedgerRetentionHoldRequest with ToJson::{to_json}

///|
pub extend LedgerRetentionHoldReply with ToJson::{to_json}

///|
pub extend PreviewLedgerRetentionRequest with ToJson::{to_json}

///|
pub extend LedgerRetentionPreviewReply with ToJson::{to_json}

///|
pub extend ConfirmLedgerArchiveRequest with ToJson::{to_json}

///|
pub extend LedgerArchiveConfirmReply with ToJson::{to_json}

///|
pub extend CompactLedgerDetailRequest with ToJson::{to_json}

///|
pub extend LedgerCompactionReply with ToJson::{to_json}

///|
pub extend ShowLedgerArchiveDetailRequest with ToJson::{to_json}

///|
pub extend LedgerArchiveDetailReply with ToJson::{to_json}

///|
pub extend RestoreLedgerDetailRequest with ToJson::{to_json}

///|
pub extend WireRetentionHoldStatus with ToJson::{to_json}

///|
pub extend WireCompactionEligibility with ToJson::{to_json}

///|
pub extend LedgerDetailRestorationReply with ToJson::{to_json}
