// The canonical text uses the workflow YAML vocabulary in JSON flow style.
// Write keys in a fixed order and spell out defaults. The same reader checks
// both a pack and a rule pinned by a run.

///|
fn condition_yaml(condition : TriggerCondition) -> Json {
  match condition {
    Stage(id) => { "stage": Json::string(id.to_string()) }
    Step(id) => { "step": Json::string(id.to_string()) }
    Health(health) => { "health": Json::string(health.key()) }
    CheckResult(result) => { "check-result": Json::string(result.key()) }
    ArtifactStatus(kind, status) =>
      {
        "artifact": {
          "kind": Json::string(kind.pack_text()),
          "status": Json::string(status.key()),
        },
      }
  }
}

///|
fn put_duration(
  fields : Map[String, Json],
  key : String,
  duration : TriggerDuration?,
) -> Unit {
  if duration is Some(d) {
    fields[key] = Json::string("\{d.value}ms")
  }
}

///|
fn source_yaml(source : TriggerSource) -> Json {
  let fields : Map[String, Json] = Map([])
  match source {
    RunStarted => fields["event"] = "run.started"
    RunBlocked => fields["event"] = "run.blocked"
    RunCompleted => fields["event"] = "run.completed"
    RunCancelled => fields["event"] = "run.cancelled"
    RunStageEntered(id) => {
      fields["event"] = "run.stage_entered"
      if id is Some(id) {
        fields["stage"] = Json::string(id.to_string())
      }
    }
    RunStepRecorded(id) => {
      fields["event"] = "run.step_recorded"
      if id is Some(id) {
        fields["step"] = Json::string(id.to_string())
      }
    }
    RunHealthChanged(health) => {
      fields["event"] = "run.health_changed"
      fields["to"] = Json::string(health.key())
    }
    RunBudgetExceeded(budget) => {
      fields["event"] = "run.budget_exceeded"
      if budget is Some(b) {
        fields["budget"] = Json::string(b.key())
      }
    }
    PrChecksChanged(result) => {
      fields["event"] = "pr.checks_changed"
      if result is Some(r) {
        fields["result"] = Json::string(r.key())
      }
    }
    FilesystemChanged(f) => {
      fields["event"] = "filesystem.changed"
      fields["root"] = Json::string(f.root.text)
      fields["patterns"] = Json::array(
        [
          for p in f.patterns => Json::string(p.text)
        ],
      )
      fields["exclude"] = Json::array(
        [
          for p in f.exclude => Json::string(p.text)
        ],
      )
      fields["changes"] = Json::array(
        [
          for c in f.changes => Json::string(c.key())
        ],
      )
      put_duration(fields, "debounce", f.debounce)
    }
    TimeElapsed(duration, condition) => {
      fields["event"] = "time.elapsed"
      put_duration(fields, "duration", Some(duration))
      fields["condition"] = condition_yaml(condition)
    }
    TimeSchedule(s) => {
      fields["event"] = "time.schedule"
      fields["time"] = Json::string(s.time.text)
      fields["weekdays"] = Json::array(
        [
          for day in s.weekdays => Json::string(day.key())
        ],
      )
      fields["zone"] = Json::string(s.zone.text)
    }
  }
  Json::object(fields)
}

///|
fn action_yaml(action : TriggerAction) -> Json {
  match action {
    RunCheck(check) =>
      { "kind": "run_check", "check": Json::string(check.text) }
    EnlistAgent(role) =>
      { "kind": "enlist_agent", "role": Json::string(role.pack_text()) }
    CreateActionItem(template) =>
      { "kind": "create_action_item", "template": Json::string(template.text) }
    DraftImprovement(draft) => {
      let target : Json = match draft.target {
        Current => "current"
        Product(p) => { "product": p.text }
        Work(w) => { "work": w.text }
      }
      {
        "kind": "draft_improvement",
        "mode": if draft.target is Current {
          "child"
        } else {
          "independent"
        },
        "target": target,
        "learnings": ToJson::to_json(draft.learnings),
        "change": draft.change.text,
        "measure": draft.measure.text,
      }
    }
    OpenIssue(repository, template) =>
      {
        "kind": "open_issue",
        "repository": Json::string(repository.text),
        "template": Json::string(template.text),
      }
  }
}

///|
/// Writes a deterministic flow mapping for a run to pin. Parse it with Trigger::parse.
pub fn Trigger::canonical(self : Trigger) -> String {
  let fields : Map[String, Json] = {
    "id": Json::string(self.id.text),
    "enabled": Json::boolean(self.enabled),
    "overridable": Json::boolean(self.overridable),
    "on": source_yaml(self.source),
    "conditions": Json::array([ for c in self.conditions => condition_yaml(c) ]),
    "action": action_yaml(self.action),
    "policy": Json::string(self.policy.key()),
  }
  put_duration(fields, "cooldown", self.cooldown)
  Json::object(fields).stringify()
}

///|
/// Computes the rule revision independently of the structural workflow digest.
pub fn Trigger::revision(self : Trigger) -> TriggerRevision {
  let hash = @crypto.sha256(@utf8.encode(self.canonical()))
  { text: "sha256:" + @crypto.bytes_to_hex_string(hash), }
}
