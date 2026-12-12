// Versioned `schema_version = 1` JSONL event envelope codec for durable live
// workflow runs (design LRUN-1).
//
// Persisted envelope shape:
// `{"schema_version": 1, "sequence": <int64>, "recorded_at": "<iso8601>", "event": <LiveRunEvent>}`
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": {...}}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.
// Optional fields absent from older v1 envelopes decode with explicit defaults
// (`None` / `[]`). Unknown schema versions fail closed with
// `UnsupportedEventSchemaVersion`.

///|
/// Supported live-run event envelope schema version.
pub let live_run_event_schema_version : Int32 = 1

///|
/// Raised when decoding a persisted live-run event envelope fails.
#derive(Eq, Debug)
pub(all) suberror LiveRunCodecError {
  InvalidJson(stream~ : String, sequence~ : Int64, reason~ : String)
  UnsupportedEventSchemaVersion(
    stream~ : String,
    sequence~ : Int64,
    found~ : Int32,
    supported~ : Int32,
  )
  MalformedEvent(stream~ : String, sequence~ : Int64, reason~ : String)
}

///|
/// Human-readable description of a `LiveRunCodecError`.
pub fn LiveRunCodecError::message(self : LiveRunCodecError) -> String {
  match self {
    InvalidJson(stream~, sequence~, reason~) =>
      "invalid JSON in live run stream '\{stream}' at sequence \{sequence}: \{reason}"
    UnsupportedEventSchemaVersion(stream~, sequence~, found~, supported~) =>
      "UnsupportedEventSchemaVersion in stream '\{stream}' at sequence \{sequence}: found schema_version \{found}, supported \{supported}"
    MalformedEvent(stream~, sequence~, reason~) =>
      "malformed event in live run stream '\{stream}' at sequence \{sequence}: \{reason}"
  }
}

///|
fn pad_digits(n : Int64, width : Int32) -> String {
  let raw = n.to_string()
  if raw.length() >= width {
    raw
  } else {
    "0".repeat(width - raw.length()) + raw
  }
}

///|
/// Pure Howard Hinnant civil-from-days algorithm converting Unix milliseconds
/// to canonical RFC 3339 / ISO-8601 UTC text (`YYYY-MM-DDTHH:MM:SS.sssZ`).
pub fn unix_millis_to_iso8601(ms : @app.UnixMillis) -> String {
  let raw = ms.to_int64()
  let mut total_secs = raw / 1000L
  let mut millis = raw % 1000L
  if millis < 0L {
    millis += 1000L
    total_secs -= 1L
  }
  let mut days = total_secs / 86_400L
  let mut rem_secs = total_secs % 86_400L
  if rem_secs < 0L {
    rem_secs += 86_400L
    days -= 1L
  }
  let z = days + 719_468L
  let era = if z >= 0L { z / 146_097L } else { (z - 146_096L) / 146_097L }
  let doe = z - era * 146_097L
  let yoe = (doe - doe / 1460L + doe / 36_524L - doe / 146_096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let day = doy - (153L * mp + 2L) / 5L + 1L
  let month = if mp < 10L { mp + 3L } else { mp - 9L }
  let year = if month <= 2L { y + 1L } else { y }
  let hour = rem_secs / 3600L
  let minute = rem_secs % 3600L / 60L
  let second = rem_secs % 60L
  "\{pad_digits(year, 4)}-\{pad_digits(month, 2)}-\{pad_digits(day, 2)}T\{pad_digits(hour, 2)}:\{pad_digits(minute, 2)}:\{pad_digits(second, 2)}.\{pad_digits(millis, 3)}Z"
}

///|
fn parse_uint_slice(text : String, start : Int32, len : Int32) -> Int64? {
  guard start >= 0 && start + len <= text.length() else { return None }
  let slice = text[start:start + len].to_owned()
  for c in slice {
    if !(c >= '0' && c <= '9') {
      return None
    }
  }
  let v = @string.parse_int64(slice) catch { _ => return None }
  Some(v)
}

///|
/// Parses canonical UTC ISO-8601 (`YYYY-MM-DDTHH:MM:SS[.sss]Z`) into
/// `UnixMillis`.
pub fn iso8601_to_unix_millis(text : String) -> @app.UnixMillis? {
  guard text.length() >= 20 && text.has_suffix("Z") else { return None }
  guard text[4] == '-' &&
    text[7] == '-' &&
    text[10] == 'T' &&
    text[13] == ':' &&
    text[16] == ':' else {
    return None
  }
  guard parse_uint_slice(text, 0, 4) is Some(year) &&
    parse_uint_slice(text, 5, 2) is Some(month) &&
    parse_uint_slice(text, 8, 2) is Some(day) &&
    parse_uint_slice(text, 11, 2) is Some(hour) &&
    parse_uint_slice(text, 14, 2) is Some(minute) &&
    parse_uint_slice(text, 17, 2) is Some(second) else {
    return None
  }
  guard month >= 1L &&
    month <= 12L &&
    day >= 1L &&
    day <= 31L &&
    hour <= 23L &&
    minute <= 59L &&
    second <= 59L else {
    return None
  }
  let mut millis = 0L
  if text.length() > 20 {
    guard text[19] == '.' else { return None }
    let frac = text[20:text.length() - 1].to_owned()
    guard frac.length() >= 1 && frac.length() <= 3 else { return None }
    guard parse_uint_slice(frac, 0, frac.length()) is Some(fv) else {
      return None
    }
    millis = match frac.length() {
      1 => fv * 100L
      2 => fv * 10L
      _ => fv
    }
  }
  let y = if month <= 2L { year - 1L } else { year }
  let era = if y >= 0L { y / 400L } else { (y - 399L) / 400L }
  let yoe = y - era * 400L
  let mp = if month > 2L { month - 3L } else { month + 9L }
  let doy = (153L * mp + 2L) / 5L + day - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  let days = era * 146_097L + doe - 719_468L
  let total_ms = (days * 86_400L + hour * 3600L + minute * 60L + second) * 1000L +
    millis
  Some(@app.UnixMillis(total_ms)) catch {
    _ => None
  }
}

///|
/// Encodes one `LiveRunEvent` using constructor-wrapper JSON union encoding.
pub fn encode_live_run_event_json(event : LiveRunEvent) -> Json {
  match event {
    RunStarted(
      project~,
      run_id~,
      binding~,
      workflow~,
      workflow_digest~,
      initial_triggers~,
      stage~,
      step~,
      policy~,
      started_at~,
    ) => {
      let obj : Map[String, Json] = Map([
        ("project", project.to_json()),
        ("run_id", run_id.to_json()),
        ("binding", binding.to_json()),
        ("workflow", workflow.to_json()),
        ("workflow_digest", workflow_digest.to_json()),
        ("stage", stage.to_json()),
        ("started_at", Json::string(unix_millis_to_iso8601(started_at))),
      ])
      if !initial_triggers.is_empty() {
        obj["trigger_snapshot"] = encode_trigger_snapshot(initial_triggers)
      }
      if step is Some(v) {
        obj["step"] = v.to_json()
      }
      if policy is Some(p) {
        obj["policy"] = level_policy_to_wire(p).to_json()
      }
      Json::object({ "RunStarted": Json::object(obj) })
    }
    StageAdvanced(from_stage~, to_stage~, step~, gate_satisfied~, advanced_at~) => {
      let obj : Map[String, Json] = Map([
        ("from_stage", from_stage.to_json()),
        ("to_stage", to_stage.to_json()),
        ("advanced_at", Json::string(unix_millis_to_iso8601(advanced_at))),
      ])
      if step is Some(v) {
        obj["step"] = v.to_json()
      }
      if gate_satisfied is Some(v) {
        obj["gate_satisfied"] = v.to_json()
      }
      Json::object({ "StageAdvanced": Json::object(obj) })
    }
    PolicyNarrowed(policy~, narrowed_at~) =>
      Json::object({
        "PolicyNarrowed": Json::object({
          "policy": level_policy_to_wire(policy).to_json(),
          "narrowed_at": Json::string(unix_millis_to_iso8601(narrowed_at)),
        }),
      })
    StepExecutionRecorded(
      stage~,
      step~,
      actor~,
      outcome~,
      detail~,
      audit~,
      recorded_at~,
    ) => {
      let obj : Map[String, Json] = Map([
        ("stage", stage.to_json()),
        ("step", step.to_json()),
        ("outcome", outcome.to_json()),
        ("audit", @model_policy.encode_model_audit_record_json(audit)),
        ("recorded_at", Json::string(unix_millis_to_iso8601(recorded_at))),
      ])
      if actor is Some(v) {
        obj["actor"] = v.to_json()
      }
      if detail is Some(v) {
        obj["detail"] = Json::string(v)
      }
      Json::object({ "StepExecutionRecorded": Json::object(obj) })
    }
    StepBlocked(
      action_item_id~,
      stage~,
      step~,
      actor~,
      blocked_item~,
      blocked_at~,
    ) => {
      let obj : Map[String, Json] = Map([
        ("action_item_id", action_item_id.to_json()),
        ("stage", stage.to_json()),
        ("step", step.to_json()),
        (
          "blocked_item",
          @model_policy.encode_blocked_action_item_json(blocked_item),
        ),
        ("blocked_at", Json::string(unix_millis_to_iso8601(blocked_at))),
      ])
      if actor is Some(v) {
        obj["actor"] = v.to_json()
      }
      Json::object({ "StepBlocked": Json::object(obj) })
    }
    BlockedActionResolved(action_item_id~, resolution~, resolved_at~) =>
      Json::object({
        "BlockedActionResolved": Json::object({
          "action_item_id": action_item_id.to_json(),
          "resolution": Json::string(resolution),
          "resolved_at": Json::string(unix_millis_to_iso8601(resolved_at)),
        }),
      })
    RunCompleted(completed_at~) =>
      Json::object({
        "RunCompleted": Json::object({
          "completed_at": Json::string(unix_millis_to_iso8601(completed_at)),
        }),
      })
    RunCancelled(reason~, cancelled_at~) => {
      let obj : Map[String, Json] = Map([
        ("cancelled_at", Json::string(unix_millis_to_iso8601(cancelled_at))),
      ])
      if reason is Some(v) {
        obj["reason"] = Json::string(v)
      }
      Json::object({ "RunCancelled": Json::object(obj) })
    }
  }
}

///|
/// Encodes a `StoredLiveRunEvent` into its versioned (`schema_version = 1`)
/// JSONL envelope object.
pub fn encode_live_run_envelope_json(stored : StoredLiveRunEvent) -> Json {
  Json::object({
    "schema_version": Json::number(live_run_event_schema_version.to_double()),
    "sequence": Json::number(stored.sequence.to_double()),
    "recorded_at": Json::string(unix_millis_to_iso8601(stored.recorded_at)),
    "event": encode_live_run_event_json(stored.event),
  })
}

///|
/// Encodes a `StoredLiveRunEvent` as a single-line JSON string.
pub fn encode_live_run_envelope_string(stored : StoredLiveRunEvent) -> String {
  encode_live_run_envelope_json(stored).stringify()
}

///|
fn decode_timestamp(
  stream : String,
  sequence : Int64,
  field : String,
  json : Json,
) -> @app.UnixMillis raise LiveRunCodecError {
  match json {
    String(s) =>
      match iso8601_to_unix_millis(s) {
        Some(ts) => ts
        None =>
          @json.from_json(json) catch {
            _ =>
              raise MalformedEvent(
                stream~,
                sequence~,
                reason="invalid timestamp in field '\{field}': \{s}",
              )
          }
      }
    Number(n, ..) =>
      @app.UnixMillis(n.to_int64()) catch {
        _ =>
          raise MalformedEvent(
            stream~,
            sequence~,
            reason="invalid numeric timestamp in field '\{field}'",
          )
      }
    _ =>
      raise MalformedEvent(
        stream~,
        sequence~,
        reason="expected ISO-8601 string in field '\{field}'",
      )
  }
}

///|
fn[T : @json.FromJson] decode_req(
  stream : String,
  sequence : Int64,
  obj : Map[String, Json],
  key : String,
) -> T raise LiveRunCodecError {
  guard obj.get(key) is Some(v) else {
    raise MalformedEvent(
      stream~,
      sequence~,
      reason="missing required field '\{key}'",
    )
  }
  @json.from_json(v) catch {
    err =>
      raise MalformedEvent(
        stream~,
        sequence~,
        reason="invalid field '\{key}': \{err}",
      )
  }
}

///|
fn[T : @json.FromJson] decode_opt(
  stream : String,
  sequence : Int64,
  obj : Map[String, Json],
  key : String,
) -> T? raise LiveRunCodecError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(v) => {
      let decoded : T = @json.from_json(v) catch {
        err =>
          raise MalformedEvent(
            stream~,
            sequence~,
            reason="invalid optional field '\{key}': \{err}",
          )
      }
      Some(decoded)
    }
  }
}

///|
fn decode_event_json(
  stream : String,
  sequence : Int64,
  envelope_recorded_at : @app.UnixMillis,
  json : Json,
) -> LiveRunEvent raise LiveRunCodecError {
  guard json is Object(outer) && outer.length() == 1 else {
    raise MalformedEvent(
      stream~,
      sequence~,
      reason="event must be a constructor-wrapper object with exactly one key",
    )
  }
  let mut variant_name = ""
  let mut payload_val : Json = Json::null()
  for k, v in outer {
    variant_name = k
    payload_val = v
  }
  guard payload_val is Object(obj) else {
    raise MalformedEvent(
      stream~,
      sequence~,
      reason="event variant '\{variant_name}' payload must be a JSON object",
    )
  }
  let ts_or_envelope = (key : String) => {
    match obj.get(key) {
      Some(v) => decode_timestamp(stream, sequence, key, v)
      None => envelope_recorded_at
    }
  }
  match variant_name {
    "RunStarted" => {
      let wire_policy : @app.WirePolicyLayer? = decode_opt(
        stream, sequence, obj, "policy",
      )
      let policy : @model_policy.LevelPolicy? = match wire_policy {
        Some(wp) =>
          Some(
            level_policy_from_wire(wp) catch {
              err =>
                raise MalformedEvent(
                  stream~,
                  sequence~,
                  reason="invalid RunStarted.policy: \{err.message()}",
                )
            },
          )
        None => None
      }
      RunStarted(
        project=decode_req(stream, sequence, obj, "project"),
        run_id=decode_req(stream, sequence, obj, "run_id"),
        binding=decode_req(stream, sequence, obj, "binding"),
        workflow=decode_req(stream, sequence, obj, "workflow"),
        workflow_digest=decode_req(stream, sequence, obj, "workflow_digest"),
        initial_triggers=decode_trigger_snapshot(
          stream,
          sequence,
          obj.get("trigger_snapshot"),
        ),
        stage=decode_req(stream, sequence, obj, "stage"),
        step=decode_opt(stream, sequence, obj, "step"),
        policy~,
        started_at=ts_or_envelope("started_at"),
      )
    }
    "StageAdvanced" =>
      StageAdvanced(
        from_stage=decode_req(stream, sequence, obj, "from_stage"),
        to_stage=decode_req(stream, sequence, obj, "to_stage"),
        step=decode_opt(stream, sequence, obj, "step"),
        gate_satisfied=decode_opt(stream, sequence, obj, "gate_satisfied"),
        advanced_at=ts_or_envelope("advanced_at"),
      )
    "PolicyNarrowed" => {
      let wire_policy : @app.WirePolicyLayer = decode_req(
        stream, sequence, obj, "policy",
      )
      let policy = level_policy_from_wire(wire_policy) catch {
        err =>
          raise MalformedEvent(
            stream~,
            sequence~,
            reason="invalid PolicyNarrowed.policy: \{err.message()}",
          )
      }
      PolicyNarrowed(policy~, narrowed_at=ts_or_envelope("narrowed_at"))
    }
    "StepExecutionRecorded" => {
      guard obj.get("audit") is Some(audit_json) else {
        raise MalformedEvent(
          stream~,
          sequence~,
          reason="missing required field 'audit'",
        )
      }
      let audit = @model_policy.decode_model_audit_record_json(audit_json) catch {
        UnsupportedSchemaVersion(version~) =>
          raise UnsupportedEventSchemaVersion(
            stream~,
            sequence~,
            found=version,
            supported=live_run_event_schema_version,
          )
        err =>
          raise MalformedEvent(
            stream~,
            sequence~,
            reason="invalid StepExecutionRecorded.audit: \{err}",
          )
      }
      StepExecutionRecorded(
        stage=decode_req(stream, sequence, obj, "stage"),
        step=decode_req(stream, sequence, obj, "step"),
        actor=decode_opt(stream, sequence, obj, "actor"),
        outcome=decode_req(stream, sequence, obj, "outcome"),
        detail=decode_opt(stream, sequence, obj, "detail"),
        audit~,
        recorded_at=ts_or_envelope("recorded_at"),
      )
    }
    "StepBlocked" => {
      guard obj.get("blocked_item") is Some(item_json) else {
        raise MalformedEvent(
          stream~,
          sequence~,
          reason="missing required field 'blocked_item'",
        )
      }
      let blocked_item = @model_policy.decode_blocked_action_item_json(
        item_json,
      ) catch {
        UnsupportedSchemaVersion(version~) =>
          raise UnsupportedEventSchemaVersion(
            stream~,
            sequence~,
            found=version,
            supported=live_run_event_schema_version,
          )
        err =>
          raise MalformedEvent(
            stream~,
            sequence~,
            reason="invalid StepBlocked.blocked_item: \{err}",
          )
      }
      StepBlocked(
        action_item_id=decode_req(stream, sequence, obj, "action_item_id"),
        stage=decode_req(stream, sequence, obj, "stage"),
        step=decode_req(stream, sequence, obj, "step"),
        actor=decode_opt(stream, sequence, obj, "actor"),
        blocked_item~,
        blocked_at=ts_or_envelope("blocked_at"),
      )
    }
    "BlockedActionResolved" =>
      BlockedActionResolved(
        action_item_id=decode_req(stream, sequence, obj, "action_item_id"),
        resolution=decode_req(stream, sequence, obj, "resolution"),
        resolved_at=ts_or_envelope("resolved_at"),
      )
    "RunCompleted" => RunCompleted(completed_at=ts_or_envelope("completed_at"))
    "RunCancelled" =>
      RunCancelled(
        reason=decode_opt(stream, sequence, obj, "reason"),
        cancelled_at=ts_or_envelope("cancelled_at"),
      )
    other =>
      raise MalformedEvent(
        stream~,
        sequence~,
        reason="unknown LiveRunEvent variant '\{other}'",
      )
  }
}

///|
/// Decodes a persisted versioned JSONL envelope JSON value. Fails closed with
/// `UnsupportedEventSchemaVersion` for any `schema_version != 1`.
pub fn decode_live_run_envelope_json(
  json : Json,
  stream~ : String = "",
  fallback_sequence~ : Int64 = 0L,
) -> StoredLiveRunEvent raise LiveRunCodecError {
  guard json is Object(obj) else {
    raise MalformedEvent(
      stream~,
      sequence=fallback_sequence,
      reason="event envelope must be a JSON object",
    )
  }
  let sequence : Int64 = match obj.get("sequence") {
    Some(Number(n, ..)) => n.to_int64()
    Some(String(s)) =>
      @string.parse_int64(s) catch {
        _ =>
          raise MalformedEvent(
            stream~,
            sequence=fallback_sequence,
            reason="invalid sequence string '\{s}'",
          )
      }
    _ => fallback_sequence
  }
  let schema_version : Int32 = match obj.get("schema_version") {
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        raise MalformedEvent(
          stream~,
          sequence~,
          reason="schema_version must be an integer",
        )
      } else {
        n.to_int()
      }
    _ =>
      raise MalformedEvent(
        stream~,
        sequence~,
        reason="missing integer field 'schema_version'",
      )
  }
  if schema_version != live_run_event_schema_version {
    raise UnsupportedEventSchemaVersion(
      stream~,
      sequence~,
      found=schema_version,
      supported=live_run_event_schema_version,
    )
  }
  guard obj.get("recorded_at") is Some(ts_json) else {
    raise MalformedEvent(
      stream~,
      sequence~,
      reason="missing required field 'recorded_at'",
    )
  }
  let recorded_at = decode_timestamp(stream, sequence, "recorded_at", ts_json)
  guard obj.get("event") is Some(event_json) else {
    raise MalformedEvent(
      stream~,
      sequence~,
      reason="missing required field 'event'",
    )
  }
  let event = decode_event_json(stream, sequence, recorded_at, event_json)
  { sequence, recorded_at, event, }
}

///|
/// Parses and decodes a single JSONL envelope line string.
pub fn decode_live_run_envelope_string(
  text : String,
  stream~ : String = "",
  fallback_sequence~ : Int64 = 0L,
) -> StoredLiveRunEvent raise LiveRunCodecError {
  let json = @json.parse(text) catch {
    err =>
      raise InvalidJson(
        stream~,
        sequence=fallback_sequence,
        reason=err.to_string(),
      )
  }
  decode_live_run_envelope_json(json, stream~, fallback_sequence~)
}

///|
/// Returns the stable `event_type` string for a `LiveRunEvent` (used in
/// `@eventing.ProposedEvent`).
pub fn live_run_event_type_name(event : LiveRunEvent) -> String {
  match event {
    RunStarted(..) => "RunStarted"
    StageAdvanced(..) => "StageAdvanced"
    PolicyNarrowed(..) => "PolicyNarrowed"
    StepExecutionRecorded(..) => "StepExecutionRecorded"
    StepBlocked(..) => "StepBlocked"
    BlockedActionResolved(..) => "BlockedActionResolved"
    RunCompleted(..) => "RunCompleted"
    RunCancelled(..) => "RunCancelled"
  }
}

///|
pub extend LiveRunCodecError with Eq::{not_equal, equal}

///|
pub extend LiveRunCodecError with @debug.Debug::{to_repr}
