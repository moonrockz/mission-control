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
  guard self.current_project_target(server, projects) is Some((project, _)) else {
    return None
  }
  Some((project, self.call(server, @app.list_workspaces, project.id)))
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
    "Run `mission-control workspace add <project> <path>` to track an existing checkout."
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
/// Outcome of resolving a workspace argument for `workspace show` or `workspace sources`.
priv enum ResolvedWorkspace {
  Target(@app.Project, @app.WorkspaceSet, @app.Workspace)
  Failed(Outcome)
}

///|
/// Resolves an optional workspace argument (`None` = current folder, `urn:mc:ws:...`,
/// `<project>/<workspace>`, or `<workspace>` in the current project).
async fn ProjectCommand::resolve_workspace(
  self : ProjectCommand,
  host : Host,
  server : ServerInfo,
  projects : ArrayView[@app.Project],
  argument : String?,
) -> ResolvedWorkspace noraise {
  match argument {
    None => {
      guard host.working_folder() is Some(raw_current) else {
        return Failed(
          self.writer.fail(
            "no project contains \{host.working_dir}. To add a project: mission-control project add\{self.selection.option} <folder>",
          ),
        )
      }
      let current = (host.real_folder)(raw_current)
      let found = host.current_project_workspaces(server, projects) catch {
        failure => return Failed(self.launch_failure(failure))
      }
      guard found is Some((project, result)) else {
        return Failed(
          self.writer.fail(
            "no project contains \{host.working_dir}. To add a project: mission-control project add\{self.selection.option} <folder>",
          ),
        )
      }
      match result {
        Populated(set) =>
          match nearest_workspace_in_set(set, current) {
            Some((ws, _)) => Target(project, set, ws)
            None =>
              Failed(
                self.writer.fail(
                  "no workspace in \{project.title} contains \{host.working_dir}. To see the workspaces: mission-control workspace list\{self.selection.option} \{project.id.short_id()}",
                ),
              )
          }
        Empty =>
          Failed(
            self.writer.fail(
              "no workspaces in \{project.title}. \{empty_workspace_hint(project)}",
            ),
          )
        Unavailable(reason~, remembered~) =>
          Failed(
            self.writer.fail(unavailable_message(project, reason, remembered)),
          )
      }
    }
    Some(argument) if argument.has_prefix("urn:mc:ws:") => {
      let target_id = @app.WorkspaceId::WorkspaceId(argument) catch {
        _ =>
          return Failed(self.writer.fail("no workspace matches '\{argument}'."))
      }
      // A full workspace URN resolves across all projects.
      for project in projects {
        let result = host.call(server, @app.list_workspaces, project.id) catch {
          failure => return Failed(self.launch_failure(failure))
        }
        if result is Populated(set) && set.get(target_id) is Some(ws) {
          return Target(project, set, ws)
        }
      }
      Failed(self.writer.fail("no workspace matches '\{argument}'."))
    }
    Some(argument) => {
      let (project, workspace_arg, result) = match
        split_project_workspace(argument) {
        Some((project_arg, workspace_arg)) => {
          let project = host.find_project(projects, project_arg) catch {
            error => return Failed(self.no_project(project_arg, error))
          }
          let result = host.call(server, @app.list_workspaces, project.id) catch {
            failure => return Failed(self.launch_failure(failure))
          }
          (project, workspace_arg, result)
        }
        None => {
          let current = host.current_project_workspaces(server, projects) catch {
            failure => return Failed(self.launch_failure(failure))
          }
          guard current is Some((project, result)) else {
            return Failed(
              self.writer.fail(
                "no project contains \{host.working_dir}. Use '<project>/<workspace>' or run from inside a project.",
              ),
            )
          }
          (project, argument, result)
        }
      }
      match result {
        Populated(set) =>
          match match_workspace(set, workspace_arg) {
            Found(ws) => Target(project, set, ws)
            Ambiguous(matches) =>
              Failed(self.ambiguous_workspace(workspace_arg, matches))
            Missing =>
              Failed(
                self.writer.fail(
                  "no workspace matches '\{argument}' in \{project.title}. To see the workspaces: mission-control workspace list\{self.selection.option} \{project.id.short_id()}",
                ),
              )
          }
        Empty =>
          Failed(
            self.writer.fail(
              "no workspace matches '\{argument}' because \{project.title} has no workspaces. \{empty_workspace_hint(project)}",
            ),
          )
        Unavailable(reason~, remembered~) =>
          Failed(
            self.writer.fail(unavailable_message(project, reason, remembered)),
          )
      }
    }
  }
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
  match command.resolve_workspace(host, server, projects, argument) {
    Target(project, set, ws) =>
      command.write_workspace_details(project, set, ws)
    Failed(outcome) => outcome
  }
}

///|
fn source_row(source : @app.WorkspaceSource) -> Array[String] {
  match source {
    InTree(src) => {
      let status = match src.status {
        Available => "available"
        EscapesWorkspace => "escapes-workspace"
        Unavailable(reason) => "unavailable (\{reason})"
      }
      [
        src.id.short_id(),
        src.name.to_string(),
        "-",
        src.role.wire_name(),
        "in-tree",
        src.access.wire_name(),
        status,
        src.path,
      ]
    }
    Mounted(Resolved(m)) => {
      let status = match m.status {
        Available => "available"
        Missing => "missing"
        Unavailable(reason) => "unavailable (\{reason})"
      }
      [
        m.id.short_id(),
        m.name.to_string(),
        "-",
        m.role.wire_name(),
        m.trust.wire_name(),
        m.access.wire_name(),
        status,
        m.resolved_path,
      ]
    }
    Mounted(Refused(m)) =>
      [
        m.id.short_id(),
        m.name.to_string(),
        "-",
        m.role.map(r => r.wire_name()).unwrap_or("-"),
        m.trust.wire_name(),
        "-",
        "refused",
        "\{@core.mount_refusal_summary(m.reason)} (\{m.origin})",
      ]
    Bundle(b) => {
      let status = match b.status {
        Available => "available"
        EscapesContainer => "escapes-container"
        Unavailable(reason) => "unavailable (\{reason})"
      }
      let scope = match b.container {
        Workspace => "in-tree"
        Mount(_) => "mounted"
      }
      let kind = match b.kind {
        Okf(version~) => "OKF \{version}"
        Folder => "Folder"
      }
      [
        b.id.short_id(),
        b.name.to_string(),
        kind,
        @app.SourceRole::KnowledgeBase.wire_name(),
        scope,
        b.access.wire_name(),
        status,
        b.path,
      ]
    }
  }
}

///|
/// The limit of a discovery problem, such as `its depth limit of 32`.
fn discovery_limit_text(limit : @app.DiscoveryLimit) -> String {
  match limit {
    Folders(value) => "its folder limit of \{value}"
    Depth(value) => "its depth limit of \{value}"
    Names(value) => "its limit of \{value} top-level names"
  }
}

///|
/// The container of a discovery problem: `the workspace`, or `mount` and the
/// name of the mount. The text has the mount identifier when `sources` has no
/// mount with that identifier.
fn discovery_container_text(
  container : @app.BundleContainer,
  sources : ReadOnlyArray[@app.WorkspaceSource],
) -> String {
  match container {
    Workspace => "the workspace"
    Mount(id) => {
      for source in sources {
        match source {
          Mounted(Resolved(mount)) if mount.id == id =>
            return "mount \{mount.name.to_string()}"
          Mounted(Refused(mount)) if mount.id == id =>
            return "mount \{mount.name.to_string()}"
          _ => ()
        }
      }
      "mount \{id.to_string()}"
    }
  }
}

///|
fn source_problem_text(
  problem : @app.SourceProblem,
  sources : ReadOnlyArray[@app.WorkspaceSource],
) -> String {
  match problem {
    ConfigReadFailed(origin~, reason~) =>
      "Problem: cannot read \{origin}: \{reason}"
    ConfigParseFailed(origin~, reason~) =>
      "Problem: cannot parse \{origin}: \{reason}"
    ConfigTooLarge(origin~) =>
      "Problem: \{origin} exceeds the 1 MiB configuration size limit"
    InvalidMountName(origin~, name~, ..) =>
      "Problem: invalid mount name '\{name}' in \{origin}"
    InvalidBundleEntry(origin~, name~, reason~) =>
      "Problem: invalid bundle entry '\{name}' in \{origin}: \{reason}"
    InvalidDiscoverySetting(origin~, key~, reason~) =>
      "Problem: invalid discovery setting '\{key}' in \{origin}: \{reason}"
    DiscoveryLimitReached(strategy~, container~, limit~) => {
      let scope_text = discovery_container_text(container, sources)
      "Problem: discovery strategy '\{strategy}' reached \{discovery_limit_text(limit)} in \{scope_text}"
    }
    DiscoveryScopeUnreadable(strategy~, container~, reason~) => {
      let scope_text = discovery_container_text(container, sources)
      "Problem: discovery strategy '\{strategy}' cannot read \{scope_text}: \{reason}"
    }
  }
}

///|
/// `workspace sources`: lists the composed in-tree, mounted and bundle sources
/// of one workspace, writing configuration problems to stderr (or `workspace.source.problem`
/// JSONL records).
async fn workspace_sources(
  host : Host,
  argument : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let (project, ws) = match
    command.resolve_workspace(host, server, projects, argument) {
    Target(project, _, ws) => (project, ws)
    Failed(outcome) => return outcome
  }
  let reply = host.call(server, @app.list_workspace_sources, {
    project: project.id,
    workspace: ws.id,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  let rows = reply.sources.iter().map(source_row).collect()
  for i, line in columns(rows) {
    command.writer.record(
      WorkspaceSource({ workspace: reply.workspace, source: reply.sources[i], }),
      line,
    )
  }
  for problem in reply.problems {
    command.writer.stderr_record(
      WorkspaceSourceProblem({ workspace: reply.workspace, problem, }),
      source_problem_text(problem, reply.sources),
    )
  }
  command.writer.done(ExitCode::success())
}

///|
fn write_mutation_result(
  command : ProjectCommand,
  project : @app.Project,
  mutation : @app.WorkspaceMutation,
) -> Outcome {
  match mutation.workspaces {
    Populated(set) => {
      let rows = set
        .workspaces()
        .iter()
        .map(ws => {
          [
            ws.id.short_id(),
            ws.backend.to_string(),
            list_position_text(ws.position),
            ws.path,
          ]
        })
        .collect()
      let lines = columns(rows)
      for i, ws in set.workspaces() {
        command.writer.record(workspace_record(project, set, ws), lines[i])
      }
    }
    Empty | Unavailable(..) => command.writer.message(mutation.detail)
  }
  command.writer.done(ExitCode::success())
}

///|
/// `workspace create`: creates a linked Git worktree for a project through the
/// instance server.
async fn workspace_create(
  host : Host,
  request : @request.WorkspaceCreateRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match request.project {
    Some(arg) =>
      host.find_project(projects, arg) catch {
        error => return command.no_project(arg, error)
      }
    None => {
      let current = host.current_project_workspaces(server, projects) catch {
        failure => return command.launch_failure(failure)
      }
      match current {
        Some((p, _)) => p
        None =>
          return command.writer.fail(
            "no project contains \{host.working_dir}. Pass --project <project> or run inside a Git project.",
          )
      }
    }
  }
  let resolved_path = host.folder(request.path).to_string()
  let mutation = host.call(server, @app.create_workspace, {
    project: project.id,
    path: resolved_path,
    branch: request.branch,
    start_point: request.start_point,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  write_mutation_result(command, project, mutation)
}

///|
/// `workspace rename`: renames the active Git branch of a workspace.
async fn workspace_rename(
  host : Host,
  request : @request.WorkspaceRenameRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let (project, ws) = match
    command.resolve_workspace(host, server, projects, request.workspace) {
    Target(project, _, ws) => (project, ws)
    Failed(outcome) => return outcome
  }
  let mutation = host.call(server, @app.rename_workspace, {
    workspace: { project: project.id, workspace: ws.id, },
    new_branch: request.new_branch,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  write_mutation_result(command, project, mutation)
}

///|
/// `workspace reset`: resets a Git workspace to a target ref or HEAD.
async fn workspace_reset(
  host : Host,
  request : @request.WorkspaceResetRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let (project, ws) = match
    command.resolve_workspace(host, server, projects, request.workspace) {
    Target(project, _, ws) => (project, ws)
    Failed(outcome) => return outcome
  }
  let mutation = host.call(server, @app.reset_workspace, {
    workspace: { project: project.id, workspace: ws.id, },
    target: request.target,
    hard: request.hard,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  write_mutation_result(command, project, mutation)
}

///|
/// `workspace delete`: removes a non-default Git worktree workspace.
async fn workspace_delete(
  host : Host,
  request : @request.WorkspaceDeleteRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let (project, ws) = match
    command.resolve_workspace(host, server, projects, Some(request.workspace)) {
    Target(project, _, ws) => (project, ws)
    Failed(outcome) => return outcome
  }
  let mutation = host.call(server, @app.delete_workspace, {
    workspace: { project: project.id, workspace: ws.id, },
    force: request.force,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  write_mutation_result(command, project, mutation)
}

///|
async fn workspace_add(
  host : Host,
  arg : String,
  path : @request.TargetPath,
  options : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, options)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = host.find_project(projects, arg) catch {
    error => return command.no_project(arg, error)
  }
  let resolved = host.folder(path).to_string()
  let mutation = host.call(server, @app.bind_workspace, {
    project: project.id,
    path: resolved,
    branch: None,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  write_mutation_result(command, project, mutation)
}

///|
async fn workspace_forget(
  host : Host,
  arg : String,
  options : @request.InstanceRequest,
) -> Outcome {
  let command = ProjectCommand::of(host, options)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  guard split_project_workspace(arg) is Some((name, key)) else {
    return command.writer.fail("Expected PROJECT/WORKSPACE.")
  }
  let project = host.find_project(projects, name) catch {
    error => return command.no_project(name, error)
  }
  let choices = host.call(server, @app.read_workspace_choices, {
    project: project.id,
    source: Saved,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  let result = host.call(server, @app.list_workspaces, project.id) catch {
    failure => return command.launch_failure(failure)
  }
  let workspace = match result {
    Populated(set) =>
      match match_workspace(set, key) {
        Found(ws) => ws.id
        Ambiguous(matches) => return command.ambiguous_workspace(key, matches)
        Missing =>
          return command.writer.fail(
            "No registered workspace matches '\{arg}'.",
          )
      }
    Unavailable(remembered~, reason~) => {
      let matches = remembered.filter(ws => {
        ws.id.to_string() == key || ws.id.short_id() == key
      })
      guard matches.length() == 1 else {
        return command.writer.fail(
          unavailable_message(project, reason, remembered),
        )
      }
      matches[0].id
    }
    Empty => return command.writer.fail(empty_workspace_hint(project))
  }
  let mutation = host.call(server, @app.forget_workspace, {
    workspace: { project: project.id, workspace, },
    revision: choices.revision,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  write_mutation_result(command, project, mutation)
}
