///|
/// One interactive command. Never pass temporary answers through the result log.
priv struct IssueSession {
  host : Host
  server : ServerInfo
  target : @app.WorkspaceRef
  mut ended : Bool
}

///|
/// Terminal escapes and directional controls must not disguise a prompt.
fn issue_terminal(text : String) -> String {
  let out = StringBuilder()
  for c in text {
    match c {
      '\n' => out.write_char(c)
      '\u0000'..<='\u001f'
      | '\u007f'..<='\u009f'
      | '\u202a'..<='\u202e'
      | '\u2066'..<='\u2069' =>
        out.write_string("U+" + c.to_int().to_string(radix=16))
      _ => out.write_char(c)
    }
  }
  out.to_string()
}

///|
async fn IssueSession::say(self : IssueSession, text : String) -> Unit noraise {
  (self.host.write)(Stdout(issue_terminal(text)))
}

///|
async fn IssueSession::ask(
  self : IssueSession,
  prompt : String,
) -> String raise LaunchFailure {
  guard !self.ended && self.host.read_stdin_line is Some(read) else {
    self.ended = true
    return ""
  }
  self.say(prompt)
  match (read() catch { _ => raise Refused("Could not read your answer.") }) {
    Some(Line(text)) => text.trim().to_owned()
    Some(Oversized) => raise Refused("Answer too long. Use a shorter excerpt.")
    None => {
      self.ended = true
      ""
    }
  }
}

///|
async fn[T] IssueSession::choose(
  self : IssueSession,
  prompt : String,
  options : Array[(String, T)],
  enter~ : String = "go back",
) -> T? raise LaunchFailure {
  if self.ended {
    return None
  }
  for i, option in options {
    self.say("\{i+1}. " + option.0)
  }
  while !self.ended {
    let answer = self.ask(prompt + " (number or Enter to " + enter + ")")
    if answer.is_empty() {
      return None
    }
    for i, option in options {
      if answer == (i + 1).to_string() ||
        answer.to_lower() == option.0.to_lower() {
        return Some(option.1)
      }
    }
    self.say("Choose a listed option.")
  }
  None
}

///|
async fn IssueSession::confirm(
  self : IssueSession,
  prompt : String,
) -> Bool raise LaunchFailure {
  self.ask(prompt + " [yes/No]").to_lower() == "yes"
}

///|
async fn IssueSession::request(
  self : IssueSession,
  action : @app.IssuePlanAction,
) -> @app.IssuePlanReply raise LaunchFailure {
  self.host.call(self.server, @app.issue_plan, { target: self.target, action, })
}

///|
fn IssueSession::identity(
  self : IssueSession,
  row : @app.IssuePlanRow,
) -> @app.WorkItemRef raise LaunchFailure {
  guard row.work.source is Issue(issue) else {
    raise Refused("Expected a GitHub issue.")
  }
  let id = @core.IssueKey(self.target, issue.node_id).work_item() catch {
    _ => raise Refused("Could not verify the issue identity.")
  }
  guard row.work.id is None || row.work.id == Some(id) else {
    raise Refused("Work item mismatch. Inspect the issue again.")
  }
  id
}

///|
async fn IssueSession::inspect_issue(
  self : IssueSession,
  locator : @core.IssueLocator,
  expected? : @app.WorkItemRef,
) -> @app.WorkItemRef? raise LaunchFailure {
  let response = self.request(Inspect(locator.url()))
  guard response.rows.length() == 1 &&
    response.rows[0].work.source is Issue(issue) &&
    issue.url.to_lower() == locator.url().to_lower() else {
    raise Refused("Could not verify the selected GitHub URL. Inspect it again.")
  }
  let row = response.rows[0]
  let id = self.identity(row)
  if expected is Some(assignment) && id != assignment {
    self.say("The assignment now points to a different issue. Refresh Today.")
    return None
  }
  self.say(work_text(row.work))
  self.say(
    "Save the title, state, source and time privately. GitHub stays unchanged.",
  )
  guard self.choose("Track this issue?", [
      ("Track only", false),
      ("Track and continue", true),
    ])
    is Some(proceed) else {
    return None
  }
  let tracked = self.request(Track(issue.url, issue.node_id))
  guard tracked.rows.length() == 1 &&
    tracked.rows[0].work.id == Some(id) &&
    self.identity(tracked.rows[0]) == id else {
    raise Refused("Could not verify the saved item. Run work list to check it.")
  }
  self.say("Tracked · " + id.to_string())
  if proceed {
    Some(id)
  } else {
    None
  }
}

///|
async fn IssueSession::run(
  self : IssueSession,
  start : @request.PlanStart,
) -> Unit raise LaunchFailure {
  self.say(
    "Intent · Plan · " +
    self.target.project.to_string() +
    "/" +
    self.target.workspace.to_string(),
  )
  match start {
    Open(id) => self.selected(id)
    Inspect(locator) =>
      if self.inspect_issue(locator) is Some(id) {
        self.selected(id)
      }
    Saved => self.pick_issue()
  }
}

///|
priv enum IssueEntry {
  Paste
  Assignment(@core.IssueLocator, @app.WorkItemRef?)
  SavedItem(@app.WorkItemRef)
}

///|
/// A connected work report can also include unassigned read-only items.
/// Only a live GitHub assignment to its authenticated actor belongs on Today.
fn github_assignment(
  report : @app.WorkspaceWorkReport,
  item : @app.WorkItem,
) -> Bool {
  report.configured &&
  report.actor is Authenticated(login~, sources~) &&
  sources.contains(GitHub) &&
  report.sources.iter().any(s => s.kind is GitHub && s.status is Available(..)) &&
  item.source_kind is GitHub &&
  item.kind is Issue &&
  item.assignee is Some(assigned) &&
  !assigned.is_empty() &&
  assigned.to_lower() == login.to_lower()
}

///|
async fn IssueSession::pick_issue(
  self : IssueSession,
) -> Unit raise LaunchFailure {
  while !self.ended {
    let saved = self.request(List)
    let ids = Map([])
    for row in saved.rows {
      let id = self.identity(row)
      guard row.work.id == Some(id) && !ids.contains(id) else {
        raise Refused("Ambiguous work item. Check the workspace and refresh.")
      }
      ids[id] = true
    }
    let options : Array[(String, IssueEntry)] = [
      ("Paste a GitHub issue URL", Paste),
    ]
    let assignments = try
      self.host.call(self.server, @app.list_workspace_work, self.target)
    catch {
      _ => {
        self.say(
          "Assignments unavailable. Check your connection and work sources.",
        )
        None
      }
    } noraise {
      result => Some(result)
    }
    let assigned = Map([])
    if assignments is Some(report) && report.workspace == self.target.workspace {
      for source in report.sources {
        if source.kind is GitHub && source.status is Unavailable(reason~) {
          self.say("GitHub assignments unavailable · " + reason)
        }
      }
      for item in report.items {
        guard github_assignment(report, item) &&
          item.url is Some(url) &&
          @core.IssueLocator::parse(url) is Some(locator) else {
          continue
        }
        // Keep URL-only assignments distinct until the provider verifies the node.
        let mut start : IssueEntry = Assignment(locator, None)
        if item.github_node is Some(node) {
          let id = @core.IssueKey(self.target, node).work_item() catch {
            _ => continue
          }
          if assigned.contains(id) {
            continue
          }
          assigned[id] = true
          start = if ids.contains(id) {
            SavedItem(id)
          } else {
            Assignment(locator, Some(id))
          }
        }
        options.push(
          ("Today · Assigned to you · " + item.title + " · " + url, start),
        )
      }
    }
    for row in saved.rows {
      guard row.work.source is Issue(issue) &&
        row.work.id is Some(id) &&
        !assigned.contains(id) else {
        continue
      }
      let label = if row.followed {
        "Today · Following"
      } else {
        "Plan · Tracked"
      }
      options.push(
        (label + " · " + issue.title + " · " + issue.url, SavedItem(id)),
      )
    }
    guard self.choose("Open an issue", options, enter="finish") is Some(choice) else {
      return
    }
    match choice {
      Paste => {
        let url = self.ask("GitHub issue URL")
        guard @core.IssueLocator::parse(url) is Some(locator) else {
          self.say("Use https://github.com/OWNER/REPO/issues/NUMBER.")
          continue
        }
        if self.inspect_issue(locator) is Some(id) {
          self.selected(id)
        }
      }
      Assignment(locator, expected) =>
        if self.inspect_issue(locator, expected?) is Some(id) {
          self.selected(id)
        }
      SavedItem(id) => self.selected(id)
    }
  }
}
