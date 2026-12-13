// Pure four-target TURN-1 helpers for `AssistForm`:
// - Canonical start-request digest and replay-binding decision (task 3.1)
// - Pure physical path containment verifier excluding checkout, `.git`, common
//   dirs, and mounts with fail-closed behavior (task 3.2, P1 gate)
// - Static data-independent answer JSON Schema, strict 4-field Hosted Non-MCP
//   bridge pre-check BEFORE `try_decode_bridge_envelope`, and attached-mode
//   answer decoding (task 3.3, P1 gate). Performs no I/O.

///|
/// Computes a deterministic canonical digest over a complete `AssistForm` start
/// request (`form`, `workspace_id`, `prompt`, `provider_id`, `model`, `effort`,
/// `mutation_policy`) so `client_request_id` retries bind strictly to the
/// original input without persisting the full form target (`TURN-1`, task 3.1).
pub fn canonical_form_assist_request_digest(
  workspace_id~ : String,
  prompt~ : String,
  provider_id~ : String?,
  model~ : String?,
  effort~ : @app.AgentEffortDto?,
  mutation_policy~ : @app.AgentMutationPolicyDto?,
  form~ : @app.ProductFormTarget,
) -> String {
  let obj : Map[String, Json] = {
    "action": Json::string("assist-form"),
    "workspace_id": Json::string(workspace_id),
    "prompt": Json::string(prompt),
    "provider_id": match provider_id {
      Some(p) => Json::string(p)
      None => Json::null()
    },
    "model": match model {
      Some(m) => Json::string(m)
      None => Json::null()
    },
    "effort": match effort {
      Some(e) => ToJson::to_json(e)
      None => Json::null()
    },
    "mutation_policy": match mutation_policy {
      Some(mp) => ToJson::to_json(mp)
      None => Json::null()
    },
    "form": form.to_json(),
  }
  let encoded = Json::object(obj).stringify()
  raw_byte_fingerprint(@utf8.encode(encoded))
}

///|
/// Pure decision when a `start_agent_session` call arrives with a
/// `client_request_id` that already exists in durable history (`TURN-1`).
#derive(Eq, Debug)
pub(all) enum StartReplayDecision {
  /// Existing session matches action and canonical request digest: return it
  /// without launching a second provider.
  ReuseExisting
  /// Existing session conflicts with this request (different form revision,
  /// requested fields, prompt/provider choices, or cross-action collision).
  RejectMismatch(String)
}

///|
pub extend StartReplayDecision with Eq::{equal, not_equal}

///|
pub extend StartReplayDecision with @debug.Debug::{to_repr}

///|
/// Compares an existing `SessionStarted` record's `(action_id, start_request_digest)`
/// against an incoming start request sharing the same `client_request_id`.
pub fn evaluate_start_request_replay(
  existing_action_id~ : String,
  existing_digest~ : String?,
  incoming_action_id~ : String,
  incoming_digest~ : String?,
) -> StartReplayDecision {
  let involves_assist = existing_action_id == "assist-form" ||
    incoming_action_id == "assist-form"
  if !involves_assist {
    return ReuseExisting
  }
  if existing_action_id != incoming_action_id {
    return RejectMismatch(
      "client_request_id was already used for action '\{existing_action_id}' and cannot be reused for '\{incoming_action_id}'.",
    )
  }
  match (existing_digest, incoming_digest) {
    (Some(a), Some(b)) if a == b => ReuseExisting
    _ =>
      RejectMismatch(
        "client_request_id was already used for a different Assist form request (changed draft revision, requested fields, prompt, or provider settings).",
      )
  }
}

///|
/// Typed refusal raised when a storage, scratch, temp, or MCP config path
/// overlaps a protected root or cannot be safely contained (`TURN-1`, task 3.2).
#derive(Eq, Debug)
pub(all) enum PrivatePathSafetyError {
  OverlapsProtectedRoot(candidate~ : String, protected_root~ : String)
  UncertainContainment(candidate~ : String, reason~ : String)
}

///|
pub extend PrivatePathSafetyError with Eq::{equal, not_equal}

///|
pub extend PrivatePathSafetyError with @debug.Debug::{to_repr}

///|
/// Human-readable message for a `PrivatePathSafetyError`.
pub fn PrivatePathSafetyError::message(self : PrivatePathSafetyError) -> String {
  match self {
    OverlapsProtectedRoot(candidate~, protected_root~) =>
      "Refused unsafe temporary/storage path '\{candidate}': overlaps protected root '\{protected_root}'."
    UncertainContainment(candidate~, reason~) =>
      "Refused temporary/storage path '\{candidate}': could not verify physical containment (\{reason})."
  }
}

///|
/// Pure physical safety check for storage, run nonce, Codex schema, provider
/// scratch, `TMPDIR`/`TEMP`/`TMP`, and MCP config destinations (`TURN-1`,
/// task 3.2 P1 gate).
///
/// Resolves `candidate` through its physically resolved nearest existing parent
/// plus not-yet-created `missing_suffix` via `rejoin_real_path`, then rejects
/// any overlap with `protected_roots` (physical checkout, `.git`, Git common
/// dir, and mounted source roots — in EITHER direction: inside a protected root
/// OR an ancestor containing a protected root!).
pub fn verify_private_path_outside_protected_roots(
  candidate~ : FolderPath,
  resolved_nearest_parent~ : FolderPath?,
  missing_suffix~ : ArrayView[String] = [],
  protected_roots~ : ReadOnlyArray[FolderPath],
) -> Result[FolderPath, PrivatePathSafetyError] {
  let resolved = match resolved_nearest_parent {
    Some(parent) => rejoin_real_path(parent, missing_suffix)
    None =>
      return Err(
        UncertainContainment(
          candidate=candidate.to_string(),
          reason="nearest existing parent could not be resolved",
        ),
      )
  }
  for root in protected_roots {
    if root.contains(resolved) || resolved.contains(root) {
      return Err(
        OverlapsProtectedRoot(
          candidate=resolved.to_string(),
          protected_root=root.to_string(),
        ),
      )
    }
  }
  Ok(resolved)
}

///|
/// Static, completely data-independent JSON Schema for
/// `ProductFormCandidateAnswer` (`TURN-1`, task 3.3 P1 gate).
///
/// Contains ZERO draft text, ZERO custom attribute keys, and ZERO evidence so
/// passing it via CLI `--json-schema` or a Codex `--output-schema` file leaks
/// zero private form data!
pub fn assist_form_static_answer_schema() -> Json {
  let field_id_schema : Json = {
    "anyOf": [
      {
        "type": "string",
        "enum": [
          "Title", "Description", "Owner", "Version", "VersioningStrategy", "Lifecycle",
          "ComponentKind", "Tags", "Repositories", "CharterPreamble", "CharterWhy",
          "CharterWho", "CharterNot",
        ],
      },
      {
        "type": "object",
        "additionalProperties": false,
        "required": ["CustomAttribute"],
        "properties": {
          "CustomAttribute": {
            "type": "object",
            "additionalProperties": false,
            "required": ["key"],
            "properties": { "key": { "type": "string", "minLength": 3 } },
          },
        },
      },
    ],
  }
  let field_value_schema : Json = {
    "anyOf": [
      {
        "type": "object",
        "additionalProperties": false,
        "required": ["TextValue"],
        "properties": { "TextValue": { "type": "string", "minLength": 1 } },
      },
      {
        "type": "object",
        "additionalProperties": false,
        "required": ["VersioningStrategyValue"],
        "properties": {
          "VersioningStrategyValue": {
            "anyOf": [
              { "type": "string", "enum": ["SemVer", "CalVer", "DateBased"] },
              {
                "type": "object",
                "additionalProperties": false,
                "required": ["Custom"],
                "properties": { "Custom": { "type": "string", "minLength": 1 } },
              },
            ],
          },
        },
      },
      {
        "type": "object",
        "additionalProperties": false,
        "required": ["LifecycleValue"],
        "properties": {
          "LifecycleValue": {
            "anyOf": [
              {
                "type": "string",
                "enum": ["Experimental", "Active", "Deprecated"],
              },
              {
                "type": "object",
                "additionalProperties": false,
                "required": ["Custom"],
                "properties": { "Custom": { "type": "string", "minLength": 1 } },
              },
            ],
          },
        },
      },
      {
        "type": "object",
        "additionalProperties": false,
        "required": ["StringListValue"],
        "properties": {
          "StringListValue": {
            "type": "array",
            "minItems": 1,
            "items": { "type": "string", "minLength": 1 },
          },
        },
      },
    ],
  }
  {
    "type": "object",
    "additionalProperties": false,
    "required": ["suggestions", "note"],
    "properties": {
      "suggestions": {
        "type": "array",
        "items": {
          "type": "object",
          "additionalProperties": false,
          "required": ["field", "value", "rationale", "source_ids"],
          "properties": {
            "field": field_id_schema,
            "value": field_value_schema,
            "rationale": { "type": "string" },
            "source_ids": { "type": "array", "items": { "type": "string" } },
          },
        },
      },
      "note": { "type": ["string", "null"] },
    },
  }
}

///|
/// Static, data-independent system instructions for `AssistForm` turns.
/// Contains zero draft values, zero custom attribute keys, and zero evidence.
pub let assist_form_static_system_context : String = "Mission Control read-only Product Form Assistance. Read all form state, eligible fields, and untrusted workspace evidence from stdin. Never modify files. Return strictly the requested JSON answer contract."

///|
/// Specialized Hosted Non-MCP catalog prompt for `AssistForm` (`TURN-1`,
/// task 3.3). Keeps ALL private form data, evidence, and instructions inside
/// the stdin prompt and requires the exact 4-field bridge envelope with
/// `final_answer: null` and `final_structured_json` carrying the serialized
/// `ProductFormCandidateAnswer` JSON string.
pub fn format_assist_form_bridge_catalog_prompt(
  packet_body : String,
  permitted_tools : ReadOnlyArray[@app.ToolSpec],
) -> String {
  let sb = StringBuilder()
  sb.write_string(
    "You have read-only access to Mission Control workspace tools through a strict JSON bridge.\n",
  )
  sb.write_string("Available read-only tools (id — description):\n")
  for spec in permitted_tools {
    sb.write_string("- \{spec.id} — \{spec.description}\n")
  }
  sb.write_string("\nRESPONSE CONTRACT (STRICT 4-FIELD BRIDGE ENVELOPE):\n")
  sb.write_string(
    "Every response MUST be a JSON object with EXACTLY the four keys: \"kind\", \"calls\", \"final_answer\", \"final_structured_json\".\n",
  )
  sb.write_string(
    "1) To call up to \{hosted_bridge_max_calls_per_round} read-only tools (rounds 1..\{hosted_bridge_max_rounds - 1}):\n",
  )
  sb.write_string(
    "   {\"kind\":\"tool_calls\",\"calls\":[{\"tool\":\"<id>\",\"arguments_json\":\"{...}\"}],\"final_answer\":null,\"final_structured_json\":null}\n",
  )
  sb.write_string(
    "2) To return your final Product Form answer (<= 32 KiB UTF-8 JSON string in final_structured_json):\n",
  )
  sb.write_string(
    "   {\"kind\":\"final\",\"calls\":[],\"final_answer\":null,\"final_structured_json\":\"{\\\"suggestions\\\":[...],\\\"note\\\":null}\"}\n",
  )
  sb.write_string(
    "Rules: On final responses, \"calls\" MUST be [], \"final_answer\" MUST be null, and \"final_structured_json\" MUST be a valid JSON string matching {\"suggestions\":[{\"field\":...,\"value\":...,\"rationale\":\"...\",\"source_ids\":[...]}],\"note\":null|\"...\"}. Do NOT return bare form JSON or prose outside the bridge envelope.\n\n",
  )
  sb.write_string(packet_body)
  sb.to_string()
}

///|
/// Decoded decision from `decode_strict_assist_form_bridge_envelope` (`TURN-1`,
/// task 3.3 P1 gate).
#derive(Eq, Debug)
pub(all) enum StrictFormBridgeDecision {
  BridgeToolCalls(ReadOnlyArray[@app.HostedBridgeCall])
  BridgeFinalAnswer(@app.ProductFormCandidateAnswer)
}

///|
pub extend StrictFormBridgeDecision with Eq::{equal, not_equal}

///|
pub extend StrictFormBridgeDecision with @debug.Debug::{to_repr}

///|
/// Strictly validates a raw Hosted Non-MCP bridge reply for `AssistForm`
/// BEFORE `try_decode_bridge_envelope` or conversion to `TurnOutcome`
/// (`TURN-1`, task 3.3 P1 gate).
///
/// Rejects:
/// - non-object replies, bare form JSON, missing or extra keys beyond the
///   exact 4 bridge keys (`kind`, `calls`, `final_answer`, `final_structured_json`)
/// - `tool_calls` rounds with empty `calls` or non-null `final_answer`/`final_structured_json`
/// - `final` rounds with non-empty `calls`, non-null `final_answer` (dual-channel),
///   missing/null/blank/oversized (> 32 KiB UTF-8) `final_structured_json`, or
///   invalid `ProductFormCandidateAnswer` inner JSON.
pub fn decode_strict_assist_form_bridge_envelope(
  raw : Json,
) -> Result[StrictFormBridgeDecision, String] {
  guard raw is Object(obj) else {
    return Err("Assist form bridge reply must be a JSON object.")
  }
  if obj.length() != 4 {
    return Err(
      "Assist form bridge reply must contain exactly the 4 bridge fields (kind, calls, final_answer, final_structured_json).",
    )
  }
  for k, _ in obj {
    if k != "kind" &&
      k != "calls" &&
      k != "final_answer" &&
      k != "final_structured_json" {
      return Err("Unexpected field '\{k}' in Assist form bridge reply.")
    }
  }
  let kind = match obj.get("kind") {
    Some(String(s)) => s
    _ => return Err("Bridge field 'kind' must be a string.")
  }
  let calls_arr = match obj.get("calls") {
    Some(Array(xs)) => xs
    _ => return Err("Bridge field 'calls' must be an array.")
  }
  let final_answer_json = match obj.get("final_answer") {
    Some(v) => v
    None => return Err("Missing bridge field 'final_answer'.")
  }
  let final_structured_json = match obj.get("final_structured_json") {
    Some(v) => v
    None => return Err("Missing bridge field 'final_structured_json'.")
  }
  match kind {
    "tool_calls" => {
      if !(final_answer_json is Null) || !(final_structured_json is Null) {
        return Err(
          "Bridge tool_calls round must have null final_answer and null final_structured_json.",
        )
      }
      if calls_arr.is_empty() {
        return Err(
          "Bridge tool_calls round must include at least one tool call.",
        )
      }
      let calls : Array[@app.HostedBridgeCall] = []
      for item in calls_arr {
        let parsed : @app.HostedBridgeCall = @json.from_json(item) catch {
          err => return Err("Invalid tool call in bridge envelope: \{err}")
        }
        calls.push(parsed)
      }
      Ok(BridgeToolCalls(ReadOnlyArray::from_array(calls)))
    }
    "final" => {
      if !calls_arr.is_empty() {
        return Err("Bridge final round must have an empty calls array.")
      }
      if !(final_answer_json is Null) {
        return Err(
          "Bridge final round for Assist form must have null final_answer (competing dual-channel reply rejected).",
        )
      }
      let raw_inner = match final_structured_json {
        String(s) => s
        _ =>
          return Err(
            "Bridge final round for Assist form requires a JSON string in final_structured_json.",
          )
      }
      let trimmed = raw_inner.trim().to_owned()
      if trimmed.is_empty() {
        return Err("Bridge final_structured_json must not be empty.")
      }
      let inner_bytes = utf8_byte_len(trimmed)
      if inner_bytes > @app.max_product_form_answer_bytes {
        return Err(
          "Assist form answer exceeds maximum size (\{inner_bytes} bytes > \{@app.max_product_form_answer_bytes} bytes).",
        )
      }
      let inner_json = @json.parse(trimmed) catch {
        err =>
          return Err("Bridge final_structured_json is not valid JSON: \{err}")
      }
      let answer : @app.ProductFormCandidateAnswer = @json.from_json(inner_json) catch {
        err =>
          return Err(
            "Bridge final_structured_json failed strict ProductFormCandidateAnswer decode: \{err}",
          )
      }
      Ok(BridgeFinalAnswer(answer))
    }
    _ => Err("Unknown bridge envelope kind '\{kind}'.")
  }
}

///|
/// Extracts and strictly validates a raw Assist form bridge reply from a
/// provider `TurnOutcome`'s `structured_output` or exact trimmed `answer`
/// (never extracting snippets from surrounding prose) (`TURN-1`, task 3.3).
pub fn decode_strict_assist_form_bridge_turn(
  structured_output~ : Json?,
  answer_text~ : String,
) -> Result[StrictFormBridgeDecision, String] {
  match structured_output {
    Some(json) => decode_strict_assist_form_bridge_envelope(json)
    None => {
      let trimmed = answer_text.trim().to_owned()
      if trimmed.is_empty() {
        return Err("Assist form bridge returned an empty reply.")
      }
      let parsed = @json.parse(trimmed) catch {
        _ =>
          return Err(
            "Assist form bridge reply was not a valid 4-field JSON bridge envelope.",
          )
      }
      decode_strict_assist_form_bridge_envelope(parsed)
    }
  }
}

///|
/// Decodes and validates a `ProductFormCandidateAnswer` from an MCP-attached
/// provider turn (`TURN-1`, task 3.3 / 3.4).
///
/// Uses `structured_output` exclusively when present; falls back to complete
/// trimmed `final_text` ONLY when `text_only_provider == true` (never
/// extracting JSON snippets from prose). Enforces the 32 KiB UTF-8 size cap.
pub fn decode_attached_assist_form_answer(
  structured_output~ : Json?,
  final_text~ : String,
  text_only_provider~ : Bool = false,
) -> Result[@app.ProductFormCandidateAnswer, String] {
  let candidate_json : Json = match structured_output {
    Some(json) => {
      let serialized = json.stringify()
      let bytes = utf8_byte_len(serialized)
      if bytes > @app.max_product_form_answer_bytes {
        return Err(
          "Assist form structured answer exceeds maximum size (\{bytes} bytes > \{@app.max_product_form_answer_bytes} bytes).",
        )
      }
      json
    }
    None => {
      if !text_only_provider {
        return Err(
          "Assist form requires a designated structured answer; untrusted text fallback is disabled.",
        )
      }
      let trimmed = final_text.trim().to_owned()
      if trimmed.is_empty() {
        return Err("Assist form provider returned an empty answer.")
      }
      let bytes = utf8_byte_len(trimmed)
      if bytes > @app.max_product_form_answer_bytes {
        return Err(
          "Assist form answer exceeds maximum size (\{bytes} bytes > \{@app.max_product_form_answer_bytes} bytes).",
        )
      }
      @json.parse(trimmed) catch {
        _ =>
          return Err(
            "Assist form answer was not a complete JSON object (snippet extraction is forbidden).",
          )
      }
    }
  }
  let decoded : @app.ProductFormCandidateAnswer = @json.from_json(
    candidate_json,
  ) catch {
    err =>
      return Err(
        "Assist form answer failed strict ProductFormCandidateAnswer decode: \{err}",
      )
  }
  Ok(decoded)
}
