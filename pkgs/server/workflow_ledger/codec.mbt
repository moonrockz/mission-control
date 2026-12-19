// Versioned JSON event codec and explicit core-to-wire mappers for the
// workflow ledger (`add-workflow-ledger` Group 1).
//
// Events use constructor-wrapper JSON encoding (`{"DiscoveryRecorded": {...}}`)
// with an explicit `schema_version` envelope (currently `1`).

///|
/// Current persisted schema version for workflow ledger event streams.
pub let workflow_ledger_event_schema_version : Int32 = 1

///|
/// Raised when decoding a persisted workflow ledger event envelope fails.
#derive(Eq, Debug)
pub(all) suberror LedgerCodecError {
  UnsupportedSchemaVersion(found~ : Int32, supported~ : Int32)
  MalformedEnvelope(reason~ : String)
  /// The record has a name that this version does not know, such as a new kind
  /// of event. A newer version possibly wrote it. `what` says what has the name.
  UnknownName(what~ : String, name~ : String)
}

///|
pub fn LedgerCodecError::message(self : LedgerCodecError) -> String {
  match self {
    UnsupportedSchemaVersion(found~, supported~) =>
      "Unsupported workflow ledger event schema_version \{found} (supported: \{supported})"
    MalformedEnvelope(reason~) =>
      "Malformed workflow ledger event envelope: \{reason}"
    UnknownName(what~, name~) =>
      "Unknown \{what} '\{name}'. A newer version of Mission Control possibly wrote it"
  }
}

///|
fn status_label(status : RevisionStatus) -> String {
  match status {
    Draft => "Draft"
    Ready => "Ready"
  }
}

///|
fn parse_status_label(text : String) -> RevisionStatus raise LedgerCodecError {
  match text {
    "Draft" => Draft
    "Ready" => Ready
    other => raise unknown_name("revision status", other)
  }
}

///|
fn req_str(
  obj : Map[String, Json],
  key : String,
) -> String raise LedgerCodecError {
  match obj.get(key) {
    Some(String(s)) => s
    _ => raise MalformedEnvelope(reason="missing string field '\{key}'")
  }
}

///|
fn opt_str(
  obj : Map[String, Json],
  key : String,
) -> String? raise LedgerCodecError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ => raise MalformedEnvelope(reason="field '\{key}' must be a string")
  }
}

///|
fn req_int32(
  obj : Map[String, Json],
  key : String,
) -> Int32 raise LedgerCodecError {
  match obj.get(key) {
    Some(Number(n, ..)) => {
      let i = n.to_int()
      if i.to_double() != n {
        raise MalformedEnvelope(
          reason="field '\{key}' must be an exact integer, got \{n}",
        )
      }
      i
    }
    _ => raise MalformedEnvelope(reason="missing integer field '\{key}'")
  }
}

///|
fn opt_int32(
  obj : Map[String, Json],
  key : String,
) -> Int32? raise LedgerCodecError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(Number(n, ..)) => {
      let i = n.to_int()
      if i.to_double() != n {
        raise MalformedEnvelope(
          reason="field '\{key}' must be an exact integer, got \{n}",
        )
      }
      Some(i)
    }
    _ => raise MalformedEnvelope(reason="field '\{key}' must be an integer")
  }
}

///|
fn req_unix_millis(
  obj : Map[String, Json],
  key : String,
) -> @app.UnixMillis raise LedgerCodecError {
  match obj.get(key) {
    Some(value) =>
      @json.from_json(value) catch {
        err =>
          raise MalformedEnvelope(
            reason="invalid timestamp '\{key}': \{@debug.to_string(err)}",
          )
      }
    None => raise MalformedEnvelope(reason="missing timestamp field '\{key}'")
  }
}

///|
/// Schema version expected on the wire and in the JSON envelope for `event`.
pub fn event_schema_version(event : WorkflowLedgerEvent) -> Int32 {
  match event {
    RecordSetAside(..) => workflow_ledger_marker_schema_version
    _ => workflow_ledger_event_schema_version
  }
}

///|
/// Encodes a `WorkflowLedgerEvent` as a versioned JSON envelope using
/// constructor-wrapper encoding.
pub fn encode_event_json(event : WorkflowLedgerEvent) -> Json {
  if event is RecordSetAside(marker~) {
    return encode_set_aside_marker_json(marker)
  }
  let payload : Json = match event {
    DiscoveryRecorded(
      fact_id~,
      project~,
      discovery_id~,
      title~,
      producer~,
      source_ref~,
      rationale~,
      recorded_at~,
    ) =>
      Json::object({
        "DiscoveryRecorded": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "project": Json::string(project.to_string()),
          "discovery_id": Json::string(discovery_id.as_str()),
          "title": Json::string(title.as_str()),
          "producer": Json::string(producer.as_str()),
          "source_ref": Json::string(source_ref.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": @json.to_json(recorded_at),
        }),
      })
    RevisionRecorded(
      fact_id~,
      revision~,
      supersedes~,
      intent_uri~,
      source_ref~,
      source_digest~,
      status~,
      producer~,
      rationale~,
      recorded_at~,
    ) => {
      let fields : Map[String, Json] = Map([
        ("fact_id", Json::string(fact_id.as_str())),
        ("revision", @json.to_json(revision.to_int())),
        ("source_ref", Json::string(source_ref.as_str())),
        ("source_digest", Json::string(source_digest.as_str())),
        ("status", Json::string(status_label(status))),
        ("producer", Json::string(producer.as_str())),
        ("rationale", Json::string(rationale.as_str())),
        ("recorded_at", @json.to_json(recorded_at)),
      ])
      if supersedes is Some(prev) {
        fields["supersedes"] = @json.to_json(prev.to_int())
      }
      if intent_uri is Some(uri) {
        fields["intent_uri"] = Json::string(uri.as_str())
      }
      Json::object({ "RevisionRecorded": Json::object(fields) })
    }
    DiscoveryDeferred(fact_id~, producer~, rationale~, recorded_at~) =>
      Json::object({
        "DiscoveryDeferred": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": @json.to_json(recorded_at),
        }),
      })
    DiscoveryWithdrawn(fact_id~, producer~, rationale~, recorded_at~) =>
      Json::object({
        "DiscoveryWithdrawn": Json::object({
          "fact_id": Json::string(fact_id.as_str()),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": @json.to_json(recorded_at),
        }),
      })
    IntentHandoffRecorded(
      workspace~,
      fact_id~,
      revision~,
      intent_uri~,
      source_digest~,
      workflow~,
      workflow_digest~,
      gate~,
      evidence_refs~,
      producer~,
      rationale~,
      recorded_at~,
    ) =>
      Json::object({
        "IntentHandoffRecorded": Json::object({
          "workspace": match workspace {
            Some(w) => w.to_json()
            None => Json::null()
          },
          "fact_id": Json::string(fact_id.as_str()),
          "revision": @json.to_json(revision.to_int()),
          "intent_uri": Json::string(intent_uri.as_str()),
          "source_digest": Json::string(source_digest.as_str()),
          "workflow": Json::string(workflow.to_string()),
          "workflow_digest": Json::string(workflow_digest.to_string()),
          "gate": Json::string(gate.as_str()),
          "evidence_refs": Json::array(
            evidence_refs.iter().map(e => Json::string(e.as_str())).collect(),
          ),
          "producer": Json::string(producer.as_str()),
          "rationale": Json::string(rationale.as_str()),
          "recorded_at": @json.to_json(recorded_at),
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
/// Decodes a versioned JSON envelope into a `WorkflowLedgerEvent`.
pub fn decode_event_json(
  json : Json,
) -> WorkflowLedgerEvent raise LedgerCodecError {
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
  let (ctor_name, body) = expect_known_wrapper(event_json, "event", [
    "DiscoveryRecorded", "RevisionRecorded", "DiscoveryDeferred", "DiscoveryWithdrawn",
    "IntentHandoffRecorded", "RecordSetAside",
  ])
  check_event_schema_version(schema_version, ctor_name == "RecordSetAside")
  match ctor_name {
    "DiscoveryRecorded" => {
      let fact_raw = req_str(body, "fact_id")
      let proj_raw = req_str(body, "project")
      let disc_raw = req_str(body, "discovery_id")
      let title_raw = req_str(body, "title")
      let prod_raw = req_str(body, "producer")
      let src_raw = req_str(body, "source_ref")
      let rat_raw = req_str(body, "rationale")
      let recorded_at = req_unix_millis(body, "recorded_at")
      let fact_id = FactId(fact_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let project = @app.ProjectId(proj_raw) catch {
        err => raise MalformedEnvelope(reason=@debug.to_string(err))
      }
      let discovery_id = DiscoveryId(disc_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let title = DiscoveryTitle(title_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let producer = ProducerRef(prod_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let source_ref = SourceRef(src_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let rationale = Rationale(rat_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      DiscoveryRecorded(
        fact_id~,
        project~,
        discovery_id~,
        title~,
        producer~,
        source_ref~,
        rationale~,
        recorded_at~,
      )
    }
    "RevisionRecorded" => {
      let fact_raw = req_str(body, "fact_id")
      let rev_raw = req_int32(body, "revision")
      let sup_raw = opt_int32(body, "supersedes")
      let uri_raw = opt_str(body, "intent_uri")
      let src_raw = req_str(body, "source_ref")
      let dig_raw = req_str(body, "source_digest")
      let status = parse_status_label(req_str(body, "status"))
      let prod_raw = req_str(body, "producer")
      let rat_raw = req_str(body, "rationale")
      let recorded_at = req_unix_millis(body, "recorded_at")
      let fact_id = FactId(fact_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let revision = RevisionNumber(rev_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let supersedes : RevisionNumber? = match sup_raw {
        None => None
        Some(n) =>
          Some(
            RevisionNumber(n) catch {
              err => raise MalformedEnvelope(reason=err.message())
            },
          )
      }
      let intent_uri : @intent.PortableIntentUri? = match uri_raw {
        None => None
        Some(raw) =>
          Some(
            @intent.PortableIntentUri(raw) catch {
              err => raise MalformedEnvelope(reason=@debug.to_string(err))
            },
          )
      }
      let source_ref = SourceRef(src_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let source_digest = SourceDigest(dig_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let producer = ProducerRef(prod_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let rationale = Rationale(rat_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      RevisionRecorded(
        fact_id~,
        revision~,
        supersedes~,
        intent_uri~,
        source_ref~,
        source_digest~,
        status~,
        producer~,
        rationale~,
        recorded_at~,
      )
    }
    "DiscoveryDeferred" => {
      let fact_raw = req_str(body, "fact_id")
      let prod_raw = req_str(body, "producer")
      let rat_raw = req_str(body, "rationale")
      let recorded_at = req_unix_millis(body, "recorded_at")
      let fact_id = FactId(fact_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let producer = ProducerRef(prod_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let rationale = Rationale(rat_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      DiscoveryDeferred(fact_id~, producer~, rationale~, recorded_at~)
    }
    "DiscoveryWithdrawn" => {
      let fact_raw = req_str(body, "fact_id")
      let prod_raw = req_str(body, "producer")
      let rat_raw = req_str(body, "rationale")
      let recorded_at = req_unix_millis(body, "recorded_at")
      let fact_id = FactId(fact_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let producer = ProducerRef(prod_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let rationale = Rationale(rat_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      DiscoveryWithdrawn(fact_id~, producer~, rationale~, recorded_at~)
    }
    "IntentHandoffRecorded" => {
      let workspace : @app.WorkspaceRef? = match body.get("workspace") {
        None | Some(Null) => None
        Some(raw) =>
          Some(
            @json.from_json(raw) catch {
              _ => raise MalformedEnvelope(reason="invalid handoff workspace")
            },
          )
      }
      let fact_raw = req_str(body, "fact_id")
      let rev_raw = req_int32(body, "revision")
      let uri_raw = req_str(body, "intent_uri")
      let dig_raw = req_str(body, "source_digest")
      let wf_raw = req_str(body, "workflow")
      let wfd_raw = req_str(body, "workflow_digest")
      let gate_raw = req_str(body, "gate")
      let prod_raw = req_str(body, "producer")
      let rat_raw = req_str(body, "rationale")
      let recorded_at = req_unix_millis(body, "recorded_at")
      guard body.get("evidence_refs") is Some(Array(raw_refs)) else {
        raise MalformedEnvelope(reason="missing array field 'evidence_refs'")
      }
      let fact_id = FactId(fact_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let revision = RevisionNumber(rev_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let intent_uri = @intent.PortableIntentUri(uri_raw) catch {
        err => raise MalformedEnvelope(reason=@debug.to_string(err))
      }
      let source_digest = SourceDigest(dig_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let workflow = @app.WireWorkflowName(wf_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let workflow_digest = @app.WorkflowDigest(wfd_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let gate = GateName(gate_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let refs : Array[EvidenceRef] = []
      for item in raw_refs {
        guard item is String(s) else {
          raise MalformedEnvelope(reason="evidence_refs item must be a string")
        }
        let parsed = EvidenceRef(s) catch {
          err => raise MalformedEnvelope(reason=err.message())
        }
        refs.push(parsed)
      }
      let producer = ProducerRef(prod_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      let rationale = Rationale(rat_raw) catch {
        err => raise MalformedEnvelope(reason=err.message())
      }
      IntentHandoffRecorded(
        workspace~,
        fact_id~,
        revision~,
        intent_uri~,
        source_digest~,
        workflow~,
        workflow_digest~,
        gate~,
        evidence_refs=ReadOnlyArray::from_array(refs),
        producer~,
        rationale~,
        recorded_at~,
      )
    }
    "RecordSetAside" =>
      RecordSetAside(marker=decode_set_aside_marker_body(body))
    other => raise unknown_name("event", other)
  }
}

///|
/// Event type tag used by `moonrockz/eventing` envelopes.
pub fn event_type_name(event : WorkflowLedgerEvent) -> String {
  match event {
    DiscoveryRecorded(..) => "workflow_ledger.discovery_recorded.v1"
    RevisionRecorded(..) => "workflow_ledger.revision_recorded.v1"
    DiscoveryDeferred(..) => "workflow_ledger.discovery_deferred.v1"
    DiscoveryWithdrawn(..) => "workflow_ledger.discovery_withdrawn.v1"
    IntentHandoffRecorded(..) => "workflow_ledger.intent_handoff_recorded.v1"
    RecordSetAside(..) => record_set_aside_event_type_name
  }
}

///|
/// Maps a pure `WorkflowLedgerRejection` into its wire refusal code.
pub fn rejection_to_wire_code(
  rejection : WorkflowLedgerRejection,
) -> @app.WireLedgerRefusalCode {
  match rejection {
    DiscoveryAlreadyExists(..) => DiscoveryAlreadyExists
    DiscoveryNotFound => DiscoveryNotFound
    DiscoveryNotActive(..) => DiscoveryNotActive
    RevisionNotFound(..) => RevisionNotFound
    StaleRevision(..) => StaleRevision
    StaleSourceDigest(..) => StaleSourceDigest
    IntentIdentityMismatch(..) => InvalidInput
    IntentNotReady(..) => IntentNotReady
    GateNotSatisfied(..) => GateNotSatisfied
    MissingGateEvidence(..) => MissingGateEvidence
    HandoffAlreadyRecorded(..) => HandoffAlreadyRecorded
    MissingRecordAfterRepair(..) => GateNotSatisfied
    RevisionLimitReached(..) | DiscoveryKeyMismatch(..) => InvalidInput
  }
}

///|
fn wire_discovery_id(
  id : DiscoveryId,
) -> @app.WireDiscoveryId raise @app.WorkflowLedgerWireError {
  @app.WireDiscoveryId(id.as_str())
}

///|
fn wire_fact_id(
  id : FactId,
) -> @app.WireFactId raise @app.WorkflowLedgerWireError {
  @app.WireFactId(id.as_str())
}

///|
fn wire_revision_number(
  rev : RevisionNumber,
) -> @app.WireRevisionNumber raise @app.WorkflowLedgerWireError {
  @app.WireRevisionNumber(rev.to_int())
}

///|
fn wire_producer_ref(
  p : ProducerRef,
) -> @app.WireProducerRef raise @app.WorkflowLedgerWireError {
  @app.WireProducerRef(p.as_str())
}

///|
fn wire_source_ref(
  s : SourceRef,
) -> @app.WireSourceRef raise @app.WorkflowLedgerWireError {
  @app.WireSourceRef(s.as_str())
}

///|
fn wire_source_digest(
  d : SourceDigest,
) -> @app.WireSourceDigest raise @app.WorkflowLedgerWireError {
  @app.WireSourceDigest(d.as_str())
}

///|
fn wire_evidence_ref(
  e : EvidenceRef,
) -> @app.WireEvidenceRef raise @app.WorkflowLedgerWireError {
  @app.WireEvidenceRef(e.as_str())
}

///|
fn wire_gate_name(
  g : GateName,
) -> @app.WireGateName raise @app.WorkflowLedgerWireError {
  @app.WireGateName(g.as_str())
}

///|
fn wire_title(
  t : DiscoveryTitle,
) -> @app.WireDiscoveryTitle raise @app.WorkflowLedgerWireError {
  @app.WireDiscoveryTitle(t.as_str())
}

///|
fn wire_rationale(
  r : Rationale,
) -> @app.WireRationale raise @app.WorkflowLedgerWireError {
  @app.WireRationale(r.as_str())
}

///|
fn wire_intent_uri(
  u : @intent.PortableIntentUri,
) -> @app.WirePortableIntentUri raise @app.WorkflowLedgerWireError {
  @app.WirePortableIntentUri(u.as_str())
}

///|
fn wire_status(s : RevisionStatus) -> @app.WireRevisionStatus {
  match s {
    Draft => Draft
    Ready => Ready
  }
}

///|
fn wire_lifecycle(
  l : DiscoveryLifecycle,
) -> @app.WireDiscoveryLifecycle raise @app.WorkflowLedgerWireError {
  match l {
    Active => Active
    Deferred(rationale~, producer~, deferred_at~) =>
      Deferred(
        rationale=wire_rationale(rationale),
        producer=wire_producer_ref(producer),
        deferred_at~,
      )
    Withdrawn(rationale~, producer~, withdrawn_at~) =>
      Withdrawn(
        rationale=wire_rationale(rationale),
        producer=wire_producer_ref(producer),
        withdrawn_at~,
      )
  }
}

///|
fn wire_handoff(
  h : IntentHandoffRecord,
) -> @app.WireIntentHandoff raise @app.WorkflowLedgerWireError {
  let evidence_refs : Array[@app.WireEvidenceRef] = []
  for e in h.evidence_refs() {
    evidence_refs.push(wire_evidence_ref(e))
  }
  {
    workspace: h.workspace(),
    fact_id: wire_fact_id(h.fact_id()),
    revision: wire_revision_number(h.revision()),
    intent_uri: wire_intent_uri(h.intent_uri()),
    source_digest: wire_source_digest(h.source_digest()),
    workflow: h.workflow(),
    workflow_digest: h.workflow_digest(),
    gate: wire_gate_name(h.gate()),
    evidence_refs: ReadOnlyArray::from_array(evidence_refs),
    producer: wire_producer_ref(h.producer()),
    rationale: wire_rationale(h.rationale()),
    recorded_at: h.recorded_at(),
  }
}

///|
fn wire_decision_kind(k : LedgerDecisionKind) -> @app.WireLedgerDecisionKind {
  match k {
    DiscoveryRecorded => DiscoveryRecorded
    RevisionRecorded => RevisionRecorded
    DiscoveryDeferred => DiscoveryDeferred
    DiscoveryWithdrawn => DiscoveryWithdrawn
    IntentHandoffRecorded => IntentHandoffRecorded
  }
}

///|
fn map_state_to_wire_detail(
  rec : RecordedDiscovery,
  verified_at~ : @app.UnixMillis,
  journal_configured~ : Bool,
  publication_state~ : @app.WirePublicationState,
) -> @app.WireLedgerDiscoveryDetail raise @app.WorkflowLedgerWireError {
  let revisions : Array[@app.WireLedgerRevision] = []
  for rev in rec.revisions() {
    let supersedes : @app.WireRevisionNumber? = match rev.supersedes() {
      Some(prev) => Some(wire_revision_number(prev))
      None => None
    }
    let intent_uri : @app.WirePortableIntentUri? = match rev.intent_uri() {
      Some(u) => Some(wire_intent_uri(u))
      None => None
    }
    let handoff : @app.WireIntentHandoff? = match rev.handoff() {
      Some(h) => Some(wire_handoff(h))
      None => None
    }
    revisions.push({
      fact_id: wire_fact_id(rev.fact_id()),
      revision: wire_revision_number(rev.revision()),
      supersedes,
      intent_uri,
      source_ref: wire_source_ref(rev.source_ref()),
      source_digest: wire_source_digest(rev.source_digest()),
      status: wire_status(rev.status()),
      producer: wire_producer_ref(rev.producer()),
      rationale: wire_rationale(rev.rationale()),
      recorded_at: rev.recorded_at(),
      handoff,
    })
  }
  let handoffs : Array[@app.WireIntentHandoff] = []
  for h in rec.handoffs() {
    handoffs.push(wire_handoff(h))
  }
  let decisions : Array[@app.WireLedgerDecision] = []
  for d in rec.decisions() {
    let revision : @app.WireRevisionNumber? = match d.revision() {
      Some(r) => Some(wire_revision_number(r))
      None => None
    }
    let source_ref : @app.WireSourceRef? = match d.source_ref() {
      Some(s) => Some(wire_source_ref(s))
      None => None
    }
    decisions.push({
      sequence: d.sequence(),
      fact_id: wire_fact_id(d.fact_id()),
      decision: wire_decision_kind(d.kind()),
      revision,
      producer: wire_producer_ref(d.producer()),
      rationale: wire_rationale(d.rationale()),
      source_ref,
      recorded_at: d.recorded_at(),
    })
  }
  {
    project: rec.project(),
    discovery_id: wire_discovery_id(rec.discovery_id()),
    title: wire_title(rec.title()),
    producer: wire_producer_ref(rec.producer()),
    source_ref: wire_source_ref(rec.source_ref()),
    rationale: wire_rationale(rec.rationale()),
    lifecycle: wire_lifecycle(rec.lifecycle()),
    revisions: ReadOnlyArray::from_array(revisions),
    handoffs: ReadOnlyArray::from_array(handoffs),
    decisions: ReadOnlyArray::from_array(decisions),
    freshness: {
      local_sequence: rec.last_sequence(),
      journal_configured,
      publication_state,
      verified_at,
    },
    created_at: rec.created_at(),
    updated_at: rec.updated_at(),
  }
}

///|
/// Maps a populated `WorkflowLedgerState` to its wire detail DTO with explicit
/// source freshness metadata, raising a typed error if any domain value
/// exceeds wire bounds.
pub fn state_to_wire_detail(
  state : WorkflowLedgerState,
  verified_at~ : @app.UnixMillis,
  journal_configured~ : Bool = false,
  publication_state~ : @app.WirePublicationState = LocalOnly,
) -> @app.WireLedgerDiscoveryDetail? raise @app.WorkflowLedgerWireError {
  match state {
    Empty => None
    Recorded(rec) =>
      Some(
        map_state_to_wire_detail(
          rec,
          verified_at~,
          journal_configured~,
          publication_state~,
        ),
      )
  }
}

///|
fn map_state_to_wire_summary(
  rec : RecordedDiscovery,
  verified_at~ : @app.UnixMillis,
  journal_configured~ : Bool,
  publication_state~ : @app.WirePublicationState,
) -> @app.WireLedgerDiscoverySummary raise @app.WorkflowLedgerWireError {
  let handoffs = rec.handoffs()
  let latest_handoff : @app.WireRevisionNumber? = if handoffs.is_empty() {
    None
  } else {
    Some(wire_revision_number(handoffs[handoffs.length() - 1].revision()))
  }
  let current_revision : @app.WireRevisionNumber? = match
    rec.current_revision() {
    Some(r) => Some(wire_revision_number(r.revision()))
    None => None
  }
  {
    project: rec.project(),
    discovery_id: wire_discovery_id(rec.discovery_id()),
    title: wire_title(rec.title()),
    lifecycle: wire_lifecycle(rec.lifecycle()),
    current_revision,
    latest_handoff_revision: latest_handoff,
    revision_count: rec.revisions().length(),
    handoff_count: handoffs.length(),
    freshness: {
      local_sequence: rec.last_sequence(),
      journal_configured,
      publication_state,
      verified_at,
    },
    created_at: rec.created_at(),
    updated_at: rec.updated_at(),
  }
}

///|
/// Maps a populated `WorkflowLedgerState` to its wire summary DTO, raising a
/// typed error if any domain value exceeds wire bounds.
pub fn state_to_wire_summary(
  state : WorkflowLedgerState,
  verified_at~ : @app.UnixMillis,
  journal_configured~ : Bool = false,
  publication_state~ : @app.WirePublicationState = LocalOnly,
) -> @app.WireLedgerDiscoverySummary? raise @app.WorkflowLedgerWireError {
  match state {
    Empty => None
    Recorded(rec) =>
      Some(
        map_state_to_wire_summary(
          rec,
          verified_at~,
          journal_configured~,
          publication_state~,
        ),
      )
  }
}
