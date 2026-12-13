// Tests of the comments of a workspace on the real file system: the file stores,
// the checks of the paths, the identifier source, the limits, the repair of
// the bindings and the five commands.

///|
/// A workspace on the real file system, and an app that serves it.
priv struct Comments {
  app : App
  /// The folder of the test. The workspace and the folders outside it are in
  /// it.
  folder : String
  /// The root of the workspace.
  root : String
  workspace : @app.WorkspaceRef
  /// The time of the clock of the app, in milliseconds.
  clock : Ref[Int64]
}

///|
/// The time of Ana's comment: 2026-12-06T14:03:11.250Z.
fn ana_ms() -> Int64 {
  (@resource.Timestamp("2026-12-06T14:03:11.250Z") catch {
    _ => abort("a valid time")
  }).unix_ms()
}

///|
/// The proposal of the worked example.
let proposal_text : String = "# Add thing\n\nThe score of a proposal SHALL be at least 80 before the gate passes.\n\n## Impact\n\nNone.\n"

///|
let proposal_path : String = "openspec/changes/add-thing/proposal.md"

///|
let archived_path : String = "openspec/changes/archive/2026-12-06-add-thing/proposal.md"

///|
/// An app over the real file system with a clock that gives `clock`.
fn comments_app(
  instance : @core.InstanceFolder,
  group : @async.TaskGroup[Unit],
  clock : Ref[Int64],
  projects~ : @core.ProjectList = @core.ProjectList::empty(),
  random~ : (Int32) -> Bytes? = @env.rand,
  limits~ : SearchLimits = standard_search_limits,
) -> App {
  App(
    instance,
    @contracts.Version::current(),
    projects,
    states=FolderStates(group, check=folder_state),
    machine=RealMachine::RealMachine(group) as &Machine,
    publish=(_, _) => (),
    has_view=_ => false,
    stop=() => (),
    now=() => millis(clock.val) catch { _ => abort("not a time") },
    random~,
    search_limits=limits,
  )
}

///|
/// Adds a folder as a project of the app, and gives the reference of its
/// workspace.
async fn add_workspace(app : App, root : String) -> @app.WorkspaceRef {
  let request : @app.AddProject = { path: root, title: None, caption: None, }
  let added : @app.AddedProject = @json.from_json(
    app.call(@app.add_project.name(), request.to_json()),
  )
  let listed : @app.ProjectWorkspaces = @json.from_json(
    app.call(@app.list_workspaces.name(), added.project.id.to_json()),
  )
  guard listed is Populated(set) else { fail("the project has no workspace") }
  { project: added.project.id, workspace: set.workspaces()[0].id, }
}

///|
/// Runs a test with a new workspace folder `ws` and an app that serves it. The
/// clock of the app starts at the time of Ana's comment.
async fn with_comments(
  run : async (Comments) -> Unit,
  git~ : Bool = false,
  email~ : String? = None,
  random~ : (Int32) -> Bytes? = @env.rand,
  limits~ : SearchLimits = standard_search_limits,
) -> Unit {
  with_folder("mc-comments-", async fn(folder) {
    let root = below(folder, "ws")
    @fs.mkdir(root)
    if git {
      init_repository(root)
      if email is Some(address) {
        run_git(root, ["config", "user.email", address])
      }
    }
    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(test_platform(), home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let clock = Ref(ana_ms())
    @async.with_task_group(async fn(group) {
      let app = comments_app(instance, group, clock, random~, limits~)
      let workspace = add_workspace(app, root)
      run({ app, folder, root, workspace, clock, })
    })
  })
}

///|
/// Calls a command as a client does.
async fn[Req : ToJson, Res : @json.FromJson] Comments::call(
  self : Comments,
  command : @proton_contract.Command[Req, Res],
  request : Req,
) -> Res {
  @json.from_json(self.app.call(command.name(), request.to_json()))
}

///|
/// The text of the refusal of a command. The test fails when the command does
/// not refuse.
async fn[Req : ToJson, Res] Comments::refusal(
  self : Comments,
  command : @proton_contract.Command[Req, Res],
  request : Req,
) -> String {
  try self.app.call(command.name(), request.to_json()) catch {
    Refusal(text) => text
    error => fail("not a refusal: \{error}")
  } noraise {
    _ => fail("\{command.name()} was not refused")
  }
}

///|
/// Writes a file below the root of the workspace.
async fn Comments::write(self : Comments, path : String, text : String) -> Unit {
  write_below(self.root, path, text)
}

///|
/// The path of the machine for a path below the root of the workspace.
fn Comments::at(self : Comments, path : String) -> String {
  let mut result = self.root
  for name in path.split("/") {
    result = below(result, name.to_owned())
  }
  result
}

///|
/// The text of a file of `.mission-control`, or `<none>`.
async fn Comments::meta(self : Comments, name : String) -> String {
  let path = self.at(".mission-control/" + name)
  @fs.read_file(path).text() catch {
    _ => "<none>"
  }
}

///|
/// The files of `.mission-control` and their text, to show that a command
/// wrote nothing.
async fn Comments::snapshot(self : Comments) -> String {
  let found = @fs.kind(self.at(".mission-control"), follow_symlink=false) catch {
    _ => @fs.FileKind::Unknown
  }
  let kind = match found {
    Directory => "folder"
    Regular => "file"
    SymLink => "link"
    Unknown => "none"
    _ => "other"
  }
  let texts = [
    self.meta("comments.jsonl"),
    self.meta("resources.jsonl"),
    self.meta(".gitattributes"),
  ]
  "\{kind}|\{texts.join("|")}"
}

///|
async fn Comments::list(self : Comments) -> @app.WorkspaceComments {
  self.call(@app.list_workspace_comments, self.workspace)
}

///|
async fn Comments::add(
  self : Comments,
  target : @app.CommentTarget,
  text : String,
) -> @app.WorkspaceComments {
  self.call(@app.add_comment, { workspace: self.workspace, target, text, })
}

///|
fn document(path : String) -> @app.CommentTarget {
  Document(path~)
}

///|
/// The range target of the first place of `exact` in `text`.
fn range_of(path : String, text : String, exact : String) -> @app.CommentTarget {
  let start = text.find(exact).unwrap()
  Range(path~, start~, end=start + exact.length(), exact~)
}

///|
/// The paths of the documents of a reply.
fn document_paths(comments : @app.WorkspaceComments) -> Array[String] {
  comments.documents.iter().map(document => document.path).collect()
}

///|
/// The lines of a log, without the empty text after the last line feed.
fn lines_of(text : String) -> Array[String] {
  text
  .split("\n")
  .filter(line => !line.is_empty())
  .map(line => line.to_owned())
  .collect()
}

///|
/// The binding events of the binding log of the workspace.
async fn Comments::bindings(self : Comments) -> Array[@resource.ResourceBound] {
  @resource.read_binding_log(self.meta("resources.jsonl"))
  .events()
  .iter()
  .collect()
}

///|
/// The comment events of the comment log of the workspace.
async fn Comments::comment_events(
  self : Comments,
) -> Array[@resource.CommentEvent] {
  @resource.read_comment_log(self.meta("comments.jsonl"))
  .events()
  .iter()
  .collect()
}

///|
/// Makes a link to a file. Gives `false`, and the test returns, only on
/// Windows when the system refuses the privilege of a symbolic link (error
/// 1314): Windows makes a link to a file only with that privilege, which an
/// account without administrator rights or Developer Mode does not have. On
/// each other system a failure fails the test.
async fn file_link(target : String, link : String) -> Bool {
  @fs.symlink(target~, link, force_symlink=true) catch {
    @os_error.OSError(1314, ..) if @async.platform is Windows => {
      println(
        "skip: Windows refused the privilege of a symbolic link (error 1314); the link test of a file runs on Linux and macOS",
      )
      return false
    }
    error => raise error
  }
  true
}

///|
/// A binding event, for logs that a test writes.
fn binding_line(
  event : String,
  resource : String,
  path : String,
  fingerprint : String,
  at~ : String = "2026-12-06T14:03:11.250Z",
) -> String raise {
  @resource.ResourceBound(
    envelope=@resource.Envelope(
      event=@resource.EventId(event),
      at=@resource.Timestamp(at),
      by=@resource.Actor("human:ana@example.org"),
    ),
    resource=@resource.ResourceId(resource),
    location=InWorkspace(@resource.WorkspacePath(path)),
    fingerprint=@text.Fingerprint(fingerprint),
  ).to_line()
}

///|
/// A comment event on a document, for logs that a test writes.
fn comment_line(
  event : String,
  comment : String,
  resource : String,
  text : String,
) -> String raise {
  @resource.CommentEvent::CommentAdded(
    @resource.Envelope(
      event=@resource.EventId(event),
      at=@resource.Timestamp("2026-12-06T14:03:11.250Z"),
      by=@resource.Actor("human:ana@example.org"),
    ),
    @resource.Comment(
      id=@resource.CommentId(comment),
      target=OnResource(@resource.ResourceId(resource)),
      body=@resource.CommentBody(text),
    ),
  ).to_line()
}

///|
/// The fingerprint of a text, as the server computes it.
fn fingerprint_of(text : String) -> String {
  @text.fingerprint(@text.document_text(text)).as_str()
}

// The file stores.

///|
async test "the file stores read an appended event, and an event appended two times as one" {
  with_comments(async fn(comments) {
    let paths = CommentsPaths(@core.FolderPath(comments.root, test_platform()))
    let store : &@store.CommentStore = FileCommentStore::{ paths, }
    let log : &@store.BindingLog = FileBindingLog::{ paths, }
    assert_eq(store.read().events().length(), 0)
    assert_eq(log.read().events().length(), 0)
    let event = @resource.read_comment_log(
        comment_line(
          "urn:mc:event:01jf2m00000000000000000001", "urn:mc:comment:01jf2m00000000000000000003",
          "urn:mc:res:01jf2k00000000000000000001", "Is this floor too strict?",
        ) +
        "\n",
      ).events()[0]
    let binding = @resource.read_binding_log(
        binding_line(
          "urn:mc:event:01jf2p00000000000000000001", "urn:mc:res:01jf2k00000000000000000001",
          proposal_path, "fnv1a64:9f3c0a17b2d44e01",
        ) +
        "\n",
      ).events()[0]
    store.append([event])
    log.append([binding])
    assert_eq(store.read().events().iter().collect(), [event])
    assert_eq(log.read().events().iter().collect(), [binding])
    store.append([event])
    log.append([binding])
    let read = store.read()
    assert_eq(read.events().iter().collect(), [event])
    assert_eq(read.problems().length(), 0)
    assert_eq(log.read().events().iter().collect(), [binding])
    assert_eq(store.id(), @resource.StoreId::workspace())
    assert_true(store.writable())
    // Each event is one line with its line feed.
    assert_eq(
      comments.meta("comments.jsonl"),
      event.to_line() + "\n" + event.to_line() + "\n",
    )
  })
}

///|
async test "an append to a log without a last line feed adds a line feed first" {
  with_comments(async fn(comments) {
    let partial = "{\"CommentAdded\":{\"event\":\"urn:mc:event:01jf2m"
    comments.write(".mission-control/comments.jsonl", partial)
    let paths = CommentsPaths(@core.FolderPath(comments.root, test_platform()))
    let store : &@store.CommentStore = FileCommentStore::{ paths, }
    let event = @resource.read_comment_log(
        comment_line(
          "urn:mc:event:01jf2m00000000000000000001", "urn:mc:comment:01jf2m00000000000000000003",
          "urn:mc:res:01jf2k00000000000000000001", "Is this floor too strict?",
        ) +
        "\n",
      ).events()[0]
    store.append([event])
    assert_eq(
      comments.meta("comments.jsonl"),
      partial + "\n" + event.to_line() + "\n",
    )
    let read = store.read()
    assert_eq(read.events().iter().collect(), [event])
    assert_eq(read.problems().length(), 1)
  })
}

///|
async test "the first write adds the line of the logs to .gitattributes and keeps the other lines" {
  with_comments(async fn(comments) {
    comments.write(".mission-control/.gitattributes", "*.ttl text eol=lf\n")
    comments.write(proposal_path, proposal_text)
    comments.add(document(proposal_path), "Is this floor too strict?") |> ignore
    assert_eq(
      comments.meta(".gitattributes"),
      "*.ttl text eol=lf\n*.jsonl text eol=lf merge=union\n",
    )
    // The line stays one line after the next write.
    comments.add(document(proposal_path), "Second comment") |> ignore
    assert_eq(
      comments.meta(".gitattributes"),
      "*.ttl text eol=lf\n*.jsonl text eol=lf merge=union\n",
    )
  })
}

// The checks of the paths.

///|
async test "a link in .mission-control is refused before a read or a write" {
  // A folder link: a symbolic link on Linux and macOS, and a junction on
  // Windows, which needs no privilege.
  with_comments(async fn(comments) {
    let outside = below(comments.folder, "outside")
    @fs.mkdir(outside)
    @fs.symlink(target=outside, comments.at(".mission-control"))
    comments.write(proposal_path, proposal_text)
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document(proposal_path),
      text: "Comment",
    }
    assert_true(
      comments
      .refusal(@app.list_workspace_comments, comments.workspace)
      .contains("link"),
    )
    assert_true(comments.refusal(@app.add_comment, request).contains("link"))
    assert_eq(@fs.readdir(outside), [])
  })
  // A link to a log that does not exist yet, outside the workspace.
  with_comments(async fn(comments) {
    let outside = below(comments.folder, "outside")
    @fs.mkdir(outside)
    @fs.mkdir(comments.at(".mission-control"))
    let target = below(outside, "comments.jsonl")
    guard file_link(target, comments.at(".mission-control/comments.jsonl")) else {
      return
    }
    comments.write(proposal_path, proposal_text)
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document(proposal_path),
      text: "Comment",
    }
    assert_true(comments.refusal(@app.add_comment, request).contains("link"))
    assert_false(@fs.exists(target))
    assert_eq(comments.meta("resources.jsonl"), "<none>")
  })
  // Links to files that exist: the binding log and the attributes.
  for name in ["resources.jsonl", ".gitattributes"] {
    with_comments(async fn(comments) {
      let outside = below(comments.folder, "outside.txt")
      @fs.write_file(outside, "kept\n")
      @fs.mkdir(comments.at(".mission-control"))
      guard file_link(outside, comments.at(".mission-control/" + name)) else {
        return
      }
      comments.write(proposal_path, proposal_text)
      let request : @app.AddComment = {
        workspace: comments.workspace,
        target: document(proposal_path),
        text: "Comment",
      }
      assert_true(comments.refusal(@app.add_comment, request).contains("link"))
      assert_true(
        comments
        .refusal(@app.list_workspace_comments, comments.workspace)
        .contains("link"),
      )
      assert_eq(@fs.read_file(outside).text(), "kept\n")
      assert_eq(comments.meta("comments.jsonl"), "<none>")
    })
  }
}

///|
async test "a wrong kind in .mission-control is refused before a read or a write" {
  // A folder where the comment log must be.
  with_comments(async fn(comments) {
    @fs.mkdir(comments.at(".mission-control"))
    @fs.mkdir(comments.at(".mission-control/comments.jsonl"))
    comments.write(proposal_path, proposal_text)
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document(proposal_path),
      text: "Comment",
    }
    assert_true(
      comments.refusal(@app.add_comment, request).contains("not a regular file"),
    )
    assert_true(
      comments
      .refusal(@app.list_workspace_comments, comments.workspace)
      .contains("not a regular file"),
    )
    assert_eq(comments.meta("resources.jsonl"), "<none>")
  })
  // A file where the folder must be.
  with_comments(async fn(comments) {
    comments.write(".mission-control", "not a folder")
    comments.write(proposal_path, proposal_text)
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document(proposal_path),
      text: "Comment",
    }
    assert_true(
      comments.refusal(@app.add_comment, request).contains("not a folder"),
    )
    assert_eq(
      @fs.read_file(comments.at(".mission-control")).text(),
      "not a folder",
    )
  })
}

///|
async test "a document link in the workspace is bound under the path of the command" {
  with_comments(async fn(comments) {
    comments.write("docs/real.md", "# Real\n")
    // A folder that is a link: a junction on Windows.
    @fs.symlink(target=comments.at("docs"), comments.at("linked"))
    let reply = comments.add(
      document("linked/real.md"),
      "Through a folder link",
    )
    assert_eq(document_paths(reply), ["linked/real.md"])
    guard file_link(comments.at("docs/real.md"), comments.at("docs/alias.md")) else {
      return
    }
    let reply = comments.add(document("docs/alias.md"), "Through a file link")
    assert_eq(document_paths(reply), ["docs/alias.md", "linked/real.md"])
    assert_eq(comments.bindings().map(binding => binding.path().to_text()), [
      "linked/real.md", "docs/alias.md",
    ])
  })
}

///|
async test "a document link out of the workspace is refused" {
  with_comments(async fn(comments) {
    let outside = below(comments.folder, "outside")
    @fs.mkdir(outside)
    @fs.write_file(below(outside, "secret.md"), "# Secret\n")
    @fs.symlink(target=outside, comments.at("escape"))
    let read : @app.ReadDocumentText = {
      workspace: comments.workspace,
      path: "escape/secret.md",
    }
    assert_true(
      comments
      .refusal(@app.read_document_text, read)
      .contains("escapes workspace"),
    )
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document("escape/secret.md"),
      text: "Comment",
    }
    assert_true(
      comments.refusal(@app.add_comment, request).contains("escapes workspace"),
    )
    assert_eq(comments.snapshot().contains("comments.jsonl"), false)
    guard file_link(below(outside, "secret.md"), comments.at("alias.md")) else {
      return
    }
    let read : @app.ReadDocumentText = {
      workspace: comments.workspace,
      path: "alias.md",
    }
    assert_true(
      comments
      .refusal(@app.read_document_text, read)
      .contains("escapes workspace"),
    )
  })
}

///|
async test "a path with a different spelling or out of the tree is refused" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let before = comments.snapshot()
    for
      path in [
        "openspec/changes/add-thing/Proposal.md", "openspec/changes/Add-Thing/proposal.md",
        "../outside.md", "/etc/hosts", "C:/Windows/win.ini", "openspec\\changes\\add-thing\\proposal.md",
        "openspec/changes/add-thing", "openspec/changes/add-thing/missing.md",
      ] {
      let read : @app.ReadDocumentText = {
        workspace: comments.workspace,
        path,
      }
      comments.refusal(@app.read_document_text, read) |> ignore
      let add : @app.AddComment = {
        workspace: comments.workspace,
        target: document(path),
        text: "Comment",
      }
      comments.refusal(@app.add_comment, add) |> ignore
    }
    assert_eq(comments.snapshot(), before)
  })
}

///|
async test "a change of only the case of a name is a move on each system" {
  with_comments(async fn(comments) {
    comments.write("docs/Guide.md", "# Guide\n")
    comments.add(document("docs/Guide.md"), "Comment on the guide") |> ignore
    @fs.rename(comments.at("docs/Guide.md"), comments.at("docs/guide.md"))
    let reply = comments.list()
    assert_eq(document_paths(reply), ["docs/guide.md"])
    assert_eq(reply.problems.length(), 0)
    // The old spelling is not a file for a command.
    let read : @app.ReadDocumentText = {
      workspace: comments.workspace,
      path: "docs/Guide.md",
    }
    comments.refusal(@app.read_document_text, read) |> ignore
  })
}

// The identifier source.

///|
async test "identifiers stay larger than the logs after a restart with a clock that went back" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let added = comments.add(
      document(proposal_path),
      "Is this floor too strict?",
    )
    let thread = added.documents[0].threads[0].id()
    comments.call(@app.set_thread_state, {
      workspace: comments.workspace,
      thread,
      state: Resolved,
    })
    |> ignore
    // A new server with an empty memory, and a clock five seconds back.
    comments.clock.val = comments.clock.val - 5000L
    @async.with_task_group(async fn(group) {
      let restarted = comments_app(
        comments.app.folder,
        group,
        comments.clock,
        projects=comments.app.projects,
      )
      let request : @app.SetThreadState = {
        workspace: comments.workspace,
        thread,
        state: Open,
      }
      let reply : @app.WorkspaceComments = @json.from_json(
        restarted.call(@app.set_thread_state.name(), request.to_json()),
      )
      assert_eq(reply.documents[0].threads[0].state, Open)
    })
    let events = comments.comment_events()
    assert_eq(events.length(), 3)
    let ids = events.map(event => event.event_id())
    assert_true(ids[2] > ids[1])
    assert_true(ids[1] > ids[0])
  })
}

///|
async test "one identifier source serves each workspace and starts after the largest identifier of the logs" {
  with_comments(async fn(comments) {
    // The clock is at 1970, so only the logs give the order.
    comments.clock.val = 1000L
    comments.write("a.md", "# A\n")
    comments.write(
      ".mission-control/resources.jsonl",
      binding_line(
        "urn:mc:event:01jf2m00000000000000000001",
        "urn:mc:res:01jf2p00000000000000000005",
        "a.md",
        fingerprint_of("# A\n"),
      ) +
      "\n",
    )
    let other = below(comments.folder, "other")
    @fs.mkdir(other)
    write_below(other, "b.md", "# B\n")
    let workspace_b = add_workspace(comments.app, other)
    comments.add(document("a.md"), "In A") |> ignore
    let in_b : @app.AddComment = {
      workspace: workspace_b,
      target: document("b.md"),
      text: "In B",
    }
    comments.call(@app.add_comment, in_b) |> ignore
    let seed = @resource.ResourceId("urn:mc:res:01jf2p00000000000000000005").ulid()
    let a_ids = comments.comment_events().map(event => event.event_id().ulid())
    let b_log = @fs.read_file(
      below(below(other, ".mission-control"), "comments.jsonl"),
    ).text()
    let b_ids = @resource.read_comment_log(b_log)
      .events()
      .iter()
      .map(event => event.event_id().ulid())
      .collect()
    assert_eq(a_ids.length(), 1)
    assert_eq(b_ids.length(), 1)
    assert_true(a_ids[0] > seed)
    assert_true(b_ids[0] > a_ids[0])
    // The identifiers keep the time of the seed: the clock is earlier.
    assert_eq(b_ids[0].time(), seed.time())
  })
}

///|
async test "a command is refused when the identifier source overflows or the clock is out of range" {
  with_comments(async fn(comments) {
    comments.write("a.md", "# A\n")
    comments.write(
      ".mission-control/resources.jsonl",
      binding_line(
        "urn:mc:event:7zzzzzzzzzzzzzzzzzzzzzzzzz",
        "urn:mc:res:01jf2p00000000000000000005",
        "a.md",
        fingerprint_of("# A\n"),
      ) +
      "\n",
    )
    let before = comments.snapshot()
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document("a.md"),
      text: "Comment",
    }
    assert_true(
      comments.refusal(@app.add_comment, request).contains("identifier"),
    )
    assert_eq(comments.snapshot(), before)
  })
  with_comments(async fn(comments) {
    comments.write("a.md", "# A\n")
    // More than 48 bits.
    comments.clock.val = 281_474_976_710_656L
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document("a.md"),
      text: "Comment",
    }
    assert_true(comments.refusal(@app.add_comment, request).contains("clock"))
    assert_eq(comments.meta("comments.jsonl"), "<none>")
  })
  with_comments(
    async fn(comments) {
      comments.write("a.md", "# A\n")
      let request : @app.AddComment = {
        workspace: comments.workspace,
        target: document("a.md"),
        text: "Comment",
      }
      assert_true(
        comments.refusal(@app.add_comment, request).contains("random bytes"),
      )
      assert_eq(comments.meta("comments.jsonl"), "<none>")
    },
    random=_ => None,
  )
}

// The limits.

///|
async test "a log larger than 16 MiB is reported and stops each write" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let added = comments.add(document(proposal_path), "Comment")
    let thread = added.documents[0].threads[0].id()
    let resource = comments.bindings()[0].resource().to_text()
    let large = "x".repeat(16 * 1024 * 1024 + 1)
    comments.write(".mission-control/comments.jsonl", large)
    let reply = comments.list()
    assert_eq(reply.documents.length(), 0)
    assert_true(
      reply.problems
      .iter()
      .any(problem => problem.contains("larger than 16 MiB")),
    )
    let add : @app.AddComment = {
      workspace: comments.workspace,
      target: document(proposal_path),
      text: "Comment",
    }
    assert_true(comments.refusal(@app.add_comment, add).contains("16 MiB"))
    let state : @app.SetThreadState = {
      workspace: comments.workspace,
      thread,
      state: Resolved,
    }
    assert_true(
      comments.refusal(@app.set_thread_state, state).contains("16 MiB"),
    )
    let attach : @app.AttachResource = {
      workspace: comments.workspace,
      resource: @app.ResourceId(resource),
      path: proposal_path,
    }
    assert_true(
      comments.refusal(@app.attach_resource, attach).contains("16 MiB"),
    )
    assert_eq(comments.bindings().length(), 1)
  })
}

///|
async test "a document larger than 2 MiB is refused" {
  with_comments(async fn(comments) {
    let large = "a".repeat(2 * 1024 * 1024 + 1)
    comments.write("large.md", large)
    // At the limit, the document is accepted.
    comments.write("limit.md", "a".repeat(2 * 1024 * 1024))
    let read : @app.ReadDocumentText = {
      workspace: comments.workspace,
      path: "large.md",
    }
    assert_true(
      comments.refusal(@app.read_document_text, read).contains("2 MiB"),
    )
    for target in [document("large.md"), range_of("large.md", large, "aaa")] {
      let request : @app.AddComment = {
        workspace: comments.workspace,
        target,
        text: "Comment",
      }
      assert_true(comments.refusal(@app.add_comment, request).contains("2 MiB"))
    }
    assert_eq(comments.meta("comments.jsonl"), "<none>")
    let at_limit : @app.DocumentText = comments.call(@app.read_document_text, {
      workspace: comments.workspace,
      path: "limit.md",
    })
    assert_eq(at_limit.text.length(), 2 * 1024 * 1024)
  })
}

///|
async test "the text of a document has no byte order mark, LF line ends and replacement characters" {
  with_comments(async fn(comments) {
    let bytes = b"\xEF\xBB\xBF# Proposal\r\n\r\nThe score \xFF SHALL be at least 80.\r\n"
    @fs.write_file(comments.at("doc.md"), bytes)
    let before = comments.snapshot()
    let reply : @app.DocumentText = comments.call(@app.read_document_text, {
      workspace: comments.workspace,
      path: "doc.md",
    })
    let expected = "# Proposal\n\nThe score \u{FFFD} SHALL be at least 80.\n"
    assert_eq(reply.text, expected)
    assert_eq(reply.fingerprint, fingerprint_of(expected))
    assert_true(reply.fingerprint.has_prefix("fnv1a64:"))
    assert_eq(comments.snapshot(), before)
  })
}

///|
async test "two comments at the same time each get one line" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    @async.with_task_group(fn(group) {
      for text in ["First comment", "Second comment", "Third comment"] {
        group.spawn_bg(async fn() {
          comments.add(document(proposal_path), text) |> ignore
        })
      }
    })
    let read = @resource.read_comment_log(comments.meta("comments.jsonl"))
    assert_eq(read.events().length(), 3)
    assert_eq(read.problems().length(), 0)
    assert_eq(lines_of(comments.meta("comments.jsonl")).length(), 3)
    // The first command made the resource, and the others used it.
    assert_eq(comments.bindings().length(), 1)
    assert_eq(comments.list().documents[0].threads.length(), 3)
  })
}

// The actor.

///|
async test "the actor of a comment comes from the Git address of the workspace" {
  with_comments(
    async fn(comments) {
      comments.write(proposal_path, proposal_text)
      let reply = comments.add(document(proposal_path), "Comment")
      assert_eq(reply.documents[0].threads[0].root.by, "human:ana@example.org")
      assert_eq(
        comments.bindings()[0].envelope().by().to_text(),
        "human:ana@example.org",
      )
    },
    git=true,
    email=Some("  ana@example.org "),
  )
}

///|
async test "the actor is human:local for an address that is not valid and outside Git" {
  with_comments(
    async fn(comments) {
      comments.write(proposal_path, proposal_text)
      let reply = comments.add(document(proposal_path), "Comment")
      assert_eq(reply.documents[0].threads[0].root.by, "human:local")
    },
    git=true,
    email=Some("Ana <ana@example.org>"),
  )
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let reply = comments.add(document(proposal_path), "Comment")
    assert_eq(reply.documents[0].threads[0].root.by, "human:local")
  })
}

// The repair of the bindings.

///|
async test "a range comment follows its archived proposal, and the list writes nothing" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let target = range_of(proposal_path, proposal_text, "SHALL be at least 80")
    comments.add(target, "Is this floor too strict?") |> ignore
    // A different part of the proposal changes, and the change is archived.
    let edited = proposal_text.replace(old="None.", new="Some impact.")
    comments.write(proposal_path, edited)
    write_below(comments.root, archived_path, edited)
    @fs.remove(comments.at(proposal_path))
    @fs.rmdir(comments.at("openspec/changes/add-thing"))
    let before = comments.snapshot()
    let reply = comments.list()
    assert_eq(comments.snapshot(), before)
    assert_eq(document_paths(reply), [archived_path])
    let thread = reply.documents[0].threads[0]
    guard thread.range is Some(range) else { fail("the thread has no range") }
    assert_eq(range.exact, "SHALL be at least 80")
    let text = @text.document_text(edited)
    let selectors = @text.RangeSelectors(
      quote=@text.TextQuote(
        exact=range.exact,
        prefix=range.prefix,
        suffix=range.suffix,
      ),
    )
    guard @text.anchor(text, selectors) is Anchored(found) else {
      fail("the quote is not in the archived proposal")
    }
    assert_eq(text.slice(found), "SHALL be at least 80")
  })
}

///|
async test "an archive one day before the UTC day of the binding is found" {
  with_comments(async fn(comments) {
    // 04:36 UTC on 2026-12-07 is 22:36 on 2026-12-06 at UTC-6.
    comments.clock.val = (@resource.Timestamp("2026-12-07T04:36:00.000Z") catch {
      _ => abort("a valid time")
    }).unix_ms()
    comments.write(proposal_path, proposal_text)
    comments.add(document(proposal_path), "Comment") |> ignore
    let edited = proposal_text + "More.\n"
    write_below(comments.root, archived_path, edited)
    @fs.remove(comments.at(proposal_path))
    assert_eq(document_paths(comments.list()), [archived_path])
  })
}

///|
async test "a new change on the old path detaches the resource until a person attaches it" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    comments.add(document(proposal_path), "On the first change") |> ignore
    let resource = comments.bindings()[0].resource()
    // The change is archived, and a new change gets its name.
    write_below(comments.root, archived_path, proposal_text)
    comments.write(proposal_path, "# Add thing again\n")
    let reply = comments.list()
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].last_path, Some(proposal_path))
    // The order of the candidates is not part of the reply.
    let candidates = reply.detached[0].candidates.iter().collect()
    candidates.sort()
    assert_eq(candidates, [proposal_path, archived_path])
    let attached = comments.call(@app.attach_resource, {
      workspace: comments.workspace,
      resource: @app.ResourceId(resource.to_text()),
      path: archived_path,
    })
    assert_eq(document_paths(attached), [archived_path])
    let last = comments.bindings()[1]
    assert_eq(last.path().to_text(), archived_path)
    assert_eq(last.excluded().iter().map(path => path.to_text()).collect(), [
      proposal_path,
    ])
    // The new change is edited: the excluded path keeps the comments away.
    comments.write(proposal_path, "# Add thing again\n\nMore.\n")
    assert_eq(document_paths(comments.list()), [archived_path])
  })
}

///|
async test "a copy of a document does not take the comments when the first document is edited" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    comments.add(document(proposal_path), "On the first change") |> ignore
    comments.write("openspec/changes/add-other/proposal.md", proposal_text)
    comments.write(proposal_path, proposal_text + "Edited.\n")
    let reply = comments.list()
    assert_eq(document_paths(reply), [proposal_path])
    assert_eq(reply.detached.length(), 0)
  })
}

///|
async test "the search skips hidden folders, links and files larger than 2 MiB" {
  with_comments(async fn(comments) {
    comments.write("docs/guide.md", "# Guide\n")
    comments.add(document("docs/guide.md"), "Comment") |> ignore
    @fs.remove(comments.at("docs/guide.md"))
    comments.write(".hidden/guide.md", "# Guide\n")
    comments.write("node_modules/guide.md", "# Guide\n")
    comments.write("large/guide.md", "# Guide\n" + "a".repeat(3 * 1024 * 1024))
    // A folder link to a folder with a copy.
    let outside = below(comments.folder, "outside")
    @fs.mkdir(outside)
    @fs.write_file(below(outside, "guide.md"), "# Guide\n")
    @fs.symlink(target=outside, comments.at("linked"))
    let reply = comments.list()
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].candidates.length(), 0)
    assert_eq(reply.problems.length(), 0)
    // A copy in a normal folder is the one candidate: a move.
    comments.write("moved/guide.md", "# Guide\n")
    assert_eq(document_paths(comments.list()), ["moved/guide.md"])
  })
}

///|
async test "the search does not follow a link to a file" {
  with_comments(async fn(comments) {
    comments.write("docs/guide.md", "# Guide\n")
    comments.add(document("docs/guide.md"), "Comment") |> ignore
    let outside = below(comments.folder, "guide.md")
    @fs.write_file(outside, "# Guide\n")
    @fs.remove(comments.at("docs/guide.md"))
    guard file_link(outside, comments.at("docs/copy.md")) else { return }
    let reply = comments.list()
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].candidates.length(), 0)
  })
}

///|
async test "the search stops at its limits and keeps the files that it found" {
  let copies = async fn(comments : Comments) {
    comments.write("docs/guide.md", "# Guide\n")
    comments.add(document("docs/guide.md"), "Comment") |> ignore
    @fs.remove(comments.at("docs/guide.md"))
    for folder in ["a", "b", "c"] {
      comments.write(folder + "/guide.md", "# Guide\n")
    }
  }
  let incomplete = (reply : @app.WorkspaceComments) => {
    reply.problems.iter().any(problem => problem.contains("search"))
  }
  // The file limit: the search reads a and b, and stops at c.
  with_comments(
    async fn(comments) {
      copies(comments)
      let reply = comments.list()
      assert_eq(reply.detached.length(), 1)
      assert_eq(reply.detached[0].candidates.iter().collect(), [
        "a/guide.md", "b/guide.md",
      ])
      assert_true(incomplete(reply))
    },
    limits={ levels: 32, folders: 8192, files: 2, },
  )
  // The folder limit.
  with_comments(
    async fn(comments) {
      copies(comments)
      let reply = comments.list()
      assert_eq(reply.detached.length(), 1)
      assert_true(incomplete(reply))
    },
    limits={ levels: 32, folders: 2, files: 4096, },
  )
  // The level limit: a copy two levels down is not found, even when it is the
  // only copy.
  with_comments(
    async fn(comments) {
      comments.write("docs/guide.md", "# Guide\n")
      comments.add(document("docs/guide.md"), "Comment") |> ignore
      @fs.remove(comments.at("docs/guide.md"))
      comments.write("a/b/guide.md", "# Guide\n")
      let reply = comments.list()
      assert_eq(reply.detached.length(), 1)
      assert_eq(reply.detached[0].candidates.length(), 0)
      assert_true(incomplete(reply))
    },
    limits={ levels: 1, folders: 8192, files: 4096, },
  )
}

///|
async test "the search does not run when each bound file is at its path" {
  // With no folder allowed, a search that runs is not complete.
  with_comments(
    async fn(comments) {
      comments.write("docs/guide.md", "# Guide\n")
      comments.add(document("docs/guide.md"), "Comment") |> ignore
      comments.write("docs/guide.md", "# Guide\n\nEdited.\n")
      let reply = comments.list()
      assert_eq(document_paths(reply), ["docs/guide.md"])
      assert_eq(reply.problems.length(), 0)
      @fs.remove(comments.at("docs/guide.md"))
      let reply = comments.list()
      assert_eq(reply.detached.length(), 1)
      assert_true(
        reply.problems.iter().any(problem => problem.contains("search")),
      )
    },
    limits={ levels: 32, folders: 0, files: 4096, },
  )
}

///|
test "the limits of the search are 32 levels, 8192 folders and 4096 files" {
  assert_eq(standard_search_limits.levels, 32)
  assert_eq(standard_search_limits.folders, 8192)
  assert_eq(standard_search_limits.files, 4096)
  assert_eq(document_size_limit, 2L * 1024L * 1024L)
  assert_eq(log_read_limit, 16L * 1024L * 1024L)
}

///|
async test "a bound file larger than 2 MiB stays bound with a problem" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    comments.add(document(proposal_path), "Comment") |> ignore
    let logged = comments.bindings()[0].fingerprint()
    // The archive has a copy, but the relocators are not asked.
    write_below(comments.root, archived_path, proposal_text)
    comments.write(proposal_path, "a".repeat(2 * 1024 * 1024 + 1))
    let reply = comments.list()
    assert_eq(document_paths(reply), [proposal_path])
    assert_true(reply.problems.iter().any(problem => problem.contains("2 MiB")))
    // A write keeps the fingerprint of the log.
    comments.call(@app.set_thread_state, {
      workspace: comments.workspace,
      thread: reply.documents[0].threads[0].id(),
      state: Resolved,
    })
    |> ignore
    assert_eq(comments.bindings().length(), 1)
    assert_eq(comments.bindings()[0].fingerprint(), logged)
  })
}

// The commands.

///|
async test "list_workspace_comments of a workspace without comments writes nothing" {
  with_comments(async fn(comments) {
    let reply = comments.list()
    assert_eq(reply.workspace, comments.workspace.workspace)
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 0)
    assert_eq(reply.problems.length(), 0)
    assert_false(@fs.exists(comments.at(".mission-control")))
  })
}

///|
async test "add_comment on a range makes the selectors from the text and writes the binding first" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let target = range_of(proposal_path, proposal_text, "SHALL be at least 80")
    let reply = comments.add(target, "Is this floor too strict?")
    let thread = reply.documents[0].threads[0]
    assert_eq(thread.state, Open)
    guard thread.range is Some(range) else { fail("no range") }
    let start = proposal_text.find("SHALL").unwrap()
    assert_eq(range, {
      exact: "SHALL be at least 80",
      // 32 code points of context on each side.
      prefix: " thing\n\nThe score of a proposal ",
      suffix: " before the gate passes.\n\n## Imp",
      position: Some({ start, end: start + 20, }),
    })
    assert_eq(thread.root.text, "Is this floor too strict?")
    assert_eq(thread.replies.length(), 0)
    // The binding of the resource and the comment, one line each.
    let bindings = comments.bindings()
    assert_eq(bindings.length(), 1)
    assert_eq(bindings[0].path().to_text(), proposal_path)
    assert_eq(bindings[0].fingerprint().as_str(), fingerprint_of(proposal_text))
    let events = comments.comment_events()
    assert_eq(events.length(), 1)
    guard events[0] is CommentAdded(_, comment) &&
      comment.target() is OnRange(source~, ..) else {
      fail("not a range comment")
    }
    assert_eq(source, bindings[0].resource())
    // The binding event has the smaller identifier: it was made first.
    assert_true(bindings[0].event_id() < events[0].event_id())
  })
}

///|
async test "add_comment refuses a wrong range, a changed text and a body that breaks a rule" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let start = proposal_text.find("SHALL").unwrap()
    let length = proposal_text.length()
    let ranges : Array[(Int32, Int32, String)] = [
      (start, start, ""),
      (-1, 3, "# A"),
      (length - 2, length + 2, "x"),
      (start, start + 20, "SHALL be at least 85"),
    ]
    let refused = async fn(target : @app.CommentTarget, text : String) {
      comments.refusal(@app.add_comment, {
        workspace: comments.workspace,
        target,
        text,
      })
    }
    for range in ranges {
      refused(
        Range(path=proposal_path, start=range.0, end=range.1, exact=range.2),
        "Comment",
      )
      |> ignore
    }
    let long_text = "a".repeat(5000)
    comments.write("long.md", long_text)
    refused(
      Range(path="long.md", start=0, end=4097, exact="a".repeat(4097)),
      "Comment",
    )
    |> ignore
    for body in ["", "   \t\n ", "a".repeat(16385), "é".repeat(8193)] {
      assert_true(
        refused(document(proposal_path), body).contains("text of a comment"),
      )
    }
    refused(
      Reply(comment=@app.CommentId("urn:mc:comment:01jf2m00000000000000000099")),
      "Comment",
    )
    |> ignore
    // A comment identifier that is a URN, but not a ULID.
    refused(
      Reply(comment=@app.CommentId("urn:mc:comment:not-a-ulid")),
      "Comment",
    )
    |> ignore
    assert_false(@fs.exists(comments.at(".mission-control")))
    // A range of 4096 code points and a body of 16384 bytes are accepted.
    comments.add(
      Range(path="long.md", start=0, end=4096, exact="a".repeat(4096)),
      "a".repeat(16384),
    )
    |> ignore
  })
}

///|
async test "replies and the state of a thread" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let first = comments.add(
      document(proposal_path),
      "Is this floor too strict?",
    )
    let root = first.documents[0].threads[0].id()
    let replied = comments.add(Reply(comment=root), "Let us lower it to 85.")
    let reply_id = replied.documents[0].threads[0].replies[0].id
    let nested = comments.add(Reply(comment=reply_id), "Agreed.")
    let thread = nested.documents[0].threads[0]
    assert_eq(thread.comments().iter().map(comment => comment.text).collect(), [
      "Is this floor too strict?", "Let us lower it to 85.", "Agreed.",
    ])
    // The state of a thread takes only its first comment.
    let before = comments.snapshot()
    for
      thread in [
        reply_id,
        @app.CommentId("urn:mc:comment:01jf2m00000000000000000099"),
      ] {
      comments.refusal(@app.set_thread_state, {
        workspace: comments.workspace,
        thread,
        state: Resolved,
      })
      |> ignore
    }
    assert_eq(comments.snapshot(), before)
    let resolved = comments.call(@app.set_thread_state, {
      workspace: comments.workspace,
      thread: root,
      state: Resolved,
    })
    assert_eq(resolved.documents[0].threads[0].state, Resolved)
    assert_eq(resolved.open_thread_count(), 0)
    let reopened = comments.call(@app.set_thread_state, {
      workspace: comments.workspace,
      thread: root,
      state: Open,
    })
    assert_eq(reopened.documents[0].threads[0].state, Open)
  })
}

///|
async test "a thread without a binding is detached without a last path and can be attached" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let resource = "urn:mc:res:01jf2k00000000000000000001"
    comments.write(
      ".mission-control/comments.jsonl",
      comment_line(
        "urn:mc:event:01jf2m00000000000000000001", "urn:mc:comment:01jf2m00000000000000000003",
        resource, "Is this floor too strict?",
      ) +
      "\n",
    )
    let reply = comments.list()
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].last_path, None)
    assert_eq(reply.detached[0].candidates.length(), 0)
    assert_eq(reply.problems.length(), 1)
    let attached = comments.call(@app.attach_resource, {
      workspace: comments.workspace,
      resource: @app.ResourceId(resource),
      path: proposal_path,
    })
    assert_eq(document_paths(attached), [proposal_path])
    assert_eq(attached.problems.length(), 0)
    assert_eq(comments.bindings()[0].excluded().length(), 0)
  })
}

///|
async test "attach_resource refuses an unknown, a bound or a missing resource and a wrong path" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    comments.add(document(proposal_path), "Comment") |> ignore
    let bound = comments.bindings()[0].resource().to_text()
    comments.write("large.md", "a".repeat(2 * 1024 * 1024 + 1))
    let before = comments.snapshot()
    let attach = async fn(resource : String, path : String) {
      comments.refusal(@app.attach_resource, {
        workspace: comments.workspace,
        resource: @app.ResourceId(resource),
        path,
      })
    }
    assert_true(
      attach("urn:mc:res:01jf2k00000000000000000077", proposal_path).contains(
        "do not have",
      ),
    )
    assert_true(attach(bound, proposal_path).contains("not detached"))
    assert_true(
      attach("urn:mc:res:not-a-ulid", proposal_path).contains(
        "not the identifier",
      ),
    )
    // The resource becomes detached.
    @fs.remove(comments.at(proposal_path))
    for
      path in [
        "openspec/changes/add-thing/Proposal.md", "missing.md", "large.md", "../x.md",
      ] {
      attach(bound, path) |> ignore
    }
    assert_eq(comments.snapshot(), before)
  })
}

///|
async test "a write appends a pending repair before its own event" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let added = comments.add(document(proposal_path), "Comment")
    let thread = added.documents[0].threads[0].id()
    write_below(comments.root, archived_path, proposal_text)
    @fs.remove(comments.at(proposal_path))
    comments.call(@app.set_thread_state, {
      workspace: comments.workspace,
      thread,
      state: Resolved,
    })
    |> ignore
    let bindings = comments.bindings()
    assert_eq(bindings.length(), 2)
    assert_eq(bindings[1].path().to_text(), archived_path)
    assert_eq(bindings[1].resource(), bindings[0].resource())
    let events = comments.comment_events()
    assert_true(bindings[1].event_id() < events[1].event_id())
    // A file that changed in place gets its new fingerprint with the next
    // write.
    let edited = proposal_text + "Edited.\n"
    comments.write(archived_path, edited)
    comments.add(Reply(comment=thread), "Reply") |> ignore
    let bindings = comments.bindings()
    assert_eq(bindings.length(), 3)
    assert_eq(bindings[2].fingerprint().as_str(), fingerprint_of(edited))
  })
}

///|
async test "a resource without threads is not in the reply" {
  with_comments(async fn(comments) {
    comments.write("a.md", "# A\n")
    comments.write(
      ".mission-control/resources.jsonl",
      binding_line(
        "urn:mc:event:01jf2p00000000000000000001",
        "urn:mc:res:01jf2k00000000000000000001",
        "a.md",
        fingerprint_of("# A\n"),
      ) +
      "\n",
    )
    let reply = comments.list()
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 0)
    assert_eq(reply.problems.length(), 0)
  })
}

///|
async test "two resources on one document show all comments, and a new comment uses the smallest" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    let fingerprint = fingerprint_of(proposal_text)
    let small = "urn:mc:res:01jf2k00000000000000000001"
    let large = "urn:mc:res:01jf2m00000000000000000009"
    comments.write(
      ".mission-control/resources.jsonl",
      binding_line(
        "urn:mc:event:01jf2p00000000000000000001", large, proposal_path, fingerprint,
      ) +
      "\n" +
      binding_line(
        "urn:mc:event:01jf2p00000000000000000002", small, proposal_path, fingerprint,
      ) +
      "\n",
    )
    comments.write(
      ".mission-control/comments.jsonl",
      comment_line(
        "urn:mc:event:01jf2q00000000000000000001", "urn:mc:comment:01jf2q00000000000000000003",
        large, "From branch B",
      ) +
      "\n" +
      comment_line(
        "urn:mc:event:01jf2q00000000000000000002", "urn:mc:comment:01jf2q00000000000000000004",
        small, "From branch A",
      ) +
      "\n",
    )
    let reply = comments.add(document(proposal_path), "New comment")
    assert_eq(reply.documents.length(), 1)
    assert_eq(reply.documents[0].threads.length(), 3)
    let events = comments.comment_events()
    guard events[2] is CommentAdded(_, comment) &&
      comment.target() is OnResource(target) else {
      fail("not a comment on a document")
    }
    assert_eq(target.to_text(), small)
  })
}

///|
async test "two resources at one path each use the time of their own binding for the archive" {
  with_comments(async fn(comments) {
    let logged = fingerprint_of(proposal_text)
    let older = "urn:mc:res:01jf2k00000000000000000001"
    let newer = "urn:mc:res:01jf2m00000000000000000009"
    comments.write(
      ".mission-control/resources.jsonl",
      binding_line(
        "urn:mc:event:01jf2p00000000000000000001",
        older,
        proposal_path,
        logged,
        at="2026-12-06T14:03:11.250Z",
      ) +
      "\n" +
      binding_line(
        "urn:mc:event:01jf2p00000000000000000002",
        newer,
        proposal_path,
        logged,
        at="2027-01-10T09:00:00.000Z",
      ) +
      "\n",
    )
    comments.write(
      ".mission-control/comments.jsonl",
      comment_line(
        "urn:mc:event:01jf2q00000000000000000001", "urn:mc:comment:01jf2q00000000000000000003",
        older, "On the older binding",
      ) +
      "\n" +
      comment_line(
        "urn:mc:event:01jf2q00000000000000000002", "urn:mc:comment:01jf2q00000000000000000004",
        newer, "On the newer binding",
      ) +
      "\n",
    )
    // The archive of 2026-12-06 can hold the document of the older binding,
    // and it is more than one day before the newer binding.
    write_below(comments.root, archived_path, proposal_text)
    comments.write(proposal_path, "# Add thing again\n")
    let reply = comments.list()
    assert_eq(document_paths(reply), [proposal_path])
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].resource.to_string(), older)
  })
}

///|
async test "the search reads the names of a folder in lexical order" {
  with_comments(
    async fn(comments) {
      comments.write("docs/guide.md", "# Guide\n")
      comments.add(document("docs/guide.md"), "Comment") |> ignore
      @fs.remove(comments.at("docs/guide.md"))
      // `z.md` is shorter than `aa.md`, and sorts after it.
      comments.write("z.md", "# Guide\n")
      comments.write("aa.md", "# Guide\n")
      let reply = comments.list()
      assert_eq(reply.detached.length(), 1)
      assert_eq(reply.detached[0].candidates.iter().collect(), ["aa.md"])
    },
    limits={ levels: 32, folders: 8192, files: 1, },
  )
}

///|
async test "a write that would make a log larger than 16 MiB is refused and changes nothing" {
  let limit = log_read_limit.to_int()
  // A log that ends 10 bytes below the limit, so a reader still reads it.
  let near_limit = (head : String) => {
    head + " ".repeat(limit - head.length() - 11) + "\n"
  }
  // The comment log.
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    comments.write(".mission-control/comments.jsonl", near_limit(""))
    let before = comments.snapshot()
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document(proposal_path),
      text: "Comment",
    }
    let refusal = comments.refusal(@app.add_comment, request)
    assert_true(refusal.contains("comments.jsonl"))
    assert_true(refusal.contains("16 MiB"))
    assert_eq(comments.snapshot(), before)
  })
  // The binding log.
  with_comments(async fn(comments) {
    comments.write("a.md", "# A\n")
    comments.write("b.md", "# B\n")
    comments.write(
      ".mission-control/resources.jsonl",
      near_limit(
        binding_line(
          "urn:mc:event:01jf2m00000000000000000001",
          "urn:mc:res:01jf2k00000000000000000001",
          "a.md",
          fingerprint_of("# A\n"),
        ) +
        "\n",
      ),
    )
    let before = comments.snapshot()
    let request : @app.AddComment = {
      workspace: comments.workspace,
      target: document("b.md"),
      text: "Comment",
    }
    let refusal = comments.refusal(@app.add_comment, request)
    assert_true(refusal.contains("resources.jsonl"))
    assert_true(refusal.contains("16 MiB"))
    assert_eq(comments.snapshot(), before)
  })
}

///|
async test "identifiers start after the largest identifier of a losing duplicate record" {
  with_comments(async fn(comments) {
    // The clock is at 1970, so only the logs give the order.
    comments.clock.val = 1000L
    let resource = "urn:mc:res:01jf2k00000000000000000001"
    let event = "urn:mc:event:01jf2m00000000000000000001"
    let root = "urn:mc:comment:01jf2m00000000000000000003"
    let larger = "urn:mc:comment:01jf2z00000000000000000003"
    // Two records with one event identifier. The line with the larger comment
    // identifier sorts later, so the reader drops it.
    comments.write(
      ".mission-control/comments.jsonl",
      comment_line(event, root, resource, "Kept") +
      "\n" +
      comment_line(event, larger, resource, "Dropped") +
      "\n",
    )
    comments.add(Reply(comment=@app.CommentId(root)), "A reply") |> ignore
    let dropped = @resource.CommentId(larger).ulid()
    let added = comments
      .comment_events()
      .filter(found => found.event_id().to_text() != event)
    assert_eq(added.length(), 1)
    guard added[0] is CommentAdded(envelope, comment) else {
      fail("not a comment")
    }
    assert_true(envelope.event().ulid() > dropped)
    assert_true(comment.id().ulid() > dropped)
  })
}

///|
async test "a log that starts with a byte order mark keeps its first line" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    comments.add(document(proposal_path), "Is this floor too strict?") |> ignore
    // An editor saved each log with a byte order mark.
    for name in ["comments.jsonl", "resources.jsonl"] {
      let text = comments.meta(name)
      comments.write(".mission-control/" + name, "\u{FEFF}" + text)
    }
    let reply = comments.list()
    assert_eq(document_paths(reply), [proposal_path])
    assert_eq(reply.documents[0].threads.length(), 1)
    assert_eq(reply.detached.length(), 0)
    assert_eq(reply.problems, [])
  })
}

///|
async test "a change of only the case of an extension is a move" {
  with_comments(async fn(comments) {
    comments.write("docs/Guide.MD", "# Guide\n")
    comments.add(document("docs/Guide.MD"), "Comment on the guide") |> ignore
    @fs.rename(comments.at("docs/Guide.MD"), comments.at("docs/Guide.md"))
    let reply = comments.list()
    assert_eq(document_paths(reply), ["docs/Guide.md"])
    assert_eq(reply.detached.length(), 0)
    assert_eq(reply.problems, [])
  })
}

///|
async test "a path through a folder link out of the workspace tells nothing of the files there" {
  // A folder link: a symbolic link on Linux and macOS, and a junction on
  // Windows, which needs no privilege.
  with_comments(async fn(comments) {
    let outside = below(comments.folder, "outside")
    @fs.mkdir(outside)
    @fs.write_file(below(outside, "secret.md"), "# Secret\n")
    @fs.mkdir(below(outside, "folder"))
    @fs.write_file(below(below(outside, "folder"), "deeper.md"), "# Deeper\n")
    @fs.symlink(target=outside, comments.at("escape"))
    comments.write("docs/real.md", "# Real\n")
    @fs.symlink(target=comments.at("docs"), comments.at("linked"))
    // A file, another spelling, a missing file, a folder, and a file below a
    // folder: each gives the same refusal.
    for
      path in [
        "escape/secret.md", "escape/Secret.md", "escape/missing.md", "escape/folder",
        "escape/folder/deeper.md", "escape/missing/deeper.md",
      ] {
      let expected = "Refused to access outside workspace root: \{path} escapes workspace."
      let read : @app.ReadDocumentText = {
        workspace: comments.workspace,
        path,
      }
      assert_eq(comments.refusal(@app.read_document_text, read), expected)
      let add : @app.AddComment = {
        workspace: comments.workspace,
        target: document(path),
        text: "Comment",
      }
      assert_eq(comments.refusal(@app.add_comment, add), expected)
    }
    // The listings that the relocators use do not read the folder outside.
    let paths = CommentsPaths(@core.FolderPath(comments.root, test_platform()))
    let listings = Listings(paths)
    assert_true(listings.names_of("escape") is OutsideRoot)
    assert_true(listings.names_of("escape/folder") is OutsideRoot)
    assert_true(listings.names_of("linked") is Listed(["real.md"]))
    assert_true(listings.names_of("") is Listed(_))
    assert_true(listings.names_of("missing") is Unlisted)
  })
}

///|
test "a workspace path of any length is a path of the machine" {
  let root = @core.FolderPath("/work/ws", Linux) catch {
    _ => abort("a valid root")
  }
  let folder = "a".repeat(70)
  let long = [folder, folder, folder, folder, "guide.md"].join("/")
  assert_true(long.length() > 256)
  assert_eq(
    machine_path_of(root, long).map(path => path.to_string()),
    Some("/work/ws/" + long),
  )
  assert_eq(
    machine_path_of(root, "").map(path => path.to_string()),
    Some("/work/ws"),
  )
  // A name longer than 256 code points is on no file system.
  assert_eq(machine_path_of(root, "docs/" + "a".repeat(257)), None)
}

///|
async test "a document whose path is longer than 256 characters takes comments and can move" {
  let folder = "a".repeat(70)
  let long = [folder, folder, folder, folder, "guide.md"].join("/")
  let moved = [folder, folder, folder, "b".repeat(70), "guide.md"].join("/")
  assert_true(long.length() > 256)
  with_comments(async fn(comments) {
    // Windows makes a path longer than 260 characters only when long paths
    // are on for the machine (error 3 or 206 otherwise). Linux and macOS run
    // the test.
    comments.write(long, "# Guide\n") catch {
      @os_error.OSError(3 | 206, ..) if @async.platform is Windows => {
        println(
          "skip: Windows refused a path longer than 260 characters; the test of a long path runs on Linux and macOS",
        )
        return
      }
      error => raise error
    }
    let reply = comments.add(document(long), "Comment on a deep guide")
    assert_eq(document_paths(reply), [long])
    let read : @app.DocumentText = comments.call(@app.read_document_text, {
      workspace: comments.workspace,
      path: long,
    })
    assert_eq(read.text, "# Guide\n")
    // The file moves to another folder with a long path: the search finds it.
    comments.write(moved, "# Guide\n")
    @fs.remove(comments.at(long))
    let reply = comments.list()
    assert_eq(document_paths(reply), [moved])
    assert_eq(reply.problems, [])
  })
}

///|
async test "workspace source reads only bounded regular UTF-8 text" {
  with_comments(async fn(comments) {
    comments.write("AGENTS.md", "one\r\ntwo")
    comments.write("large.txt", "a".repeat(1048577))
    comments.write("limit.txt", "a".repeat(1048576))
    @fs.write_file(comments.at("binary.txt"), b"a\x00b")
    @fs.write_file(comments.at("invalid.txt"), b"a\xFFb")
    let req : @app.ReadDocumentText = {
      workspace: comments.workspace,
      path: "AGENTS.md",
    }
    let reply = comments.call(@app.read_workspace_source, req)
    assert_eq(reply.text, "one\ntwo")
    let limit = comments.call(@app.read_workspace_source, {
      ..req,
      path: "limit.txt",
    })
    assert_eq(limit.text.length(), 1048576)
    for
      path in [
        "large.txt", "binary.txt", "invalid.txt", "missing.txt", "../AGENTS.md",
        "/AGENTS.md",
      ] {
      comments.refusal(@app.read_workspace_source, { ..req, path, }) |> ignore
    }
  })
}
