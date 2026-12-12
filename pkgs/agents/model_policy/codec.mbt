///|
/// Current JSON schema version for `ModelAuditRecord` and `BlockedActionItem`
/// DTOs.
pub let model_audit_schema_version : Int32 = 1

///|
/// Raised when decoding a versioned `ModelAuditRecord` or `BlockedActionItem`
/// JSON payload fails.
#derive(Eq, Debug)
pub(all) suberror ModelAuditCodecError {
  InvalidJson(reason~ : String)
  UnsupportedSchemaVersion(version~ : Int32)
  MalformedPayload(reason~ : String)
}

///|
pub impl Show for ModelAuditCodecError with fn output(self, logger) {
  match self {
    InvalidJson(reason~) =>
      logger.write_string("invalid model audit JSON: \{reason}")
    UnsupportedSchemaVersion(version~) =>
      logger.write_string("unsupported model audit schema_version: \{version}")
    MalformedPayload(reason~) =>
      logger.write_string("malformed model audit payload: \{reason}")
  }
}

///|
fn encode_policy_level(level : PolicyLevel) -> @json.Json {
  match level {
    Workspace => @json.Json::string("Workspace")
    Workflow => @json.Json::string("Workflow")
    Stage => @json.Json::string("Stage")
    Step => @json.Json::string("Step")
    Run => @json.Json::string("Run")
  }
}

///|
fn decode_policy_level(
  json : @json.Json,
) -> PolicyLevel raise ModelAuditCodecError {
  match json {
    String("Workspace") => Workspace
    String("Workflow") => Workflow
    String("Stage") => Stage
    String("Step") => Step
    String("Run") => Run
    _ => raise MalformedPayload(reason="invalid PolicyLevel")
  }
}

///|
fn encode_blocking_source(source : BlockingSource) -> @json.Json {
  match source {
    PolicyLevel(level) => { "PolicyLevel": encode_policy_level(level) }
    RuntimeAvailability => @json.Json::string("RuntimeAvailability")
  }
}

///|
fn decode_blocking_source(
  json : @json.Json,
) -> BlockingSource raise ModelAuditCodecError {
  match json {
    String("RuntimeAvailability") => RuntimeAvailability
    Object(outer) => {
      if outer.length() != 1 {
        raise MalformedPayload(
          reason="BlockingSource union object must have exactly one key",
        )
      }
      match outer.get("PolicyLevel") {
        Some(v) => PolicyLevel(decode_policy_level(v))
        None => raise MalformedPayload(reason="unknown BlockingSource variant")
      }
    }
    _ => raise MalformedPayload(reason="invalid BlockingSource")
  }
}

///|
fn encode_exact_selector(selector : ExactModelSelector) -> @json.Json {
  @json.Json::object({
    "provider": @json.Json::string(selector.provider().as_string()),
    "id": @json.Json::string(selector.id().as_string()),
  })
}

///|
fn decode_exact_selector(
  json : @json.Json,
) -> ExactModelSelector raise ModelAuditCodecError {
  guard json is Object(obj) else {
    raise MalformedPayload(reason="expected object for ExactModelSelector")
  }
  let p_raw = req_str(obj, "provider")
  let i_raw = req_str(obj, "id")
  let provider = @agents_core.ProviderId(p_raw) catch {
    err => raise MalformedPayload(reason="invalid provider: \{Repr(err)}")
  }
  let id = @agents_core.ModelName(i_raw) catch {
    err => raise MalformedPayload(reason="invalid id: \{Repr(err)}")
  }
  ExactModelSelector(provider~, id~) catch {
    err => raise MalformedPayload(reason="invalid ExactModelSelector: \{err}")
  }
}

///|
fn encode_rego_error_detail(detail : RegoEvalErrorDetail) -> @json.Json {
  match detail {
    BudgetExceeded(limit~, consumed~) =>
      {
        "BudgetExceeded": {
          "limit": @json.Json::number(limit.to_double()),
          "consumed": @json.Json::number(consumed.to_double()),
        },
      }
    BuiltinFailure(name~, message~) =>
      {
        "BuiltinFailure": {
          "name": @json.Json::string(name),
          "message": @json.Json::string(message),
        },
      }
    VmConflict(path~, message~) =>
      {
        "VmConflict": {
          "path": @json.Json::string(path),
          "message": @json.Json::string(message),
        },
      }
    DecimalLimit(name~, digits~) =>
      {
        "DecimalLimit": {
          "name": @json.Json::string(name),
          "digits": @json.Json::string(digits.to_string()),
        },
      }
    InvalidOutputShape(entrypoint~, expected~, actual~) =>
      {
        "InvalidOutputShape": {
          "entrypoint": @json.Json::string(entrypoint),
          "expected": @json.Json::string(expected),
          "actual": @json.Json::string(actual),
        },
      }
  }
}

///|
fn decode_rego_error_detail(
  json : @json.Json,
) -> RegoEvalErrorDetail raise ModelAuditCodecError {
  guard json is Object(outer) && outer.length() == 1 else {
    raise MalformedPayload(
      reason="RegoEvalErrorDetail union object must have exactly one key",
    )
  }
  match outer.get("BudgetExceeded") {
    Some(Object(obj)) =>
      BudgetExceeded(
        limit=req_int32(obj, "limit"),
        consumed=req_int32(obj, "consumed"),
      )
    _ =>
      match outer.get("BuiltinFailure") {
        Some(Object(obj)) =>
          BuiltinFailure(
            name=req_str(obj, "name"),
            message=req_str(obj, "message"),
          )
        _ =>
          match outer.get("VmConflict") {
            Some(Object(obj)) =>
              VmConflict(
                path=req_str(obj, "path"),
                message=req_str(obj, "message"),
              )
            _ =>
              match outer.get("DecimalLimit") {
                Some(Object(obj)) => {
                  let digits_str = req_str(obj, "digits")
                  let digits = @string.parse_int64(digits_str) catch {
                    _ =>
                      raise MalformedPayload(
                        reason="invalid int64 string for digits",
                      )
                  }
                  DecimalLimit(name=req_str(obj, "name"), digits~)
                }
                _ =>
                  match outer.get("InvalidOutputShape") {
                    Some(Object(obj)) =>
                      InvalidOutputShape(
                        entrypoint=req_str(obj, "entrypoint"),
                        expected=req_str(obj, "expected"),
                        actual=req_str(obj, "actual"),
                      )
                    _ =>
                      raise MalformedPayload(
                        reason="unknown RegoEvalErrorDetail variant",
                      )
                  }
              }
          }
      }
  }
}

///|
fn encode_block_reason(reason : BlockReason) -> @json.Json {
  match reason {
    DefaultUnknown(declared_at~, selector~) =>
      {
        "DefaultUnknown": {
          "declared_at": encode_policy_level(declared_at),
          "selector": encode_exact_selector(selector),
        },
      }
    DefaultExcluded(blocking_level~, declared_at~, selector~) =>
      {
        "DefaultExcluded": {
          "blocking_level": encode_policy_level(blocking_level),
          "declared_at": encode_policy_level(declared_at),
          "selector": encode_exact_selector(selector),
        },
      }
    DefaultUnavailable(declared_at~, selector~) =>
      {
        "DefaultUnavailable": {
          "declared_at": encode_policy_level(declared_at),
          "selector": encode_exact_selector(selector),
        },
      }
    NoAllowedModel(level~) =>
      {
        "NoAllowedModel": {
          "level": match level {
            Some(lv) => encode_policy_level(lv)
            None => @json.Json::null()
          },
        },
      }
    NoDefaultConfigured(candidates~) => {
      let arr : Array[@json.Json] = []
      for c in candidates {
        arr.push(@agents_core.encode_model_descriptor_json(c))
      }
      { "NoDefaultConfigured": { "candidates": @json.Json::array(arr) } }
    }
    PriorStepMissing(level~, reference~) =>
      {
        "PriorStepMissing": {
          "level": encode_policy_level(level),
          "reference": @json.Json::string(reference.as_string()),
        },
      }
    RegoEvaluationError(level~, detail~) =>
      {
        "RegoEvaluationError": {
          "level": encode_policy_level(level),
          "detail": encode_rego_error_detail(detail),
        },
      }
    ResourceLimitExceeded(level~, detail~) =>
      {
        "ResourceLimitExceeded": {
          "level": match level {
            Some(lv) => encode_policy_level(lv)
            None => @json.Json::null()
          },
          "detail": @json.Json::string(detail),
        },
      }
  }
}

///|
fn decode_block_reason(
  json : @json.Json,
) -> BlockReason raise ModelAuditCodecError {
  guard json is Object(outer) && outer.length() == 1 else {
    raise MalformedPayload(
      reason="BlockReason union object must have exactly one key",
    )
  }
  if outer.get("DefaultUnknown") is Some(Object(obj)) {
    return DefaultUnknown(
      declared_at=decode_policy_level(req_field(obj, "declared_at")),
      selector=decode_exact_selector(req_field(obj, "selector")),
    )
  }
  if outer.get("DefaultExcluded") is Some(Object(obj)) {
    return DefaultExcluded(
      blocking_level=decode_policy_level(req_field(obj, "blocking_level")),
      declared_at=decode_policy_level(req_field(obj, "declared_at")),
      selector=decode_exact_selector(req_field(obj, "selector")),
    )
  }
  if outer.get("DefaultUnavailable") is Some(Object(obj)) {
    return DefaultUnavailable(
      declared_at=decode_policy_level(req_field(obj, "declared_at")),
      selector=decode_exact_selector(req_field(obj, "selector")),
    )
  }
  if outer.get("NoAllowedModel") is Some(Object(obj)) {
    let level : PolicyLevel? = match obj.get("level") {
      None | Some(Null) => None
      Some(v) => Some(decode_policy_level(v))
    }
    return NoAllowedModel(level~)
  }
  if outer.get("NoDefaultConfigured") is Some(Object(obj)) {
    guard obj.get("candidates") is Some(Array(items)) else {
      raise MalformedPayload(reason="missing candidates array")
    }
    let out : Array[@agents_core.ModelDescriptor] = []
    for item in items {
      let desc = @agents_core.decode_model_descriptor_json(item) catch {
        err =>
          raise MalformedPayload(reason="invalid candidate descriptor: \{err}")
      }
      out.push(desc)
    }
    return NoDefaultConfigured(candidates=ReadOnlyArray::from_array(out))
  }
  if outer.get("PriorStepMissing") is Some(Object(obj)) {
    let ref_raw = req_str(obj, "reference")
    let reference = StepReference(ref_raw) catch {
      err => raise MalformedPayload(reason="invalid StepReference: \{err}")
    }
    return PriorStepMissing(
      level=decode_policy_level(req_field(obj, "level")),
      reference~,
    )
  }
  if outer.get("RegoEvaluationError") is Some(Object(obj)) {
    return RegoEvaluationError(
      level=decode_policy_level(req_field(obj, "level")),
      detail=decode_rego_error_detail(req_field(obj, "detail")),
    )
  }
  if outer.get("ResourceLimitExceeded") is Some(Object(obj)) {
    let level : PolicyLevel? = match obj.get("level") {
      None | Some(Null) => None
      Some(v) => Some(decode_policy_level(v))
    }
    return ResourceLimitExceeded(level~, detail=req_str(obj, "detail"))
  }
  raise MalformedPayload(reason="unknown BlockReason variant")
}

///|
fn encode_string_array(items : ReadOnlyArray[String]) -> @json.Json {
  let arr : Array[@json.Json] = []
  for item in items {
    arr.push(@json.Json::string(item))
  }
  @json.Json::array(arr)
}

///|
fn decode_string_array(
  obj : Map[String, @json.Json],
  key : String,
) -> ReadOnlyArray[String] raise ModelAuditCodecError {
  guard obj.get(key) is Some(Array(items)) else {
    raise MalformedPayload(reason="missing array field `\{key}`")
  }
  let out : Array[String] = []
  for item in items {
    guard item is String(s) else {
      raise MalformedPayload(
        reason="expected string element in array field `\{key}`",
      )
    }
    out.push(s)
  }
  ReadOnlyArray::from_array(out)
}

///|
fn encode_layer_trace(layer : LayerEvaluationTrace) -> @json.Json {
  @json.Json::object({
    "layer_id": @json.Json::string(layer.layer_id().as_string()),
    "candidates_before": @json.Json::number(
      layer.candidates_before().to_double(),
    ),
    "candidates_after": @json.Json::number(layer.candidates_after().to_double()),
    "matched_excludes": encode_string_array(layer.matched_excludes()),
    "cross_step_denials": encode_string_array(layer.cross_step_denials()),
    "rego_denials": encode_string_array(layer.rego_denials()),
    "rego_steps_consumed": @json.Json::number(
      layer.rego_steps_consumed().to_double(),
    ),
  })
}

///|
fn decode_layer_trace(
  json : @json.Json,
) -> LayerEvaluationTrace raise ModelAuditCodecError {
  guard json is Object(obj) else {
    raise MalformedPayload(reason="expected object for LayerEvaluationTrace")
  }
  let layer_id = LayerId(req_str(obj, "layer_id")) catch {
    err => raise MalformedPayload(reason="invalid layer_id: \{err}")
  }
  {
    layer_id,
    candidates_before: req_int32(obj, "candidates_before"),
    candidates_after: req_int32(obj, "candidates_after"),
    matched_excludes: decode_string_array(obj, "matched_excludes"),
    cross_step_denials: decode_string_array(obj, "cross_step_denials"),
    rego_denials: decode_string_array(obj, "rego_denials"),
    rego_steps_consumed: req_int32(obj, "rego_steps_consumed"),
  }
}

///|
fn encode_layer_traces(
  layers : ReadOnlyArray[LayerEvaluationTrace],
) -> @json.Json {
  let arr : Array[@json.Json] = []
  for lt in layers {
    arr.push(encode_layer_trace(lt))
  }
  @json.Json::array(arr)
}

///|
fn decode_layer_traces(
  obj : Map[String, @json.Json],
  key : String,
) -> ReadOnlyArray[LayerEvaluationTrace] raise ModelAuditCodecError {
  guard obj.get(key) is Some(Array(items)) else {
    raise MalformedPayload(reason="missing array field `\{key}`")
  }
  let out : Array[LayerEvaluationTrace] = []
  for item in items {
    out.push(decode_layer_trace(item))
  }
  ReadOnlyArray::from_array(out)
}

///|
fn encode_level_trace_status(status : LevelTraceStatus) -> @json.Json {
  match status {
    Evaluated(summary) =>
      {
        "Evaluated": {
          "layer_traces": encode_layer_traces(summary.layer_traces()),
          "candidates_before": @json.Json::number(
            summary.candidates_before().to_double(),
          ),
          "candidates_after": @json.Json::number(
            summary.candidates_after().to_double(),
          ),
          "rego_steps_consumed": @json.Json::number(
            summary.rego_steps_consumed().to_double(),
          ),
        },
      }
    Blocked(summary) =>
      {
        "Blocked": {
          "layer_traces": encode_layer_traces(summary.layer_traces()),
          "candidates_before": @json.Json::number(
            summary.candidates_before().to_double(),
          ),
          "rego_steps_consumed": @json.Json::number(
            summary.rego_steps_consumed().to_double(),
          ),
          "reason": encode_block_reason(summary.reason()),
        },
      }
    NotEvaluated => @json.Json::string("NotEvaluated")
  }
}

///|
fn decode_level_trace_status(
  json : @json.Json,
) -> LevelTraceStatus raise ModelAuditCodecError {
  match json {
    String("NotEvaluated") => NotEvaluated
    Object(outer) => {
      if outer.length() != 1 {
        raise MalformedPayload(
          reason="LevelTraceStatus union object must have exactly one key",
        )
      }
      if outer.get("Evaluated") is Some(Object(obj)) {
        return Evaluated({
          layer_traces: decode_layer_traces(obj, "layer_traces"),
          candidates_before: req_int32(obj, "candidates_before"),
          candidates_after: req_int32(obj, "candidates_after"),
          rego_steps_consumed: req_int32(obj, "rego_steps_consumed"),
        })
      }
      if outer.get("Blocked") is Some(Object(obj)) {
        return Blocked({
          layer_traces: decode_layer_traces(obj, "layer_traces"),
          candidates_before: req_int32(obj, "candidates_before"),
          rego_steps_consumed: req_int32(obj, "rego_steps_consumed"),
          reason: decode_block_reason(req_field(obj, "reason")),
        })
      }
      raise MalformedPayload(reason="unknown LevelTraceStatus variant")
    }
    _ => raise MalformedPayload(reason="invalid LevelTraceStatus")
  }
}

///|
fn encode_context(context : ResolutionContext) -> @json.Json {
  @json.Json::object({
    "workflow_id": match context.workflow_id() {
      Some(v) => @json.Json::string(v.as_string())
      None => @json.Json::null()
    },
    "stage_id": match context.stage_id() {
      Some(v) => @json.Json::string(v.as_string())
      None => @json.Json::null()
    },
    "step_id": match context.step_id() {
      Some(v) => @json.Json::string(v.as_string())
      None => @json.Json::null()
    },
    "run_id": match context.run_id() {
      Some(v) => @json.Json::string(v.as_string())
      None => @json.Json::null()
    },
  })
}

///|
fn decode_opt_scope_id(
  obj : Map[String, @json.Json],
  key : String,
) -> ScopeId? raise ModelAuditCodecError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => {
      let id = ScopeId(s) catch {
        err => raise MalformedPayload(reason="invalid `\{key}`: \{err}")
      }
      Some(id)
    }
    _ => raise MalformedPayload(reason="expected string or null for `\{key}`")
  }
}

///|
fn decode_context(
  json : @json.Json,
) -> ResolutionContext raise ModelAuditCodecError {
  guard json is Object(obj) else {
    raise MalformedPayload(reason="expected object for ResolutionContext")
  }
  {
    workflow_id: decode_opt_scope_id(obj, "workflow_id"),
    stage_id: decode_opt_scope_id(obj, "stage_id"),
    step_id: decode_opt_scope_id(obj, "step_id"),
    run_id: decode_opt_scope_id(obj, "run_id"),
  }
}

///|
fn req_field(
  obj : Map[String, @json.Json],
  key : String,
) -> @json.Json raise ModelAuditCodecError {
  match obj.get(key) {
    Some(v) => v
    None => raise MalformedPayload(reason="missing required field `\{key}`")
  }
}

///|
fn req_str(
  obj : Map[String, @json.Json],
  key : String,
) -> String raise ModelAuditCodecError {
  match obj.get(key) {
    Some(String(s)) => s
    _ => raise MalformedPayload(reason="missing string field `\{key}`")
  }
}

///|
fn req_int32(
  obj : Map[String, @json.Json],
  key : String,
) -> Int32 raise ModelAuditCodecError {
  match obj.get(key) {
    Some(Number(n, ..)) =>
      if n.is_nan() ||
        n.is_inf() ||
        n.floor() != n ||
        n < -2147483648.0 ||
        n > 2147483647.0 {
        raise MalformedPayload(reason="invalid integer field `\{key}`")
      } else {
        n.to_int()
      }
    _ => raise MalformedPayload(reason="missing integer field `\{key}`")
  }
}

///|
fn check_schema_version(
  obj : Map[String, @json.Json],
) -> Unit raise ModelAuditCodecError {
  let ver = req_int32(obj, "schema_version")
  if ver != model_audit_schema_version {
    raise UnsupportedSchemaVersion(version=ver)
  }
}

///|
/// Encodes a `ModelAuditRecord` into its versioned (`schema_version = 1`) JSON
/// DTO representation using constructor-wrapper union encoding.
pub fn encode_model_audit_record_json(record : ModelAuditRecord) -> @json.Json {
  let trace_arr : Array[@json.Json] = []
  for entry in record.trace() {
    trace_arr.push(
      @json.Json::object({
        "level": encode_policy_level(entry.level()),
        "status": encode_level_trace_status(entry.status()),
      }),
    )
  }
  @json.Json::object({
    "schema_version": @json.Json::number(model_audit_schema_version.to_double()),
    "context": encode_context(record.context()),
    "resolved": match record.resolved() {
      Some(d) => @agents_core.encode_model_descriptor_json(d)
      None => @json.Json::null()
    },
    "effective_default": match record.effective_default() {
      Some(def_rec) =>
        @json.Json::object({
          "level": encode_policy_level(def_rec.level()),
          "layer_id": match def_rec.layer_id() {
            Some(id) => @json.Json::string(id.as_string())
            None => @json.Json::null()
          },
          "selector": encode_exact_selector(def_rec.selector()),
        })
      None => @json.Json::null()
    },
    "trace": @json.Json::array(trace_arr),
    "blocked_reason": match record.blocked_reason() {
      Some(reason) => encode_block_reason(reason)
      None => @json.Json::null()
    },
  })
}

///|
/// Encodes a `ModelAuditRecord` into a deterministic JSON string.
pub fn encode_model_audit_record_string(record : ModelAuditRecord) -> String {
  encode_model_audit_record_json(record).stringify()
}

///|
fn early_halt_level(reason : BlockReason) -> PolicyLevel? {
  match reason {
    PriorStepMissing(level~, ..) => Some(level)
    RegoEvaluationError(level~, ..) => Some(level)
    ResourceLimitExceeded(level~, ..) => level
    DefaultUnknown(..)
    | DefaultExcluded(..)
    | DefaultUnavailable(..)
    | NoAllowedModel(..)
    | NoDefaultConfigured(..) => None
  }
}

///|
fn validate_layer_traces(
  level : PolicyLevel,
  level_before : Int32,
  level_steps : Int32,
  expected_after : Int32?,
  layers : ReadOnlyArray[LayerEvaluationTrace],
) -> Unit raise ModelAuditCodecError {
  if level_before < 0 || level_steps < 0 {
    raise MalformedPayload(
      reason="ModelAuditRecord.trace counts for `\{level}` must be nonnegative",
    )
  }
  if expected_after is Some(after) {
    if after < 0 {
      raise MalformedPayload(
        reason="ModelAuditRecord.trace candidates_after for `\{level}` must be nonnegative",
      )
    }
    if after > level_before {
      raise MalformedPayload(
        reason="ModelAuditRecord.trace candidates_after (\{after}) exceeds candidates_before (\{level_before}) at `\{level}`",
      )
    }
  }
  let mut cur = level_before
  let mut step_sum = 0
  for lt in layers {
    let before = lt.candidates_before()
    let after = lt.candidates_after()
    let steps = lt.rego_steps_consumed()
    if before < 0 || after < 0 || steps < 0 {
      raise MalformedPayload(
        reason="LayerEvaluationTrace counts at `\{level}` must be nonnegative",
      )
    }
    if before != cur {
      raise MalformedPayload(
        reason="LayerEvaluationTrace candidates_before (\{before}) breaks continuity with previous count (\{cur}) at `\{level}`",
      )
    }
    if after > before {
      raise MalformedPayload(
        reason="LayerEvaluationTrace candidates_after (\{after}) exceeds candidates_before (\{before}) at `\{level}`",
      )
    }
    cur = after
    step_sum += steps
  }
  if step_sum != level_steps {
    raise MalformedPayload(
      reason="Level rego_steps_consumed (\{level_steps}) disagrees with layer sum (\{step_sum}) at `\{level}`",
    )
  }
  if expected_after is Some(after) && cur != after {
    raise MalformedPayload(
      reason="Level candidates_after (\{after}) disagrees with final layer count (\{cur}) at `\{level}`",
    )
  }
}

///|
fn validate_audit_trace(
  outcome : AuditOutcome,
  trace : Array[LevelEvaluationTrace],
) -> Unit raise ModelAuditCodecError {
  let expected_levels = PolicyLevel::all()
  if trace.length() != expected_levels.length() {
    raise MalformedPayload(
      reason="ModelAuditRecord.trace must contain exactly 5 level entries",
    )
  }
  let mut saw_blocked_at : (Int32, BlockReason)? = None
  let mut prev_after : Int32? = None
  for idx in 0..<trace.length() {
    let entry = trace[idx]
    if entry.level() != expected_levels[idx] {
      raise MalformedPayload(
        reason="ModelAuditRecord.trace entries must be ordered Workspace..Run",
      )
    }
    match (saw_blocked_at, entry.status()) {
      (None, Evaluated(summary)) => {
        if prev_after is Some(prev) && summary.candidates_before() != prev {
          raise MalformedPayload(
            reason="ModelAuditRecord.trace candidates_before (\{summary.candidates_before()}) at `\{entry.level()}` disagrees with previous level candidates_after (\{prev})",
          )
        }
        validate_layer_traces(
          entry.level(),
          summary.candidates_before(),
          summary.rego_steps_consumed(),
          Some(summary.candidates_after()),
          summary.layer_traces(),
        )
        prev_after = Some(summary.candidates_after())
      }
      (None, Blocked(summary)) => {
        if prev_after is Some(prev) && summary.candidates_before() != prev {
          raise MalformedPayload(
            reason="ModelAuditRecord.trace candidates_before (\{summary.candidates_before()}) at blocked `\{entry.level()}` disagrees with previous level candidates_after (\{prev})",
          )
        }
        validate_layer_traces(
          entry.level(),
          summary.candidates_before(),
          summary.rego_steps_consumed(),
          None,
          summary.layer_traces(),
        )
        saw_blocked_at = Some((idx, summary.reason()))
      }
      (None, NotEvaluated) =>
        raise MalformedPayload(
          reason="ModelAuditRecord.trace cannot mark `\{entry.level()}` NotEvaluated without an earlier Blocked level",
        )
      (Some(_), NotEvaluated) => ()
      (Some(_), Evaluated(_)) | (Some(_), Blocked(_)) =>
        raise MalformedPayload(
          reason="ModelAuditRecord.trace must mark every level after a Blocked level as NotEvaluated",
        )
    }
  }
  match outcome {
    Selected(_) => {
      if saw_blocked_at is Some(_) {
        raise MalformedPayload(
          reason="Selected ModelAuditRecord cannot contain a Blocked or NotEvaluated level trace",
        )
      }
      match prev_after {
        Some(final_after) if final_after >= 1 => ()
        _ =>
          raise MalformedPayload(
            reason="Selected ModelAuditRecord must retain at least 1 surviving candidate at the final level",
          )
      }
    }
    Blocked(reason) =>
      match early_halt_level(reason) {
        Some(expected_level) =>
          match saw_blocked_at {
            None =>
              raise MalformedPayload(
                reason="Blocked ModelAuditRecord for `\{expected_level}` halt must mark that level Blocked instead of all Evaluated",
              )
            Some((blocked_idx, trace_reason)) => {
              if expected_levels[blocked_idx] != expected_level {
                raise MalformedPayload(
                  reason="Blocked level trace at `\{expected_levels[blocked_idx]}` disagrees with BlockReason level `\{expected_level}`",
                )
              }
              if trace_reason != reason {
                raise MalformedPayload(
                  reason="Blocked level trace reason disagrees with ModelAuditRecord.blocked_reason",
                )
              }
            }
          }
        None =>
          if saw_blocked_at is Some(_) {
            raise MalformedPayload(
              reason="Post-narrowing blocked ModelAuditRecord cannot contain an early-halt Blocked level trace",
            )
          }
      }
  }
}

///|
/// Decodes a versioned (`schema_version = 1`) `ModelAuditRecord` JSON DTO,
/// verifying exclusive `resolved` vs `blocked_reason` outcome semantics and
/// the five-level `Workspace..Run` trace consistency invariants.
pub fn decode_model_audit_record_json(
  json : @json.Json,
) -> ModelAuditRecord raise ModelAuditCodecError {
  guard json is Object(obj) else {
    raise MalformedPayload(reason="expected JSON object for ModelAuditRecord")
  }
  check_schema_version(obj)
  let context = decode_context(req_field(obj, "context"))
  let resolved : @agents_core.ModelDescriptor? = match obj.get("resolved") {
    None | Some(Null) => None
    Some(v) =>
      Some(
        @agents_core.decode_model_descriptor_json(v) catch {
          err =>
            raise MalformedPayload(reason="invalid resolved descriptor: \{err}")
        },
      )
  }
  let effective_default : EffectiveDefaultRecord? = match
    obj.get("effective_default") {
    None | Some(Null) => None
    Some(Object(d_obj)) => {
      let layer_id : LayerId? = match d_obj.get("layer_id") {
        None | Some(Null) => None
        Some(String(s)) =>
          Some(
            LayerId(s) catch {
              err => raise MalformedPayload(reason="invalid layer_id: \{err}")
            },
          )
        _ =>
          raise MalformedPayload(
            reason="expected string or null for effective_default.layer_id",
          )
      }
      Some({
        level: decode_policy_level(req_field(d_obj, "level")),
        layer_id,
        selector: decode_exact_selector(req_field(d_obj, "selector")),
      })
    }
    _ =>
      raise MalformedPayload(
        reason="expected object or null for effective_default",
      )
  }
  guard obj.get("trace") is Some(Array(trace_items)) else {
    raise MalformedPayload(reason="missing trace array")
  }
  let trace : Array[LevelEvaluationTrace] = []
  for item in trace_items {
    guard item is Object(t_obj) else {
      raise MalformedPayload(reason="expected object for LevelEvaluationTrace")
    }
    let level = decode_policy_level(req_field(t_obj, "level"))
    let status = decode_level_trace_status(req_field(t_obj, "status"))
    trace.push({ level, status, })
  }
  let blocked_reason : BlockReason? = match obj.get("blocked_reason") {
    None | Some(Null) => None
    Some(v) => Some(decode_block_reason(v))
  }
  let outcome : AuditOutcome = match (resolved, blocked_reason) {
    (Some(desc), None) => Selected(desc)
    (None, Some(reason)) => Blocked(reason)
    (Some(_), Some(_)) =>
      raise MalformedPayload(
        reason="ModelAuditRecord cannot contain both `resolved` and `blocked_reason`",
      )
    (None, None) =>
      raise MalformedPayload(
        reason="ModelAuditRecord must contain either `resolved` or `blocked_reason`",
      )
  }
  validate_audit_trace(outcome, trace)
  {
    context,
    outcome,
    effective_default,
    trace: ReadOnlyArray::from_array(trace),
  }
}

///|
/// Parses a JSON string and decodes a versioned `ModelAuditRecord`.
pub fn decode_model_audit_record_string(
  text : String,
) -> ModelAuditRecord raise ModelAuditCodecError {
  let json = @json.parse(text[:]) catch {
    err => raise InvalidJson(reason="\{err}")
  }
  decode_model_audit_record_json(json)
}

///|
/// Encodes a `BlockedActionItem` into its versioned (`schema_version = 1`)
/// JSON DTO representation.
pub fn encode_blocked_action_item_json(item : BlockedActionItem) -> @json.Json {
  @json.Json::object({
    "schema_version": @json.Json::number(model_audit_schema_version.to_double()),
    "blocking_source": encode_blocking_source(item.blocking_source()),
    "reason": encode_block_reason(item.reason()),
    "summary": @json.Json::string(item.summary()),
    "suggested_actions": encode_string_array(item.suggested_actions()),
    "audit": encode_model_audit_record_json(item.audit()),
  })
}

///|
/// Encodes a `BlockedActionItem` into a deterministic JSON string.
pub fn encode_blocked_action_item_string(item : BlockedActionItem) -> String {
  encode_blocked_action_item_json(item).stringify()
}

///|
/// Decodes a versioned (`schema_version = 1`) `BlockedActionItem` JSON DTO.
pub fn decode_blocked_action_item_json(
  json : @json.Json,
) -> BlockedActionItem raise ModelAuditCodecError {
  guard json is Object(obj) else {
    raise MalformedPayload(reason="expected JSON object for BlockedActionItem")
  }
  check_schema_version(obj)
  let suggested_actions = decode_string_array(obj, "suggested_actions")
  if suggested_actions.is_empty() {
    raise MalformedPayload(reason="suggested_actions must be non-empty")
  }
  let reason = decode_block_reason(req_field(obj, "reason"))
  let audit = decode_model_audit_record_json(req_field(obj, "audit"))
  if audit.outcome() != Blocked(reason) {
    raise MalformedPayload(
      reason="BlockedActionItem.reason disagrees with audit.outcome",
    )
  }
  {
    blocking_source: decode_blocking_source(req_field(obj, "blocking_source")),
    reason,
    summary: req_str(obj, "summary"),
    suggested_actions,
    audit,
  }
}

///|
/// Parses a JSON string and decodes a versioned `BlockedActionItem`.
pub fn decode_blocked_action_item_string(
  text : String,
) -> BlockedActionItem raise ModelAuditCodecError {
  let json = @json.parse(text[:]) catch {
    err => raise InvalidJson(reason="\{err}")
  }
  decode_blocked_action_item_json(json)
}
