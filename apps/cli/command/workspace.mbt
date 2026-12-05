///|
/// The checkout position of a workspace, formatted for a compact list row.
fn list_position_text(position : @app.Position) -> String {
  match position {
    Unversioned => "-"
    Unborn(line~) => "\{line} (unborn)"
    OnLine(line~, ..) => line.to_string()
    Detached(revision~) => "detached (\{revision.short()})"
  }
}

///|
/// The checkout position of a workspace, formatted for `workspace show`.
fn show_position_text(position : @app.Position) -> String {
  match position {
    Unversioned => "unversioned"
    Unborn(line~) => "\{line} (unborn)"
    OnLine(line~, revision~) => "\{line} (\{revision.short()})"
    Detached(revision~) => "detached (\{revision.short()})"
  }
}

///|
/// Plain-English description of an unavailable repository store.
fn unavailable_reason_text(reason : @app.UnavailableReason) -> String {
  match reason {
    StoreMissing => "the repository store was not found"
    BackendNotKnown(backend) => "unknown workspace backend '\{backend}'"
    ToolMissing => "the required VCS tool was not found"
    TimedOut => "inspecting the repository timed out"
    Failed(message) => message
  }
}

///|
/// Builds the failure message for an unavailable project workspace store, including any
/// remembered workspaces.
fn unavailable_message(
  project : @app.Project,
  reason : @app.UnavailableReason,
  remembered : ReadOnlyArray[@app.RememberedWorkspace],
) -> String {
  let lines = [
    "workspaces of \{project.title} are unavailable: \{unavailable_reason_text(reason)}",
  ]
  if !remembered.is_empty() {
    lines.push("Remembered workspaces:")
    let rows = remembered
      .iter()
      .map(ws => [ws.id.short_id(), ws.name.to_string(), ws.path])
      .collect()
    for line in columns(rows) {
      lines.push("  \{line}")
    }
  }
  lines.join("\n")
}

///|
/// The JSONL record of one workspace.
fn workspace_record(
  project : @app.Project,
  set : @app.WorkspaceSet,
  ws : @app.Workspace,
) -> @output.Record {
  Workspace({
    id: ws.id,
    project: project.id,
    name: ws.name,
    backend: ws.backend,
    folder: ws.folder,
    position: ws.position,
    path: ws.path,
    opened: ws.opened,
    is_default: ws.id == set.default_id(),
  })
}

///|
/// Resolves a workspace path string into a `FolderPath` on the host platform.
fn workspace_folder(
  path : String,
  platform : @core.Platform,
) -> @core.FolderPath? {
  Some(@core.FolderPath::FolderPath(path, platform)) catch {
    _ => None
  }
}

///|
/// Finds the workspace in `set` whose path contains `current` most closely (deepest path).
fn nearest_workspace_in_set(
  set : @app.WorkspaceSet,
  current : @core.FolderPath,
) -> (@app.Workspace, Int32)? {
  let platform = current.platform()
  let mut best : (@app.Workspace, Int32)? = None
  for ws in set.workspaces() {
    guard workspace_folder(ws.path, platform) is Some(root) else { continue }
    if root.contains(current) {
      let depth = root.to_string().length()
      match best {
        None => best = Some((ws, depth))
        Some((_, best_depth)) if depth > best_depth => best = Some((ws, depth))
        _ => ()
      }
    }
  }
  best
}

///|
/// Finds the project and live workspaces that contain the host's current working folder,
/// checking both direct project paths and peer workspaces (such as linked Git worktrees).
async fn Host::current_project_workspaces(
  self : Host,
  server : ServerInfo,
  projects : ArrayView[@app.Project],
) -> (@app.Project, @app.ProjectWorkspaces)? raise LaunchFailure {
  guard self.working_folder() is Some(raw_current) else { return None }
  let current = (self.real_folder)(raw_current)
  let mut best : (@app.Project, @app.ProjectWorkspaces, Int32)? = None
  let folder_backend = @app.BackendId::folder()
  // Check non-folder projects (e.g. Git repos) via live workspaces so linked worktrees
  // outside the main checkout folder are discovered.
  for project in projects {
    if project.backend != folder_backend {
      let result = self.call(server, @app.list_workspaces, project.id)
      if result is Populated(set) &&
        nearest_workspace_in_set(set, current) is Some((_, depth)) {
        match best {
          None => best = Some((project, result, depth))
          Some((_, _, best_depth)) if depth > best_depth =>
            best = Some((project, result, depth))
          _ => ()
        }
      }
    }
  }
  // Also consider the nearest project path match (covers plain-folder projects and
  // unavailable/empty repositories whose main folder contains `current`).
  if @core.nearest_project(projects, current) is Some(project) {
    let depth = project.path.length()
    let should_use = match best {
      None => true
      Some((best_project, _, best_depth)) =>
        best_project.id != project.id && depth > best_depth
    }
    if should_use {
      let result = self.call(server, @app.list_workspaces, project.id)
      best = Some((project, result, depth))
    }
  }
  best.map(found => (found.0, found.1))
}

///|
/// Splits `<project>/<workspace>` when the argument is not a URN or path.
fn split_project_workspace(argument : String) -> (String, String)? {
  if argument.has_prefix("urn:mc:ws:") ||
    argument.has_prefix("/") ||
    argument.has_prefix("./") ||
    argument.has_prefix("../") ||
    argument.contains("\\") {
    return None
  }
  match argument.find("/") {
    Some(at) if at > 0 && at + 1 < argument.length() =>
      Some((argument[:at].to_owned(), argument[at + 1:].to_owned()))
    _ => None
  }
}

///|
/// Outcome of looking up one workspace inside a workspace set.
priv enum WorkspaceLookup {
  Found(@app.Workspace)
  Missing
  Ambiguous(Array[@app.Workspace])
}

///|
/// Matches a workspace argument inside a `WorkspaceSet` by full URN, unique short ID,
/// or workspace name.
fn match_workspace(
  set : @app.WorkspaceSet,
  argument : String,
) -> WorkspaceLookup {
  let workspaces = set.workspaces()
  for ws in workspaces {
    if ws.id.to_string() == argument {
      return Found(ws)
    }
  }
  let by_short : Array[@app.Workspace] = []
  for ws in workspaces {
    if ws.id.short_id() == argument {
      by_short.push(ws)
    }
  }
  match by_short {
    [one] => return Found(one)
    [_, _, ..] => return Ambiguous(by_short)
    [] => ()
  }
  let by_name : Array[@app.Workspace] = []
  for ws in workspaces {
    if ws.name.to_string() == argument {
      by_name.push(ws)
    }
  }
  match by_name {
    [one] => Found(one)
    [_, _, ..] => Ambiguous(by_name)
    [] => Missing
  }
}

///|
/// Formats an ambiguous workspace error listing all candidates.
fn ProjectCommand::ambiguous_workspace(
  self : ProjectCommand,
  argument : String,
  matches : Array[@app.Workspace],
) -> Outcome {
  let rows = matches.map(ws => [ws.id.to_string(), ws.path])
  let lines = [
    "\{matches.length()} workspaces match '\{argument}'. Use the URN ID:",
  ]
  for line in columns(rows) {
    lines.push("  \{line}")
  }
  self.writer.fail(lines.join("\n"))
}

///|
/// Guidance shown when a repository project has zero workspaces.
fn empty_workspace_hint(project : @app.Project) -> String {
  if project.backend == @app.BackendId::git() {
    "Run `git worktree add <path>` to create a workspace."
  } else {
    "Create a checkout for this repository to add a workspace."
  }
}

///|
/// `workspace list`: lists the peer workspaces of a project, or of the project containing
/// the current directory.
async fn workspace_list(
  host : Host,
  argument : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let (project, result) = match argument {
    Some(argument) => {
      let project = host.find_project(projects, argument) catch {
        error => return command.no_project(argument, error)
      }
      let result = host.call(server, @app.list_workspaces, project.id) catch {
        failure => return command.launch_failure(failure)
      }
      (project, result)
    }
    None => {
      let current = host.current_project_workspaces(server, projects) catch {
        failure => return command.launch_failure(failure)
      }
      guard current is Some(found) else {
        return command.writer.fail(
          "no project contains \{host.working_dir}. To add a project: mission-control project add\{command.selection.option} <folder>",
        )
      }
      found
    }
  }
  match result {
    Populated(set) => {
      let workspaces = set.workspaces()
      let rows = workspaces
        .iter()
        .map(ws => {
          [
            ws.id.short_id(),
            ws.name.to_string(),
            ws.backend.to_string(),
            list_position_text(ws.position),
            ws.path,
            match ws.folder {
              Present => ""
              Missing => "Folder not found"
            },
          ]
        })
        .collect()
      for i, line in columns(rows) {
        command.writer.record(
          workspace_record(project, set, workspaces[i]),
          line,
        )
      }
      command.writer.done(ExitCode::success())
    }
    Empty => {
      command.writer.message(
        "No workspaces in \{project.title}. \{empty_workspace_hint(project)}",
      )
      command.writer.done(ExitCode::success())
    }
    Unavailable(reason~, remembered~) =>
      command.writer.fail(unavailable_message(project, reason, remembered))
  }
}

///|
/// Writes the details of one workspace and completes with exit code 0.
fn ProjectCommand::write_workspace_details(
  self : ProjectCommand,
  project : @app.Project,
  set : @app.WorkspaceSet,
  ws : @app.Workspace,
) -> Outcome {
  let lines = columns([
    ["ID", ws.id.to_string()],
    ["Project", project.id.to_string()],
    ["Name", ws.name.to_string()],
    ["Backend", ws.backend.to_string()],
    ["Position", show_position_text(ws.position)],
    [
      "State",
      match ws.folder {
        Present => "Folder found"
        Missing => "Folder not found"
      },
    ],
    ["Path", ws.path],
    ["Default", if ws.id == set.default_id() { "yes" } else { "no" }],
    [
      "Last opened",
      match ws.opened {
        Some(time) => @output.time_text(time)
        None => "never"
      },
    ],
  ])
  self.writer.record(workspace_record(project, set, ws), lines.join("\n"))
  self.writer.done(ExitCode::success())
}

///|
/// `workspace show`: prints the details of one workspace, or of the workspace containing
/// the current directory.
async fn workspace_show(
  host : Host,
  argument : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  match argument {
    None => {
      guard host.working_folder() is Some(raw_current) else {
        return command.writer.fail(
          "no project contains \{host.working_dir}. To add a project: mission-control project add\{command.selection.option} <folder>",
        )
      }
      let current = (host.real_folder)(raw_current)
      let found = host.current_project_workspaces(server, projects) catch {
        failure => return command.launch_failure(failure)
      }
      guard found is Some((project, result)) else {
        return command.writer.fail(
          "no project contains \{host.working_dir}. To add a project: mission-control project add\{command.selection.option} <folder>",
        )
      }
      match result {
        Populated(set) =>
          match nearest_workspace_in_set(set, current) {
            Some((ws, _)) => command.write_workspace_details(project, set, ws)
            None =>
              command.writer.fail(
                "no workspace in \{project.title} contains \{host.working_dir}. To see the workspaces: mission-control workspace list\{command.selection.option} \{project.id.short_id()}",
              )
          }
        Empty =>
          command.writer.fail(
            "no workspaces in \{project.title}. \{empty_workspace_hint(project)}",
          )
        Unavailable(reason~, remembered~) =>
          command.writer.fail(unavailable_message(project, reason, remembered))
      }
    }
    Some(argument) if argument.has_prefix("urn:mc:ws:") => {
      let target_id = @app.WorkspaceId::WorkspaceId(argument) catch {
        _ => return command.writer.fail("no workspace matches '\{argument}'.")
      }
      // A full workspace URN resolves across all projects.
      for project in projects {
        let result = host.call(server, @app.list_workspaces, project.id) catch {
          failure => return command.launch_failure(failure)
        }
        if result is Populated(set) && set.get(target_id) is Some(ws) {
          return command.write_workspace_details(project, set, ws)
        }
      }
      command.writer.fail("no workspace matches '\{argument}'.")
    }
    Some(argument) => {
      let (project, workspace_arg, result) = match
        split_project_workspace(argument) {
        Some((project_arg, workspace_arg)) => {
          let project = host.find_project(projects, project_arg) catch {
            error => return command.no_project(project_arg, error)
          }
          let result = host.call(server, @app.list_workspaces, project.id) catch {
            failure => return command.launch_failure(failure)
          }
          (project, workspace_arg, result)
        }
        None => {
          let current = host.current_project_workspaces(server, projects) catch {
            failure => return command.launch_failure(failure)
          }
          guard current is Some((project, result)) else {
            return command.writer.fail(
              "no project contains \{host.working_dir}. Use '<project>/<workspace>' or run from inside a project.",
            )
          }
          (project, argument, result)
        }
      }
      match result {
        Populated(set) =>
          match match_workspace(set, workspace_arg) {
            Found(ws) => command.write_workspace_details(project, set, ws)
            Ambiguous(matches) =>
              command.ambiguous_workspace(workspace_arg, matches)
            Missing =>
              command.writer.fail(
                "no workspace matches '\{argument}' in \{project.title}. To see the workspaces: mission-control workspace list\{command.selection.option} \{project.id.short_id()}",
              )
          }
        Empty =>
          command.writer.fail(
            "no workspace matches '\{argument}' because \{project.title} has no workspaces. \{empty_workspace_hint(project)}",
          )
        Unavailable(reason~, remembered~) =>
          command.writer.fail(unavailable_message(project, reason, remembered))
      }
    }
  }
}
