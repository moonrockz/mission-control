///|
/// The JSON form of the report of a run, for the tool `tool`. The object has
/// the keys `tool`, `version`, `command`, `base`, `ok`, `commits`,
/// `requirement_lines`, `delivery_lines`, `commits_after_last_delivery`,
/// `requirement_lines_after_last_delivery`, `tasks`, `budgets` and
/// `exceeded`, in this order. Each exceeded budget is an object with its
/// constructor name as its one key. `Json::stringify()` writes the object as
/// one compact line.
pub fn report_json(
  report : Report,
  options : Options,
  tool : @extension.Tool,
) -> Json {
  let exceeded = report.exceeded(options)
  {
    "tool": Json::string(tool.name()),
    "version": Json::string(tool.version().to_string()),
    "command": "factory converge",
    "base": Json::string(options.base.text),
    "ok": Json::boolean(exceeded.is_empty()),
    "commits": whole(report.commits),
    "requirement_lines": whole(report.requirement_lines),
    "delivery_lines": whole(report.delivery_lines),
    "commits_after_last_delivery": whole(report.commits_since_delivery),
    "requirement_lines_after_last_delivery": whole(
      report.requirement_lines_since_delivery,
    ),
    "tasks": Json::array(report.tasks.iter().map(task_json).collect()),
    "budgets": {
      "lines": whole(options.max_lines.value),
      "commits": whole(options.max_commits.value),
    },
    "exceeded": Json::array(exceeded.map(Exceeded::to_wire)),
  }
}

///|
fn whole(value : Int32) -> Json {
  Json::number(value.to_double())
}

///|
fn task_json(task : TaskCount) -> Json {
  {
    "change": Json::string(task.change()),
    "ticked": whole(task.ticked),
    "open": whole(task.open),
  }
}

///|
/// The wrapper form of an exceeded budget: the constructor name is the one
/// key, and the payload is its value.
fn Exceeded::to_wire(self : Exceeded) -> Json {
  match self {
    LineBudget(lines~, budget~) =>
      { "LineBudget": { "lines": whole(lines), "budget": whole(budget.value) } }
    CommitBudget(commits~, budget~) =>
      {
        "CommitBudget": {
          "commits": whole(commits),
          "budget": whole(budget.value),
        },
      }
  }
}
