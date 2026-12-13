///|
fn event_type_const(name : String) -> @eventing.EventType {
  @eventing.EventType(name) catch {
    _ => panic()
  }
}

///|
/// Wire event type for `ChangeOpened` (schema v1).
pub let event_type_change_opened_v1 : @eventing.EventType = event_type_const(
  "factory.change.opened.v1",
)

///|
/// Wire event type for `ChangeClosed` (schema v1).
pub let event_type_change_closed_v1 : @eventing.EventType = event_type_const(
  "factory.change.closed.v1",
)

///|
/// Wire event type for `ReviewRecorded` (schema v1).
pub let event_type_review_recorded_v1 : @eventing.EventType = event_type_const(
  "factory.review.recorded.v1",
)

///|
/// Wire event type for `AdditionalReviewAuthorized` (schema v1).
pub let event_type_additional_review_authorized_v1 : @eventing.EventType = event_type_const(
  "factory.review.authorized.v1",
)

///|
/// Wire event type for `FindingClosed` (schema v1).
pub let event_type_finding_closed_v1 : @eventing.EventType = event_type_const(
  "factory.finding.closed.v1",
)

///|
/// Legacy wire event type for `EvidenceRecorded` (schema v1, before `addresses_situations`).
pub let event_type_evidence_recorded_v1 : @eventing.EventType = event_type_const(
  "factory.evidence.recorded.v1",
)

///|
/// Current wire event type for `EvidenceRecorded` (schema v2, including `addresses_situations`).
pub let event_type_evidence_recorded_v2 : @eventing.EventType = event_type_const(
  "factory.evidence.recorded.v2",
)

///|
/// Wire event type for `SituationOpened` (schema v1).
pub let event_type_situation_opened_v1 : @eventing.EventType = event_type_const(
  "factory.situation.opened.v1",
)

///|
/// Wire event type for `AttemptRecorded` (schema v1).
pub let event_type_attempt_recorded_v1 : @eventing.EventType = event_type_const(
  "factory.attempt.recorded.v1",
)

///|
/// Wire event type for `SituationEscalated` (schema v1).
pub let event_type_situation_escalated_v1 : @eventing.EventType = event_type_const(
  "factory.situation.escalated.v1",
)

///|
/// Wire event type for `SituationResolved` (schema v1).
pub let event_type_situation_resolved_v1 : @eventing.EventType = event_type_const(
  "factory.situation.resolved.v1",
)

///|
/// Wire event type for `ExceptionRecorded` (schema v1).
pub let event_type_exception_recorded_v1 : @eventing.EventType = event_type_const(
  "factory.exception.recorded.v1",
)

///|
/// Wire event type for `ExceptionInvalidated` (schema v1).
pub let event_type_exception_invalidated_v1 : @eventing.EventType = event_type_const(
  "factory.exception.invalidated.v1",
)

///|
fn json_obj(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    map[entry.0] = entry.1
  }
  @json.Json::object(map)
}

///|
fn json_tagged(tag : String, value : @json.Json) -> @json.Json {
  json_obj([(tag, value)])
}

///|
fn json_opt_string(value : String?) -> @json.Json {
  match value {
    Some(s) => @json.Json::string(s)
    None => @json.Json::null()
  }
}

///|
fn json_opt_int64(value : Int64?) -> @json.Json {
  match value {
    Some(n) => @json.Json::number(n.to_double())
    None => @json.Json::null()
  }
}

///|
fn encode_exception_invalidation_reason(
  reason : ExceptionInvalidationReason,
) -> @json.Json {
  match reason {
    Expired => @json.Json::string("Expired")
    ScopeChanged(new_digest~) =>
      json_tagged(
        "ScopeChanged",
        json_obj([("new_digest", @json.Json::string(new_digest.as_string()))]),
      )
    Revoked(by~, note~) =>
      json_tagged(
        "Revoked",
        json_obj([
          ("by", @json.Json::string(by.as_string())),
          ("note", @json.Json::string(note.as_string())),
        ]),
      )
  }
}

///|
fn encode_review_kind(kind : ReviewKind) -> @json.Json {
  match kind {
    Adversarial => @json.Json::string("Adversarial")
    Code => @json.Json::string("Code")
  }
}

///|
fn encode_finding_severity(sev : FindingSeverity) -> @json.Json {
  match sev {
    Blocker => @json.Json::string("Blocker")
    Normal => @json.Json::string("Normal")
  }
}

///|
fn encode_required_evidence(req : RequiredEvidenceKind) -> @json.Json {
  match req {
    Structural => @json.Json::string("Structural")
    Behavioral(require_reproduction~) =>
      json_tagged(
        "Behavioral",
        json_obj([
          ("require_reproduction", @json.Json::boolean(require_reproduction)),
        ]),
      )
    Proof(obligation~) =>
      json_tagged(
        "Proof",
        json_obj([("obligation", @json.Json::string(obligation.as_string()))]),
      )
  }
}

///|
fn encode_recorded_evidence_kind(kind : RecordedEvidenceKind) -> @json.Json {
  match kind {
    Structural => @json.Json::string("Structural")
    Behavioral(reproduced_before_fix~) =>
      json_tagged(
        "Behavioral",
        json_obj([
          (
            "reproduced_before_fix",
            json_opt_string(reproduced_before_fix.map(id => id.as_string())),
          ),
        ]),
      )
    Proof(obligation~) =>
      json_tagged(
        "Proof",
        json_obj([("obligation", @json.Json::string(obligation.as_string()))]),
      )
  }
}

///|
fn encode_evidence_outcome(outcome : EvidenceOutcome) -> @json.Json {
  match outcome {
    Passed => @json.Json::string("Passed")
    Failed(detail~) =>
      json_tagged("Failed", json_obj([("detail", @json.Json::string(detail))]))
    Unresolved(reason~) =>
      json_tagged(
        "Unresolved",
        json_obj([("reason", @json.Json::string(reason))]),
      )
  }
}

///|
fn encode_situation_kind(kind : SituationKind) -> @json.Json {
  match kind {
    Blocker => @json.Json::string("Blocker")
    FlakyCheck => @json.Json::string("FlakyCheck")
    EnvironmentFault => @json.Json::string("EnvironmentFault")
    ExternalWait => @json.Json::string("ExternalWait")
    ScopeConflict => @json.Json::string("ScopeConflict")
  }
}

///|
fn encode_attempt_outcome(outcome : AttemptOutcome) -> @json.Json {
  match outcome {
    Failed(detail~) =>
      json_tagged("Failed", json_obj([("detail", @json.Json::string(detail))]))
    Progress(detail~) =>
      json_tagged(
        "Progress",
        json_obj([("detail", @json.Json::string(detail))]),
      )
    Passed(evidence_id~) =>
      json_tagged(
        "Passed",
        json_obj([("evidence_id", @json.Json::string(evidence_id.as_string()))]),
      )
  }
}

///|
fn encode_escalation_reason(reason : EscalationReason) -> @json.Json {
  match reason {
    NonConvergingLoop(failures~, input_digest~) =>
      json_tagged(
        "NonConvergingLoop",
        json_obj([
          ("failures", @json.Json::number(failures.to_double())),
          ("input_digest", @json.Json::string(input_digest.as_string())),
        ]),
      )
    OwnerDecisionNeeded(question~) =>
      json_tagged(
        "OwnerDecisionNeeded",
        json_obj([("question", @json.Json::string(question.as_string()))]),
      )
    ExternalBlocked(detail~) =>
      json_tagged(
        "ExternalBlocked",
        json_obj([("detail", @json.Json::string(detail.as_string()))]),
      )
  }
}

///|
fn encode_situation_resolution(resolution : SituationResolution) -> @json.Json {
  match resolution {
    ClosedByEvidence(evidence_id~) =>
      json_tagged(
        "ClosedByEvidence",
        json_obj([("evidence_id", @json.Json::string(evidence_id.as_string()))]),
      )
    Mitigated(note~) =>
      json_tagged(
        "Mitigated",
        json_obj([("note", @json.Json::string(note.as_string()))]),
      )
    WaivedByOwner(authorized_by~, reason~) =>
      json_tagged(
        "WaivedByOwner",
        json_obj([
          ("authorized_by", @json.Json::string(authorized_by.as_string())),
          ("reason", @json.Json::string(reason.as_string())),
        ]),
      )
  }
}

///|
fn encode_close_outcome(outcome : ChangeCloseOutcome) -> @json.Json {
  match outcome {
    Merged(commit~, pr_url~) =>
      json_tagged(
        "Merged",
        json_obj([
          ("commit", @json.Json::string(commit.as_string())),
          ("pr_url", json_opt_string(pr_url)),
        ]),
      )
    Abandoned(reason~) =>
      json_tagged(
        "Abandoned",
        json_obj([("reason", @json.Json::string(reason.as_string()))]),
      )
  }
}

///|
fn encode_finding_opened(f : FindingOpened) -> @json.Json {
  json_obj([
    ("finding_id", @json.Json::string(f.finding_id().as_string())),
    ("severity", encode_finding_severity(f.severity())),
    ("required_evidence", encode_required_evidence(f.required_evidence())),
    (
      "expected_check",
      json_opt_string(f.expected_check().map(c => c.as_string())),
    ),
    ("closure_condition", @json.Json::string(f.closure_condition().as_string())),
    ("summary", @json.Json::string(f.summary().as_string())),
  ])
}

///|
fn encode_factory_event(event : FactoryEvent) -> @eventing.EncodedEvent {
  match event {
    ChangeOpened(
      change_id~,
      base_branch~,
      openspec_change~,
      required_checks~,
      loop_threshold~,
    ) => {
      let checks_json = required_checks
        .checks()
        .iter()
        .map(c => @json.Json::string(c.as_string()))
        .collect()
      let payload = json_tagged(
        "ChangeOpened",
        json_obj([
          ("change_id", @json.Json::string(change_id.as_string())),
          ("base_branch", @json.Json::string(base_branch.as_string())),
          (
            "openspec_change",
            json_opt_string(openspec_change.map(c => c.as_string())),
          ),
          ("required_checks", @json.Json::array(checks_json)),
          (
            "loop_threshold",
            @json.Json::number(loop_threshold.to_int().to_double()),
          ),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_change_opened_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    ChangeClosed(outcome~) => {
      let payload = json_tagged(
        "ChangeClosed",
        json_obj([("outcome", encode_close_outcome(outcome))]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_change_closed_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    ReviewRecorded(
      review_id~,
      kind~,
      scope_id~,
      revision~,
      reviewer~,
      findings~,
    ) => {
      let findings_json = findings.iter().map(encode_finding_opened).collect()
      let payload = json_tagged(
        "ReviewRecorded",
        json_obj([
          ("review_id", @json.Json::string(review_id.as_string())),
          ("kind", encode_review_kind(kind)),
          ("scope_id", @json.Json::string(scope_id.as_string())),
          ("revision", @json.Json::string(revision.as_string())),
          ("reviewer", @json.Json::string(reviewer.as_string())),
          ("findings", @json.Json::array(findings_json)),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_review_recorded_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    AdditionalReviewAuthorized(kind~, scope_id~, authorized_by~, reason~) => {
      let payload = json_tagged(
        "AdditionalReviewAuthorized",
        json_obj([
          ("kind", encode_review_kind(kind)),
          ("scope_id", @json.Json::string(scope_id.as_string())),
          ("authorized_by", @json.Json::string(authorized_by.as_string())),
          ("reason", @json.Json::string(reason.as_string())),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_additional_review_authorized_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    FindingClosed(finding_id~, evidence_id~, note~) => {
      let payload = json_tagged(
        "FindingClosed",
        json_obj([
          ("finding_id", @json.Json::string(finding_id.as_string())),
          ("evidence_id", @json.Json::string(evidence_id.as_string())),
          ("note", @json.Json::string(note)),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_finding_closed_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    EvidenceRecorded(
      evidence_id~,
      check_name~,
      kind~,
      revision~,
      input_digest~,
      target_env~,
      command_or_location~,
      addresses_findings~,
      addresses_situations~,
      outcome~,
    ) => {
      let addrs_json = addresses_findings
        .iter()
        .map(id => @json.Json::string(id.as_string()))
        .collect()
      let sits_json = addresses_situations
        .iter()
        .map(id => @json.Json::string(id.as_string()))
        .collect()
      let payload = json_tagged(
        "EvidenceRecorded",
        json_obj([
          ("evidence_id", @json.Json::string(evidence_id.as_string())),
          ("check_name", @json.Json::string(check_name.as_string())),
          ("kind", encode_recorded_evidence_kind(kind)),
          ("revision", @json.Json::string(revision.as_string())),
          ("input_digest", @json.Json::string(input_digest.as_string())),
          ("target_env", @json.Json::string(target_env)),
          ("command_or_location", @json.Json::string(command_or_location)),
          ("addresses_findings", @json.Json::array(addrs_json)),
          ("addresses_situations", @json.Json::array(sits_json)),
          ("outcome", encode_evidence_outcome(outcome)),
        ]),
      )
      let v2_schema = @eventing.SchemaVersion::first().next() catch {
        _ => panic()
      }
      @eventing.EncodedEvent(
        event_type=event_type_evidence_recorded_v2,
        schema_version=v2_schema,
        payload=@eventing.Payload::Json(payload),
      )
    }
    SituationOpened(situation_id~, kind~, summary~, input_digest~, check_name~) => {
      let payload = json_tagged(
        "SituationOpened",
        json_obj([
          ("situation_id", @json.Json::string(situation_id.as_string())),
          ("kind", encode_situation_kind(kind)),
          ("summary", @json.Json::string(summary.as_string())),
          ("input_digest", @json.Json::string(input_digest.as_string())),
          ("check_name", json_opt_string(check_name.map(c => c.as_string()))),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_situation_opened_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    AttemptRecorded(situation_id~, input_digest~, outcome~) => {
      let payload = json_tagged(
        "AttemptRecorded",
        json_obj([
          ("situation_id", @json.Json::string(situation_id.as_string())),
          ("input_digest", @json.Json::string(input_digest.as_string())),
          ("outcome", encode_attempt_outcome(outcome)),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_attempt_recorded_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    SituationEscalated(situation_id~, reason~) => {
      let payload = json_tagged(
        "SituationEscalated",
        json_obj([
          ("situation_id", @json.Json::string(situation_id.as_string())),
          ("reason", encode_escalation_reason(reason)),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_situation_escalated_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    SituationResolved(situation_id~, resolution~) => {
      let payload = json_tagged(
        "SituationResolved",
        json_obj([
          ("situation_id", @json.Json::string(situation_id.as_string())),
          ("resolution", encode_situation_resolution(resolution)),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_situation_resolved_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    ExceptionRecorded(
      exception_id~,
      finding_id~,
      scope~,
      rationale~,
      evidence_ref~,
      authorized_by~,
      author_actor~,
      check_name~,
      input_digest~,
      recorded_at_ms~,
      expires_at_ms~,
    ) => {
      let payload = json_tagged(
        "ExceptionRecorded",
        json_obj([
          ("exception_id", @json.Json::string(exception_id.as_string())),
          ("finding_id", @json.Json::string(finding_id.as_string())),
          ("scope", @json.Json::string(scope.as_string())),
          ("rationale", @json.Json::string(rationale.as_string())),
          ("evidence_ref", @json.Json::string(evidence_ref.as_string())),
          ("authorized_by", @json.Json::string(authorized_by.as_string())),
          ("author_actor", @json.Json::string(author_actor.as_string())),
          ("check_name", @json.Json::string(check_name.as_string())),
          ("input_digest", @json.Json::string(input_digest.as_string())),
          ("recorded_at_ms", @json.Json::number(recorded_at_ms.to_double())),
          ("expires_at_ms", json_opt_int64(expires_at_ms)),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_exception_recorded_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
    ExceptionInvalidated(exception_id~, reason~, invalidated_at_ms~) => {
      let payload = json_tagged(
        "ExceptionInvalidated",
        json_obj([
          ("exception_id", @json.Json::string(exception_id.as_string())),
          ("reason", encode_exception_invalidation_reason(reason)),
          (
            "invalidated_at_ms",
            @json.Json::number(invalidated_at_ms.to_double()),
          ),
        ]),
      )
      @eventing.EncodedEvent(
        event_type=event_type_exception_invalidated_v1,
        payload=@eventing.Payload::Json(payload),
      )
    }
  }
}

///|
fn malformed(
  event_type : @eventing.EventType,
  reason : String,
) -> @eventing.CodecError {
  @eventing.CodecError::MalformedPayload(event_type~, reason~)
}

///|
fn expect_json_payload(
  event_type : @eventing.EventType,
  payload : @eventing.Payload,
) -> @json.Json raise @eventing.CodecError {
  match payload {
    Json(j) => j
    other =>
      raise @eventing.CodecError::PayloadMismatch(
        event_type~,
        expected=@eventing.PayloadKind::Json,
        actual=other.kind(),
      )
  }
}

///|
fn expect_object(
  event_type : @eventing.EventType,
  value : @json.Json,
  context : String,
) -> Map[String, @json.Json] raise @eventing.CodecError {
  match value {
    Object(map) => map
    _ => raise malformed(event_type, context + ": expected JSON object")
  }
}

///|
fn expect_tagged_object(
  event_type : @eventing.EventType,
  value : @json.Json,
  expected_tag : String,
) -> Map[String, @json.Json] raise @eventing.CodecError {
  let outer = expect_object(event_type, value, expected_tag)
  if outer.length() != 1 {
    raise malformed(
      event_type,
      expected_tag + ": expected single externally tagged key",
    )
  }
  match outer.get(expected_tag) {
    Some(inner) => expect_object(event_type, inner, expected_tag + " payload")
    None =>
      raise malformed(
        event_type,
        "expected externally tagged constructor " + expected_tag,
      )
  }
}

///|
fn expect_single_tag(
  event_type : @eventing.EventType,
  value : @json.Json,
  context : String,
) -> (String, @json.Json) raise @eventing.CodecError {
  let obj = expect_object(event_type, value, context)
  if obj.length() != 1 {
    raise malformed(
      event_type,
      context + ": expected single externally tagged key",
    )
  }
  for k, v in obj {
    return (k, v)
  }
  raise malformed(event_type, context + ": empty tagged object")
}

///|
fn req_field(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> @json.Json raise @eventing.CodecError {
  match obj.get(field) {
    Some(v) => v
    None => raise malformed(event_type, "missing field: " + field)
  }
}

///|
fn req_string(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> String raise @eventing.CodecError {
  match req_field(event_type, obj, field) {
    String(s) => s
    _ => raise malformed(event_type, "field must be string: " + field)
  }
}

///|
fn req_non_empty_text(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> NonEmptyText raise @eventing.CodecError {
  let raw = req_string(event_type, obj, field)
  lift_parse(event_type, field, () => NonEmptyText(raw, field~))
}

///|
fn opt_string(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> String? raise @eventing.CodecError {
  match obj.get(field) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    Some(_) =>
      raise malformed(event_type, "field must be string or null: " + field)
  }
}

///|
fn req_bool(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> Bool raise @eventing.CodecError {
  match req_field(event_type, obj, field) {
    True => true
    False => false
    _ => raise malformed(event_type, "field must be boolean: " + field)
  }
}

///|
/// Parse a strict base-10 integer string into `Int32`, rejecting any fractional
/// part, exponent, leading `+`, or out-of-range value.
fn parse_strict_int32_repr(
  event_type : @eventing.EventType,
  field : String,
  raw : String,
) -> Int32 raise @eventing.CodecError {
  if raw.is_empty() {
    raise malformed(event_type, "field must be exact integer: " + field)
  }
  let mut idx = 0
  let negative = raw.has_prefix("-")
  if negative {
    idx = 1
  }
  if idx >= raw.length() {
    raise malformed(event_type, "field must be exact integer: " + field)
  }
  let mut acc : Int64 = 0L
  let limit : Int64 = if negative { 2147483648L } else { 2147483647L }
  let chars = raw.to_array()
  // Reject leading zeros on multi-digit integers (matches RFC 8259)
  if chars.length() - idx > 1 && chars[idx] == '0' {
    raise malformed(event_type, "field must be exact integer: " + field)
  }
  while idx < chars.length() {
    let code = chars[idx].to_int()
    if code < '0'.to_int() || code > '9'.to_int() {
      raise malformed(event_type, "field must be exact integer: " + field)
    }
    let digit = (code - '0'.to_int()).to_int64()
    acc = acc * 10L + digit
    if acc > limit {
      raise malformed(event_type, "field out of Int32 range: " + field)
    }
    idx += 1
  }
  if negative {
    (-acc).to_int()
  } else {
    acc.to_int()
  }
}

///|
fn req_int(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> Int32 raise @eventing.CodecError {
  match req_field(event_type, obj, field) {
    Number(n, repr~) =>
      match repr {
        Some(raw) => parse_strict_int32_repr(event_type, field, raw)
        None => {
          if n < -2147483648.0 || n > 2147483647.0 {
            raise malformed(event_type, "field out of Int32 range: " + field)
          }
          let i = n.to_int()
          if i.to_double() != n {
            raise malformed(event_type, "field must be integer: " + field)
          }
          i
        }
      }
    _ => raise malformed(event_type, "field must be number: " + field)
  }
}

///|
fn parse_strict_int64_repr(
  event_type : @eventing.EventType,
  field : String,
  raw : String,
) -> Int64 raise @eventing.CodecError {
  if raw.is_empty() {
    raise malformed(event_type, "field must be exact integer: " + field)
  }
  let mut idx = 0
  let negative = raw.has_prefix("-")
  if negative {
    idx = 1
  }
  if idx >= raw.length() {
    raise malformed(event_type, "field must be exact integer: " + field)
  }
  let chars = raw.to_array()
  if chars.length() - idx > 1 && chars[idx] == '0' {
    raise malformed(event_type, "field must be exact integer: " + field)
  }
  let max_safe : Int64 = 9007199254740991L
  let mut acc : Int64 = 0L
  while idx < chars.length() {
    let code = chars[idx].to_int()
    if code < '0'.to_int() || code > '9'.to_int() {
      raise malformed(event_type, "field must be exact integer: " + field)
    }
    let digit = (code - '0'.to_int()).to_int64()
    if acc > (max_safe - digit) / 10L {
      raise malformed(event_type, "field out of safe Int64 range: " + field)
    }
    acc = acc * 10L + digit
    idx += 1
  }
  if negative {
    -acc
  } else {
    acc
  }
}

///|
fn parse_int64_json(
  event_type : @eventing.EventType,
  field : String,
  value : @json.Json,
) -> Int64 raise @eventing.CodecError {
  match value {
    Number(n, repr~) =>
      match repr {
        Some(raw) => parse_strict_int64_repr(event_type, field, raw)
        None => {
          if n < -9007199254740991.0 || n > 9007199254740991.0 {
            raise malformed(
              event_type,
              "field out of safe Int64 range: " + field,
            )
          }
          let i = n.to_int64()
          if i.to_double() != n {
            raise malformed(event_type, "field must be integer: " + field)
          }
          i
        }
      }
    _ => raise malformed(event_type, "field must be number: " + field)
  }
}

///|
fn req_int64(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> Int64 raise @eventing.CodecError {
  parse_int64_json(event_type, field, req_field(event_type, obj, field))
}

///|
fn opt_int64(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> Int64? raise @eventing.CodecError {
  match obj.get(field) {
    None | Some(Null) => None
    Some(v) => Some(parse_int64_json(event_type, field, v))
  }
}

///|
fn decode_exception_invalidation_reason(
  et : @eventing.EventType,
  v : @json.Json,
) -> ExceptionInvalidationReason raise @eventing.CodecError {
  match v {
    String("Expired") => Expired
    Object(_) => {
      let (tag, body) = expect_single_tag(et, v, "ExceptionInvalidationReason")
      let map = expect_object(et, body, tag)
      match tag {
        "ScopeChanged" => {
          let new_digest = lift_parse(et, "new_digest", () => {
            InputDigest(req_string(et, map, "new_digest"))
          })
          ScopeChanged(new_digest~)
        }
        "Revoked" => {
          let by = lift_parse(et, "by", () => {
            OwnerIdentity(req_string(et, map, "by"))
          })
          let note = req_non_empty_text(et, map, "note")
          Revoked(by~, note~)
        }
        _ => raise malformed(et, "unknown ExceptionInvalidationReason: " + tag)
      }
    }
    _ => raise malformed(et, "invalid ExceptionInvalidationReason")
  }
}

///|
fn req_array(
  event_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  field : String,
) -> Array[@json.Json] raise @eventing.CodecError {
  match req_field(event_type, obj, field) {
    Array(items) => items
    _ => raise malformed(event_type, "field must be array: " + field)
  }
}

///|
fn[T] lift_parse(
  event_type : @eventing.EventType,
  context : String,
  f : () -> T raise,
) -> T raise @eventing.CodecError {
  f() catch {
    e => raise malformed(event_type, context + ": \{e}")
  }
}

///|
fn decode_review_kind(
  et : @eventing.EventType,
  v : @json.Json,
) -> ReviewKind raise @eventing.CodecError {
  match v {
    String("Adversarial") => Adversarial
    String("Code") => Code
    _ => raise malformed(et, "invalid ReviewKind")
  }
}

///|
fn decode_finding_severity(
  et : @eventing.EventType,
  v : @json.Json,
) -> FindingSeverity raise @eventing.CodecError {
  match v {
    String("Blocker") => Blocker
    String("Normal") => Normal
    _ => raise malformed(et, "invalid FindingSeverity")
  }
}

///|
fn decode_required_evidence(
  et : @eventing.EventType,
  v : @json.Json,
) -> RequiredEvidenceKind raise @eventing.CodecError {
  match v {
    String("Structural") => Structural
    Object(_) => {
      let (tag, body) = expect_single_tag(et, v, "RequiredEvidenceKind")
      let map = expect_object(et, body, tag)
      match tag {
        "Behavioral" =>
          Behavioral(
            require_reproduction=req_bool(et, map, "require_reproduction"),
          )
        "Proof" => {
          let ob = lift_parse(et, "obligation", () => {
            ObligationId(req_string(et, map, "obligation"))
          })
          Proof(obligation=ob)
        }
        _ => raise malformed(et, "unknown RequiredEvidenceKind: " + tag)
      }
    }
    _ => raise malformed(et, "invalid RequiredEvidenceKind")
  }
}

///|
fn decode_recorded_evidence_kind(
  et : @eventing.EventType,
  v : @json.Json,
) -> RecordedEvidenceKind raise @eventing.CodecError {
  match v {
    String("Structural") => Structural
    Object(_) => {
      let (tag, body) = expect_single_tag(et, v, "RecordedEvidenceKind")
      let map = expect_object(et, body, tag)
      match tag {
        "Behavioral" => {
          let repro = match opt_string(et, map, "reproduced_before_fix") {
            Some(s) =>
              Some(lift_parse(et, "reproduced_before_fix", () => EvidenceId(s)))
            None => None
          }
          Behavioral(reproduced_before_fix=repro)
        }
        "Proof" => {
          let ob = lift_parse(et, "obligation", () => {
            ObligationId(req_string(et, map, "obligation"))
          })
          Proof(obligation=ob)
        }
        _ => raise malformed(et, "unknown RecordedEvidenceKind: " + tag)
      }
    }
    _ => raise malformed(et, "invalid RecordedEvidenceKind")
  }
}

///|
fn decode_evidence_outcome(
  et : @eventing.EventType,
  v : @json.Json,
) -> EvidenceOutcome raise @eventing.CodecError {
  match v {
    String("Passed") => Passed
    Object(_) => {
      let (tag, body) = expect_single_tag(et, v, "EvidenceOutcome")
      let map = expect_object(et, body, tag)
      match tag {
        "Failed" => Failed(detail=req_string(et, map, "detail"))
        "Unresolved" => Unresolved(reason=req_string(et, map, "reason"))
        _ => raise malformed(et, "unknown EvidenceOutcome: " + tag)
      }
    }
    _ => raise malformed(et, "invalid EvidenceOutcome")
  }
}

///|
fn decode_situation_kind(
  et : @eventing.EventType,
  v : @json.Json,
) -> SituationKind raise @eventing.CodecError {
  match v {
    String("Blocker") => Blocker
    String("FlakyCheck") => FlakyCheck
    String("EnvironmentFault") => EnvironmentFault
    String("ExternalWait") => ExternalWait
    String("ScopeConflict") => ScopeConflict
    _ => raise malformed(et, "invalid SituationKind")
  }
}

///|
fn decode_attempt_outcome(
  et : @eventing.EventType,
  v : @json.Json,
) -> AttemptOutcome raise @eventing.CodecError {
  let (tag, body) = expect_single_tag(et, v, "AttemptOutcome")
  let map = expect_object(et, body, tag)
  match tag {
    "Failed" => Failed(detail=req_string(et, map, "detail"))
    "Progress" => Progress(detail=req_string(et, map, "detail"))
    "Passed" => {
      let ev_id = lift_parse(et, "evidence_id", () => {
        EvidenceId(req_string(et, map, "evidence_id"))
      })
      Passed(evidence_id=ev_id)
    }
    _ => raise malformed(et, "unknown AttemptOutcome: " + tag)
  }
}

///|
fn decode_escalation_reason(
  et : @eventing.EventType,
  v : @json.Json,
) -> EscalationReason raise @eventing.CodecError {
  let (tag, body) = expect_single_tag(et, v, "EscalationReason")
  let map = expect_object(et, body, tag)
  match tag {
    "NonConvergingLoop" => {
      let failures = req_int(et, map, "failures")
      let digest = lift_parse(et, "input_digest", () => {
        InputDigest(req_string(et, map, "input_digest"))
      })
      NonConvergingLoop(failures~, input_digest=digest)
    }
    "OwnerDecisionNeeded" =>
      OwnerDecisionNeeded(question=req_non_empty_text(et, map, "question"))
    "ExternalBlocked" =>
      ExternalBlocked(detail=req_non_empty_text(et, map, "detail"))
    _ => raise malformed(et, "unknown EscalationReason: " + tag)
  }
}

///|
fn decode_situation_resolution(
  et : @eventing.EventType,
  v : @json.Json,
) -> SituationResolution raise @eventing.CodecError {
  let (tag, body) = expect_single_tag(et, v, "SituationResolution")
  let map = expect_object(et, body, tag)
  match tag {
    "ClosedByEvidence" => {
      let ev_id = lift_parse(et, "evidence_id", () => {
        EvidenceId(req_string(et, map, "evidence_id"))
      })
      ClosedByEvidence(evidence_id=ev_id)
    }
    "Mitigated" => Mitigated(note=req_non_empty_text(et, map, "note"))
    "WaivedByOwner" => {
      let owner = lift_parse(et, "authorized_by", () => {
        OwnerIdentity(req_string(et, map, "authorized_by"))
      })
      WaivedByOwner(
        authorized_by=owner,
        reason=req_non_empty_text(et, map, "reason"),
      )
    }
    _ => raise malformed(et, "unknown SituationResolution: " + tag)
  }
}

///|
fn decode_close_outcome(
  et : @eventing.EventType,
  v : @json.Json,
) -> ChangeCloseOutcome raise @eventing.CodecError {
  let (tag, body) = expect_single_tag(et, v, "ChangeCloseOutcome")
  let map = expect_object(et, body, tag)
  match tag {
    "Merged" => {
      let commit = lift_parse(et, "commit", () => {
        Revision(req_string(et, map, "commit"))
      })
      let pr_url = opt_string(et, map, "pr_url")
      Merged(commit~, pr_url~)
    }
    "Abandoned" => Abandoned(reason=req_non_empty_text(et, map, "reason"))
    _ => raise malformed(et, "unknown ChangeCloseOutcome: " + tag)
  }
}

///|
fn decode_finding_opened(
  et : @eventing.EventType,
  v : @json.Json,
) -> FindingOpened raise @eventing.CodecError {
  let map = expect_object(et, v, "FindingOpened")
  let finding_id = lift_parse(et, "finding_id", () => {
    FindingId(req_string(et, map, "finding_id"))
  })
  let severity = decode_finding_severity(et, req_field(et, map, "severity"))
  let required_evidence = decode_required_evidence(
    et,
    req_field(et, map, "required_evidence"),
  )
  let expected_check = match opt_string(et, map, "expected_check") {
    Some(s) => Some(lift_parse(et, "expected_check", () => CheckName(s)))
    None => None
  }
  let closure_condition = req_non_empty_text(et, map, "closure_condition")
  let summary = req_non_empty_text(et, map, "summary")
  FindingOpened(
    finding_id~,
    severity~,
    required_evidence~,
    expected_check~,
    closure_condition~,
    summary~,
  )
}

///|
fn decode_factory_event(
  event_type : @eventing.EventType,
  payload : @eventing.Payload,
) -> FactoryEvent raise @eventing.CodecError {
  // Check wire EventType version BEFORE payload kind so unsupported future
  // versions always fail with UnknownEventType regardless of payload format.
  match event_type.as_string() {
    "factory.change.opened.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "ChangeOpened")
      let change_id = lift_parse(event_type, "change_id", () => {
        ChangeId(req_string(event_type, map, "change_id"))
      })
      let base_branch = lift_parse(event_type, "base_branch", () => {
        BranchName(req_string(event_type, map, "base_branch"))
      })
      let openspec_change = match
        opt_string(event_type, map, "openspec_change") {
        Some(s) =>
          Some(lift_parse(event_type, "openspec_change", () => ChangeId(s)))
        None => None
      }
      let checks_arr : Array[CheckName] = []
      for item in req_array(event_type, map, "required_checks") {
        match item {
          String(s) =>
            checks_arr.push(
              lift_parse(event_type, "required_checks", () => CheckName(s)),
            )
          _ =>
            raise malformed(event_type, "required_checks item must be string")
        }
      }
      let threshold = lift_parse(event_type, "loop_threshold", () => {
        LoopThreshold(req_int(event_type, map, "loop_threshold"))
      })
      ChangeOpened(
        change_id~,
        base_branch~,
        openspec_change~,
        required_checks=RequiredCheckSet(ReadOnlyArray::from_array(checks_arr)),
        loop_threshold=threshold,
      )
    }
    "factory.change.closed.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "ChangeClosed")
      let outcome = decode_close_outcome(
        event_type,
        req_field(event_type, map, "outcome"),
      )
      ChangeClosed(outcome~)
    }
    "factory.review.recorded.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "ReviewRecorded")
      let review_id = lift_parse(event_type, "review_id", () => {
        ReviewId(req_string(event_type, map, "review_id"))
      })
      let kind = decode_review_kind(
        event_type,
        req_field(event_type, map, "kind"),
      )
      let scope_id = lift_parse(event_type, "scope_id", () => {
        ReviewScopeId(req_string(event_type, map, "scope_id"))
      })
      let revision = lift_parse(event_type, "revision", () => {
        Revision(req_string(event_type, map, "revision"))
      })
      let reviewer = lift_parse(event_type, "reviewer", () => {
        ReviewerIdentity(req_string(event_type, map, "reviewer"))
      })
      let findings : Array[FindingOpened] = []
      for item in req_array(event_type, map, "findings") {
        findings.push(decode_finding_opened(event_type, item))
      }
      ReviewRecorded(
        review_id~,
        kind~,
        scope_id~,
        revision~,
        reviewer~,
        findings=ReadOnlyArray::from_array(findings),
      )
    }
    "factory.review.authorized.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(
        event_type, json, "AdditionalReviewAuthorized",
      )
      let kind = decode_review_kind(
        event_type,
        req_field(event_type, map, "kind"),
      )
      let scope_id = lift_parse(event_type, "scope_id", () => {
        ReviewScopeId(req_string(event_type, map, "scope_id"))
      })
      let authorized_by = lift_parse(event_type, "authorized_by", () => {
        OwnerIdentity(req_string(event_type, map, "authorized_by"))
      })
      let reason = req_non_empty_text(event_type, map, "reason")
      AdditionalReviewAuthorized(kind~, scope_id~, authorized_by~, reason~)
    }
    "factory.finding.closed.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "FindingClosed")
      let finding_id = lift_parse(event_type, "finding_id", () => {
        FindingId(req_string(event_type, map, "finding_id"))
      })
      let evidence_id = lift_parse(event_type, "evidence_id", () => {
        EvidenceId(req_string(event_type, map, "evidence_id"))
      })
      let note = req_string(event_type, map, "note")
      FindingClosed(finding_id~, evidence_id~, note~)
    }
    "factory.evidence.recorded.v2" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "EvidenceRecorded")
      let evidence_id = lift_parse(event_type, "evidence_id", () => {
        EvidenceId(req_string(event_type, map, "evidence_id"))
      })
      let check_name = lift_parse(event_type, "check_name", () => {
        CheckName(req_string(event_type, map, "check_name"))
      })
      let kind = decode_recorded_evidence_kind(
        event_type,
        req_field(event_type, map, "kind"),
      )
      let revision = lift_parse(event_type, "revision", () => {
        Revision(req_string(event_type, map, "revision"))
      })
      let input_digest = lift_parse(event_type, "input_digest", () => {
        InputDigest(req_string(event_type, map, "input_digest"))
      })
      let target_env = req_string(event_type, map, "target_env")
      let command_or_location = req_string(
        event_type, map, "command_or_location",
      )
      let addrs : Array[FindingId] = []
      for item in req_array(event_type, map, "addresses_findings") {
        match item {
          String(s) =>
            addrs.push(
              lift_parse(event_type, "addresses_findings", () => FindingId(s)),
            )
          _ =>
            raise malformed(
              event_type, "addresses_findings item must be string",
            )
        }
      }
      let sits : Array[SituationId] = []
      for item in req_array(event_type, map, "addresses_situations") {
        match item {
          String(s) =>
            sits.push(
              lift_parse(event_type, "addresses_situations", () => {
                SituationId(s)
              }),
            )
          _ =>
            raise malformed(
              event_type, "addresses_situations item must be string",
            )
        }
      }
      let outcome = decode_evidence_outcome(
        event_type,
        req_field(event_type, map, "outcome"),
      )
      EvidenceRecorded(
        evidence_id~,
        check_name~,
        kind~,
        revision~,
        input_digest~,
        target_env~,
        command_or_location~,
        addresses_findings=ReadOnlyArray::from_array(addrs),
        addresses_situations=ReadOnlyArray::from_array(sits),
        outcome~,
      )
    }
    "factory.situation.opened.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "SituationOpened")
      let situation_id = lift_parse(event_type, "situation_id", () => {
        SituationId(req_string(event_type, map, "situation_id"))
      })
      let kind = decode_situation_kind(
        event_type,
        req_field(event_type, map, "kind"),
      )
      let summary = req_non_empty_text(event_type, map, "summary")
      let input_digest = lift_parse(event_type, "input_digest", () => {
        InputDigest(req_string(event_type, map, "input_digest"))
      })
      let check_name = match opt_string(event_type, map, "check_name") {
        Some(s) =>
          Some(lift_parse(event_type, "check_name", () => CheckName(s)))
        None => None
      }
      SituationOpened(
        situation_id~,
        kind~,
        summary~,
        input_digest~,
        check_name~,
      )
    }
    "factory.attempt.recorded.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "AttemptRecorded")
      let situation_id = lift_parse(event_type, "situation_id", () => {
        SituationId(req_string(event_type, map, "situation_id"))
      })
      let input_digest = lift_parse(event_type, "input_digest", () => {
        InputDigest(req_string(event_type, map, "input_digest"))
      })
      let outcome = decode_attempt_outcome(
        event_type,
        req_field(event_type, map, "outcome"),
      )
      AttemptRecorded(situation_id~, input_digest~, outcome~)
    }
    "factory.situation.escalated.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "SituationEscalated")
      let situation_id = lift_parse(event_type, "situation_id", () => {
        SituationId(req_string(event_type, map, "situation_id"))
      })
      let reason = decode_escalation_reason(
        event_type,
        req_field(event_type, map, "reason"),
      )
      SituationEscalated(situation_id~, reason~)
    }
    "factory.situation.resolved.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "SituationResolved")
      let situation_id = lift_parse(event_type, "situation_id", () => {
        SituationId(req_string(event_type, map, "situation_id"))
      })
      let resolution = decode_situation_resolution(
        event_type,
        req_field(event_type, map, "resolution"),
      )
      SituationResolved(situation_id~, resolution~)
    }
    "factory.exception.recorded.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "ExceptionRecorded")
      let exception_id = lift_parse(event_type, "exception_id", () => {
        ExceptionId(req_string(event_type, map, "exception_id"))
      })
      let finding_id = lift_parse(event_type, "finding_id", () => {
        FindingId(req_string(event_type, map, "finding_id"))
      })
      let scope = req_non_empty_text(event_type, map, "scope")
      let rationale = req_non_empty_text(event_type, map, "rationale")
      let evidence_ref = req_non_empty_text(event_type, map, "evidence_ref")
      let authorized_by = lift_parse(event_type, "authorized_by", () => {
        OwnerIdentity(req_string(event_type, map, "authorized_by"))
      })
      let author_actor = lift_parse(event_type, "author_actor", () => {
        ReviewerIdentity(req_string(event_type, map, "author_actor"))
      })
      let check_name = lift_parse(event_type, "check_name", () => {
        CheckName(req_string(event_type, map, "check_name"))
      })
      let input_digest = lift_parse(event_type, "input_digest", () => {
        InputDigest(req_string(event_type, map, "input_digest"))
      })
      let recorded_at_ms = req_int64(event_type, map, "recorded_at_ms")
      let expires_at_ms = opt_int64(event_type, map, "expires_at_ms")
      ExceptionRecorded(
        exception_id~,
        finding_id~,
        scope~,
        rationale~,
        evidence_ref~,
        authorized_by~,
        author_actor~,
        check_name~,
        input_digest~,
        recorded_at_ms~,
        expires_at_ms~,
      )
    }
    "factory.exception.invalidated.v1" => {
      let json = expect_json_payload(event_type, payload)
      let map = expect_tagged_object(event_type, json, "ExceptionInvalidated")
      let exception_id = lift_parse(event_type, "exception_id", () => {
        ExceptionId(req_string(event_type, map, "exception_id"))
      })
      let reason = decode_exception_invalidation_reason(
        event_type,
        req_field(event_type, map, "reason"),
      )
      let invalidated_at_ms = req_int64(event_type, map, "invalidated_at_ms")
      ExceptionInvalidated(exception_id~, reason~, invalidated_at_ms~)
    }
    _ => raise @eventing.CodecError::UnknownEventType(event_type~)
  }
}

///|
/// Default upcaster pipeline migrating legacy wire event versions into current
/// schemas without mutating original payloads.
///
/// Currently upgrades `factory.evidence.recorded.v1` (without
/// `addresses_situations`) to `factory.evidence.recorded.v2` with
/// `addresses_situations: []`.
pub fn factory_upcaster() -> @eventing.Upcaster {
  @eventing.Upcaster::for_event_type(event_type_evidence_recorded_v1, payload => {
    let json = expect_json_payload(event_type_evidence_recorded_v1, payload)
    let inner = expect_tagged_object(
      event_type_evidence_recorded_v1, json, "EvidenceRecorded",
    )
    let upgraded_inner : Map[String, @json.Json] = Map([])
    for k, v in inner {
      if k == "addresses_situations" {
        raise malformed(
          event_type_evidence_recorded_v1, "v1 payload must not include v2-only field: addresses_situations",
        )
      }
      upgraded_inner[k] = v
    }
    upgraded_inner["addresses_situations"] = @json.Json::array([])
    let upgraded_outer = json_tagged(
      "EvidenceRecorded",
      @json.Json::object(upgraded_inner),
    )
    (event_type_evidence_recorded_v2, @eventing.Payload::Json(upgraded_outer))
  })
}

///|
/// Parse raw JSON text strictly (rejecting duplicate object keys and preserving
/// exact number tokens so near-integer floats like `2.0000000000000001` are
/// rejected) and decode a `FactoryEvent` through `factory_event_codec`.
pub fn decode_factory_event_raw_json(
  event_type : @eventing.EventType,
  raw_json : String,
  upcaster~ : @eventing.Upcaster = @eventing.Upcaster::identity(),
) -> FactoryEvent raise @eventing.CodecError {
  let json = @json.parse(
    raw_json,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => raise malformed(event_type, "invalid raw json: \{err}")
  }
  factory_event_codec(upcaster~).decode(
    event_type,
    @eventing.Payload::Json(json),
  )
}

///|
/// Construct the externally tagged JSON `EventCodec` for `FactoryEvent`.
///
/// Includes `factory_upcaster()` by default, optionally chained with an extra
/// caller-provided `upcaster`. Unsupported future versions fail cleanly with
/// `CodecError::UnknownEventType` for any payload format without mutating
/// stored payloads.
pub fn factory_event_codec(
  upcaster~ : @eventing.Upcaster = @eventing.Upcaster::identity(),
) -> @eventing.EventCodec[FactoryEvent] {
  @eventing.EventCodec(
    encode=ev => encode_factory_event(ev),
    decode=decode_factory_event,
  ).with_upcaster(upcaster.and_then(factory_upcaster()))
}
