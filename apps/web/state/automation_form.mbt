///|
/// These are editing fields, not a second workflow parser. Only the server
/// resolves the draft against the registered workspace and installed packs.
#derive(Eq, Debug)
pub(all) enum RuleField {
  File
  WorkflowNameField
  Layer
  Identifier
  Enabled
  Overridable
  Event
  Stage
  Step
  Health
  Budget
  CheckResult
  Root
  Patterns
  Exclusions
  Changes
  Debounce
  Duration
  Clock
  Weekdays
  Zone
  ConditionKind(Int32)
  ConditionValue(Int32)
  ConditionStatus(Int32)
  Action
  Check
  Role
  Repository
  Template
  PlanTarget
  TargetRef
  LearningIds
  PlanChange
  Measure
  PolicyField
  Cooldown
}

///|
#derive(Eq, Debug)
pub struct RuleForm {
  workspace : @app.WorkspaceRef
  create : Bool
  count : Int32
  priv fields : ReadOnlyArray[(RuleField, String)]
}

///|
pub fn RuleForm::new(workspace : @app.WorkspaceRef) -> RuleForm {
  {
    workspace,
    create: true,
    count: 0,
    fields: [
      (Layer, "workspace"),
      (Enabled, "true"),
      (Overridable, "false"),
      (Event, "run.budget_exceeded"),
      (Budget, "commits"),
      (Action, "enlist_agent"),
      (Role, "delivery-manager"),
      (Root, "worktree"),
      (Changes, "added, modified"),
      (Zone, "UTC"),
      (PolicyField, "approval_required"),
      (ConditionKind(-1), "stage"),
      (ConditionStatus(-1), "present"),
    ],
  }
}

///|
pub fn RuleForm::value(self : RuleForm, field : RuleField) -> String {
  self.fields.iter().find_first(p => p.0 == field).map(p => p.1).unwrap_or("")
}

///|
pub fn RuleForm::change(
  self : RuleForm,
  field : RuleField,
  text : String,
) -> RuleForm {
  if field is ConditionKind(index) &&
    text == "artifact" &&
    self.value(ConditionStatus(index)).is_empty() {
    return self.change(ConditionStatus(index), "present").change(field, text)
  }
  let values = self.fields.iter().filter(p => p.0 != field).collect()
  values.push((field, text))
  { ..self, fields: ReadOnlyArray::from_array(values), }
}

///|
pub fn RuleForm::append_condition(self : RuleForm) -> RuleForm {
  let n = self.count
  let next = self
    .change(ConditionKind(n), "stage")
    .change(ConditionValue(n), "")
    .change(ConditionStatus(n), "present")
  { ..next, count: n + 1, }
}

///|
pub fn RuleForm::remove_condition(self : RuleForm, index : Int32) -> RuleForm {
  guard index >= 0 && index < self.count else { return self }
  let mut next = self
  for i in index..<(self.count - 1) {
    next = next
      .change(ConditionKind(i), self.value(ConditionKind(i + 1)))
      .change(ConditionValue(i), self.value(ConditionValue(i + 1)))
      .change(ConditionStatus(i), self.value(ConditionStatus(i + 1)))
  }
  { ..next, count: self.count - 1, }
}

///|
fn RuleForm::clause(self : RuleForm, index : Int32) -> Json {
  let kind = self.value(ConditionKind(index))
  let value = Json::string(self.value(ConditionValue(index)))
  match kind {
    "artifact" =>
      {
        "artifact": {
          "kind": value,
          "status": Json::string(self.value(ConditionStatus(index))),
        },
      }
    "health" => { "health": value }
    "check-result" => { "check-result": value }
    "step" => { "step": value }
    _ => { "stage": value }
  }
}

///|
fn RuleForm::array(
  self : RuleForm,
  field : RuleField,
  separator : String,
) -> Json {
  let parts = self
    .value(field)
    .split(separator)
    .map(p => p.trim().to_owned())
    .filter(s => !s.is_empty())
    .collect()
  ToJson::to_json(parts)
}

///|
pub fn RuleForm::definition(self : RuleForm) -> String {
  fn put(map : Map[String, Json], name : String, field : RuleField) -> Unit {
    let value = self.value(field)
    if !value.is_empty() {
      map[name] = Json::string(value)
    }
  }
  let source : Map[String, Json] = { "event": Json::string(self.value(Event)) }
  match self.value(Event) {
    "run.stage_entered" => put(source, "stage", Stage)
    "run.step_recorded" => put(source, "step", Step)
    "run.health_changed" => put(source, "to", Health)
    "run.budget_exceeded" => put(source, "budget", Budget)
    "pr.checks_changed" => put(source, "result", CheckResult)
    "time.elapsed" => {
      put(source, "duration", Duration)
      source["condition"] = self.clause(-1)
    }
    "time.schedule" => {
      put(source, "time", Clock)
      put(source, "zone", Zone)
      source["weekdays"] = self.array(Weekdays, ",")
    }
    "filesystem.changed" => {
      put(source, "root", Root)
      source["patterns"] = self.array(Patterns, "\n")
      source["exclude"] = self.array(Exclusions, "\n")
      source["changes"] = self.array(Changes, ",")
      put(source, "debounce", Debounce)
    }
    _ => ()
  }
  let action : Map[String, Json] = { "kind": Json::string(self.value(Action)) }
  match self.value(Action) {
    "run_check" => put(action, "check", Check)
    "enlist_agent" => put(action, "role", Role)
    "draft_improvement" => {
      let mode = self.value(PlanTarget)
      let target = self.value(TargetRef)
      action["mode"] = if mode == "work" || mode == "product" {
        "independent"
      } else {
        "child"
      }
      action["target"] = match mode {
        "work" => { "work": target }
        "product" => { "product": target }
        _ => "current"
      }
      action["learnings"] = self.array(LearningIds, ",")
      put(action, "change", PlanChange)
      put(action, "measure", Measure)
    }
    "open_issue" => {
      put(action, "repository", Repository)
      put(action, "template", Template)
    }
    _ => put(action, "template", Template)
  }
  let fields : Map[String, Json] = {
    "id": Json::string(self.value(Identifier)),
    "enabled": Json::boolean(self.value(Enabled) == "true"),
    "overridable": Json::boolean(self.value(Overridable) == "true"),
    "on": Json::object(source),
    "conditions": Json::array([ for i in 0..<self.count => self.clause(i) ]),
    "action": Json::object(action),
    "policy": Json::string(self.value(PolicyField)),
  }
  put(fields, "cooldown", Cooldown)
  Json::object(fields).stringify()
}

///|
/// Point at the field before asking the server to resolve the whole pack.
fn RuleForm::duration_error(self : RuleForm) -> (String, String)? {
  for
    (key, id, title) in [
      (RuleField::Duration, "duration", "Duration"),
      (Debounce, "debounce", "Wait for writes to settle"),
      (Cooldown, "cooldown", "Cooldown"),
    ] {
    if key is Duration && self.value(Event) != "time.elapsed" {
      continue
    }
    if key is Debounce && self.value(Event) != "filesystem.changed" {
      continue
    }
    let value = self.value(key)
    if key != Duration && value.is_empty() {
      continue
    }
    let error = Some(
      (
        "automation-" + id,
        title + " needs a positive whole number followed by ms, s, m, h or d.",
      ),
    )
    let (digits, scale) : (StringView, Int64) = match value {
      [.. n, 'm', 's'] => (n, 1)
      [.. n, 's'] => (n, 1000)
      [.. n, 'm'] => (n, 60000)
      [.. n, 'h'] => (n, 3600000)
      [.. n, 'd'] => (n, 86400000)
      _ => return error
    }
    guard digits.iter().all(c => c is ('0'..<='9')) else { return error }
    let number = @string.parse_int64(digits) catch { _ => return error }
    if number <= 0L || number > 9223372036854775807L / scale {
      return error
    }
  }
  None
}

///|
pub fn RuleForm::draft(self : RuleForm) -> Result[@app.TriggerDraft, String] {
  if self.duration_error() is Some((_, message)) {
    return Err(message)
  }
  let workflow = @app.WireWorkflowName(self.value(WorkflowNameField)) catch {
    _ => return Err("Enter the workflow name from the pack.")
  }
  guard self.value(File).has_suffix(".yaml") else {
    return Err("Choose an existing workflow file ending in .yaml.")
  }
  guard !self.value(Identifier).trim().is_empty() else {
    return Err("Enter a rule ID.")
  }
  if self.value(Event) == "filesystem.changed" &&
    (
      self.value(Root).trim().is_empty() ||
      self.value(Patterns).trim().is_empty()
    ) {
    return Err("Specify an approved root and at least one file pattern.")
  }
  Ok({
    workspace: self.workspace,
    workflow,
    file: self.value(File),
    policy_root: self.value(Layer) == "policy",
    create: self.create,
    definition: self.definition(),
  })
}

///|
/// Only open a canonical declaration that the controls can round-trip.
/// An unknown field from a newer server must never disappear on save.
pub fn RuleForm::edit(
  workspace : @app.WorkspaceRef,
  workflow : @app.WireWorkflowName,
  text : String,
) -> RuleForm? {
  let original = @json.parse(text) catch { _ => return None }
  guard original is Object(fields) &&
    fields.get("on") is Some(Object(source)) &&
    fields.get("action") is Some(Object(action)) &&
    fields.get("conditions") is Some(Array(conditions)) else {
    return None
  }
  let mut form = RuleForm::new(workspace).change(
    WorkflowNameField,
    workflow.to_string(),
  )
  fn read(map : Map[String, Json], key : String, field : RuleField) -> Unit {
    let value = match map.get(key) {
      Some(String(text)) => text
      Some(True) => "true"
      Some(False) => "false"
      Some(Array(items)) => {
        let values = []
        for item in items {
          if item is String(s) {
            values.push(s)
          }
        }
        values.join(if field is (Patterns | Exclusions) { "\n" } else { ", " })
      }
      _ => ""
    }
    form = form.change(field, value)
  }
  for
    (key, field) in [
      ("id", RuleField::Identifier),
      ("enabled", Enabled),
      ("overridable", Overridable),
      ("policy", PolicyField),
      ("cooldown", Cooldown),
    ] {
    read(fields, key, field)
  }
  for
    (key, field) in [
      ("event", RuleField::Event),
      ("stage", Stage),
      ("step", Step),
      ("to", Health),
      ("budget", Budget),
      ("result", CheckResult),
      ("root", Root),
      ("patterns", Patterns),
      ("exclude", Exclusions),
      ("changes", Changes),
      ("debounce", Debounce),
      ("duration", Duration),
      ("time", Clock),
      ("zone", Zone),
      ("weekdays", Weekdays),
    ] {
    read(source, key, field)
  }
  for
    (key, field) in [
      ("kind", RuleField::Action),
      ("check", Check),
      ("role", Role),
      ("repository", Repository),
      ("template", Template),
      ("learnings", LearningIds),
      ("change", PlanChange),
      ("measure", Measure),
    ] {
    read(action, key, field)
  }
  if form.value(Action) == "draft_improvement" {
    match action.get("target") {
      Some({ "work": String(id), .. }) =>
        form = form.change(PlanTarget, "work").change(TargetRef, id)
      Some({ "product": String(id), .. }) =>
        form = form.change(PlanTarget, "product").change(TargetRef, id)
      _ => form = form.change(PlanTarget, "current")
    }
  }
  fn clause(json : Json, index : Int32) -> Unit {
    if json is Object(values) {
      for key, value in values {
        form = form.change(ConditionKind(index), key)
        if key == "artifact" && value is Object(item) {
          read(item, "kind", ConditionValue(index))
          read(item, "status", ConditionStatus(index))
        } else {
          read(values, key, ConditionValue(index))
        }
      }
    }
  }
  if source.get("condition") is Some(value) {
    clause(value, -1)
  }
  for index, condition in conditions {
    clause(condition, index)
  }
  let result = { ..form, count: conditions.length(), create: false, }
  let check = @json.parse(result.definition()) catch { _ => return None }
  if check == original {
    Some(result)
  } else {
    None
  }
}
