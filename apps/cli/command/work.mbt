///|
fn work_text(item : @app.WorkView) -> String {
  let status = match item.source {
    Issue(i) => "Issue " + i.url + " [" + i.state + "]"
    Discussion(d) =>
      "Discussion " +
      d.url +
      (if d.answered { " [answered]" } else { " [unanswered]" })
  }
  let lines = [
    status + " " + item.source.title(),
    "GitHub ID " +
    item.source.node_id() +
    " observed at " +
    item.observed_at.to_int64().to_string() +
    " ms",
  ]
  if item.id is Some(id) {
    lines.push("Work item " + id.to_string())
  }
  if item.promotion is Some(p) {
    lines.push("Discovery " + p.discovery.to_string() + " at " + p.path)
    if p.current_revision is Some(r) {
      lines.push("Current revision \{r}")
    }
    if p.preview is Some(draft) {
      lines.push(draft)
      lines.push("Approve with --apply --plan-digest " + p.digest)
    } else if !p.complete {
      lines.push("Draft pending")
    }
  }
  if item.delivery is Some(d) {
    lines.push(
      "Change \{d.slug} from revision \{d.revision} on stream \{d.stream}",
    )
    lines.push(d.outcome + " / " + d.verification + " " + d.merge.unwrap_or(""))
    for check in d.checks {
      lines.push(
        check.name +
        " " +
        check.result +
        " " +
        check.revision.unwrap_or("") +
        " " +
        check.evidence.unwrap_or(""),
      )
    }
  }
  lines.join("\n")
}

///|
async fn work_command(
  host : Host,
  request : @request.WorkRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = match connect_intent_server(host, command) {
    Ok(p) => p
    Err(outcome) => return outcome
  }
  let target = match
    resolve_intent_workspace_ref(
      host,
      command,
      server,
      projects[:],
      request.workspace,
    ) {
    Ok(ws) => ws
    Err(outcome) => return outcome
  }
  let reply = try {
    match request.operation {
      Projects(item, inspect~) => {
        let result = host.call(server, @app.query_work_projects, {
          target,
          item,
          inspect,
        })
        return command.project_observations(
          target,
          item,
          result,
          inspect~,
          link=false,
        )
      }
      LinkProject(item, expected) => {
        let result = host.call(server, @app.link_work_project, {
          target,
          item,
          expected,
        })
        return command.project_observations(
          target,
          item,
          result,
          inspect=false,
          link=true,
        )
      }
      Query(query) => host.call(server, @app.query_work, { target, query, })
      Change(change) => host.call(server, @app.change_work, { target, change, })
    }
  } catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Refused(reason) => command.writer.fail(reason)
    Items(items) => {
      for item in items {
        let record : @output.Record = match item.source {
          Issue(_) => WorkItem(item.as_issue().unwrap())
          Discussion(discussion) =>
            WorkDiscussion({
              id: item.id,
              discussion,
              observed_at: item.observed_at,
              promotion: item.promotion,
              delivery: item.delivery,
            })
        }
        command.writer.record(record, work_text(item))
      }
      command.writer.done(ExitCode::success())
    }
  }
}
