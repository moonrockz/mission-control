///|
/// A `project` or `workspace` command while it runs. It works with the server of one
/// instance and opens no view.
priv struct ProjectCommand {
  host : Host
  selection : Selection
  writer : Writer
}

///|
fn ProjectCommand::of(
  host : Host,
  request : @request.InstanceRequest,
) -> ProjectCommand raise @request.UsageError {
  {
    host,
    selection: Selection::of(request.instance, host.env_vars),
    writer: Writer::new(request.format),
  }
}

///|
/// Finds or starts the server. A server of another version is good, and the user gets a
/// line about it.
async fn ProjectCommand::server(
  self : ProjectCommand,
) -> ServerInfo raise LaunchFailure {
  let choice = port_choice(None, self.selection.name)
  let server = self.host.start(self.selection, choice)
  if server.version != @contracts.version() {
    self.writer.message(version_line(server, self.selection))
  }
  server
}

///|
/// Finds or starts the server, and gives it with its projects.
async fn ProjectCommand::projects(
  self : ProjectCommand,
) -> (ServerInfo, Array[@app.Project]) raise LaunchFailure {
  let server = self.server()
  let request = @proton_contract.EmptyRequest::{ }
  (server, self.host.call(server, @app.list_projects, request))
}

///|
fn ProjectCommand::launch_failure(
  self : ProjectCommand,
  failure : LaunchFailure,
) -> Outcome {
  self.writer.launch_failure(failure, option=self.selection.option)
}

///|
/// The end of a command whose argument does not select one project. The text has the
/// argument as the user typed it, and not the path that it means.
fn ProjectCommand::no_project(
  self : ProjectCommand,
  argument : String,
  error : @core.ProjectRefError,
) -> Outcome {
  match error {
    Ambiguous(name, matches) => {
      let rows = matches
        .iter()
        .map(project => [project.id.to_string(), project.path])
        .collect()
      let lines = [
        "\{matches.length()} projects match '\{name}'. Use the ID or the path:",
      ]
      for line in columns(rows) {
        lines.push("  \{line}")
      }
      self.writer.fail(lines.join("\n"))
    }
    NoMatch(_) | InvalidRef(_) =>
      self.writer.fail(
        "no project matches '\{argument}'. To see the projects: mission-control project list\{self.selection.option}",
      )
  }
}

///|
/// Reads the argument of the user. Without a current folder, an ID, a name and an
/// absolute path still have a meaning.
fn Host::project_ref(
  self : Host,
  argument : String,
) -> @core.ProjectRef raise @core.ProjectRefError {
  if self.working_folder() is Some(current) {
    return @core.ProjectRef(argument, current)
  }
  let platform = self.path_platform()
  let folder = text => {
    @core.FolderPath(text, platform) catch {
      _ => raise @core.ProjectRefError::InvalidRef(argument)
    }
  }
  let root = folder(if platform is Windows { "C:\\" } else { "/" })
  match @core.ProjectRef(argument, root) {
    ByPath(_) => ByPath(folder(argument))
    other => other
  }
}

///|
/// Finds the project that the argument of the user names. A path that is not in the list
/// can be another way to write one that is there. The path of the list comes first, so a
/// user can always name a project with it, and then no folder is read.
async fn Host::find_project(
  self : Host,
  projects : ArrayView[@app.Project],
  argument : String,
) -> @app.Project raise @core.ProjectRefError {
  let named = self.project_ref(argument)
  named.find(projects) catch {
    NoMatch(_) if named is ByPath(folder) =>
      @core.ProjectRef::ByPath((self.real_folder)(folder)).find(projects)
    error => raise error
  }
}

///|
/// The record of a project.
fn project_record(project : @app.Project) -> @output.Record {
  let { id, title, caption, name, backend, path, folder, added, opened, .. } = project
  Project({ id, title, caption, name, backend, path, folder, added, opened, })
}

///|
/// The display title, the URN ID and the path, such as
/// `docs (urn:mc:proj:docs-01234567) /work/docs`.
fn project_text(project : @app.Project) -> String {
  "\{project.title} (\{project.id}) \{project.path}"
}

///|
/// `project add`: adds a folder to the list.
async fn project_add(
  host : Host,
  request : @request.ProjectAddRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let path = host.folder(request.folder).to_string()
  let { project, addition, .. } = host.call(
    command.server(),
    @app.add_project,
    { path, title: request.title, caption: request.caption, },
  ) catch {
    failure => return command.launch_failure(failure)
  }
  let text = match addition {
    New => "Added \{project_text(project)}"
    AlreadyListed => "Already in the list: \{project_text(project)}"
  }
  // The record does not say that the project was in the list.
  if addition is AlreadyListed && request.instance.format is Jsonl {
    command.writer.message(text)
  }
  command.writer.record(project_record(project), text)
  command.writer.done(ExitCode::success())
}

///|
/// `project remove`: removes a project from the list. Its files stay.
async fn project_remove(
  host : Host,
  argument : String,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let found = host.find_project(projects, argument) catch {
    error => return command.no_project(argument, error)
  }
  let removed = host.call(server, @app.remove_project, found.id) catch {
    failure => return command.launch_failure(failure)
  }
  let { id, name, path, folder, .. } = removed
  let text = "Removed \{project_text(removed)}"
  command.writer.record(
    ProjectRemoved({ id, name, path, }),
    match folder {
      Present => "\{text}. Its files are still there."
      Missing => text
    },
  )
  command.writer.done(ExitCode::success())
}

///|
/// `project list`: shows the projects in the order of the list. Projects with one name
/// also show their parent folders.
async fn project_list(
  host : Host,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (_, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let rows = projects.map(project => {
    let title = project.title.to_string()
    [
      project.id.short_id(),
      match project.parent {
        Some(parent) => "\{title} (\{parent})"
        None => title
      },
      project.path,
      match project.folder {
        Present => ""
        Missing => "Folder not found"
      },
    ]
  })
  for i, line in columns(rows) {
    command.writer.record(project_record(projects[i]), line)
  }
  if projects.is_empty() {
    command.writer.message(
      "No projects. Add one: mission-control project add\{command.selection.option} <folder>",
    )
  }
  command.writer.done(ExitCode::success())
}

///|
/// `project show`: shows the details of a project, or of the nearest project that
/// contains the current folder.
async fn project_show(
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
  let rows = [
    ["ID", project.id.to_string()],
    ["Title", project.title.to_string()],
  ]
  if project.caption is Some(caption) {
    rows.push(["Caption", caption.to_string()])
  }
  rows.append([
    ["Name", project.name],
    ["Backend", project.backend.to_string()],
    ["Path", project.path],
    [
      "State",
      match project.folder {
        Present => "Folder found"
        Missing => "Folder not found"
      },
    ],
    ["Added", @output.time_text(project.added)],
    [
      "Last opened",
      match project.opened {
        Some(time) => @output.time_text(time)
        None => "never"
      },
    ],
  ])
  let lines = columns(rows)
  command.writer.record(project_record(project), lines.join("\n"))
  command.writer.done(ExitCode::success())
}
