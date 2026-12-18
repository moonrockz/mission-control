// Versioned JSON event codec (`schema_version = 1`) and explicit core-to-wire
// mappers for Group 2's project relationship, observation, and correction
// stream (`LedgerLinkEvent` / `LedgerLinkState`).
//
// Uses strict constructor-wrapper JSON encoding with zero `"kind"` or `"type"`
// discriminator fields.

///|
fn[T] req_str_ledger(
  obj : Map[String, Json],
  key : String,
  ctor : (String) -> T raise WorkflowLedgerError,
) -> T raise LedgerCodecError {
  let raw = req_str(obj, key)
  ctor(raw) catch {
    err => raise MalformedEnvelope(reason=err.message())
  }
}

///|
fn[T] req_int32_ledger(
  obj : Map[String, Json],
  key : String,
  ctor : (Int32) -> T raise WorkflowLedgerError,
) -> T raise LedgerCodecError {
  let raw = req_int32(obj, key)
  ctor(raw) catch {
    err => raise MalformedEnvelope(reason=err.message())
  }
}

///|
fn req_live_run_id(
  obj : Map[String, Json],
  key : String,
) -> @app.LiveRunId raise LedgerCodecError {
  let raw = req_str(obj, key)
  @app.LiveRunId(raw) catch {
    err => raise MalformedEnvelope(reason=@debug.to_string(err))
  }
}

///|
fn effort_kind_json(kind : EffortKind) -> Json {
  kind.to_wire().to_json()
}

///|
/// Reads the kind of an effort from a stored or published record. A kind of a
/// later version stays readable, and a damaged declared kind is an error.
fn req_effort_kind(
  obj : Map[String, Json],
) -> EffortKind raise LedgerCodecError {
  guard obj.get("effort_kind") is Some(json) else {
    raise MalformedEnvelope(reason="missing field 'effort_kind'")
  }
  let kind : @app.WireEffortKind = @json.from_json(json) catch {
    err => raise MalformedEnvelope(reason="effort_kind: \{err}")
  }
  EffortKind::of_wire(kind)
}

///|
fn relation_label(r : LinkRelation) -> String {
  match r {
    ContributesTo => "ContributesTo"
    DeliversRevision => "DeliversRevision"
    ExecutesFor => "ExecutesFor"
    ProducesArtifact => "ProducesArtifact"
    FeedbackFrom => "FeedbackFrom"
    Corrects => "Corrects"
  }
}

///|
fn parse_relation_label(text : String) -> LinkRelation raise LedgerCodecError {
  match text {
    "ContributesTo" => ContributesTo
    "DeliversRevision" => DeliversRevision
    "ExecutesFor" => ExecutesFor
    "ProducesArtifact" => ProducesArtifact
    "FeedbackFrom" => FeedbackFrom
    "Corrects" => Corrects
    other => raise unknown_name("link relation", other)
  }
}

///|
fn pr_state_label(s : PullRequestObservedState) -> String {
  match s {
    Open => "Open"
    Merged => "Merged"
    ClosedUnmerged => "ClosedUnmerged"
  }
}

///|
fn parse_pr_state_label(
  text : String,
) -> PullRequestObservedState raise LedgerCodecError {
  match text {
    "Open" => Open
    "Merged" => Merged
    "ClosedUnmerged" => ClosedUnmerged
    other => raise unknown_name("pull request state", other)
  }
}

///|
fn run_outcome_label(o : RunObservedOutcome) -> String {
  match o {
    Running => "Running"
    Succeeded => "Succeeded"
    Failed => "Failed"
    Cancelled => "Cancelled"
    Unknown => "Unknown"
  }
}

///|
fn parse_run_outcome_label(
  text : String,
) -> RunObservedOutcome raise LedgerCodecError {
  match text {
    "Running" => Running
    "Succeeded" => Succeeded
    "Failed" => Failed
    "Cancelled" => Cancelled
    "Unknown" => Unknown
    other => raise unknown_name("run outcome", other)
  }
}

///|
fn goal_outcome_label(g : GoalOutcomeStatus) -> String {
  match g {
    Unknown => "Unknown"
    Achieved => "Achieved"
    PartiallyAchieved => "PartiallyAchieved"
    NotAchieved => "NotAchieved"
  }
}

///|
fn parse_goal_outcome_label(
  text : String,
) -> GoalOutcomeStatus raise LedgerCodecError {
  match text {
    "Unknown" => Unknown
    "Achieved" => Achieved
    "PartiallyAchieved" => PartiallyAchieved
    "NotAchieved" => NotAchieved
    other => raise unknown_name("goal outcome", other)
  }
}

///|
fn req_bool(
  obj : Map[String, Json],
  key : String,
) -> Bool raise LedgerCodecError {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => raise MalformedEnvelope(reason="missing boolean field '\{key}'")
  }
}

///|
fn opt_unix_millis(
  obj : Map[String, Json],
  key : String,
) -> @app.UnixMillis? raise LedgerCodecError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(value) =>
      Some(
        @json.from_json(value) catch {
          err =>
            raise MalformedEnvelope(
              reason="invalid timestamp '\{key}': \{@debug.to_string(err)}",
            )
        },
      )
  }
}

///|
fn expect_single_wrapper(
  json : Json,
  what : String,
) -> (String, Map[String, Json]) raise LedgerCodecError {
  guard json is Object(wrapper) && wrapper.length() == 1 else {
    raise MalformedEnvelope(
      reason="\{what} must be a single-key constructor wrapper object",
    )
  }
  let mut ctor = ""
  let mut body_json : Json = Json::null()
  for k, v in wrapper {
    ctor = k
    body_json = v
  }
  guard body_json is Object(body) else {
    raise MalformedEnvelope(
      reason="\{what} payload for '\{ctor}' must be an object",
    )
  }
  (ctor, body)
}

///|
fn encode_provenance_json(p : ObservationProvenance) -> Json {
  let obj : Map[String, Json] = Map([
    ("producer", Json::string(p.producer().as_str())),
    ("source", Json::string(p.source().as_str())),
    ("source_revision", Json::string(p.source_revision().as_str())),
    ("observed_at", @json.to_json(p.observed_at())),
    ("rationale", Json::string(p.rationale().as_str())),
  ])
  if p.effective_at() is Some(eff) {
    obj["effective_at"] = @json.to_json(eff)
  }
  Json::object(obj)
}

///|
fn decode_provenance_json(
  json : Json,
) -> ObservationProvenance raise LedgerCodecError {
  guard json is Object(obj) else {
    raise MalformedEnvelope(reason="provenance must be an object")
  }
  let producer = req_str_ledger(obj, "producer", s => ProducerRef(s))
  let source = req_str_ledger(obj, "source", s => SourceAuthorityId(s))
  let source_revision = req_str_ledger(obj, "source_revision", s => {
    SourceRevision(s)
  })
  let observed_at = req_unix_millis(obj, "observed_at")
  let effective_at = opt_unix_millis(obj, "effective_at")
  let rationale = req_str_ledger(obj, "rationale", s => Rationale(s))
  ObservationProvenance(
    producer~,
    source~,
    source_revision~,
    observed_at~,
    effective_at~,
    rationale~,
  )
}

///|
fn encode_entity_ref_json(entity : LedgerEntityRef) -> Json {
  match entity {
    Effort(project~, effort_id~, kind~) =>
      Json::object({
        "Effort": Json::object({
          "project": Json::string(project.to_string()),
          "effort_id": Json::string(effort_id.as_str()),
          "effort_kind": effort_kind_json(kind),
        }),
      })
    DiscoveryRevision(project~, discovery_id~, revision~) =>
      Json::object({
        "DiscoveryRevision": Json::object({
          "project": Json::string(project.to_string()),
          "discovery_id": Json::string(discovery_id.as_str()),
          "revision": @json.to_json(revision.to_int()),
        }),
      })
    WorkItem(project~, work_item_id~) =>
      Json::object({
        "WorkItem": Json::object({
          "project": Json::string(project.to_string()),
          "work_item_id": Json::string(work_item_id.as_str()),
        }),
      })
    LiveRun(project~, run_id~) =>
      Json::object({
        "LiveRun": Json::object({
          "project": Json::string(project.to_string()),
          "run_id": Json::string(run_id.to_string()),
        }),
      })
    PullRequest(project~, forge~, repository~, number~) =>
      Json::object({
        "PullRequest": Json::object({
          "project": Json::string(project.to_string()),
          "forge": Json::string(forge.as_str()),
          "repository": Json::string(repository.as_str()),
          "number": @json.to_json(number.to_int()),
        }),
      })
    Release(project~, forge~, repository~, tag~) =>
      Json::object({
        "Release": Json::object({
          "project": Json::string(project.to_string()),
          "forge": Json::string(forge.as_str()),
          "repository": Json::string(repository.as_str()),
          "tag": Json::string(tag.as_str()),
        }),
      })
    Artifact(project~, source~, source_ref~) =>
      Json::object({
        "Artifact": Json::object({
          "project": Json::string(project.to_string()),
          "source": Json::string(source.as_str()),
          "source_ref": Json::string(source_ref.as_str()),
        }),
      })
    Milestone(project~, milestone_id~) =>
      Json::object({
        "Milestone": Json::object({
          "project": Json::string(project.to_string()),
          "milestone_id": Json::string(milestone_id.as_str()),
        }),
      })
  }
}

///|
fn decode_entity_ref_json(
  json : Json,
) -> LedgerEntityRef raise LedgerCodecError {
  let (ctor, body) = expect_known_wrapper(json, "entity reference", [
    "Effort", "DiscoveryRevision", "WorkItem", "LiveRun", "PullRequest", "Release",
    "Artifact", "Milestone",
  ])
  let project = @app.ProjectId(req_str(body, "project")) catch {
    err => raise MalformedEnvelope(reason=@debug.to_string(err))
  }
  match ctor {
    "Effort" => {
      let effort_id = req_str_ledger(body, "effort_id", s => EffortId(s))
      let kind = req_effort_kind(body)
      Effort(project~, effort_id~, kind~)
    }
    "DiscoveryRevision" => {
      let discovery_id = req_str_ledger(body, "discovery_id", s => {
        DiscoveryId(s)
      })
      let revision = req_int32_ledger(body, "revision", n => RevisionNumber(n))
      DiscoveryRevision(project~, discovery_id~, revision~)
    }
    "WorkItem" => {
      let work_item_id = req_str_ledger(body, "work_item_id", s => {
        WorkItemKey(s)
      })
      WorkItem(project~, work_item_id~)
    }
    "LiveRun" => {
      let run_id = req_live_run_id(body, "run_id")
      LiveRun(project~, run_id~)
    }
    "PullRequest" => {
      let forge = req_str_ledger(body, "forge", s => ForgeHost(s))
      let repository = req_str_ledger(body, "repository", s => RepositorySlug(s))
      let number = req_int32_ledger(body, "number", n => PullRequestNumber(n))
      PullRequest(project~, forge~, repository~, number~)
    }
    "Release" => {
      let forge = req_str_ledger(body, "forge", s => ForgeHost(s))
      let repository = req_str_ledger(body, "repository", s => RepositorySlug(s))
      let tag = req_str_ledger(body, "tag", s => ReleaseTag(s))
      Release(project~, forge~, repository~, tag~)
    }
    "Artifact" => {
      let source = req_str_ledger(body, "source", s => SourceAuthorityId(s))
      let source_ref = req_str_ledger(body, "source_ref", s => SourceRef(s))
      Artifact(project~, source~, source_ref~)
    }
    "Milestone" => {
      let milestone_id = req_str_ledger(body, "milestone_id", s => {
        MilestoneId(s)
      })
      Milestone(project~, milestone_id~)
    }
    other => raise unknown_name("entity reference", other)
  }
}

///|
fn encode_pr_ref_json(pr : PullRequestRef) -> Json {
  Json::object({
    "project": Json::string(pr.project().to_string()),
    "forge": Json::string(pr.forge().as_str()),
    "repository": Json::string(pr.repository().as_str()),
    "number": @json.to_json(pr.number().to_int()),
  })
}

///|
fn decode_pr_ref_json(json : Json) -> PullRequestRef raise LedgerCodecError {
  guard json is Object(obj) else {
    raise MalformedEnvelope(reason="PullRequestRef must be an object")
  }
  let project = @app.ProjectId(req_str(obj, "project")) catch {
    err => raise MalformedEnvelope(reason=@debug.to_string(err))
  }
  let forge = req_str_ledger(obj, "forge", s => ForgeHost(s))
  let repository = req_str_ledger(obj, "repository", s => RepositorySlug(s))
  let number = req_int32_ledger(obj, "number", n => PullRequestNumber(n))
  PullRequestRef(project~, forge~, repository~, number~)
}

///|
fn encode_release_ref_json(rel : ReleaseRef) -> Json {
  Json::object({
    "project": Json::string(rel.project().to_string()),
    "forge": Json::string(rel.forge().as_str()),
    "repository": Json::string(rel.repository().as_str()),
    "tag": Json::string(rel.tag().as_str()),
  })
}

///|
fn decode_release_ref_json(json : Json) -> ReleaseRef raise LedgerCodecError {
  guard json is Object(obj) else {
    raise MalformedEnvelope(reason="ReleaseRef must be an object")
  }
  let project = @app.ProjectId(req_str(obj, "project")) catch {
    err => raise MalformedEnvelope(reason=@debug.to_string(err))
  }
  let forge = req_str_ledger(obj, "forge", s => ForgeHost(s))
  let repository = req_str_ledger(obj, "repository", s => RepositorySlug(s))
  let tag = req_str_ledger(obj, "tag", s => ReleaseTag(s))
  ReleaseRef(project~, forge~, repository~, tag~)
}

///|
fn encode_discovery_rev_ref_json(rev : DiscoveryRevisionRef) -> Json {
  Json::object({
    "project": Json::string(rev.project().to_string()),
    "discovery_id": Json::string(rev.discovery_id().as_str()),
    "revision": @json.to_json(rev.revision().to_int()),
  })
}

///|
fn decode_discovery_rev_ref_json(
  json : Json,
) -> DiscoveryRevisionRef raise LedgerCodecError {
  guard json is Object(obj) else {
    raise MalformedEnvelope(reason="DiscoveryRevisionRef must be an object")
  }
  let project = @app.ProjectId(req_str(obj, "project")) catch {
    err => raise MalformedEnvelope(reason=@debug.to_string(err))
  }
  let discovery_id = req_str_ledger(obj, "discovery_id", s => DiscoveryId(s))
  let revision = req_int32_ledger(obj, "revision", n => RevisionNumber(n))
  DiscoveryRevisionRef(project~, discovery_id~, revision~)
}

///|
fn encode_live_run_ref_json(run : LiveRunRef) -> Json {
  Json::object({
    "project": Json::string(run.project().to_string()),
    "run_id": Json::string(run.run_id().to_string()),
  })
}

///|
fn decode_live_run_ref_json(json : Json) -> LiveRunRef raise LedgerCodecError {
  guard json is Object(obj) else {
    raise MalformedEnvelope(reason="LiveRunRef must be an object")
  }
  let project = @app.ProjectId(req_str(obj, "project")) catch {
    err => raise MalformedEnvelope(reason=@debug.to_string(err))
  }
  let run_id = req_live_run_id(obj, "run_id")
  LiveRunRef(project~, run_id~)
}

///|
fn encode_observation_json(obs : LedgerObservationPayload) -> Json {
  match obs {
    PullRequestStateObserved(pr~, state~, authoritative~) =>
      Json::object({
        "PullRequestStateObserved": Json::object({
          "pr": encode_pr_ref_json(pr),
          "state": Json::string(pr_state_label(state)),
          "authoritative": Json::boolean(authoritative),
        }),
      })
    RunOutcomeObserved(run~, outcome~) =>
      Json::object({
        "RunOutcomeObserved": Json::object({
          "run": encode_live_run_ref_json(run),
          "outcome": Json::string(run_outcome_label(outcome)),
        }),
      })
    ReleasePublished(release~, delivered_revision~) => {
      let obj : Map[String, Json] = Map([
        ("release", encode_release_ref_json(release)),
      ])
      if delivered_revision is Some(rev) {
        obj["delivered_revision"] = encode_discovery_rev_ref_json(rev)
      }
      Json::object({ "ReleasePublished": Json::object(obj) })
    }
    OutcomeAssessed(subject~, status~, summary~) =>
      Json::object({
        "OutcomeAssessed": Json::object({
          "subject": encode_entity_ref_json(subject),
          "status": Json::string(goal_outcome_label(status)),
          "summary": Json::string(summary.as_str()),
        }),
      })
    ReleaseFeedbackRecorded(
      release~,
      origin_discovery~,
      origin_revision~,
      followup_discovery~,
      summary~,
    ) =>
      Json::object({
        "ReleaseFeedbackRecorded": Json::object({
          "release": encode_release_ref_json(release),
          "origin_discovery": Json::string(origin_discovery.as_str()),
          "origin_revision": @json.to_json(origin_revision.to_int()),
          "followup_discovery": Json::string(followup_discovery.as_str()),
          "summary": Json::string(summary.as_str()),
        }),
      })
  }
}

///|
fn decode_observation_json(
  json : Json,
) -> LedgerObservationPayload raise LedgerCodecError {
  let (ctor, body) = expect_known_wrapper(json, "observation", [
    "PullRequestStateObserved", "RunOutcomeObserved", "ReleasePublished", "OutcomeAssessed",
    "ReleaseFeedbackRecorded",
  ])
  match ctor {
    "PullRequestStateObserved" => {
      guard body.get("pr") is Some(pr_json) else {
        raise MalformedEnvelope(
          reason="missing 'pr' in PullRequestStateObserved",
        )
      }
      let pr = decode_pr_ref_json(pr_json)
      let state = parse_pr_state_label(req_str(body, "state"))
      let authoritative = req_bool(body, "authoritative")
      PullRequestStateObserved(pr~, state~, authoritative~)
    }
    "RunOutcomeObserved" => {
      guard body.get("run") is Some(run_json) else {
        raise MalformedEnvelope(reason="missing 'run' in RunOutcomeObserved")
      }
      let run = decode_live_run_ref_json(run_json)
      let outcome = parse_run_outcome_label(req_str(body, "outcome"))
      RunOutcomeObserved(run~, outcome~)
    }
    "ReleasePublished" => {
      guard body.get("release") is Some(rel_json) else {
        raise MalformedEnvelope(reason="missing 'release' in ReleasePublished")
      }
      let release = decode_release_ref_json(rel_json)
      let delivered_revision : DiscoveryRevisionRef? = match
        body.get("delivered_revision") {
        None | Some(Null) => None
        Some(j) => Some(decode_discovery_rev_ref_json(j))
      }
      ReleasePublished(release~, delivered_revision~)
    }
    "OutcomeAssessed" => {
      guard body.get("subject") is Some(sub_json) else {
        raise MalformedEnvelope(reason="missing 'subject' in OutcomeAssessed")
      }
      let subject = decode_entity_ref_json(sub_json)
      let status = parse_goal_outcome_label(req_str(body, "status"))
      let summary = req_str_ledger(body, "summary", s => Rationale(s))
      OutcomeAssessed(subject~, status~, summary~)
    }
    "ReleaseFeedbackRecorded" => {
      guard body.get("release") is Some(rel_json) else {
        raise MalformedEnvelope(
          reason="missing 'release' in ReleaseFeedbackRecorded",
        )
      }
      let release = decode_release_ref_json(rel_json)
      let origin_discovery = req_str_ledger(body, "origin_discovery", s => {
        DiscoveryId(s)
      })
      let origin_revision = req_int32_ledger(body, "origin_revision", n => {
        RevisionNumber(n)
      })
      let followup_discovery = req_str_ledger(body, "followup_discovery", s => {
        DiscoveryId(s)
      })
      let summary = req_str_ledger(body, "summary", s => Rationale(s))
      ReleaseFeedbackRecorded(
        release~,
        origin_discovery~,
        origin_revision~,
        followup_discovery~,
        summary~,
      )
    }
    other => raise unknown_name("observation", other)
  }
}

///|
fn encode_resolution_json(res : CorrectionResolution) -> Json {
  match res {
    Superseded => Json::string("Superseded")
    Retracted => Json::string("Retracted")
    Disputed(authoritative_fact~) => {
      let obj : Map[String, Json] = Map([])
      if authoritative_fact is Some(fid) {
        obj["authoritative_fact"] = Json::string(fid.as_str())
      }
      Json::object({ "Disputed": Json::object(obj) })
    }
  }
}

///|
fn decode_resolution_json(
  json : Json,
) -> CorrectionResolution raise LedgerCodecError {
  let what = "correction resolution"
  check_known_name(json, what, ["Superseded", "Retracted", "Disputed"])
  match json {
    String("Superseded") => Superseded
    String("Retracted") => Retracted
    Object({ "Disputed": Object(body), .. }) => {
      let authoritative_fact : FactId? = match
        opt_str(body, "authoritative_fact") {
        None => None
        Some(raw) =>
          Some(
            FactId(raw) catch {
              err => raise MalformedEnvelope(reason=err.message())
            },
          )
      }
      Disputed(authoritative_fact~)
    }
    _ => raise MalformedEnvelope(reason="\{what} has a wrong shape")
  }
}

///|
/// Schema version expected on the wire and in the JSON envelope for `event`.
pub fn link_event_schema_version(event : LedgerLinkEvent) -> Int32 {
  match event {
    RecordSetAside(..) => workflow_ledger_marker_schema_version
    _ => workflow_ledger_event_schema_version
  }
}

///|
/// Encodes a `LedgerLinkEvent` as a versioned JSON envelope using
/// constructor-wrapper encoding.
pub fn encode_link_event_json(event : LedgerLinkEvent) -> Json {
  if event is RecordSetAside(marker~) {
    return encode_set_aside_marker_json(marker)
  }
  let payload : Json = match event {
    EffortRegistered(fact_id~, project~, effort_id~, kind~, title~, provenance~) =>
      Json::object({
        "EffortRegistered": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "project": Json::string(project.to_string()),
          "effort_id": Json::string(effort_id.as_str()),
          "effort_kind": effort_kind_json(kind),
          "title": Json::string(title.as_str()),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    LinkAdded(fact_id~, link_id~, from_ref~, to_ref~, relation~, provenance~) =>
      Json::object({
        "LinkAdded": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "link_id": Json::string(link_id.as_str()),
          "from_ref": encode_entity_ref_json(from_ref),
          "to_ref": encode_entity_ref_json(to_ref),
          "relation": Json::string(relation_label(relation)),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    LinkRemoved(fact_id~, link_id~, provenance~) =>
      Json::object({
        "LinkRemoved": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "link_id": Json::string(link_id.as_str()),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    ObservationRecorded(fact_id~, observation~, provenance~) =>
      Json::object({
        "ObservationRecorded": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "observation": encode_observation_json(observation),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    FactCorrected(fact_id~, corrects_fact~, resolution~, provenance~) =>
      Json::object({
        "FactCorrected": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "corrects_fact": Json::string(corrects_fact.as_str()),
          "resolution": encode_resolution_json(resolution),
          "provenance": encode_provenance_json(provenance),
        }),
      })
    RecordSetAside(..) => abort("handled before payload encoding")
  }
  Json::object({
    "schema_version": @json.to_json(workflow_ledger_event_schema_version),
    "event": payload,
  })
}

///|
/// Decodes a versioned JSON envelope into a `LedgerLinkEvent`.
pub fn decode_link_event_json(
  json : Json,
) -> LedgerLinkEvent raise LedgerCodecError {
  guard json is Object(root) else {
    raise MalformedEnvelope(reason="envelope must be a JSON object")
  }
  let schema_version = req_int32(root, "schema_version")
  if schema_version < 1 {
    raise MalformedEnvelope(
      reason="schema_version \{schema_version} is not a version",
    )
  }
  if schema_version > workflow_ledger_marker_schema_version {
    raise UnsupportedSchemaVersion(
      found=schema_version,
      supported=workflow_ledger_marker_schema_version,
    )
  }
  guard root.get("event") is Some(event_json) else {
    raise MalformedEnvelope(reason="missing 'event' wrapper object")
  }
  let (ctor, body) = expect_known_wrapper(event_json, "link event", [
    "EffortRegistered", "LinkAdded", "LinkRemoved", "ObservationRecorded", "FactCorrected",
    "RecordSetAside",
  ])
  check_event_schema_version(schema_version, ctor == "RecordSetAside")
  if ctor == "RecordSetAside" {
    return RecordSetAside(marker=decode_set_aside_marker_body(body))
  }
  let fact_id = req_str_ledger(body, "fact_id", s => FactId(s))
  guard body.get("provenance") is Some(prov_json) else {
    raise MalformedEnvelope(reason="missing 'provenance'")
  }
  let provenance = decode_provenance_json(prov_json)
  match ctor {
    "EffortRegistered" => {
      let project = @app.ProjectId(req_str(body, "project")) catch {
        err => raise MalformedEnvelope(reason=@debug.to_string(err))
      }
      let effort_id = req_str_ledger(body, "effort_id", s => EffortId(s))
      let kind = req_effort_kind(body)
      let title = req_str_ledger(body, "title", s => DiscoveryTitle(s))
      EffortRegistered(
        fact_id~,
        project~,
        effort_id~,
        kind~,
        title~,
        provenance~,
      )
    }
    "LinkAdded" => {
      let link_id = req_str_ledger(body, "link_id", s => LinkId(s))
      guard body.get("from_ref") is Some(from_json) else {
        raise MalformedEnvelope(reason="missing 'from_ref'")
      }
      guard body.get("to_ref") is Some(to_json) else {
        raise MalformedEnvelope(reason="missing 'to_ref'")
      }
      let from_ref = decode_entity_ref_json(from_json)
      let to_ref = decode_entity_ref_json(to_json)
      let relation = parse_relation_label(req_str(body, "relation"))
      LinkAdded(fact_id~, link_id~, from_ref~, to_ref~, relation~, provenance~)
    }
    "LinkRemoved" => {
      let link_id = req_str_ledger(body, "link_id", s => LinkId(s))
      LinkRemoved(fact_id~, link_id~, provenance~)
    }
    "ObservationRecorded" => {
      guard body.get("observation") is Some(obs_json) else {
        raise MalformedEnvelope(reason="missing 'observation'")
      }
      let observation = decode_observation_json(obs_json)
      ObservationRecorded(fact_id~, observation~, provenance~)
    }
    "FactCorrected" => {
      let corrects_fact = req_str_ledger(body, "corrects_fact", s => FactId(s))
      guard body.get("resolution") is Some(res_json) else {
        raise MalformedEnvelope(reason="missing 'resolution'")
      }
      let resolution = decode_resolution_json(res_json)
      FactCorrected(fact_id~, corrects_fact~, resolution~, provenance~)
    }
    other => raise unknown_name("link event", other)
  }
}

///|
/// Event type tag used by `moonrockz/eventing` envelopes for link stream events.
pub fn link_event_type_name(event : LedgerLinkEvent) -> String {
  match event {
    EffortRegistered(..) => "workflow_ledger.effort_registered.v1"
    LinkAdded(..) => "workflow_ledger.link_added.v1"
    LinkRemoved(..) => "workflow_ledger.link_removed.v1"
    ObservationRecorded(..) => "workflow_ledger.observation_recorded.v1"
    FactCorrected(..) => "workflow_ledger.fact_corrected.v1"
    RecordSetAside(..) => record_set_aside_event_type_name
  }
}

///|
/// Maps a pure `LedgerLinkRejection` to its wire refusal code.
pub fn link_rejection_to_wire_code(
  rejection : LedgerLinkRejection,
) -> @app.WireLedgerRefusalCode {
  match rejection {
    CrossProjectBoundary(..) => CrossProjectBoundary
    EffortAlreadyExists(..) => EffortAlreadyExists
    EffortKindMismatch(..)
    | UnknownEffortKind(..)
    | NoNewFeaturePush(..)
    | InvalidMilestoneLink(..)
    | UnknownMilestone(..) => InvalidInput
    LinkAlreadyExists(..) => LinkAlreadyExists
    LinkNotFound(..) => LinkNotFound
    LinkAlreadyRemoved(..) => LinkAlreadyRemoved
    FactNotFound(..) => FactNotFound
    DuplicateFactId(..) => InvalidInput
  }
}

///|
fn wire_relation(r : LinkRelation) -> @app.WireLinkRelation {
  match r {
    ContributesTo => ContributesTo
    DeliversRevision => DeliversRevision
    ExecutesFor => ExecutesFor
    ProducesArtifact => ProducesArtifact
    FeedbackFrom => FeedbackFrom
    Corrects => Corrects
  }
}

///|
fn wire_pr_state(
  s : PullRequestObservedState,
) -> @app.WirePullRequestObservedState {
  match s {
    Open => Open
    Merged => Merged
    ClosedUnmerged => ClosedUnmerged
  }
}

///|
fn wire_run_outcome(o : RunObservedOutcome) -> @app.WireRunObservedOutcome {
  match o {
    Running => Running
    Succeeded => Succeeded
    Failed => Failed
    Cancelled => Cancelled
    Unknown => Unknown
  }
}

///|
fn wire_goal_outcome(g : GoalOutcomeStatus) -> @app.WireGoalOutcomeStatus {
  match g {
    Unknown => Unknown
    Achieved => Achieved
    PartiallyAchieved => PartiallyAchieved
    NotAchieved => NotAchieved
  }
}

///|
fn wire_provenance(
  p : ObservationProvenance,
) -> @app.WireObservationProvenance raise @app.WorkflowLedgerWireError {
  {
    producer: wire_producer_ref(p.producer()),
    source: @app.WireSourceAuthorityId(p.source().as_str()),
    source_revision: @app.WireSourceRevision(p.source_revision().as_str()),
    observed_at: p.observed_at(),
    effective_at: p.effective_at(),
    rationale: wire_rationale(p.rationale()),
  }
}

///|
/// The reference as the contract has it.
pub fn entity_to_wire(
  entity : LedgerEntityRef,
) -> @app.WireLedgerEntityRef raise @app.WorkflowLedgerWireError {
  wire_entity_ref(entity)
}

///|
fn wire_entity_ref(
  entity : LedgerEntityRef,
) -> @app.WireLedgerEntityRef raise @app.WorkflowLedgerWireError {
  match entity {
    Effort(project~, effort_id~, kind~) =>
      Effort(
        project~,
        effort_id=@app.WireEffortId(effort_id.as_str()),
        effort_kind=kind.to_wire(),
      )
    DiscoveryRevision(project~, discovery_id~, revision~) =>
      DiscoveryRevision(
        project~,
        discovery_id=wire_discovery_id(discovery_id),
        revision=wire_revision_number(revision),
      )
    WorkItem(project~, work_item_id~) =>
      WorkItem(
        project~,
        work_item_id=@app.WireWorkItemKey(work_item_id.as_str()),
      )
    LiveRun(project~, run_id~) => LiveRun(project~, run_id~)
    PullRequest(project~, forge~, repository~, number~) =>
      PullRequest(
        project~,
        forge=@app.WireForgeHost(forge.as_str()),
        repository=@app.WireRepositorySlug(repository.as_str()),
        number=@app.WirePullRequestNumber(number.to_int()),
      )
    Release(project~, forge~, repository~, tag~) =>
      Release(
        project~,
        forge=@app.WireForgeHost(forge.as_str()),
        repository=@app.WireRepositorySlug(repository.as_str()),
        tag=@app.WireReleaseTag(tag.as_str()),
      )
    Artifact(project~, source~, source_ref~) =>
      Artifact(
        project~,
        source=@app.WireSourceAuthorityId(source.as_str()),
        source_ref=wire_source_ref(source_ref),
      )
    Milestone(project~, milestone_id~) =>
      Milestone(
        project~,
        milestone_id=@app.WireMilestoneId(milestone_id.as_str()),
      )
  }
}

///|
fn wire_pr_ref(
  pr : PullRequestRef,
) -> @app.WirePullRequestRef raise @app.WorkflowLedgerWireError {
  {
    project: pr.project(),
    forge: @app.WireForgeHost(pr.forge().as_str()),
    repository: @app.WireRepositorySlug(pr.repository().as_str()),
    number: @app.WirePullRequestNumber(pr.number().to_int()),
  }
}

///|
fn wire_release_ref(
  rel : ReleaseRef,
) -> @app.WireReleaseRef raise @app.WorkflowLedgerWireError {
  {
    project: rel.project(),
    forge: @app.WireForgeHost(rel.forge().as_str()),
    repository: @app.WireRepositorySlug(rel.repository().as_str()),
    tag: @app.WireReleaseTag(rel.tag().as_str()),
  }
}

///|
fn wire_discovery_rev_ref(
  rev : DiscoveryRevisionRef,
) -> @app.WireDiscoveryRevisionRef raise @app.WorkflowLedgerWireError {
  {
    project: rev.project(),
    discovery_id: wire_discovery_id(rev.discovery_id()),
    revision: wire_revision_number(rev.revision()),
  }
}

///|
fn wire_live_run_ref(run : LiveRunRef) -> @app.WireLiveRunRef {
  { project: run.project(), run_id: run.run_id(), }
}

///|
fn wire_observation(
  obs : LedgerObservationPayload,
) -> @app.WireLedgerObservationPayload raise @app.WorkflowLedgerWireError {
  match obs {
    PullRequestStateObserved(pr~, state~, authoritative~) =>
      PullRequestStateObserved(
        pr=wire_pr_ref(pr),
        state=wire_pr_state(state),
        authoritative~,
      )
    RunOutcomeObserved(run~, outcome~) =>
      RunOutcomeObserved(
        run=wire_live_run_ref(run),
        outcome=wire_run_outcome(outcome),
      )
    ReleasePublished(release~, delivered_revision~) => {
      let rev : @app.WireDiscoveryRevisionRef? = match delivered_revision {
        Some(r) => Some(wire_discovery_rev_ref(r))
        None => None
      }
      ReleasePublished(
        release=wire_release_ref(release),
        delivered_revision=rev,
      )
    }
    OutcomeAssessed(subject~, status~, summary~) =>
      OutcomeAssessed(
        subject=wire_entity_ref(subject),
        status=wire_goal_outcome(status),
        summary=wire_rationale(summary),
      )
    ReleaseFeedbackRecorded(
      release~,
      origin_discovery~,
      origin_revision~,
      followup_discovery~,
      summary~,
    ) =>
      ReleaseFeedbackRecorded(
        release=wire_release_ref(release),
        origin_discovery=wire_discovery_id(origin_discovery),
        origin_revision=wire_revision_number(origin_revision),
        followup_discovery=wire_discovery_id(followup_discovery),
        summary=wire_rationale(summary),
      )
  }
}

///|
fn wire_resolution(
  res : CorrectionResolution,
) -> @app.WireCorrectionResolution raise @app.WorkflowLedgerWireError {
  match res {
    Superseded => Superseded
    Retracted => Retracted
    Disputed(authoritative_fact~) => {
      let af : @app.WireFactId? = match authoritative_fact {
        Some(fid) => Some(wire_fact_id(fid))
        None => None
      }
      Disputed(authoritative_fact=af)
    }
  }
}

///|
/// Maps a `LedgerLinkState` to its wire view DTO with deduplicated counts,
/// release outcomes, discrepancies, and explicit source freshness metadata.
pub fn link_state_to_wire_view(
  state : LedgerLinkState,
  effort_filter~ : EffortId? = None,
  verified_at~ : @app.UnixMillis,
  journal_configured~ : Bool = false,
  publication_state~ : @app.WirePublicationState = LocalOnly,
) -> @app.WireLedgerLinksView raise @app.WorkflowLedgerWireError {
  let efforts : Array[@app.WireLedgerEffortRecord] = []
  for e in state.efforts() {
    if effort_filter is Some(target) && e.effort_id() != target {
      continue
    }
    let work_items = state.distinct_work_items_for_effort(e.effort_id())
    let runs = state.distinct_runs_for_effort(e.effort_id())
    let prs = state.distinct_pull_requests_for_effort(e.effort_id())
    let merged_prs = state.distinct_merged_prs_for_effort(e.effort_id())
    let wire_prs : Array[@app.WireLedgerEntityRef] = []
    for pr in prs {
      wire_prs.push(wire_entity_ref(pr))
    }
    efforts.push({
      fact_id: wire_fact_id(e.fact_id()),
      project: e.project(),
      effort_id: @app.WireEffortId(e.effort_id().as_str()),
      effort_kind: e.kind().to_wire(),
      title: wire_title(e.title()),
      provenance: wire_provenance(e.provenance()),
      distinct_work_item_count: work_items.length(),
      distinct_run_count: runs.length(),
      distinct_pull_request_count: prs.length(),
      distinct_merged_pr_count: merged_prs.length(),
      linked_runs: runs,
      linked_pull_requests: ReadOnlyArray::from_array(wire_prs),
    })
  }
  let links : Array[@app.WireLedgerLinkRecord] = []
  for l in state.links() {
    let lifecycle : @app.WireLinkLifecycle = match l.lifecycle() {
      Active => Active
      Removed(removed_fact_id~, removed_at~, producer~, rationale~) =>
        Removed(
          removed_fact_id=wire_fact_id(removed_fact_id),
          removed_at~,
          producer=wire_producer_ref(producer),
          rationale=wire_rationale(rationale),
        )
    }
    links.push({
      fact_id: wire_fact_id(l.fact_id()),
      link_id: @app.WireLinkId(l.link_id().as_str()),
      from_ref: wire_entity_ref(l.from_ref()),
      to_ref: wire_entity_ref(l.to_ref()),
      relation: wire_relation(l.relation()),
      lifecycle,
      provenance: wire_provenance(l.provenance()),
    })
  }
  let blocked_facts = state.inactive_or_disputed_fact_set()
  let observations : Array[@app.WireLedgerObservationRecord] = []
  for o in state.observations() {
    observations.push({
      fact_id: wire_fact_id(o.fact_id()),
      observation: wire_observation(o.observation()),
      provenance: wire_provenance(o.provenance()),
      disputed: blocked_facts.contains(o.fact_id()),
    })
  }
  let discrepancies : Array[@app.WireLedgerDiscrepancyRecord] = []
  for d in state.discrepancies() {
    let af : @app.WireFactId? = match d.authoritative_fact_id() {
      Some(fid) => Some(wire_fact_id(fid))
      None => None
    }
    discrepancies.push({
      subject: wire_entity_ref(d.subject()),
      claim_fact_id: wire_fact_id(d.claim_fact_id()),
      authoritative_fact_id: af,
      reason: d.reason(),
      can_authorize_gate: d.can_authorize_gate(),
    })
  }
  let corrections : Array[@app.WireLedgerCorrectionRecord] = []
  for c in state.corrections() {
    corrections.push({
      fact_id: wire_fact_id(c.fact_id()),
      corrects_fact: wire_fact_id(c.corrects_fact()),
      resolution: wire_resolution(c.resolution()),
      provenance: wire_provenance(c.provenance()),
    })
  }
  let release_outcomes : Array[@app.WireReleaseOutcomeSummary] = []
  for ro in state.release_outcomes() {
    let deliv : @app.WireDiscoveryRevisionRef? = match ro.delivered_revision() {
      Some(r) => Some(wire_discovery_rev_ref(r))
      None => None
    }
    let fds : Array[@app.WireDiscoveryId] = []
    for d in ro.feedback_discoveries() {
      fds.push(wire_discovery_id(d))
    }
    release_outcomes.push({
      release: wire_release_ref(ro.release()),
      delivered_revision: deliv,
      outcome: wire_goal_outcome(ro.outcome()),
      feedback_discoveries: ReadOnlyArray::from_array(fds),
    })
  }
  {
    project: state.project(),
    efforts: ReadOnlyArray::from_array(efforts),
    links: ReadOnlyArray::from_array(links),
    observations: ReadOnlyArray::from_array(observations),
    discrepancies: ReadOnlyArray::from_array(discrepancies),
    corrections: ReadOnlyArray::from_array(corrections),
    release_outcomes: ReadOnlyArray::from_array(release_outcomes),
    freshness: {
      local_sequence: state.last_sequence(),
      journal_configured,
      publication_state,
      verified_at,
    },
  }
}
