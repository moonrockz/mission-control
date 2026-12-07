///|
let comments_log : String = ".mission-control/comments.jsonl"

///|
let binding_log : String = ".mission-control/resources.jsonl"

///|
let proposal_text : String = "# Add thing\n\nThe score of a proposal SHALL be at least 80.\n\n## Impact\n\nNone.\n"

///|
priv struct Workspace {
  root : @core.FolderPath
  server : @server.RunningServer
  mut workspace : @app.WorkspaceRef?
  mut proposal : @app.TreePath?
  mut archived : @app.TreePath?
  mut original_thread : @app.CommentId?
  mut listed : @app.WorkspaceComments?
  mut logs_before_list : (Bytes, Bytes)?
}

///|
async fn with_workspace(run : async (Workspace) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let folder = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-resource-")),
    platform,
  )
  defer @server.remove_tree(folder)
  let root = folder.join_tree(@app.TreePath("workspace"))
  @fs.mkdir(root.to_string())
  let home = folder.join_tree(@app.TreePath("home"))
  let instance = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": home.to_string(),
  }).instance(@app.InstanceName::dev())
  let ready = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(group => {
    let serving = group.spawn(no_wait=true, () => {
      @server.serve(
        {
          folder: instance,
          port: Free,
          version: @contracts.Version::current(),
        },
        running => ignore(ready.try_put(running) catch { _ => false }),
        reads=group,
      )
    })
    let server = ready.get()
    run({
      root,
      server,
      workspace: None,
      proposal: None,
      archived: None,
      original_thread: None,
      listed: None,
      logs_before_list: None,
    })
    server.stop()
    serving.wait()
  })
}

///|
fn Workspace::at(self : Workspace, path : @app.TreePath) -> String {
  self.root.join_tree(path).to_string()
}

///|
async fn Workspace::write(
  self : Workspace,
  path : @app.TreePath,
  text : String,
) -> Unit {
  let file = self.root.join_tree(path)
  guard file.parent() is Some(parent) else { fail("Expected a file path") }
  @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
  @fs.write_file(file.to_string(), text)
}

///|
fn Workspace::proposal(self : Workspace) -> @app.TreePath raise {
  guard self.proposal is Some(path) else {
    fail("The proposal was not written")
  }
  path
}

///|
fn Workspace::archived(self : Workspace) -> @app.TreePath raise {
  guard self.archived is Some(path) else {
    fail("The proposal was not archived")
  }
  path
}

///|
async fn Workspace::registered(self : Workspace) -> @app.WorkspaceRef {
  if self.workspace is Some(workspace) {
    return workspace
  }
  let added = self.server.call(@app.add_project, {
    path: self.root.to_string(),
    title: None,
    caption: None,
  })
  let listed = self.server.call(@app.list_workspaces, added.project.id)
  guard listed is Populated(set) else { fail("The project has no workspace") }
  let workspace : @app.WorkspaceRef = {
    project: added.project.id,
    workspace: set.default_id(),
  }
  self.workspace = Some(workspace)
  workspace
}

///|
async fn Workspace::read_document(
  self : Workspace,
  path : @app.TreePath,
) -> @text.DocumentText {
  let reply = self.server.call(@app.read_document_text, {
    workspace: self.registered(),
    path: path.to_string(),
  })
  @text.DocumentText::of_document_text(reply.text)
}

///|
async fn Workspace::add_comment(
  self : Workspace,
  target : @app.CommentTarget,
  body : String,
) -> @app.WorkspaceComments {
  self.server.call(@app.add_comment, {
    workspace: self.registered(),
    target,
    text: body,
  })
}

///|
async fn Workspace::document_comment(self : Workspace, body : String) -> Unit {
  self.add_comment(Document(path=self.proposal().to_string()), body) |> ignore
}

///|
async fn Workspace::logs(self : Workspace) -> (Bytes, Bytes) {
  let comments = @fs.read_file(self.at(@app.TreePath(comments_log))).binary()
  let bindings = @fs.read_file(self.at(@app.TreePath(binding_log))).binary()
  (comments, bindings)
}

///|
fn Workspace::listed(self : Workspace) -> @app.WorkspaceComments raise {
  guard self.listed is Some(comments) else {
    fail("The comments were not listed")
  }
  comments
}

///|
fn only_thread(
  comments : @app.WorkspaceComments,
) -> @app.WireCommentThread raise {
  let threads = comments.threads().iter().collect()
  guard threads is [thread] else { fail("Expected one thread") }
  thread
}
