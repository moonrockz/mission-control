///|
#derive(Eq, Debug)
pub(all) enum WorkOperation {
  Plan(PlanStart)
  Query(@app.IntakeQuery)
  Projects(@app.WorkItemRef, inspect~ : Bool)
  LinkProject(@app.WorkItemRef, String)
  Change(@app.IntakeChange)
}

///|
/// Start with saved issues, a GitHub URL or a specific saved work item.
#derive(Eq, Debug)
pub(all) enum PlanStart {
  Saved
  Inspect(@core.IssueLocator)
  Open(@app.WorkItemRef)
}

///|
#derive(Eq, Debug)
pub(all) struct WorkRequest {
  workspace : String?
  instance : InstanceRequest
  operation : WorkOperation
}

///|
fn parse_work(
  verb : @contracts.WorkCommand,
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance = None
  let mut format = Text
  let mut operand = None
  let mut apply = false
  let opts : Map[String, String] = Map([])
  let checks : Array[String] = []
  while r.next() is Some((arg, inline)) {
    if opts.contains(arg) {
      raise UnexpectedArgument(arg)
    }
    match arg {
      "--apply" if verb is Promote && inline is None && !apply => apply = true
      "--require-check" if verb is Materialize =>
        checks.push(r.value(arg, inline))
      _ if !arg.has_prefix("-") && operand is None => operand = Some(arg)
      _ if !arg.has_prefix("-") => raise UnexpectedArgument(arg)
      _ => {
        let allowed = match arg {
          "--format" => !(verb is Plan)
          "--instance" | "--workspace" => true
          "--expect" => verb is (Track | ProjectLink)
          "--slug" => verb is (Promote | Materialize)
          "--bundle"
          | "--title"
          | "--producer"
          | "--rationale"
          | "--plan-digest" => verb is Promote
          "--revision" | "--capability" => verb is Materialize
          _ => false
        }
        if !allowed {
          raise UnknownOption(arg)
        }
        opts[arg] = r.value(arg, inline)
      }
    }
  }
  fn required(key : String) -> String raise UsageError {
    guard opts.get(key) is Some(value) else { raise MissingArgument(key) }
    value
  }
  if opts.get("--instance") is Some(s) {
    instance = Some(parse_instance("--instance", s))
  }
  if opts.get("--format") is Some(s) {
    format = parse_format(s)
  }
  let operation : WorkOperation = match verb {
    Plan =>
      match operand {
        None => Plan(Saved)
        Some(value) if @core.IssueLocator::parse(value) is Some(locator) =>
          Plan(Inspect(locator))
        Some(value) => {
          guard value.has_prefix("work-") else {
            raise InvalidValue(
              "URL or ITEM", value, "use a GitHub issue URL or a work item ID",
            )
          }
          let item = @app.WorkItemRef(value) catch {
            _ =>
              raise InvalidValue(
                "URL or ITEM", value, "use a GitHub issue URL or a work item ID",
              )
          }
          Plan(Open(item))
        }
      }
    List => {
      if operand is Some(s) {
        raise UnexpectedArgument(s)
      }
      Query(List)
    }
    Inspect | Track => {
      guard operand is Some(url) else { raise MissingArgument("URL") }
      if verb is Inspect {
        Query(Inspect(url))
      } else {
        Change(Track(url, required("--expect")))
      }
    }
    _ => {
      guard operand is Some(id) else { raise MissingArgument("ITEM") }
      let item = @app.WorkItemRef(id) catch {
        _ => raise InvalidValue("ITEM", id, "invalid work item")
      }
      if verb is (ProjectInspect | ProjectList) {
        Projects(item, inspect=verb is ProjectInspect)
      } else if verb is ProjectLink {
        let reference = required("--expect")
        if !@app.is_project_reference(reference) {
          raise InvalidValue(
            "--expect", reference, "use the reference from work project inspect",
          )
        }
        LinkProject(item, reference)
      } else if verb is Show {
        Query(Show(item))
      } else if verb is Materialize {
        if checks.is_empty() {
          raise MissingArgument("--require-check")
        }
        Change(
          Materialize({
            item,
            slug: required("--slug"),
            revision: parse_ledger_revision_number(
              "--revision",
              required("--revision"),
            ),
            capability: required("--capability"),
            checks,
          }),
        )
      } else {
        let title = match opts.get("--title") {
          Some(t) => Some(parse_ledger_title("--title", t))
          None => None
        }
        let plan : @app.PromoteItem = {
          item,
          bundle: required("--bundle"),
          slug: required("--slug"),
          title,
          producer: parse_ledger_producer("--producer", required("--producer")),
          rationale: parse_ledger_rationale(
            "--rationale",
            required("--rationale"),
          ),
        }
        if apply {
          Change(Promote(plan, required("--plan-digest")))
        } else {
          if opts.contains("--plan-digest") {
            raise MissingArgument("--apply")
          }
          Query(Preview(plan))
        }
      }
    }
  }
  Work({
    operation,
    workspace: opts.get("--workspace"),
    instance: { instance, format, },
  })
}
