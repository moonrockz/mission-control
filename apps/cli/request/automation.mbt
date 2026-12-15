///|
#derive(Eq, Debug)
pub(all) struct AutomationRequest {
  project : String?
  instance : InstanceRequest
  operation : AutomationOperation
}

///|
#derive(Eq, Debug)
pub(all) enum AutomationOperation {
  Improve(@app.ImprovementVerb, String, ReadOnlyArray[@app.ImprovementField])
  Draft(@app.TriggerDraft)
  Save(@app.TriggerSave)
  Read(@app.LiveRunId?, @app.TriggerQuery)
  Preview(
    @app.LiveRunId,
    @app.TriggerKey,
    @app.WorkflowDigest,
    @app.TriggerSample?,
  )
  Adoption(@app.LiveRunId, @app.TriggerKey, @app.WorkflowDigest)
  Evaluate(@app.LiveRunId, @app.TriggerKey, @app.WorkflowDigest)
  Write(
    @app.LiveRunId,
    @app.TriggerKey,
    @app.WorkflowDigest,
    @app.RevisionId,
    @app.TriggerControl,
  )
}

///|
fn parse_automation(
  command : @contracts.Command,
  args : ArrayView[String],
) -> Request raise UsageError {
  let reader : Reader = { args, i: 0, }
  let options : Map[String, String] = Map([])
  let positional = []
  while reader.next() is Some((name, inline)) {
    if name.has_prefix("-") {
      guard !options.contains(name) else { raise Conflict(name, name) }
      match name {
        "--dry-run" => {
          guard inline is None else { raise UnexpectedArgument(name) }
          options[name] = "yes"
        }
        "--run"
        | "--draft"
        | "--sample"
        | "--rule"
        | "--revision"
        | "--mutation"
        | "--grant"
        | "--expires"
        | "--issued"
        | "--review"
        | "--answer"
        | "--request"
        | "--instance"
        | "--format" => options[name] = reader.value(name, inline)
        _ => raise UnknownOption(name)
      }
    } else {
      positional.push(name)
    }
  }
  fn take(key : String) -> String? {
    let value = options.get(key)
    options.remove(key)
    value
  }
  fn demand(key : String) -> String raise UsageError {
    guard take(key) is Some(value) else { raise MissingValue(key) }
    value
  }
  fn digest(name : String) -> @app.RevisionId raise UsageError {
    let value = demand(name)
    @app.RevisionId(value) catch {
      _ =>
        raise InvalidValue(
          name, value, "expected a 64-digit lowercase hexadecimal ID",
        )
    }
  }
  fn key(value : String) -> @app.TriggerKey raise UsageError {
    @app.TriggerKey(value) catch {
      _ => raise InvalidValue("KEY", value, "expected a qualified trigger key")
    }
  }
  fn item(value : String) -> @app.ActionItemId raise UsageError {
    @app.ActionItemId(value) catch {
      _ => raise InvalidValue("REQUEST", value, "expected an action request ID")
    }
  }
  let instance = take("--instance").map(s => parse_instance("--instance", s))
  let format = take("--format").map(parse_format).unwrap_or(Text)
  let run = take("--run").map(s => parse_live_run_id("--run", s))
  let mut offset = 0
  fn target(label : String) -> String raise UsageError {
    guard positional.get(0) is Some(value) else { raise MissingArgument(label) }
    offset = 1
    value
  }
  let operation : AutomationOperation = match command {
    Trigger(List) => Read(run, List)
    Trigger(Show) => Read(run, Show(key(target("KEY"))))
    Trigger(History) => Read(run, History(take("--rule").map(key)))
    Trigger(Preview | Save) if options.contains("--draft") ||
      command is Trigger(Save) => {
      guard run is None else { raise Conflict("--run", "--draft") }
      let raw = demand("--draft")
      let draft : @app.TriggerDraft = @json.from_json(@json.parse(raw)) catch {
        _ =>
          raise InvalidValue(
            "--draft", "", "expected a workflow trigger draft as JSON",
          )
      }
      if command is Trigger(Preview) {
        Draft(draft)
      } else {
        let text = demand("--issued")
        let issued = @app.UnixMillis(@string.parse_int64(text)) catch {
          _ =>
            raise InvalidValue("--issued", text, "expected Unix milliseconds")
        }
        Save({
          draft,
          issued,
          review: digest("--review"),
          mutation: digest("--mutation"),
        })
      }
    }
    Trigger(Preview | Evaluate) => {
      let rule = key(target("KEY"))
      guard run is Some(selected) else { raise MissingValue("--run") }
      let rev = demand("--revision")
      let revision = @app.WorkflowDigest(rev) catch {
        _ => raise InvalidValue("--revision", rev, "expected a sha256: digest")
      }
      if command is Trigger(Preview) {
        Adoption(selected, rule, revision)
      } else if take("--dry-run") is Some(_) {
        let sample : @app.TriggerSample? = take("--sample").map(value => {
          @json.from_json(@json.parse(value)) catch {
            _ =>
              raise InvalidValue(
                "--sample", "", "expected a trigger sample as JSON",
              )
          }
        })
        Preview(selected, rule, revision, sample)
      } else {
        guard !options.contains("--sample") else {
          raise Conflict("--sample", "live evaluation")
        }
        Evaluate(selected, rule, revision)
      }
    }
    Approval(List) => Read(run, Approvals)
    Action(List) => Read(run, Actions)
    Action(Show) => Read(run, Action(item(target("REQUEST"))))
    _ => {
      let rule = key(target("KEY"))
      guard run is Some(selected) else { raise MissingValue("--run") }
      let rev = demand("--revision")
      let revision = @app.WorkflowDigest(rev) catch {
        _ => raise InvalidValue("--revision", rev, "expected a sha256: digest")
      }
      let mutation = digest("--mutation")
      let control : @app.TriggerControl = match command {
        Trigger(Adopt) => {
          let text = demand("--issued")
          let issued = @app.UnixMillis(@string.parse_int64(text)) catch {
            _ =>
              raise InvalidValue("--issued", text, "expected Unix milliseconds")
          }
          Adopt(digest("--review"), issued)
        }
        Trigger(Pause) => Pause
        Trigger(Resume) => Resume
        Trigger(Grant) => {
          let text = demand("--expires")
          let until = @app.UnixMillis(@string.parse_int64(text)) catch {
            _ =>
              raise InvalidValue(
                "--expires", text, "expected Unix milliseconds",
              )
          }
          Grant(until)
        }
        Trigger(Revoke) => Revoke(digest("--grant"))
        Action(Respond) => {
          let value = demand("--answer")
          let answer = @app.TriggerAnswer(value) catch {
            _ =>
              raise InvalidValue(
                "--answer", "", "expected a nonempty answer on one line",
              )
          }
          Respond(item(demand("--request")), answer)
        }
        Approval(Approve) =>
          Approve(item(demand("--request")), digest("--review"))
        Approval(Reject) =>
          Reject(item(demand("--request")), digest("--review"))
        _ => raise UnexpectedArgument(command.path_text())
      }
      Write(selected, rule, revision, mutation, control)
    }
  }
  for flag in options.keys() {
    raise UnknownOption(flag)
  }
  if positional.get(offset + 1) is Some(extra) {
    raise UnexpectedArgument(extra)
  }
  Automation({
    project: positional.get(offset),
    instance: { instance, format, },
    operation,
  })
}
