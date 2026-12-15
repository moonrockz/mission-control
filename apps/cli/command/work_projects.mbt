///|
fn project_observation_text(row : @app.WorkProject) -> String {
  let board = row.project
  let lines = [
    board.title + " " + board.url,
    "Status " + board.status.unwrap_or("unavailable"),
    "Work item " + row.work_id.to_string() + " for GitHub issue " + row.issue_id,
    "GitHub Project " + board.project_id + " item " + board.item_id,
    (if row.confirmation is Some(_) {
      "Preview observed at "
    } else {
      "Last observed at "
    }) +
    row.observed_at.to_int64().to_string() +
    " ms",
  ]
  if row.replaces is Some(old) {
    lines.push("Replaces item " + old)
  }
  if row.confirmation is Some(reference) {
    lines.push("Linking keeps these details offline even if access changes.")
    lines.push("Confirm with --expect " + reference)
  }
  lines.join("\n")
}

///|
/// Verify the complete reply before emitting a selection.
fn check_project_rows(
  target : @app.WorkspaceRef,
  item : @app.WorkItemRef,
  rows : ReadOnlyArray[@app.WorkProject],
  inspect~ : Bool,
  link~ : Bool,
) -> Unit raise {
  guard (!link || rows.length() == 1) && (!inspect || rows.length() <= 20) else {
    fail("wrong count")
  }
  let mut previous = ""
  let seen = Map([])
  let references = Map([])
  for row in rows {
    let board = row.project
    @core.check_project_observation(board)
    guard row.work_id == item &&
      @core.IssueKey(target, row.issue_id).work_item() == item &&
      row.observed_at.to_int64() >= 0L &&
      previous.lexical_compare(board.project_id) < 0 &&
      !seen.contains(board.item_id) &&
      (row.confirmation is Some(_)) == inspect else {
      fail("wrong observation")
    }
    previous = board.project_id
    seen[board.item_id] = true
    if row.confirmation is Some(reference) {
      guard @app.is_project_reference(reference) &&
        !references.contains(reference) else {
        fail("invalid reference")
      }
      references[reference] = true
    }
    if row.replaces is Some(old) {
      guard inspect && old != board.item_id else { fail("invalid replacement") }
      ignore(@core.ProjectLookup(old))
    }
  }
}

///|
fn ProjectCommand::project_observations(
  self : ProjectCommand,
  target : @app.WorkspaceRef,
  item : @app.WorkItemRef,
  reply : @app.WorkProjectsReply,
  inspect~ : Bool,
  link~ : Bool,
) -> Outcome {
  match reply {
    Refused(reason) => self.writer.fail(reason)
    Projects(rows) => {
      check_project_rows(target, item, rows, inspect~, link~) catch {
        _ =>
          return self.writer.fail(
            "Invalid GitHub Project reply. Check the server version.",
          )
      }
      if rows.is_empty() && self.writer.format is Text {
        self.writer.lines.push(
          Stdout(
            if inspect {
              "No visible active GitHub Project items."
            } else {
              "No saved GitHub Project links."
            },
          ),
        )
      }
      for row in rows {
        self.writer.record(WorkProject(row), project_observation_text(row))
      }
      self.writer.done(ExitCode::success())
    }
  }
}
