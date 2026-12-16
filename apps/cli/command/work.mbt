///|
fn work_text(item : @app.WorkView) -> String {
  let status = match item.source {
    Actions(a) => "GitHub Actions " + a.url + " [failure]"
    Issue(i) => "Issue " + i.url + " [" + i.state + "]"
    Discussion(d) =>
      "Discussion " +
      d.url +
      (if d.answered { " [answered]" } else { " [unanswered]" })
  }
  let lines = [
    status + " " + item.source.title(),
    (match item.source {
      Actions(a) =>
        "Run \{a.run_id} attempt \{a.attempt} at \{a.head_sha}" +
        (if item.id is Some(_) { " last" } else { "" })
      Issue(i) => "GitHub ID " + i.node_id
      Discussion(d) => "GitHub ID " + d.node_id
    }) +
    " observed at " +
    item.observed_at.to_int64().to_string() +
    " ms",
  ]
  if item.source is Actions(a) && a.confirmation is Some(reference) {
    lines.push("Confirm with --expect " + reference)
  }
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
      Plan(start) => {
        let session : IssueSession = { host, server, target, ended: false, }
        session.run(start)
        return command.writer.done(ExitCode::success())
      }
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
      Query(query) =>
        host.call(server, @app.query_mixed_work, { target, query, })
      Change(change) =>
        host.call(server, @app.change_mixed_work, { target, change, })
    }
  } catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Refused(reason) => command.writer.fail(reason)
    Items(items) => {
      check_attempt_replies(target, request.operation, items) catch {
        _ =>
          return command.writer.fail(
            "Invalid GitHub Actions reply. Inspect the failed attempt again.",
          )
      }
      for item in items {
        let record : @output.Record = match item.source {
          Actions(actions) =>
            WorkActions({
              id: item.id,
              actions,
              observed_at: item.observed_at,
              promotion: item.promotion,
              delivery: item.delivery,
            })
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

///|
/// Validate every Actions row before writing any part of a mixed reply.
fn check_attempt_replies(
  target : @app.WorkspaceRef,
  operation : @request.WorkOperation,
  rows : Array[@app.WorkView],
) -> Unit raise {
  let requested = match operation {
    Query(Inspect(url)) | Change(Track(url, _)) =>
      @core.ActionLocator::parse(url)
    _ => None
  }
  if requested is Some(_) {
    guard rows is [{ source: Actions(_), .. }] else {
      fail("expected a failed attempt")
    }
  }
  for item in rows {
    guard item.source is Actions(a) else { continue }
    let failure = @core.FailedAttempt(a)
    let id = @core.action_work_id(target, failure)
    if requested is Some(locator) && !locator.matches(failure) {
      fail("different attempt")
    }
    guard item.observed_at.to_int64() >= 0L else { fail("invalid time") }
    match operation {
      Query(Inspect(_)) => {
        guard requested is Some(_) &&
          item.id is None &&
          item.delivery is None &&
          item.promotion is None &&
          a.confirmation is Some(reference) &&
          @app.is_work_reference(reference) else {
          fail("invalid selection")
        }
      }
      _ => {
        guard item.id == Some(id) && a.confirmation is None else {
          fail("invalid saved item")
        }
        let ok = match operation {
          Query(List) => true
          Query(Show(other)) => other == id
          Query(Preview(input)) | Change(Promote(input, _)) => input.item == id
          Change(Materialize(input)) => input.item == id
          Change(Track(_, _)) => requested is Some(_)
          _ => false
        }
        if !ok {
          fail("wrong work item")
        }
      }
    }
  }
}
