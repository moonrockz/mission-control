///|
fn trigger_stage(node : Node) -> StageId raise WorkflowPackError {
  let value = trigger_text(node, "stage")
  StageId(value) catch {
    _ => raise problem_at(node.line(), InvalidStage(value))
  }
}

///|
fn trigger_step(node : Node) -> StepId raise WorkflowPackError {
  let value = trigger_text(node, "step")
  StepId(value) catch {
    _ => raise problem_at(node.line(), InvalidStep(value))
  }
}

///|
/// A conjunction is unchanged by repeating or reordering tests. Normalize
/// declarations and restrictions before computing the revision or pinning.
fn normalized_conditions(
  items : Array[TriggerCondition],
) -> ReadOnlyArray[TriggerCondition] {
  let by_key : Map[String, TriggerCondition] = Map([])
  for item in items {
    by_key[condition_yaml(item).stringify()] = item
  }
  let keys = by_key.keys().collect()
  keys.sort()
  ReadOnlyArray::from_array(keys.map(key => by_key[key]))
}

///|
fn trigger_health(
  node : Node,
  key : String,
) -> TriggerHealth raise WorkflowPackError {
  trigger_choice(node, key, trigger_health_values, TriggerHealth::key)
}

///|
fn trigger_result(
  node : Node,
  key : String,
) -> TriggerCheckResult raise WorkflowPackError {
  trigger_choice(node, key, trigger_checkresult_values, TriggerCheckResult::key)
}

///|
fn trigger_policy(node : Node) -> TriggerPolicy raise WorkflowPackError {
  trigger_choice(node, "policy", trigger_policy_values, TriggerPolicy::key)
}

///|
fn trigger_condition(node : Node) -> TriggerCondition raise WorkflowPackError {
  let fields = mapping(node, "condition")
  only_keys(fields, ["stage", "step", "health", "check-result", "artifact"])
  guard fields is [(key, _, arg)] else {
    raise problem_at(
      node.line(),
      WrongShape(key="condition", expected="one test"),
    )
  }
  match key {
    "stage" => Stage(trigger_stage(arg))
    "step" => Step(trigger_step(arg))
    "health" => Health(trigger_health(arg, key))
    "check-result" => CheckResult(trigger_result(arg, key))
    "artifact" => {
      let fields = mapping(arg, key)
      only_keys(fields, ["kind", "status"])
      let kind_node = require(fields, "kind", arg.line())
      let value = trigger_text(kind_node, "kind")
      let kind = ArtifactKind(value) catch {
        _ => raise problem_at(kind_node.line(), InvalidKind(value))
      }
      let status = require(fields, "status", arg.line())
      let raw = trigger_text(status, "status")
      guard ContractStatus::parse(raw) is Some(value) else {
        raise problem_at(status.line(), InvalidStatus(raw))
      }
      ArtifactStatus(kind, value)
    }
    _ => raise problem_at(arg.line(), UnknownKey(key))
  }
}

///|
fn trigger_conditions(
  node : Node?,
) -> ReadOnlyArray[TriggerCondition] raise WorkflowPackError {
  match node {
    None => []
    Some(Seq(items, _)) => normalized_conditions(items.map(trigger_condition))
    Some(n) =>
      raise problem_at(
        n.line(),
        WrongShape(key="conditions", expected="a list"),
      )
  }
}

///|
fn trigger_source(node : Node) -> TriggerSource raise WorkflowPackError {
  let fields = mapping(node, "on")
  let need = key => require(fields, key, node.line())
  let event = need("event")
  let name = trigger_text(event, "event")
  match name {
    "run.started" | "run.blocked" | "run.completed" | "run.cancelled" => {
      only_keys(fields, ["event"])
      match name {
        "run.started" => RunStarted
        "run.blocked" => RunBlocked
        "run.completed" => RunCompleted
        _ => RunCancelled
      }
    }
    "run.stage_entered" => {
      only_keys(fields, ["event", "stage"])
      RunStageEntered(
        match get(fields, "stage") {
          None => None
          Some(n) => Some(trigger_stage(n))
        },
      )
    }
    "run.step_recorded" => {
      only_keys(fields, ["event", "step"])
      RunStepRecorded(
        match get(fields, "step") {
          None => None
          Some(n) => Some(trigger_step(n))
        },
      )
    }
    "run.health_changed" => {
      only_keys(fields, ["event", "to"])
      RunHealthChanged(trigger_health(need("to"), "to"))
    }
    "run.budget_exceeded" => {
      only_keys(fields, ["event", "budget"])
      RunBudgetExceeded(
        match get(fields, "budget") {
          None => None
          Some(n) =>
            Some(
              trigger_choice(
                n,
                "budget",
                trigger_budget_values,
                TriggerBudget::key,
              ),
            )
        },
      )
    }
    "pr.checks_changed" => {
      only_keys(fields, ["event", "result"])
      PrChecksChanged(
        match get(fields, "result") {
          None => None
          Some(n) => Some(trigger_result(n, "result"))
        },
      )
    }
    "filesystem.changed" => {
      only_keys(fields, [
        "event", "root", "patterns", "exclude", "changes", "debounce",
      ])
      FilesystemChanged({
        root: trigger_ref(need("root"), "root"),
        patterns: trigger_patterns(need("patterns"), "patterns"),
        exclude: match get(fields, "exclude") {
          None | Some(Seq([], _)) => []
          Some(n) => trigger_patterns(n, "exclude")
        },
        changes: match get(fields, "changes") {
          None => trigger_filechange_values
          Some(n) =>
            trigger_set(n, "changes", item => {
              trigger_choice(
                item,
                "changes",
                trigger_filechange_values,
                TriggerFileChange::key,
              )
            })
        },
        debounce: trigger_optional_duration(fields, "debounce"),
      })
    }
    "time.elapsed" => {
      only_keys(fields, ["event", "duration", "condition"])
      TimeElapsed(
        trigger_duration(need("duration"), "duration"),
        trigger_condition(need("condition")),
      )
    }
    "time.schedule" => {
      only_keys(fields, ["event", "time", "weekdays", "zone"])
      TimeSchedule({
        time: trigger_time(need("time")),
        weekdays: trigger_set(need("weekdays"), "weekdays", item => {
          trigger_choice(
            item,
            "weekdays",
            trigger_weekday_values,
            TriggerWeekday::key,
          )
        }),
        zone: trigger_zone(need("zone")),
      })
    }
    _ => raise trigger_error(event, "event", name, "a supported event")
  }
}

///|
fn trigger_action(node : Node) -> TriggerAction raise WorkflowPackError {
  let fields = mapping(node, "action")
  let need = key => require(fields, key, node.line())
  let kind = need("kind")
  let name = trigger_text(kind, "kind")
  let template = () => TriggerTemplate::{
    text: trigger_text(need("template"), "template"),
  }
  match name {
    "run_check" => {
      only_keys(fields, ["kind", "check"])
      RunCheck(trigger_ref(need("check"), "check"))
    }
    "enlist_agent" => {
      only_keys(fields, ["kind", "role"])
      let role = need("role")
      ignore(trigger_ref(role, "role"))
      EnlistAgent(role_value(role, "role"))
    }
    "create_action_item" => {
      only_keys(fields, ["kind", "template"])
      CreateActionItem(template())
    }
    "draft_improvement" => {
      only_keys(fields, [
        "kind", "mode", "target", "learnings", "change", "measure",
      ])
      let mode = need("mode")
      let node = need("target")
      let target : DraftTarget = match trigger_text(mode, "mode") {
        "child" => {
          guard trigger_text(node, "target") == "current" else {
            raise trigger_error(node, "target", "", "current")
          }
          Current
        }
        "independent" => {
          let target = mapping(node, "target")
          only_keys(target, ["product", "work"])
          match (get(target, "product"), get(target, "work")) {
            (Some(n), None) => Product(trigger_ref(n, "product"))
            (None, Some(n)) => Work(trigger_ref(n, "work"))
            _ =>
              raise trigger_error(
                node, "target", "", "one product or work item",
              )
          }
        }
        other =>
          raise trigger_error(mode, "mode", other, "child or independent")
      }
      let learnings = trigger_set(need("learnings"), "learnings", n => {
        let id = trigger_text(n, "learnings")
        guard id.length() == 64 &&
          id
          .to_array()
          .iter()
          .all(c => (c >= 'a' && c <= 'f') || (c >= '0' && c <= '9')) else {
          raise trigger_error(
            n, "learnings", id, "a learning revision (64 lowercase hex digits)",
          )
        }
        id
      })
      let content = (field : String) => {
        let node = need(field)
        let text = trigger_text(node, field)
        for c in text {
          if c < ' ' || c == '\u007f' {
            raise trigger_error(
              node, field, text, "a single line without control characters",
            )
          }
        }
        TriggerTemplate::{ text, }
      }
      DraftImprovement({
        target,
        learnings,
        change: content("change"),
        measure: content("measure"),
      })
    }
    "open_issue" => {
      only_keys(fields, ["kind", "repository", "template"])
      OpenIssue(trigger_ref(need("repository"), "repository"), template())
    }
    _ => raise trigger_error(kind, "kind", name, "a supported action")
  }
}

///|
fn parse_trigger(
  node : Node,
  change : Bool,
) -> TriggerChange raise WorkflowPackError {
  let fields = mapping(node, "trigger")
  let line = node.line()
  let need = key => require(fields, key, line)
  let id_node = need("id")
  let value = trigger_text(id_node, "id")
  guard is_pack_name(value) else {
    raise trigger_error(id_node, "id", value, "a workflow identifier")
  }
  let id : TriggerId = { text: value, }
  let conditions = trigger_conditions(get(fields, "conditions"))
  let cooldown = trigger_optional_duration(fields, "cooldown")
  let enabled = optional_bool(fields, "enabled").unwrap_or(true)
  if change && get(fields, "on") is None && get(fields, "action") is None {
    only_keys(fields, ["id", "enabled", "conditions", "policy", "cooldown"])
    let policy = match get(fields, "policy") {
      None => None
      Some(n) => Some(trigger_policy(n))
    }
    if enabled &&
      (
        get(fields, "enabled") is Some(_) ||
        (conditions.is_empty() && policy is None && cooldown is None)
      ) {
      raise problem_at(
        line,
        WrongShape(key="trigger", expected="a restriction or enabled: false"),
      )
    }
    return Restrict({
      id,
      line,
      disable: !enabled,
      conditions,
      policy,
      cooldown,
    })
  }
  only_keys(fields, [
    "id", "enabled", "overridable", "on", "conditions", "action", "policy", "cooldown",
  ])
  Declare({
    line,
    rule: {
      id,
      enabled,
      conditions,
      cooldown,
      overridable: optional_bool(fields, "overridable").unwrap_or(false),
      source: trigger_source(need("on")),
      action: trigger_action(need("action")),
      policy: trigger_policy(need("policy")),
    },
  })
}

///|
fn TriggerChange::id(self : TriggerChange) -> TriggerId {
  match self {
    Declare(d) => d.rule.id
    Restrict(r) => r.id
  }
}

///|
fn check_trigger_ids(ids : Iter[TriggerId]) -> Unit raise PackProblem {
  let seen : Set[TriggerId] = Set([])
  for id in ids {
    if seen.contains(id) {
      raise DuplicateTrigger(id.text)
    }
    seen.insert(id)
  }
}

///|
fn parse_triggers(
  node : Node?,
  change : Bool,
) -> Array[TriggerChange] raise WorkflowPackError {
  guard node is Some(n) else { return [] }
  guard n is Seq(items, _) else {
    raise problem_at(n.line(), WrongShape(key="triggers", expected="a list"))
  }
  let seen : Set[TriggerId] = Set([])
  items.map(item => {
    let decl = parse_trigger(item, change)
    let id = decl.id()
    if seen.contains(id) {
      let id_node = require(mapping(item, "trigger"), "id", item.line())
      raise problem_at(id_node.line(), DuplicateTrigger(id.text))
    }
    seen.insert(id)
    decl
  })
}

///|
/// Reads one complete rule from YAML, including the output of canonical().
pub fn Trigger::parse(input : String) -> Trigger raise WorkflowPackError {
  let tree = parse_tree(input) catch {
    @yaml.YamlError(mark~, info~) =>
      raise problem_at(mark.line, InvalidYaml(info))
  }
  guard tree is Some(root) else { raise problem_at(1, Empty) }
  if root.duplicate_key() is Some((key, line)) {
    raise problem_at(line, DuplicateKey(key))
  }
  guard parse_trigger(root, false) is Declare(d) else {
    raise problem_at(root.line(), MissingKey("on"))
  }
  d.rule
}
