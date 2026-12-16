///|
/// Show one line per observation, even when a local file name contains a line
/// break or terminal control characters.
fn review_line(value : String) -> String {
  if value.iter().any(c => c < ' ' || c == '\u{7f}') {
    Json::string(value).stringify()
  } else {
    value
  }
}

///|
fn repository_review(
  request : @app.RepositorySetupRequest,
  report : @app.RepositorySetupReport,
) -> String {
  let lines = [
    if report.applied {
      "Repository setup complete"
    } else {
      "Repository review"
    },
    "Location · " + review_line(report.path),
  ]
  match request.target {
    Registered(project, workspace) | DemoCopy(project, workspace) => {
      lines.push("Selected project · " + project.to_string())
      if workspace is Some(id) {
        lines.push("Selected workspace · " + id.to_string())
      }
    }
    ResetDemo(id) => lines.push("Reset demo · " + id.to_string())
    ExitDemo(id) => lines.push("Exit demo · " + id.to_string())
    CopyPath(path) => lines.push("Selected checkout · " + review_line(path))
    Starter(_) | Demo(_) | Existing(_) => ()
  }
  if report.demo {
    lines.push(
      "Orbit Calendar demo · Reminder #42 and all activity are samples.",
    )
  } else {
    fn choice(detected : Bool, selected : Bool) -> String {
      if detected {
        "keep"
      } else if selected {
        "include"
      } else {
        "skip"
      }
    }
    let { detected, .. } = report
    let { options, .. } = request
    lines.push("Product · " + choice(detected.product, options.product))
    let knowledge = if !options.knowledge &&
      !detected.knowledge &&
      options.product &&
      !detected.product {
      "index for the product only"
    } else {
      choice(detected.knowledge, options.knowledge)
    }
    lines.push("Knowledge · " + knowledge)
    lines.push("Workflow · " + choice(detected.workflow, options.workflow))
  }
  for item in report.keep {
    lines.push("Keep · " + review_line(item))
  }
  for item in report.add {
    lines.push(
      (if report.applied { "Applied · " } else { "Add · " }) +
      review_line(item),
    )
  }
  for item in report.conflicts {
    lines.push("Conflict · " + review_line(item))
  }
  if report.applied {
    match report.open {
      Some(opened) => {
        lines.push("Project · " + opened.project.to_string())
        lines.push("Workspace · " + opened.workspace.to_string())
      }
      None => lines.push("Return to Today.")
    }
  }
  lines.join("\n")
}

///|
/// Do not resolve a launch target or list projects. Both paths can reconcile
/// moved workspaces before the user has approved a change.
async fn run_repository_setup(
  host : Host,
  target : @app.RepositoryTarget,
  options : @app.RepositoryOptions,
  mode : @request.ReviewMode,
  instance : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, instance)
  let target : @app.RepositoryTarget = match target {
    Existing(path) =>
      Existing(host.folder(@request.TargetPath(path)).to_string())
    CopyPath(path) =>
      CopyPath(host.folder(@request.TargetPath(path)).to_string())
    _ => target
  }
  let request : @app.RepositorySetupRequest = {
    target,
    options,
    confirm: match mode {
      Confirm(digest) => Some(digest)
      Preview | Interactive => None
    },
  }
  let out = command.writer
  try {
    let server = command.server()
    let report = host.call(server, @app.repository_setup, request)
    let summary = repository_review(request, report)
    if !report.conflicts.is_empty() {
      out.lines.push(Stdout(summary))
      return out.fail("Resolve the conflicts and review again.")
    }
    match mode {
      Confirm(_) => {
        guard report.applied else {
          return out.fail("Review the current changes again.")
        }
        out.lines.push(Stdout(summary))
      }
      Preview => {
        out.lines.push(Stdout(summary))
        out.lines.push(
          Stdout(
            "No changes made. To apply, repeat this command with --confirm " +
            report.digest,
          ),
        )
      }
      Interactive => {
        (host.write)(Stdout(summary))
        let answer = host.setup_answer(
          "Apply this review? Type yes to confirm or press Enter to cancel.",
        )
        if answer.unwrap_or("").to_lower() != "yes" {
          out.lines.push(Stdout("Cancelled. No changes made."))
          return out.done(ExitCode::success())
        }
        let applied = host.call(server, @app.repository_setup, {
          ..request,
          confirm: Some(report.digest),
        })
        out.lines.push(Stdout(repository_review(request, applied)))
        guard applied.applied else {
          return out.fail("Review the current changes again.")
        }
      }
    }
    out.done(ExitCode::success())
  } catch {
    err => command.launch_failure(err)
  }
}
