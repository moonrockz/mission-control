// Parsing for live workflow run commands:
// `run start`, `run advance`, `run record-step`, `run show`, and `run audit`.

///|
/// `run start [<project>] --workflow <name> --stage <id> ...`.
#derive(Eq, Debug)
pub(all) struct RunStartRequest {
  project : String?
  run_id : @app.LiveRunId?
  workflow : @app.WireWorkflowName
  stage : @app.WireStageId
  step : @app.WireStepId?
  level : @app.LiveRunLevel
  branch : @app.LineName?
  change : @app.ChangeName?
  work_item : @app.WorkItemRef?
  product : @app.RunProductRef?
  parent : @app.LiveRunId?
  parent_stage : @app.WireStageId?
  policy : @app.WirePolicyLayer?
  instance : InstanceRequest
}

///|
/// `run advance <run-id> [<project>] ...`.
#derive(Eq, Debug)
pub(all) struct RunAdvanceRequest {
  run_id : @app.LiveRunId
  project : String?
  action : @app.LiveRunAdvanceAction
  expected_version : Int64?
  instance : InstanceRequest
}

///|
/// `run record-step <run-id> [<project>] --stage <id> --step <id> ...`.
///
/// Accepts ONLY step and candidate context; never accepts client-supplied model
/// resolution or audit trace.
#derive(Eq, Debug)
pub(all) struct RunRecordStepRequest {
  run_id : @app.LiveRunId
  project : String?
  stage : @app.WireStageId
  step : @app.WireStepId
  actor : @app.ActorRef?
  available_models : ReadOnlyArray[@app.WireExactModelSelector]?
  outcome : @app.StepExecutionOutcome
  detail : String?
  expected_version : Int64?
  instance : InstanceRequest
}

///|
/// `run show <run-id> [<project>]`.
#derive(Eq, Debug)
pub(all) struct RunShowRequest {
  run_id : @app.LiveRunId
  project : String?
  instance : InstanceRequest
}

///|
/// `run audit <run-id> [<project>]`.
#derive(Eq, Debug)
pub(all) struct RunAuditRequest {
  run_id : @app.LiveRunId
  project : String?
  instance : InstanceRequest
}

///|
fn parse_live_run_id(
  option : String,
  text : String,
) -> @app.LiveRunId raise UsageError {
  @app.LiveRunId(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_workflow_name(
  option : String,
  text : String,
) -> @app.WireWorkflowName raise UsageError {
  @app.WireWorkflowName(text) catch {
    _ => raise InvalidValue(option, text, "a workflow name is kebab-case")
  }
}

///|
fn parse_stage_id(
  option : String,
  text : String,
) -> @app.WireStageId raise UsageError {
  @app.WireStageId(text) catch {
    _ => raise InvalidValue(option, text, "a stage id is kebab-case")
  }
}

///|
fn parse_step_id(
  option : String,
  text : String,
) -> @app.WireStepId raise UsageError {
  @app.WireStepId(text) catch {
    _ => raise InvalidValue(option, text, "a step id is kebab-case")
  }
}

///|
fn parse_gate_id(
  option : String,
  text : String,
) -> @app.WireGateId raise UsageError {
  @app.WireGateId(text) catch {
    _ => raise InvalidValue(option, text, "a gate id is kebab-case")
  }
}

///|
fn parse_live_run_level(
  option : String,
  text : String,
) -> @app.LiveRunLevel raise UsageError {
  match text {
    "campaign" => Campaign
    "wave" => Wave
    "change" => Change
    "sub-workflow" | "sub_workflow" => SubWorkflow
    _ =>
      raise InvalidValue(
        option, text, "use campaign, wave, change, or sub-workflow",
      )
  }
}

///|
fn parse_line_name(
  option : String,
  text : String,
) -> @app.LineName raise UsageError {
  @app.LineName(text) catch {
    _ => raise InvalidValue(option, text, "not a valid Git branch name")
  }
}

///|
fn parse_change_name(
  option : String,
  text : String,
) -> @app.ChangeName raise UsageError {
  @app.ChangeName(text) catch {
    _ => raise InvalidValue(option, text, "not a valid OpenSpec change name")
  }
}

///|
fn parse_work_item_ref(
  option : String,
  text : String,
) -> @app.WorkItemRef raise UsageError {
  @app.WorkItemRef(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_run_product_ref(
  option : String,
  text : String,
) -> @app.RunProductRef raise UsageError {
  @app.RunProductRef(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_action_item_id(
  option : String,
  text : String,
) -> @app.ActionItemId raise UsageError {
  @app.ActionItemId(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_actor_ref(
  option : String,
  text : String,
) -> @app.ActorRef raise UsageError {
  @app.ActorRef(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_exact_model_selector(
  option : String,
  text : String,
) -> @app.WireExactModelSelector raise UsageError {
  match text.find("/") {
    Some(slash) if slash > 0 && slash + 1 < text.length() => {
      let provider = text[:slash].to_owned()
      let id = text[slash + 1:].to_owned()
      @app.WireExactModelSelector(provider~, id~) catch {
        err => raise InvalidValue(option, text, err.message())
      }
    }
    _ =>
      raise InvalidValue(
        option, text, "use <provider>/<model-id>, such as claude/claude-sonnet-4.6",
      )
  }
}

///|
/// Parses a model matcher spec from CLI flags (`--allow-model`, `--exclude-model`):
/// - key:value comma pairs: `provider:claude,id:claude-sonnet-*`, `family:gpt`, `version:4.6`
/// - provider/id shorthand: `claude/claude-*`
/// - bare model id glob: `*-preview*`
fn parse_model_matcher(
  option : String,
  text : String,
) -> @app.WireModelMatcher raise UsageError {
  if text.is_empty() {
    raise InvalidValue(option, text, "matcher must not be empty")
  }
  let mut provider : String? = None
  let mut family : String? = None
  let mut version : String? = None
  let mut id : String? = None
  if text.find(":") is Some(_) {
    for raw_part in text.split(",") {
      let part = raw_part.trim().to_owned()
      if part.is_empty() {
        continue
      }
      match part.find(":") {
        Some(colon) if colon > 0 && colon + 1 < part.length() => {
          let key = part[:colon].to_owned()
          let value = part[colon + 1:].to_owned()
          match key {
            "provider" => provider = Some(value)
            "family" => family = Some(value)
            "version" => version = Some(value)
            "id" => id = Some(value)
            _ =>
              raise InvalidValue(
                option,
                text,
                "unknown matcher key '\{key}'; use provider, family, version, or id",
              )
          }
        }
        _ =>
          raise InvalidValue(
            option, text, "expected key:value pairs such as provider:claude,id:*-sonnet-*",
          )
      }
    }
  } else if text.find("/") is Some(slash) &&
    slash > 0 &&
    slash + 1 < text.length() {
    provider = Some(text[:slash].to_owned())
    id = Some(text[slash + 1:].to_owned())
  } else {
    id = Some(text)
  }
  @app.WireModelMatcher(provider?, family?, version?, id?) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_step_outcome(
  option : String,
  text : String,
) -> @app.StepExecutionOutcome raise UsageError {
  match text {
    "succeeded" => Succeeded
    "failed" => Failed
    "cancelled" => Cancelled
    _ => raise InvalidValue(option, text, "use succeeded, failed, or cancelled")
  }
}

///|
fn parse_expected_version(
  option : String,
  text : String,
) -> Int64 raise UsageError {
  let rule = "an expected version is a whole number from 1"
  guard text.length() > 0 &&
    text.length() <= 18 &&
    text.iter().all(c => c >= '0' && c <= '9') else {
    raise InvalidValue(option, text, rule)
  }
  let mut n = 0L
  for c in text {
    n = n * 10L + (c.to_int() - '0'.to_int()).to_int64()
  }
  if n <= 0L {
    raise InvalidValue(option, text, rule)
  }
  n
}

///|
fn build_cli_policy(
  policy_yaml : String?,
  default_model : @app.WireExactModelSelector?,
  allow_models : Array[@app.WireModelMatcher],
  exclude_models : Array[@app.WireModelMatcher],
) -> @app.WirePolicyLayer? raise UsageError {
  let has_flag_policy = default_model is Some(_) ||
    !allow_models.is_empty() ||
    !exclude_models.is_empty()
  match (policy_yaml, has_flag_policy) {
    (Some(_), true) =>
      raise Conflict(
        "--policy-yaml", "--default-model/--allow-model/--exclude-model",
      )
    (Some(yaml), false) => {
      let parsed = @runs.parse_policy_layer_yaml("cli", yaml) catch {
        err => raise InvalidValue("--policy-yaml", yaml, err.message())
      }
      Some(@runs.level_policy_to_wire(parsed.policy()))
    }
    (None, true) =>
      Some({
        allow: ReadOnlyArray::from_array(allow_models),
        exclude: ReadOnlyArray::from_array(exclude_models),
        default_model,
        different_family_from: [],
        different_model_from: [],
        rego_source: None,
      })
    (None, false) => None
  }
}

///|
fn parse_run_start(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut run_id : @app.LiveRunId? = None
  let mut workflow : @app.WireWorkflowName? = None
  let mut stage : @app.WireStageId? = None
  let mut step : @app.WireStepId? = None
  let mut level : @app.LiveRunLevel = Change
  let mut branch : @app.LineName? = None
  let mut change : @app.ChangeName? = None
  let mut work_item : @app.WorkItemRef? = None
  let mut product : @app.RunProductRef? = None
  let mut parent : @app.LiveRunId? = None
  let mut parent_stage : @app.WireStageId? = None
  let mut default_model : @app.WireExactModelSelector? = None
  let allow_models : Array[@app.WireModelMatcher] = []
  let exclude_models : Array[@app.WireModelMatcher] = []
  let mut policy_yaml : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--id" => run_id = Some(parse_live_run_id(arg, r.value(arg, inline)))
      "--workflow" =>
        workflow = Some(parse_workflow_name(arg, r.value(arg, inline)))
      "--stage" => stage = Some(parse_stage_id(arg, r.value(arg, inline)))
      "--step" => step = Some(parse_step_id(arg, r.value(arg, inline)))
      "--level" => level = parse_live_run_level(arg, r.value(arg, inline))
      "--branch" => branch = Some(parse_line_name(arg, r.value(arg, inline)))
      "--change" => change = Some(parse_change_name(arg, r.value(arg, inline)))
      "--work-item" =>
        work_item = Some(parse_work_item_ref(arg, r.value(arg, inline)))
      "--product" =>
        product = Some(parse_run_product_ref(arg, r.value(arg, inline)))
      "--parent" => parent = Some(parse_live_run_id(arg, r.value(arg, inline)))
      "--parent-stage" =>
        parent_stage = Some(parse_stage_id(arg, r.value(arg, inline)))
      "--default-model" =>
        default_model = Some(
          parse_exact_model_selector(arg, r.value(arg, inline)),
        )
      "--allow-model" =>
        allow_models.push(parse_model_matcher(arg, r.value(arg, inline)))
      "--exclude-model" =>
        exclude_models.push(parse_model_matcher(arg, r.value(arg, inline)))
      "--policy-yaml" => policy_yaml = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard workflow is Some(wf) else { raise MissingArgument("--workflow") }
  guard stage is Some(st) else { raise MissingArgument("--stage") }
  let policy = build_cli_policy(
    policy_yaml, default_model, allow_models, exclude_models,
  )
  RunStart({
    project,
    run_id,
    workflow: wf,
    stage: st,
    step,
    level,
    branch,
    change,
    work_item,
    product,
    parent,
    parent_stage,
    policy,
    instance: { instance, format, },
  })
}

///|
fn parse_run_advance(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut run_id : @app.LiveRunId? = None
  let mut project : String? = None
  let mut stage : @app.WireStageId? = None
  let mut step : @app.WireStepId? = None
  let mut gate_satisfied : @app.WireGateId? = None
  let mut default_model : @app.WireExactModelSelector? = None
  let allow_models : Array[@app.WireModelMatcher] = []
  let exclude_models : Array[@app.WireModelMatcher] = []
  let mut policy_yaml : String? = None
  let mut resolve_block : @app.ActionItemId? = None
  let mut resolution : String? = None
  let mut complete = false
  let mut cancel = false
  let mut reason : String? = None
  let mut expected_version : Int64? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--stage" => stage = Some(parse_stage_id(arg, r.value(arg, inline)))
      "--step" => step = Some(parse_step_id(arg, r.value(arg, inline)))
      "--gate-satisfied" =>
        gate_satisfied = Some(parse_gate_id(arg, r.value(arg, inline)))
      "--default-model" =>
        default_model = Some(
          parse_exact_model_selector(arg, r.value(arg, inline)),
        )
      "--allow-model" =>
        allow_models.push(parse_model_matcher(arg, r.value(arg, inline)))
      "--exclude-model" =>
        exclude_models.push(parse_model_matcher(arg, r.value(arg, inline)))
      "--policy-yaml" => policy_yaml = Some(r.value(arg, inline))
      "--resolve-block" =>
        resolve_block = Some(parse_action_item_id(arg, r.value(arg, inline)))
      "--resolution" => resolution = Some(r.value(arg, inline))
      "--complete" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        complete = true
      }
      "--cancel" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        cancel = true
      }
      "--reason" => reason = Some(r.value(arg, inline))
      "--expected-version" =>
        expected_version = Some(
          parse_expected_version(arg, r.value(arg, inline)),
        )
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if run_id is None => run_id = Some(parse_live_run_id("RUN_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard run_id is Some(rid) else { raise MissingArgument("RUN_ID") }
  let policy = build_cli_policy(
    policy_yaml, default_model, allow_models, exclude_models,
  )
  let actions : Array[(String, @app.LiveRunAdvanceAction)] = []
  if stage is Some(st) {
    actions.push(("--stage", AdvanceStage(stage=st, step~, gate_satisfied~)))
  } else if step is Some(_) {
    raise Needs("--step", "--stage")
  } else if gate_satisfied is Some(_) {
    raise Needs("--gate-satisfied", "--stage")
  }
  if policy is Some(pol) {
    actions.push(("policy flags", NarrowPolicy(policy=pol)))
  }
  if resolve_block is Some(aid) {
    guard resolution is Some(res) && !res.trim().is_empty() else {
      raise Needs("--resolve-block", "--resolution")
    }
    actions.push(
      (
        "--resolve-block",
        ResolveBlockedAction(action_item_id=aid, resolution=res),
      ),
    )
  } else if resolution is Some(_) {
    raise Needs("--resolution", "--resolve-block")
  }
  if complete {
    actions.push(("--complete", CompleteRun))
  }
  if cancel {
    actions.push(("--cancel", CancelRun(reason~)))
  } else if reason is Some(_) {
    raise Needs("--reason", "--cancel")
  }
  match actions {
    [] =>
      raise MissingArgument(
        "an advance action (--stage, --resolve-block, --complete, --cancel, or policy flags)",
      )
    [(_, action)] =>
      RunAdvance({
        run_id: rid,
        project,
        action,
        expected_version,
        instance: { instance, format, },
      })
    [(first, _), (second, _), ..] => raise Conflict(first, second)
  }
}

///|
fn parse_run_record_step(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut run_id : @app.LiveRunId? = None
  let mut project : String? = None
  let mut stage : @app.WireStageId? = None
  let mut step : @app.WireStepId? = None
  let mut actor : @app.ActorRef? = None
  let available : Array[@app.WireExactModelSelector] = []
  let mut saw_available = false
  let mut outcome : @app.StepExecutionOutcome = Succeeded
  let mut detail : String? = None
  let mut expected_version : Int64? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--stage" => stage = Some(parse_stage_id(arg, r.value(arg, inline)))
      "--step" => step = Some(parse_step_id(arg, r.value(arg, inline)))
      "--actor" => actor = Some(parse_actor_ref(arg, r.value(arg, inline)))
      "--available-model" => {
        saw_available = true
        available.push(parse_exact_model_selector(arg, r.value(arg, inline)))
      }
      "--outcome" => outcome = parse_step_outcome(arg, r.value(arg, inline))
      "--detail" => detail = Some(r.value(arg, inline))
      "--expected-version" =>
        expected_version = Some(
          parse_expected_version(arg, r.value(arg, inline)),
        )
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if run_id is None => run_id = Some(parse_live_run_id("RUN_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard run_id is Some(rid) else { raise MissingArgument("RUN_ID") }
  guard stage is Some(st) else { raise MissingArgument("--stage") }
  guard step is Some(sp) else { raise MissingArgument("--step") }
  let available_models = if saw_available {
    Some(ReadOnlyArray::from_array(available))
  } else {
    None
  }
  RunRecordStep({
    run_id: rid,
    project,
    stage: st,
    step: sp,
    actor,
    available_models,
    outcome,
    detail,
    expected_version,
    instance: { instance, format, },
  })
}

///|
fn parse_run_show(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut run_id : @app.LiveRunId? = None
  let mut project : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if run_id is None => run_id = Some(parse_live_run_id("RUN_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard run_id is Some(rid) else { raise MissingArgument("RUN_ID") }
  RunShow({ run_id: rid, project, instance: { instance, format, }, })
}

///|
fn parse_run_audit(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut run_id : @app.LiveRunId? = None
  let mut project : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if run_id is None => run_id = Some(parse_live_run_id("RUN_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard run_id is Some(rid) else { raise MissingArgument("RUN_ID") }
  RunAudit({ run_id: rid, project, instance: { instance, format, }, })
}

///|
pub extend RunStartRequest with Eq::{not_equal, equal}

///|
pub extend RunStartRequest with @debug.Debug::{to_repr}

///|
pub extend RunAdvanceRequest with Eq::{not_equal, equal}

///|
pub extend RunAdvanceRequest with @debug.Debug::{to_repr}

///|
pub extend RunRecordStepRequest with Eq::{not_equal, equal}

///|
pub extend RunRecordStepRequest with @debug.Debug::{to_repr}

///|
pub extend RunShowRequest with Eq::{not_equal, equal}

///|
pub extend RunShowRequest with @debug.Debug::{to_repr}

///|
pub extend RunAuditRequest with Eq::{not_equal, equal}

///|
pub extend RunAuditRequest with @debug.Debug::{to_repr}
