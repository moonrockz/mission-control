///|
fn req_str(
  ev_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  key : String,
) -> String raise @eventing.CodecError {
  match obj.get(key) {
    Some(String(s)) => s
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="missing or non-string field \{key}",
      )
  }
}

///|
fn opt_str(
  ev_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  key : String,
) -> String? raise @eventing.CodecError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="expected string or null for field \{key}",
      )
  }
}

///|
fn req_non_neg_count(
  ev_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  key : String,
) -> NonNegCount raise @eventing.CodecError {
  match obj.get(key) {
    Some(Number(n, ..)) =>
      if n.is_nan() ||
        n.is_inf() ||
        n.floor() != n ||
        n < 0.0 ||
        n > 2147483647.0 {
        raise @eventing.MalformedPayload(
          event_type=ev_type,
          reason="invalid non-negative integer field \{key}",
        )
      } else {
        NonNegCount(n.to_int()) catch {
          _ =>
            raise @eventing.MalformedPayload(
              event_type=ev_type,
              reason="invalid non-negative integer field \{key}",
            )
        }
      }
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="missing integer field \{key}",
      )
  }
}

///|
fn req_int64(
  ev_type : @eventing.EventType,
  obj : Map[String, @json.Json],
  key : String,
) -> Int64 raise @eventing.CodecError {
  match obj.get(key) {
    Some(String(s)) =>
      @string.parse_int64(s) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid int64 string field \{key}",
          )
      }
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        raise @eventing.MalformedPayload(
          event_type=ev_type,
          reason="non-integral number field \{key}",
        )
      } else {
        n.to_int64()
      }
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="missing int64 field \{key}",
      )
  }
}

///|
fn encode_mutation_policy(policy : MutationPolicy) -> @json.Json {
  match policy {
    ReadOnly => @json.Json::string("ReadOnly")
    WorkspaceWrite => @json.Json::string("WorkspaceWrite")
    IsolatedWorktree => @json.Json::string("IsolatedWorktree")
  }
}

///|
fn decode_mutation_policy(
  ev_type : @eventing.EventType,
  j : @json.Json,
) -> MutationPolicy raise @eventing.CodecError {
  match j {
    String("ReadOnly") => ReadOnly
    String("WorkspaceWrite") => WorkspaceWrite
    String("IsolatedWorktree") => IsolatedWorktree
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid MutationPolicy",
      )
  }
}

///|
fn encode_tool_activity_status(status : ToolActivityStatus) -> @json.Json {
  match status {
    Started => @json.Json::string("Started")
    Invoked => @json.Json::string("Invoked")
    InProgress => @json.Json::string("InProgress")
    Updated => @json.Json::string("Updated")
    Completed => @json.Json::string("Completed")
    Failed => @json.Json::string("Failed")
  }
}

///|
fn decode_tool_activity_status(
  ev_type : @eventing.EventType,
  j : @json.Json,
) -> ToolActivityStatus raise @eventing.CodecError {
  match j {
    String("Started") => Started
    String("Invoked") => Invoked
    String("InProgress") => InProgress
    String("Updated") => Updated
    String("Completed") => Completed
    String("Failed") => Failed
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid ToolActivityStatus",
      )
  }
}

///|
fn encode_usage_note(note : UsageNote?) -> @json.Json {
  match note {
    None => @json.Json::null()
    Some(BaselineReset) => @json.Json::string("BaselineReset")
    Some(DecimalPrecisionExceeded) =>
      @json.Json::string("DecimalPrecisionExceeded")
    Some(ProviderNote(msg)) =>
      { "ProviderNote": { "message": @json.Json::string(msg) } }
  }
}

///|
fn decode_usage_note(
  ev_type : @eventing.EventType,
  j : @json.Json?,
) -> UsageNote? raise @eventing.CodecError {
  match j {
    None | Some(Null) => None
    Some(String("BaselineReset")) => Some(BaselineReset)
    Some(String("DecimalPrecisionExceeded")) => Some(DecimalPrecisionExceeded)
    Some(Object(outer)) => {
      if outer.length() != 1 {
        raise @eventing.MalformedPayload(
          event_type=ev_type,
          reason="UsageNote union object must have exactly one constructor key",
        )
      }
      match outer.get("ProviderNote") {
        Some(Object(obj)) =>
          Some(ProviderNote(req_str(ev_type, obj, "message")))
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid UsageNote",
          )
      }
    }
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid UsageNote",
      )
  }
}

///|
fn encode_subject_ref(target : SubjectRef) -> @json.Json {
  match target {
    Workspace(workspace_id~) =>
      { "Workspace": { "workspace_id": workspace_id } }
    DocumentPath(workspace_id~, path~) =>
      { "DocumentPath": { "workspace_id": workspace_id, "path": path } }
    ResourceId(workspace_id~, resource_id~) =>
      {
        "ResourceId": {
          "workspace_id": workspace_id,
          "resource_id": resource_id,
        },
      }
    PartRange(workspace_id~, path~, part_id~) =>
      {
        "PartRange": {
          "workspace_id": workspace_id,
          "path": path,
          "part_id": part_id,
        },
      }
    FindingRef(
      workspace_id~,
      document_path~,
      document_fingerprint~,
      rule_id~,
      part_id_or_ordinal~,
      occurrence_index~,
    ) =>
      {
        "FindingRef": {
          "workspace_id": workspace_id,
          "document_path": document_path,
          "document_fingerprint": document_fingerprint,
          "rule_id": rule_id,
          "part_id_or_ordinal": part_id_or_ordinal,
          "occurrence_index": @json.Json::number(
            occurrence_index.to_int().to_double(),
          ),
        },
      }
    DictionaryTarget(workspace_id~, graph_id~) => {
      let body : Map[String, @json.Json] = {
        "workspace_id": @json.Json::string(workspace_id),
        "graph_id": match graph_id {
          Some(g) => @json.Json::string(g)
          None => @json.Json::null()
        },
      }
      { "DictionaryTarget": @json.Json::object(body) }
    }
    RulePackTarget(workspace_id~, pack_path~) =>
      {
        "RulePackTarget": {
          "workspace_id": workspace_id,
          "pack_path": pack_path,
        },
      }
  }
}

///|
fn decode_subject_ref(
  ev_type : @eventing.EventType,
  j : @json.Json,
) -> SubjectRef raise @eventing.CodecError {
  guard j is Object(outer) && outer.length() == 1 else {
    raise @eventing.MalformedPayload(
      event_type=ev_type,
      reason="SubjectRef must be a single-key union object",
    )
  }
  match outer.get("Workspace") {
    Some(Object(obj)) =>
      return Workspace(workspace_id=req_str(ev_type, obj, "workspace_id"))
    _ => ()
  }
  match outer.get("DocumentPath") {
    Some(Object(obj)) =>
      return DocumentPath(
        workspace_id=req_str(ev_type, obj, "workspace_id"),
        path=req_str(ev_type, obj, "path"),
      )
    _ => ()
  }
  match outer.get("ResourceId") {
    Some(Object(obj)) =>
      return ResourceId(
        workspace_id=req_str(ev_type, obj, "workspace_id"),
        resource_id=req_str(ev_type, obj, "resource_id"),
      )
    _ => ()
  }
  match outer.get("PartRange") {
    Some(Object(obj)) =>
      return PartRange(
        workspace_id=req_str(ev_type, obj, "workspace_id"),
        path=req_str(ev_type, obj, "path"),
        part_id=req_str(ev_type, obj, "part_id"),
      )
    _ => ()
  }
  match outer.get("FindingRef") {
    Some(Object(obj)) => {
      let occ = req_non_neg_count(ev_type, obj, "occurrence_index")
      return FindingRef(
        workspace_id=req_str(ev_type, obj, "workspace_id"),
        document_path=req_str(ev_type, obj, "document_path"),
        document_fingerprint=req_str(ev_type, obj, "document_fingerprint"),
        rule_id=req_str(ev_type, obj, "rule_id"),
        part_id_or_ordinal=req_str(ev_type, obj, "part_id_or_ordinal"),
        occurrence_index=occ,
      )
    }
    _ => ()
  }
  match outer.get("DictionaryTarget") {
    Some(Object(obj)) => {
      let workspace_id = req_str(ev_type, obj, "workspace_id")
      let graph_id = opt_str(ev_type, obj, "graph_id")
      return DictionaryTarget(workspace_id~, graph_id~)
    }
    _ => ()
  }
  match outer.get("RulePackTarget") {
    Some(Object(obj)) =>
      return RulePackTarget(
        workspace_id=req_str(ev_type, obj, "workspace_id"),
        pack_path=req_str(ev_type, obj, "pack_path"),
      )
    _ => ()
  }
  raise @eventing.MalformedPayload(
    event_type=ev_type,
    reason="invalid SubjectRef",
  )
}

///|
fn encode_usage_opt(u : Usage?) -> @json.Json {
  match u {
    None => @json.Json::null()
    Some(usage) => {
      let scope_str = match usage.scope() {
        TurnDelta => "TurnDelta"
        CumulativeSessionSnapshot => "CumulativeSessionSnapshot"
      }
      let obj : Map[String, @json.Json] = {
        "input_tokens": @json.Json::string(usage.input_tokens().to_string()),
        "cached_input_tokens": @json.Json::string(
          usage.cached_input_tokens().to_string(),
        ),
        "output_tokens": @json.Json::string(usage.output_tokens().to_string()),
        "cost_usd": match usage.cost_usd() {
          Some(c) => @json.Json::string(c.to_string())
          None => @json.Json::null()
        },
        "scope": @json.Json::string(scope_str),
        "note": encode_usage_note(usage.note()),
      }
      @json.Json::object(obj)
    }
  }
}

///|
fn decode_usage_opt(
  ev_type : @eventing.EventType,
  j : @json.Json?,
) -> Usage? raise @eventing.CodecError {
  match j {
    None | Some(Null) => None
    Some(Object(obj)) => {
      let input_tokens = req_int64(ev_type, obj, "input_tokens")
      let cached_input_tokens = req_int64(ev_type, obj, "cached_input_tokens")
      let output_tokens = req_int64(ev_type, obj, "output_tokens")
      let cost_usd : @numerics.Decimal? = match
        opt_str(ev_type, obj, "cost_usd") {
        Some(s) =>
          Some(
            @numerics.Decimal::Decimal(s) catch {
              _ =>
                raise @eventing.MalformedPayload(
                  event_type=ev_type,
                  reason="invalid cost_usd decimal",
                )
            },
          )
        None => None
      }
      let scope : UsageReportScope = match obj.get("scope") {
        Some(String("CumulativeSessionSnapshot")) => CumulativeSessionSnapshot
        Some(String("TurnDelta")) => TurnDelta
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="missing or invalid UsageReportScope",
          )
      }
      let note = decode_usage_note(ev_type, obj.get("note"))
      let u = Usage(
        input_tokens~,
        cached_input_tokens~,
        output_tokens~,
        cost_usd~,
        scope~,
        note~,
      ) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="usage invariant violation",
          )
      }
      Some(u)
    }
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid usage payload",
      )
  }
}

///|
fn encode_admission(adm : ProposalAdmissionState) -> @json.Json {
  match adm {
    PendingVerification => @json.Json::string("PendingVerification")
    Eligible => @json.Json::string("Eligible")
    BlockedByVerification(r) =>
      { "BlockedByVerification": { "reason": @json.Json::string(r) } }
    Applying => @json.Json::string("Applying")
    Applied => @json.Json::string("Applied")
    Stale => @json.Json::string("Stale")
    Superseded => @json.Json::string("Superseded")
  }
}

///|
fn decode_admission(
  ev_type : @eventing.EventType,
  j : @json.Json,
) -> ProposalAdmissionState raise @eventing.CodecError {
  match j {
    String("PendingVerification") => PendingVerification
    String("Eligible") => Eligible
    Object(outer) => {
      if outer.length() != 1 {
        raise @eventing.MalformedPayload(
          event_type=ev_type,
          reason="ProposalAdmissionState union object must have one key",
        )
      }
      match outer.get("BlockedByVerification") {
        Some(Object(obj)) =>
          BlockedByVerification(req_str(ev_type, obj, "reason"))
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid ProposalAdmissionState",
          )
      }
    }
    String("Applying") => Applying
    String("Applied") => Applied
    String("Stale") => Stale
    String("Superseded") => Superseded
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid ProposalAdmissionState",
      )
  }
}

///|
fn encode_verification_status(s : VerificationStatus) -> @json.Json {
  match s {
    Passed => @json.Json::string("Passed")
    PassedWithWarnings => @json.Json::string("PassedWithWarnings")
    Failed => @json.Json::string("Failed")
  }
}

///|
fn decode_verification_status(
  ev_type : @eventing.EventType,
  j : @json.Json,
) -> VerificationStatus raise @eventing.CodecError {
  match j {
    String("Passed") => Passed
    String("PassedWithWarnings") => PassedWithWarnings
    String("Failed") => Failed
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid VerificationStatus",
      )
  }
}

///|
fn encode_verification_domain(d : VerificationDomain) -> @json.Json {
  match d {
    Okf => @json.Json::string("Okf")
    Ears => @json.Json::string("Ears")
    Rdf => @json.Json::string("Rdf")
    Rego => @json.Json::string("Rego")
    Rubric => @json.Json::string("Rubric")
  }
}

///|
fn decode_verification_domain(
  ev_type : @eventing.EventType,
  j : @json.Json,
) -> VerificationDomain raise @eventing.CodecError {
  match j {
    String("Okf") => Okf
    String("Ears") => Ears
    String("Rdf") => Rdf
    String("Rego") => Rego
    String("Rubric") => Rubric
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid VerificationDomain",
      )
  }
}

///|
fn encode_report(report : VerificationReport) -> @json.Json {
  let checks : Array[@json.Json] = []
  for c in report.checks() {
    checks.push({
      "id": @json.Json::string(c.id()),
      "domain": encode_verification_domain(c.domain()),
      "status": encode_verification_status(c.status()),
      "message": @json.Json::string(c.message()),
      "path": match c.path() {
        Some(p) => @json.Json::string(p)
        None => @json.Json::null()
      },
    })
  }
  let delta_json : @json.Json = match report.score_delta() {
    None => @json.Json::null()
    Some(sd) =>
      {
        "before": @json.Json::string(sd.before().to_string()),
        "after": @json.Json::string(sd.after().to_string()),
        "resolved_findings": @json.Json::number(
          sd.resolved_findings().to_int().to_double(),
        ),
        "new_findings": @json.Json::number(
          sd.new_findings().to_int().to_double(),
        ),
      }
  }
  {
    "status": encode_verification_status(report.status()),
    "checks": @json.Json::array(checks),
    "score_delta": delta_json,
  }
}

///|
fn decode_report(
  ev_type : @eventing.EventType,
  j : @json.Json,
) -> VerificationReport raise @eventing.CodecError {
  guard j is Object(obj) else {
    raise @eventing.MalformedPayload(
      event_type=ev_type,
      reason="report must be object",
    )
  }
  let status = match obj.get("status") {
    Some(v) => decode_verification_status(ev_type, v)
    None =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="missing report status",
      )
  }
  let checks : Array[VerificationCheck] = []
  match obj.get("checks") {
    Some(Array(items)) =>
      for item in items {
        guard item is Object(co) else {
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid check entry",
          )
        }
        let id = req_str(ev_type, co, "id")
        let domain = match co.get("domain") {
          Some(v) => decode_verification_domain(ev_type, v)
          None =>
            raise @eventing.MalformedPayload(
              event_type=ev_type,
              reason="missing check domain",
            )
        }
        let cstatus = match co.get("status") {
          Some(v) => decode_verification_status(ev_type, v)
          None =>
            raise @eventing.MalformedPayload(
              event_type=ev_type,
              reason="missing check status",
            )
        }
        let message = req_str(ev_type, co, "message")
        let path = opt_str(ev_type, co, "path")
        let check = VerificationCheck(
          id~,
          domain~,
          status=cstatus,
          message~,
          path~,
        ) catch {
          _ =>
            raise @eventing.MalformedPayload(
              event_type=ev_type,
              reason="invalid check id",
            )
        }
        checks.push(check)
      }
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="missing checks array",
      )
  }
  let score_delta : ScoreDelta? = match obj.get("score_delta") {
    None | Some(Null) => None
    Some(Object(sdo)) => {
      let before_s = req_str(ev_type, sdo, "before")
      let after_s = req_str(ev_type, sdo, "after")
      let before = @numerics.Decimal::Decimal(before_s) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid score_delta.before",
          )
      }
      let after = @numerics.Decimal::Decimal(after_s) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid score_delta.after",
          )
      }
      let resolved = req_non_neg_count(ev_type, sdo, "resolved_findings")
      let added = req_non_neg_count(ev_type, sdo, "new_findings")
      Some(
        ScoreDelta(
          before~,
          after~,
          resolved_findings=resolved,
          new_findings=added,
        ) catch {
          _ =>
            raise @eventing.MalformedPayload(
              event_type=ev_type,
              reason="score_delta overflow",
            )
        },
      )
    }
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid score_delta",
      )
  }
  VerificationReport(
    status~,
    checks=ReadOnlyArray::from_array(checks),
    score_delta~,
  )
}

///|
fn encode_proposal(p : Proposal) -> @json.Json {
  {
    "proposal_id": @json.Json::string(p.proposal_id().as_string()),
    "turn_id": @json.Json::string(p.turn_id().as_string()),
    "target_path": @json.Json::string(p.target_path()),
    "base_fingerprint": match p.base_fingerprint() {
      Some(f) => @json.Json::string(f)
      None => @json.Json::null()
    },
    "content_digest": @json.Json::string(p.content_digest()),
    "summary": @json.Json::string(p.summary()),
    "proposed_content": @json.Json::string(p.proposed_content()),
    "admission": encode_admission(p.admission()),
  }
}

///|
fn decode_proposal(
  ev_type : @eventing.EventType,
  j : @json.Json,
) -> Proposal raise @eventing.CodecError {
  guard j is Object(obj) else {
    raise @eventing.MalformedPayload(
      event_type=ev_type,
      reason="proposal must be object",
    )
  }
  let proposal_id = ProposalId(req_str(ev_type, obj, "proposal_id")) catch {
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid proposal_id",
      )
  }
  let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid turn_id",
      )
  }
  let target_path = req_str(ev_type, obj, "target_path")
  let base_fingerprint = opt_str(ev_type, obj, "base_fingerprint")
  let content_digest = req_str(ev_type, obj, "content_digest")
  let summary = req_str(ev_type, obj, "summary")
  let proposed_content = req_str(ev_type, obj, "proposed_content")
  let admission = match obj.get("admission") {
    Some(v) => decode_admission(ev_type, v)
    None =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="missing proposal admission",
      )
  }
  Proposal(
    proposal_id~,
    turn_id~,
    target_path~,
    base_fingerprint~,
    content_digest~,
    summary~,
    proposed_content~,
    admission~,
  ) catch {
    _ =>
      raise @eventing.MalformedPayload(
        event_type=ev_type,
        reason="invalid proposal target_path or content_digest",
      )
  }
}

///|
fn event_type_unchecked(name : String) -> @eventing.EventType {
  @eventing.EventType(name) catch {
    _ => abort("invalid built-in event type: \{name}")
  }
}

///|
fn encode_session_event(event : SessionEvent) -> @eventing.EncodedEvent {
  match event {
    SessionStarted(
      session_id~,
      provider_id~,
      mutation_policy~,
      action_id~,
      target~,
      target_label~,
      client_request_id~,
      start_request_digest~,
    ) => {
      let obj : Map[String, @json.Json] = {
        "session_id": @json.Json::string(session_id.as_string()),
        "provider_id": @json.Json::string(provider_id.as_string()),
        "mutation_policy": encode_mutation_policy(mutation_policy),
        "action_id": @json.Json::string(action_id.as_string()),
        "target": encode_subject_ref(target),
        "client_request_id": match client_request_id {
          Some(c) => @json.Json::string(c.as_string())
          None => @json.Json::null()
        },
      }
      if target_label is Some(label) {
        obj["target_label"] = @json.Json::string(label.as_string())
      }
      // Omit `start_request_digest` for all non-assist actions so existing
      // records stay byte-for-byte compatible (`TURN-1`).
      if start_request_digest is Some(d) {
        obj["start_request_digest"] = @json.Json::string(d)
      }
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.session.started"),
        payload=@eventing.Payload::Json(@json.Json::object(obj)),
      )
    }
    TurnSubmitted(turn_id~, prompt~, owner~, client_request_id~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.submitted"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "prompt": @json.Json::string(prompt.as_string()),
          "owner": {
            "instance_id": @json.Json::string(owner.instance_id()),
            "run_nonce": @json.Json::string(owner.run_nonce()),
          },
          "client_request_id": match client_request_id {
            Some(c) => @json.Json::string(c.as_string())
            None => @json.Json::null()
          },
        }),
      )
    TextChunkRecorded(turn_id~, text~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.text_chunk"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "text": @json.Json::string(text),
        }),
      )
    ReasoningChunkRecorded(turn_id~, text~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.reasoning_chunk"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "text": @json.Json::string(text),
        }),
      )
    ToolActivityRecorded(turn_id~, name~, status~, detail~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.tool_activity"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "name": @json.Json::string(name),
          "status": encode_tool_activity_status(status),
          "detail": @json.Json::string(detail),
        }),
      )
    ExternalHandleCaptured(turn_id~, handle~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.session.external_handle"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "handle": @json.Json::string(handle.as_string()),
        }),
      )
    WorktreeBound(turn_id~, binding~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.session.worktree_bound"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "checkout_root": @json.Json::string(binding.checkout_root()),
          "base_workspace": @json.Json::string(binding.base_workspace()),
        }),
      )
    ProposalRecorded(turn_id~, proposal~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.proposal.recorded"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "proposal": encode_proposal(proposal),
        }),
      )
    TurnCompleted(
      turn_id~,
      answer~,
      structured_output~,
      usage~,
      cumulative_baseline~,
    ) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.completed"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "answer": @json.Json::string(answer),
          "structured_output": match structured_output {
            Some(j) => j
            None => @json.Json::null()
          },
          "usage": encode_usage_opt(usage),
          "cumulative_baseline": encode_usage_opt(cumulative_baseline),
        }),
      )
    TurnFailed(turn_id~, reason~, usage~, cumulative_baseline~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.failed"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "reason": @json.Json::string(reason),
          "usage": encode_usage_opt(usage),
          "cumulative_baseline": encode_usage_opt(cumulative_baseline),
        }),
      )
    CancelRequested(turn_id~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.cancel_requested"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
        }),
      )
    TurnCancelled(turn_id~, usage~, cumulative_baseline~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.cancelled"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "usage": encode_usage_opt(usage),
          "cumulative_baseline": encode_usage_opt(cumulative_baseline),
        }),
      )
    TurnInterrupted(turn_id~, reason~, usage~, cumulative_baseline~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.turn.interrupted"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "reason": @json.Json::string(reason),
          "usage": encode_usage_opt(usage),
          "cumulative_baseline": encode_usage_opt(cumulative_baseline),
        }),
      )
    VerificationAttached(turn_id~, proposal_id~, report~, admission~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.verification.attached"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "proposal_id": match proposal_id {
            Some(p) => @json.Json::string(p.as_string())
            None => @json.Json::null()
          },
          "report": encode_report(report),
          "admission": match admission {
            Some(a) => encode_admission(a)
            None => @json.Json::null()
          },
        }),
      )
    ProposalApplyStarted(turn_id~, proposal_id~, target_path~, content_digest~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.proposal.apply_started"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "proposal_id": @json.Json::string(proposal_id.as_string()),
          "target_path": @json.Json::string(target_path),
          "content_digest": @json.Json::string(content_digest),
        }),
      )
    ProposalApplied(turn_id~, proposal_id~, applied_fingerprint~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.proposal.applied"),
        payload=@eventing.Payload::Json({
          "turn_id": @json.Json::string(turn_id.as_string()),
          "proposal_id": @json.Json::string(proposal_id.as_string()),
          "applied_fingerprint": @json.Json::string(applied_fingerprint),
        }),
      )
    ProvenanceRecorded(provenance~) =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.provenance.recorded"),
        payload=@eventing.Payload::Json(encode_session_provenance(provenance)),
      )
    SessionClosed =>
      @eventing.EncodedEvent(
        event_type=event_type_unchecked("agent.session.closed"),
        payload=@eventing.Payload::Json({}),
      )
  }
}

///|
fn decode_client_request_id_opt(
  ev_type : @eventing.EventType,
  obj : Map[String, @json.Json],
) -> ClientRequestId? raise @eventing.CodecError {
  match opt_str(ev_type, obj, "client_request_id") {
    Some(s) =>
      Some(
        ClientRequestId(s) catch {
          _ =>
            raise @eventing.MalformedPayload(
              event_type=ev_type,
              reason="invalid client_request_id",
            )
        },
      )
    None => None
  }
}

///|
fn decode_session_event(
  ev_type : @eventing.EventType,
  payload : @eventing.Payload,
) -> SessionEvent raise @eventing.CodecError {
  guard payload is @eventing.Payload::Json(Object(obj)) else {
    raise @eventing.PayloadMismatch(
      event_type=ev_type,
      expected=@eventing.PayloadKind::Json,
      actual=payload.kind(),
    )
  }
  match ev_type.as_string() {
    "agent.session.started" => {
      let session_id = SessionId(req_str(ev_type, obj, "session_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid session_id",
          )
      }
      let provider_id = ProviderId(req_str(ev_type, obj, "provider_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid provider_id",
          )
      }
      let mutation_policy = match obj.get("mutation_policy") {
        Some(v) => decode_mutation_policy(ev_type, v)
        None =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="missing mutation_policy",
          )
      }
      let action_id = ActionId(req_str(ev_type, obj, "action_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid action_id",
          )
      }
      let target = match obj.get("target") {
        Some(v) => decode_subject_ref(ev_type, v)
        None =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="missing target",
          )
      }
      let target_label : SessionTargetLabel? = match obj.get("target_label") {
        None | Some(Null) => None
        Some(String(s)) =>
          Some(
            SessionTargetLabel(s) catch {
              _ =>
                raise @eventing.MalformedPayload(
                  event_type=ev_type,
                  reason="invalid target_label",
                )
            },
          )
        Some(_) =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid target_label",
          )
      }
      let client_request_id = decode_client_request_id_opt(ev_type, obj)
      let start_request_digest : String? = match
        obj.get("start_request_digest") {
        None | Some(Null) => None
        Some(String(s)) if !s.trim().is_empty() => Some(s)
        Some(_) =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid start_request_digest",
          )
      }
      SessionStarted(
        session_id~,
        provider_id~,
        mutation_policy~,
        action_id~,
        target~,
        target_label~,
        client_request_id~,
        start_request_digest~,
      )
    }
    "agent.turn.submitted" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let prompt = PromptText(req_str(ev_type, obj, "prompt")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid prompt",
          )
      }
      let owner = match obj.get("owner") {
        Some(Object(oo)) =>
          TurnOwner(
            instance_id=req_str(ev_type, oo, "instance_id"),
            run_nonce=req_str(ev_type, oo, "run_nonce"),
          ) catch {
            _ =>
              raise @eventing.MalformedPayload(
                event_type=ev_type,
                reason="invalid owner",
              )
          }
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="missing owner",
          )
      }
      let client_request_id = decode_client_request_id_opt(ev_type, obj)
      TurnSubmitted(turn_id~, prompt~, owner~, client_request_id~)
    }
    "agent.turn.text_chunk" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      TextChunkRecorded(turn_id~, text=req_str(ev_type, obj, "text"))
    }
    "agent.turn.reasoning_chunk" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      ReasoningChunkRecorded(turn_id~, text=req_str(ev_type, obj, "text"))
    }
    "agent.turn.tool_activity" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let status = match obj.get("status") {
        Some(v) => decode_tool_activity_status(ev_type, v)
        None =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="missing tool activity status",
          )
      }
      ToolActivityRecorded(
        turn_id~,
        name=req_str(ev_type, obj, "name"),
        status~,
        detail=req_str(ev_type, obj, "detail"),
      )
    }
    "agent.session.external_handle" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let handle = ExternalSessionHandle(req_str(ev_type, obj, "handle")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid handle",
          )
      }
      ExternalHandleCaptured(turn_id~, handle~)
    }
    "agent.session.worktree_bound" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let binding = WorktreeBinding(
        checkout_root=req_str(ev_type, obj, "checkout_root"),
        base_workspace=req_str(ev_type, obj, "base_workspace"),
      ) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid worktree binding",
          )
      }
      WorktreeBound(turn_id~, binding~)
    }
    "agent.proposal.recorded" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let proposal = match obj.get("proposal") {
        Some(v) => decode_proposal(ev_type, v)
        None =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="missing proposal",
          )
      }
      ProposalRecorded(turn_id~, proposal~)
    }
    "agent.turn.completed" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let answer = req_str(ev_type, obj, "answer")
      let structured_output = match obj.get("structured_output") {
        None | Some(Null) => None
        Some(v) => Some(v)
      }
      let usage = decode_usage_opt(ev_type, obj.get("usage"))
      let cumulative_baseline = decode_usage_opt(
        ev_type,
        obj.get("cumulative_baseline"),
      )
      TurnCompleted(
        turn_id~,
        answer~,
        structured_output~,
        usage~,
        cumulative_baseline~,
      )
    }
    "agent.turn.failed" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      TurnFailed(
        turn_id~,
        reason=req_str(ev_type, obj, "reason"),
        usage=decode_usage_opt(ev_type, obj.get("usage")),
        cumulative_baseline=decode_usage_opt(
          ev_type,
          obj.get("cumulative_baseline"),
        ),
      )
    }
    "agent.turn.cancel_requested" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      CancelRequested(turn_id~)
    }
    "agent.turn.cancelled" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      TurnCancelled(
        turn_id~,
        usage=decode_usage_opt(ev_type, obj.get("usage")),
        cumulative_baseline=decode_usage_opt(
          ev_type,
          obj.get("cumulative_baseline"),
        ),
      )
    }
    "agent.turn.interrupted" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      TurnInterrupted(
        turn_id~,
        reason=req_str(ev_type, obj, "reason"),
        usage=decode_usage_opt(ev_type, obj.get("usage")),
        cumulative_baseline=decode_usage_opt(
          ev_type,
          obj.get("cumulative_baseline"),
        ),
      )
    }
    "agent.verification.attached" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let proposal_id : ProposalId? = match
        opt_str(ev_type, obj, "proposal_id") {
        Some(s) =>
          Some(
            ProposalId(s) catch {
              _ =>
                raise @eventing.MalformedPayload(
                  event_type=ev_type,
                  reason="invalid proposal_id",
                )
            },
          )
        None => None
      }
      let report = match obj.get("report") {
        Some(v) => decode_report(ev_type, v)
        None =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="missing report",
          )
      }
      let admission : ProposalAdmissionState? = match obj.get("admission") {
        None | Some(Null) => None
        Some(v) => Some(decode_admission(ev_type, v))
      }
      VerificationAttached(turn_id~, proposal_id~, report~, admission~)
    }
    "agent.proposal.apply_started" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let proposal_id = ProposalId(req_str(ev_type, obj, "proposal_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid proposal_id",
          )
      }
      ProposalApplyStarted(
        turn_id~,
        proposal_id~,
        target_path=req_str(ev_type, obj, "target_path"),
        content_digest=req_str(ev_type, obj, "content_digest"),
      )
    }
    "agent.proposal.applied" => {
      let turn_id = TurnId(req_str(ev_type, obj, "turn_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid turn_id",
          )
      }
      let proposal_id = ProposalId(req_str(ev_type, obj, "proposal_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid proposal_id",
          )
      }
      ProposalApplied(
        turn_id~,
        proposal_id~,
        applied_fingerprint=req_str(ev_type, obj, "applied_fingerprint"),
      )
    }
    "agent.provenance.recorded" => {
      let session_id = SessionId(req_str(ev_type, obj, "session_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid session_id",
          )
      }
      let provider_id = ProviderId(req_str(ev_type, obj, "provider_id")) catch {
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid provider_id",
          )
      }
      let model : ModelDescriptor? = match obj.get("model") {
        None | Some(Null) => None
        Some(Object(mobj)) => {
          let mp = ProviderId(req_str(ev_type, mobj, "provider")) catch {
            _ =>
              raise @eventing.MalformedPayload(
                event_type=ev_type,
                reason="invalid model.provider",
              )
          }
          let mid = ModelName(req_str(ev_type, mobj, "id")) catch {
            _ =>
              raise @eventing.MalformedPayload(
                event_type=ev_type,
                reason="invalid model.id",
              )
          }
          let mfam : ModelFamily? = match opt_str(ev_type, mobj, "family") {
            None => None
            Some(s) =>
              Some(
                ModelFamily(s) catch {
                  _ =>
                    raise @eventing.MalformedPayload(
                      event_type=ev_type,
                      reason="invalid model.family",
                    )
                },
              )
          }
          let mver : ModelVersion? = match opt_str(ev_type, mobj, "version") {
            None => None
            Some(s) =>
              Some(
                ModelVersion(s) catch {
                  _ =>
                    raise @eventing.MalformedPayload(
                      event_type=ev_type,
                      reason="invalid model.version",
                    )
                },
              )
          }
          Some(
            ModelDescriptor(provider=mp, family?=mfam, version?=mver, id=mid),
          )
        }
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="invalid model object",
          )
      }
      let context_preparation : ContextPreparation = match
        obj.get("context_preparation") {
        Some(String("UnknownContext")) => UnknownContext
        Some(Object(cobj)) => {
          if cobj.length() != 1 {
            raise @eventing.MalformedPayload(
              event_type=ev_type,
              reason="context_preparation union object must have one key",
            )
          }
          match cobj.get("FreshContext") {
            Some(Object(fobj)) => {
              let proof = ContextProofRef(req_str(ev_type, fobj, "proof_ref")) catch {
                _ =>
                  raise @eventing.MalformedPayload(
                    event_type=ev_type,
                    reason="invalid proof_ref",
                  )
              }
              FreshContext(proof_ref=proof)
            }
            Some(_) =>
              raise @eventing.MalformedPayload(
                event_type=ev_type,
                reason="invalid FreshContext payload",
              )
            None =>
              match cobj.get("InheritedContext") {
                Some(Object(iobj)) => {
                  let parent : SessionId? = match
                    opt_str(ev_type, iobj, "parent_session") {
                    None => None
                    Some(s) =>
                      Some(
                        SessionId(s) catch {
                          _ =>
                            raise @eventing.MalformedPayload(
                              event_type=ev_type,
                              reason="invalid parent_session",
                            )
                        },
                      )
                  }
                  InheritedContext(parent_session=parent)
                }
                _ =>
                  raise @eventing.MalformedPayload(
                    event_type=ev_type,
                    reason="unknown context_preparation variant",
                  )
              }
          }
        }
        _ =>
          raise @eventing.MalformedPayload(
            event_type=ev_type,
            reason="missing context_preparation",
          )
      }
      let supervisor = opt_str(ev_type, obj, "supervisor")
      let decode_str_list = (key : String) => {
        let out : Array[String] = []
        match obj.get(key) {
          None | Some(Null) => ()
          Some(Array(items)) =>
            for item in items {
              match item {
                String(s) => out.push(s)
                _ =>
                  raise @eventing.MalformedPayload(
                    event_type=ev_type,
                    reason="non-string entry in \{key}",
                  )
              }
            }
          _ =>
            raise @eventing.MalformedPayload(
              event_type=ev_type,
              reason="expected array for \{key}",
            )
        }
        ReadOnlyArray::from_array(out)
      }
      let authored_revisions = decode_str_list("authored_revisions")
      let restricted_evidence_refs = decode_str_list("restricted_evidence_refs")
      ProvenanceRecorded(
        provenance=SessionProvenance(
          session_id~,
          provider_id~,
          model?,
          context_preparation~,
          supervisor?,
          authored_revisions~,
          restricted_evidence_refs~,
        ),
      )
    }
    "agent.session.closed" => SessionClosed
    _ => raise @eventing.UnknownEventType(event_type=ev_type)
  }
}

///|
/// Pure `moonrockz/eventing` `EventCodec` for persisting and replaying
/// `SessionEvent` records across all four targets.
pub fn session_event_codec() -> @eventing.EventCodec[SessionEvent] {
  @eventing.EventCodec(
    encode=ev => encode_session_event(ev),
    decode=decode_session_event,
  )
}
