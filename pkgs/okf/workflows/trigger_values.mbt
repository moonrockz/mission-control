///|
fn TriggerHealth::key(self : TriggerHealth) -> String {
  match self {
    OffPlan => "OffPlan"
    Stuck => "Stuck"
    Drifting => "Drifting"
    OnPlan => "OnPlan"
    Idle => "Idle"
  }
}

///|
let trigger_health_values : ReadOnlyArray[TriggerHealth] = [
  OffPlan,
  Stuck,
  Drifting,
  OnPlan,
  Idle,
]

///|
fn TriggerBudget::key(self : TriggerBudget) -> String {
  match self {
    Lines => "lines"
    Commits => "commits"
  }
}

///|
let trigger_budget_values : ReadOnlyArray[TriggerBudget] = [Lines, Commits]

///|
fn TriggerCheckResult::key(self : TriggerCheckResult) -> String {
  match self {
    Pending => "pending"
    Passed => "passed"
    Failed => "failed"
    Cancelled => "cancelled"
    Skipped => "skipped"
  }
}

///|
let trigger_checkresult_values : ReadOnlyArray[TriggerCheckResult] = [
  Pending,
  Passed,
  Failed,
  Cancelled,
  Skipped,
]

///|
fn TriggerFileChange::key(self : TriggerFileChange) -> String {
  match self {
    Added => "added"
    Modified => "modified"
    Deleted => "deleted"
    Renamed => "renamed"
  }
}

///|
let trigger_filechange_values : ReadOnlyArray[TriggerFileChange] = [
  Added,
  Modified,
  Deleted,
  Renamed,
]

///|
fn TriggerWeekday::key(self : TriggerWeekday) -> String {
  match self {
    Monday => "monday"
    Tuesday => "tuesday"
    Wednesday => "wednesday"
    Thursday => "thursday"
    Friday => "friday"
    Saturday => "saturday"
    Sunday => "sunday"
  }
}

///|
let trigger_weekday_values : ReadOnlyArray[TriggerWeekday] = [
  Monday,
  Tuesday,
  Wednesday,
  Thursday,
  Friday,
  Saturday,
  Sunday,
]

///|
fn TriggerPolicy::key(self : TriggerPolicy) -> String {
  match self {
    Automatic => "automatic"
    Notify => "notify"
    Approval => "approval_required"
    Prohibited => "prohibited"
  }
}

///|
let trigger_policy_values : ReadOnlyArray[TriggerPolicy] = [
  Automatic,
  Notify,
  Approval,
  Prohibited,
]

///|
fn trigger_error(
  node : Node,
  field : String,
  value : String,
  expected : String,
) -> WorkflowPackError {
  problem_at(node.line(), InvalidTrigger(field~, value~, expected~))
}

///|
fn trigger_text(node : Node, field : String) -> String raise WorkflowPackError {
  guard node is Scalar(value, plain, None, _) else {
    raise problem_at(
      node.line(),
      WrongShape(key=field, expected="an untagged text"),
    )
  }
  if value.trim().is_empty() || (plain && is_plain_yaml_null(value)) {
    raise problem_at(node.line(), BlankText(field))
  }
  value
}

///|
fn[T] trigger_choice(
  node : Node,
  field : String,
  choices : ReadOnlyArray[T],
  key : (T) -> String,
) -> T raise WorkflowPackError {
  let value = trigger_text(node, field)
  for item in choices {
    if key(item) == value {
      return item
    }
  }
  raise trigger_error(
    node,
    field,
    value,
    choices.iter().map(key).collect().join(" or "),
  )
}

///|
fn trigger_ref(node : Node, key : String) -> TriggerRef raise WorkflowPackError {
  let value = trigger_text(node, key)
  guard is_pack_name(value) else {
    raise trigger_error(node, key, value, "a registry name")
  }
  { text: value, }
}

///|
fn trigger_duration(
  node : Node,
  field : String,
) -> TriggerDuration raise WorkflowPackError {
  let raw = trigger_text(node, field)
  let error = trigger_error(
    node, field, raw, "a positive integer with ms, s, m, h or d in the Int64 millisecond range",
  )
  let (digits, scale) : (StringView, Int64) = match raw {
    [.. digits, 'm', 's'] => (digits, 1)
    [.. digits, 's'] => (digits, 1000)
    [.. digits, 'm'] => (digits, 60000)
    [.. digits, 'h'] => (digits, 3600000)
    [.. digits, 'd'] => (digits, 86400000)
    _ => raise error
  }
  let mut n : Int64 = 0
  for c in digits {
    guard c is ('0'..<='9') else { raise error }
    let digit = (c.to_int() - '0'.to_int()).to_int64()
    guard n <= (9223372036854775807L / scale - digit) / 10 else { raise error }
    n = n * 10 + digit
  }
  guard n > 0 else { raise error }
  { value: n * scale, }
}

///|
fn trigger_optional_duration(
  entries : Array[(String, Int32, Node)],
  key : String,
) -> TriggerDuration? raise WorkflowPackError {
  match get(entries, key) {
    Some(node) => Some(trigger_duration(node, key))
    None => None
  }
}

///|
fn trigger_list(
  node : Node,
  key : String,
) -> Array[Node] raise WorkflowPackError {
  guard node is Seq(items, _) && !items.is_empty() else {
    raise problem_at(node.line(), WrongShape(key~, expected="a nonempty list"))
  }
  items
}

///|
fn[T : Compare] trigger_set(
  node : Node,
  key : String,
  parse : (Node) -> T raise WorkflowPackError,
) -> ReadOnlyArray[T] raise WorkflowPackError {
  let entries = trigger_list(node, key).map(item => (parse(item), item.line()))
  entries.sort()
  for i in 1..<entries.length() {
    if entries[i].0 == entries[i - 1].0 {
      raise problem_at(
        entries[i].1,
        WrongShape(key~, expected="distinct entries"),
      )
    }
  }
  let items = entries.map(entry => entry.0)
  ReadOnlyArray::from_array(items)
}

///|
fn trigger_patterns(
  node : Node,
  key : String,
) -> ReadOnlyArray[TriggerPattern] raise WorkflowPackError {
  trigger_set(node, key, item => {
    let raw = trigger_text(item, key)
    for part in raw.split("/") {
      if part.is_empty() ||
        part == "." ||
        part == ".." ||
        part.contains("\\") ||
        part.contains(":") ||
        part.contains("\u0000") ||
        (part.contains("**") && part != "**") {
        raise trigger_error(
          item, key, raw, "a relative glob with no parent segments",
        )
      }
    }
    TriggerPattern::{ text: raw, }
  })
}

///|
fn trigger_time(node : Node) -> TriggerTime raise WorkflowPackError {
  let value = trigger_text(node, "time")
  guard value is ['0'..<='2', '0'..<='9', ':', '0'..<='5', '0'..<='9'] &&
    value[:2] < "24" else {
    raise trigger_error(
      node, "time", value, "a local time from 00:00 through 23:59",
    )
  }
  { text: value, }
}

///|
fn trigger_zone(node : Node) -> TriggerZone raise WorkflowPackError {
  let value = trigger_text(node, "zone")
  for part in value.split("/") {
    guard !part.is_empty() &&
      part != "." &&
      part != ".." &&
      part
      .iter()
      .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_' | '+')) else {
      raise trigger_error(
        node, "zone", value, "a zone name such as UTC or America/Chicago",
      )
    }
  }
  { text: value, }
}
