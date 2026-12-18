///|
async fn planning_create_github(
  host : Host,
  req : @request.PlanningCreateGitHubRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, _, workspace) = match
    resolve_product_target(
      host,
      req.project,
      req.instance,
      subject="planning documents",
    ) {
    Ok(target) => target
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.list_planning, {
    attached: false,
    workspace,
    scope: Private,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  let report = match reply {
    Available(report) => report
    Unavailable(why) => return command.writer.fail(why)
  }
  let milestone = planning_milestone_of(report, req.milestone)
  let answer = host.call(server, @app.create_github_milestone, {
    workspace,
    milestone: milestone.document.name,
    repository: Some(req.repository),
    title: req.title,
    description: req.description,
    due: req.due,
    confirm: req.confirm,
  }) catch {
    failure => {
      if req.confirm is Some(_) {
        return command.writer.fail(
          "No confirmation received. Check " +
          Json::string(req.repository).stringify() +
          " on GitHub before trying again.",
        )
      }
      return command.launch_failure(failure)
    }
  }
  let out = command.writer.lines
  match answer {
    Draft(_) =>
      return command.writer.fail("Specify a repository with --repo OWNER/NAME.")
    Refused(why) | Uncertain(why) => return command.writer.fail(why)
    Review(review) => {
      out.push(
        Stdout(
          "Create an open GitHub milestone in \{review.repository} as \{review.login}",
        ),
      )
      out.push(
        Stdout("Title: " + Json::string(review.fields.title).stringify()),
      )
      out.push(
        Stdout(
          "Description: " + Json::string(review.fields.description).stringify(),
        ),
      )
      out.push(
        Stdout(
          "Due date: " +
          (if review.fields.due == "" {
            "none"
          } else {
            review.fields.due + " (UTC)"
          }),
        ),
      )
      out.push(
        Stdout(
          "To create it, repeat the command within five minutes with --confirm=\{review.confirmation}",
        ),
      )
    }
    Created(url) => {
      out.push(Stdout("Created " + url))
      if [
          req.milestone,
          req.project.unwrap_or(""),
          req.instance.instance.map(i => i.to_string()).unwrap_or(""),
          url,
        ]
        .iter()
        .any(unsafe_cli_arg) {
        out.push(
          Stdout(
            "Use planning map with this milestone and the address above to preview the local mapping.",
          ),
        )
        return command.writer.done(ExitCode::success())
      }
      let parts = [
        "mission-control",
        "planning",
        "map",
        quote_cli_arg(req.milestone),
        quote_cli_arg(url),
      ]
      if req.project is Some(project) {
        parts.append(["--project", quote_cli_arg(project)])
      }
      if req.instance.instance is Some(instance) {
        parts.append(["--instance", quote_cli_arg(instance.to_string())])
      }
      out.push(Stdout("Preview the local mapping with " + parts.join(" ")))
    }
  }
  command.writer.done(ExitCode::success())
}
