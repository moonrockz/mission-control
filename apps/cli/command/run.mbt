// `run list` (design CLI-1): the runs of a project, with the values that Home
// shows.

///|
/// The kind of a run as people read it, such as `Campaign`.
fn run_kind_text(kind : @app.RunKind) -> String {
  match kind {
    Spike => "Spike"
    Campaign => "Campaign"
    Change => "Change"
    Branch => "Branch"
  }
}

///|
/// The ticked tasks and all tasks of the changes of a run, such as `7/128`, or
/// `-` for a run that names no change.
fn run_tasks_text(changes : ReadOnlyArray[@app.ChangeTasks]) -> String {
  guard !changes.is_empty() else { return "-" }
  let mut ticked = 0
  let mut total = 0
  for tasks in changes {
    ticked += tasks.ticked
    total += tasks.total
  }
  "\{ticked}/\{total}"
}

///|
/// A count and its noun, such as `1 commit` or `6 commits`.
fn count_text(count : Int32, noun : String) -> String {
  if count == 1 {
    "1 \{noun}"
  } else {
    "\{count} \{noun}s"
  }
}

///|
/// The requirement lines and the commits after the last delivery commit, such
/// as `237 lines, 6 commits`, or `-` for a run with no branch.
fn run_size_text(size : @app.RunSize?) -> String {
  match size {
    None => "-"
    Some(size) =>
      "\{count_text(size.requirement_lines_after_delivery, "line")}, \{count_text(size.commits_after_delivery, "commit")}"
  }
}

///|
/// The time since the last commit, in whole minutes, hours or days, such as
/// `6m`, `3h` or `1d`. A commit after `now` is `0m`.
fn idle_text(now : Int64, last_commit_at : @app.UnixMillis) -> String {
  let elapsed = now - last_commit_at.to_int64()
  let minutes = if elapsed > 0L { elapsed / 60_000L } else { 0L }
  if minutes < 60L {
    "\{minutes}m"
  } else if minutes < 24L * 60L {
    "\{minutes / 60L}h"
  } else {
    "\{minutes / (24L * 60L)}d"
  }
}

///|
/// The pull request of a run, such as `#121` or `#121 draft`, `-` for none,
/// or `unknown` when the server does not know the pull requests.
fn run_pull_request_text(
  pull_requests : @app.PullRequestState,
  pull_request : @app.PullRequest?,
) -> String {
  match (pull_requests, pull_request) {
    (Unknown(_), _) => "unknown"
    (Known(_), None) => "-"
    (Known(_), Some(pr)) =>
      if pr.draft {
        "\{pr.number} draft"
      } else {
        "\{pr.number}"
      }
  }
}

///|
/// The header of the table of runs.
let run_table_header : Array[String] = [
  "HEALTH", "KIND", "RUN", "BRANCH", "TASKS", "SIZE AFTER DELIVERY", "IDLE", "PULL REQUEST",
  "PARKED",
]

///|
/// The cells of one run in the table of runs.
fn run_row(
  run : @app.Run,
  pull_requests : @app.PullRequestState,
  now : Int64,
) -> Array[String] {
  [
    run.health.label(),
    run_kind_text(run.kind),
    run.name.to_string(),
    match run.branch {
      Some(branch) => branch.to_string()
      None => "-"
    },
    run_tasks_text(run.changes),
    run_size_text(run.size),
    idle_text(now, run.last_commit_at),
    run_pull_request_text(pull_requests, run.pull_request),
    "-",
  ]
}

///|
/// The reason of a parked run as people read it: `merged #96` or `idle`.
fn parked_reason_text(reason : @app.ParkedReason) -> String {
  match reason {
    Merged(number) => "merged \{number}"
    Idle => "idle"
  }
}

///|
/// The cells of one parked run in the table of runs: its name, branch, idle
/// time and reason, and `-` in each column that needs the reads of its
/// commits (design RUN-6).
fn parked_row(parked : @app.ParkedRun, now : Int64) -> Array[String] {
  [
    "-",
    "-",
    parked.name().to_string(),
    match parked.branch() {
      Some(branch) => branch.to_string()
      None => "-"
    },
    "-",
    "-",
    idle_text(now, parked.last_commit_at),
    "-",
    parked_reason_text(parked.reason),
  ]
}

///|
/// `run list`: lists the runs of a project, or of the project that contains the
/// current folder, in the order of the reply, and then its parked runs.
async fn run_list(
  host : Host,
  argument : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match argument {
    Some(argument) =>
      host.find_project(projects, argument) catch {
        error => return command.no_project(argument, error)
      }
    None => {
      let current = host.current_project_target(server, projects) catch {
        failure => return command.launch_failure(failure)
      }
      guard current is Some((project, _)) else {
        return command.writer.fail(
          "no project contains \{host.working_dir}. To add a project: mission-control project add\{command.selection.option} <folder>",
        )
      }
      project
    }
  }
  let reply = host.call(server, @app.list_runs, project.id) catch {
    failure => return command.launch_failure(failure)
  }
  let report = match reply {
    Available(report) => report
    Unavailable(reason) =>
      return command.writer.fail(
        "the runs of \{project.title} are unavailable: \{reason}",
      )
  }
  let now = host.clock.now().millis()
  let runs = report.runs
  let parked = report.parked
  let rows = [run_table_header]
  for run in runs {
    rows.push(run_row(run, report.pull_requests, now))
  }
  for item in parked {
    rows.push(parked_row(item, now))
  }
  let lines = columns(rows)
  if runs.is_empty() && parked.is_empty() {
    command.writer.message("No runs in \{project.title}.")
  } else if request.format is Text {
    command.writer.lines.push(Stdout(lines[0]))
  }
  for i, run in runs {
    command.writer.record(
      DeliveryRun({
        project: project.id,
        run,
        pull_requests: report.pull_requests,
      }),
      lines[i + 1],
    )
  }
  for i, item in parked {
    command.writer.record(
      DeliveryParkedRun({ project: project.id, parked: item, }),
      lines[runs.length() + i + 1],
    )
  }
  if report.pull_requests is Unknown(reason) {
    command.writer.message("The pull requests are unknown: \{reason}")
  }
  command.writer.done(ExitCode::success())
}
