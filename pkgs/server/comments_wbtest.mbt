// Tests of the notes of a workspace on the real file system: the file stores,
// the checks of the paths, the identifier source, the limits, the repair of
// the bindings and the five commands.

///|
/// A workspace on the real file system, and an app that serves it.
priv struct Notes {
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
/// The time of Ana's note: 2026-12-06T14:03:11.250Z.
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
fn notes_app(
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
/// clock of the app starts at the time of Ana's note.
async fn with_notes(
  run : async (Notes) -> Unit,
  git~ : Bool = false,
  email~ : String? = None,
  random~ : (Int32) -> Bytes? = @env.rand,
  limits~ : SearchLimits = standard_search_limits,
) -> Unit {
  with_folder("mc-notes-", async fn(folder) {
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
      let app = notes_app(instance, group, clock, random~, limits~)
      let workspace = add_workspace(app, root)
      run({ app, folder, root, workspace, clock, })
    })
  })
}

///|
/// Calls a command as a client does.
async fn[Req : ToJson, Res : @json.FromJson] Notes::call(
  self : Notes,
  command : @proton_contract.Command[Req, Res],
  request : Req,
) -> Res {
  @json.from_json(self.app.call(command.name(), request.to_json()))
}

///|
/// The text of the refusal of a command. The test fails when the command does
/// not refuse.
async fn[Req : ToJson, Res] Notes::refusal(
  self : Notes,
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
async fn Notes::write(self : Notes, path : String, text : String) -> Unit {
  write_below(self.root, path, text)
}

///|
/// The path of the machine for a path below the root of the workspace.
fn Notes::at(self : Notes, path : String) -> String {
  let mut result = self.root
  for name in path.split("/") {
    result = below(result, name.to_owned())
  }
  result
}

///|
/// The text of a file of `.mission-control`, or `<none>`.
async fn Notes::meta(self : Notes, name : String) -> String {
  let path = self.at(".mission-control/" + name)
  @fs.read_file(path).text() catch {
    _ => "<none>"
  }
}

///|
/// The files of `.mission-control` and their text, to show that a command
/// wrote nothing.
async fn Notes::snapshot(self : Notes) -> String {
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
    self.meta("notes.jsonl"),
    self.meta("resources.jsonl"),
    self.meta(".gitattributes"),
  ]
  "\{kind}|\{texts.join("|")}"
}

///|
async fn Notes::list(self : Notes) -> @app.WorkspaceNotes {
  self.call(@app.list_workspace_notes, self.workspace)
}

///|
async fn Notes::add(
  self : Notes,
  target : @app.NoteTarget,
  text : String,
) -> @app.WorkspaceNotes {
  self.call(@app.add_note, { workspace: self.workspace, target, text, })
}

///|
fn document(path : String) -> @app.NoteTarget {
  Document(path~)
}

///|
/// The range target of the first place of `exact` in `text`.
fn range_of(path : String, text : String, exact : String) -> @app.NoteTarget {
  let start = text.find(exact).unwrap()
  Range(path~, start~, end=start + exact.length(), exact~)
}

///|
/// The paths of the documents of a reply.
fn document_paths(notes : @app.WorkspaceNotes) -> Array[String] {
  notes.documents.iter().map(document => document.path).collect()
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
async fn Notes::bindings(self : Notes) -> Array[@resource.ResourceBound] {
  @resource.read_binding_log(self.meta("resources.jsonl"))
  .events()
  .iter()
  .collect()
}

///|
/// The note events of the note log of the workspace.
async fn Notes::note_events(self : Notes) -> Array[@resource.NoteEvent] {
  @resource.read_note_log(self.meta("notes.jsonl")).events().iter().collect()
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
/// A note event on a document, for logs that a test writes.
fn note_line(
  event : String,
  note : String,
  resource : String,
  text : String,
) -> String raise {
  @resource.NoteEvent::NoteAdded(
    @resource.Envelope(
      event=@resource.EventId(event),
      at=@resource.Timestamp("2026-12-06T14:03:11.250Z"),
      by=@resource.Actor("human:ana@example.org"),
    ),
    @resource.Note(
      id=@resource.NoteId(note),
      target=OnResource(@resource.ResourceId(resource)),
      body=@resource.NoteBody(text),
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
  with_notes(async fn(notes) {
    let paths = NotesPaths(@core.FolderPath(notes.root, test_platform()))
    let store : &@store.NoteStore = FileNoteStore::{ paths, }
    let log : &@store.BindingLog = FileBindingLog::{ paths, }
    assert_eq(store.read().events().length(), 0)
    assert_eq(log.read().events().length(), 0)
    let event = @resource.read_note_log(
        note_line(
          "urn:mc:event:01jf2m00000000000000000001", "urn:mc:note:01jf2m00000000000000000003",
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
      notes.meta("notes.jsonl"),
      event.to_line() + "\n" + event.to_line() + "\n",
    )
  })
}

///|
async test "an append to a log without a last line feed adds a line feed first" {
  with_notes(async fn(notes) {
    let partial = "{\"NoteAdded\":{\"event\":\"urn:mc:event:01jf2m"
    notes.write(".mission-control/notes.jsonl", partial)
    let paths = NotesPaths(@core.FolderPath(notes.root, test_platform()))
    let store : &@store.NoteStore = FileNoteStore::{ paths, }
    let event = @resource.read_note_log(
        note_line(
          "urn:mc:event:01jf2m00000000000000000001", "urn:mc:note:01jf2m00000000000000000003",
          "urn:mc:res:01jf2k00000000000000000001", "Is this floor too strict?",
        ) +
        "\n",
      ).events()[0]
    store.append([event])
    assert_eq(
      notes.meta("notes.jsonl"),
      partial + "\n" + event.to_line() + "\n",
    )
    let read = store.read()
    assert_eq(read.events().iter().collect(), [event])
    assert_eq(read.problems().length(), 1)
  })
}

///|
async test "the first write adds the line of the logs to .gitattributes and keeps the other lines" {
  with_notes(async fn(notes) {
    notes.write(".mission-control/.gitattributes", "*.ttl text eol=lf\n")
    notes.write(proposal_path, proposal_text)
    notes.add(document(proposal_path), "Is this floor too strict?") |> ignore
    assert_eq(
      notes.meta(".gitattributes"),
      "*.ttl text eol=lf\n*.jsonl text eol=lf merge=union\n",
    )
    // The line stays one line after the next write.
    notes.add(document(proposal_path), "Second note") |> ignore
    assert_eq(
      notes.meta(".gitattributes"),
      "*.ttl text eol=lf\n*.jsonl text eol=lf merge=union\n",
    )
  })
}

// The checks of the paths.

///|
async test "a link in .mission-control is refused before a read or a write" {
  // A folder link: a symbolic link on Linux and macOS, and a junction on
  // Windows, which needs no privilege.
  with_notes(async fn(notes) {
    let outside = below(notes.folder, "outside")
    @fs.mkdir(outside)
    @fs.symlink(target=outside, notes.at(".mission-control"))
    notes.write(proposal_path, proposal_text)
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document(proposal_path),
      text: "Note",
    }
    assert_true(
      notes.refusal(@app.list_workspace_notes, notes.workspace).contains("link"),
    )
    assert_true(notes.refusal(@app.add_note, request).contains("link"))
    assert_eq(@fs.readdir(outside), [])
  })
  // A link to a log that does not exist yet, outside the workspace.
  with_notes(async fn(notes) {
    let outside = below(notes.folder, "outside")
    @fs.mkdir(outside)
    @fs.mkdir(notes.at(".mission-control"))
    let target = below(outside, "notes.jsonl")
    guard file_link(target, notes.at(".mission-control/notes.jsonl")) else {
      return
    }
    notes.write(proposal_path, proposal_text)
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document(proposal_path),
      text: "Note",
    }
    assert_true(notes.refusal(@app.add_note, request).contains("link"))
    assert_false(@fs.exists(target))
    assert_eq(notes.meta("resources.jsonl"), "<none>")
  })
  // Links to files that exist: the binding log and the attributes.
  for name in ["resources.jsonl", ".gitattributes"] {
    with_notes(async fn(notes) {
      let outside = below(notes.folder, "outside.txt")
      @fs.write_file(outside, "kept\n")
      @fs.mkdir(notes.at(".mission-control"))
      guard file_link(outside, notes.at(".mission-control/" + name)) else {
        return
      }
      notes.write(proposal_path, proposal_text)
      let request : @app.AddNote = {
        workspace: notes.workspace,
        target: document(proposal_path),
        text: "Note",
      }
      assert_true(notes.refusal(@app.add_note, request).contains("link"))
      assert_true(
        notes
        .refusal(@app.list_workspace_notes, notes.workspace)
        .contains("link"),
      )
      assert_eq(@fs.read_file(outside).text(), "kept\n")
      assert_eq(notes.meta("notes.jsonl"), "<none>")
    })
  }
}

///|
async test "a wrong kind in .mission-control is refused before a read or a write" {
  // A folder where the note log must be.
  with_notes(async fn(notes) {
    @fs.mkdir(notes.at(".mission-control"))
    @fs.mkdir(notes.at(".mission-control/notes.jsonl"))
    notes.write(proposal_path, proposal_text)
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document(proposal_path),
      text: "Note",
    }
    assert_true(
      notes.refusal(@app.add_note, request).contains("not a regular file"),
    )
    assert_true(
      notes
      .refusal(@app.list_workspace_notes, notes.workspace)
      .contains("not a regular file"),
    )
    assert_eq(notes.meta("resources.jsonl"), "<none>")
  })
  // A file where the folder must be.
  with_notes(async fn(notes) {
    notes.write(".mission-control", "not a folder")
    notes.write(proposal_path, proposal_text)
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document(proposal_path),
      text: "Note",
    }
    assert_true(notes.refusal(@app.add_note, request).contains("not a folder"))
    assert_eq(
      @fs.read_file(notes.at(".mission-control")).text(),
      "not a folder",
    )
  })
}

///|
async test "a document link in the workspace is bound under the path of the command" {
  with_notes(async fn(notes) {
    notes.write("docs/real.md", "# Real\n")
    // A folder that is a link: a junction on Windows.
    @fs.symlink(target=notes.at("docs"), notes.at("linked"))
    let reply = notes.add(document("linked/real.md"), "Through a folder link")
    assert_eq(document_paths(reply), ["linked/real.md"])
    guard file_link(notes.at("docs/real.md"), notes.at("docs/alias.md")) else {
      return
    }
    let reply = notes.add(document("docs/alias.md"), "Through a file link")
    assert_eq(document_paths(reply), ["docs/alias.md", "linked/real.md"])
    assert_eq(notes.bindings().map(binding => binding.path().to_text()), [
      "linked/real.md", "docs/alias.md",
    ])
  })
}

///|
async test "a document link out of the workspace is refused" {
  with_notes(async fn(notes) {
    let outside = below(notes.folder, "outside")
    @fs.mkdir(outside)
    @fs.write_file(below(outside, "secret.md"), "# Secret\n")
    @fs.symlink(target=outside, notes.at("escape"))
    let read : @app.ReadDocumentText = {
      workspace: notes.workspace,
      path: "escape/secret.md",
    }
    assert_true(
      notes.refusal(@app.read_document_text, read).contains("escapes workspace"),
    )
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document("escape/secret.md"),
      text: "Note",
    }
    assert_true(
      notes.refusal(@app.add_note, request).contains("escapes workspace"),
    )
    assert_eq(notes.snapshot().contains("notes.jsonl"), false)
    guard file_link(below(outside, "secret.md"), notes.at("alias.md")) else {
      return
    }
    let read : @app.ReadDocumentText = {
      workspace: notes.workspace,
      path: "alias.md",
    }
    assert_true(
      notes.refusal(@app.read_document_text, read).contains("escapes workspace"),
    )
  })
}

///|
async test "a path with a different spelling or out of the tree is refused" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let before = notes.snapshot()
    for
      path in [
        "openspec/changes/add-thing/Proposal.md", "openspec/changes/Add-Thing/proposal.md",
        "../outside.md", "/etc/hosts", "C:/Windows/win.ini", "openspec\\changes\\add-thing\\proposal.md",
        "openspec/changes/add-thing", "openspec/changes/add-thing/missing.md",
      ] {
      let read : @app.ReadDocumentText = { workspace: notes.workspace, path, }
      notes.refusal(@app.read_document_text, read) |> ignore
      let add : @app.AddNote = {
        workspace: notes.workspace,
        target: document(path),
        text: "Note",
      }
      notes.refusal(@app.add_note, add) |> ignore
    }
    assert_eq(notes.snapshot(), before)
  })
}

///|
async test "a change of only the case of a name is a move on each system" {
  with_notes(async fn(notes) {
    notes.write("docs/Guide.md", "# Guide\n")
    notes.add(document("docs/Guide.md"), "Note on the guide") |> ignore
    @fs.rename(notes.at("docs/Guide.md"), notes.at("docs/guide.md"))
    let reply = notes.list()
    assert_eq(document_paths(reply), ["docs/guide.md"])
    assert_eq(reply.problems.length(), 0)
    // The old spelling is not a file for a command.
    let read : @app.ReadDocumentText = {
      workspace: notes.workspace,
      path: "docs/Guide.md",
    }
    notes.refusal(@app.read_document_text, read) |> ignore
  })
}

// The identifier source.

///|
async test "identifiers stay larger than the logs after a restart with a clock that went back" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let added = notes.add(document(proposal_path), "Is this floor too strict?")
    let thread = added.documents[0].threads[0].id()
    notes.call(@app.set_thread_state, {
      workspace: notes.workspace,
      thread,
      state: Resolved,
    })
    |> ignore
    // A new server with an empty memory, and a clock five seconds back.
    notes.clock.val = notes.clock.val - 5000L
    @async.with_task_group(async fn(group) {
      let restarted = notes_app(
        notes.app.folder,
        group,
        notes.clock,
        projects=notes.app.projects,
      )
      let request : @app.SetThreadState = {
        workspace: notes.workspace,
        thread,
        state: Open,
      }
      let reply : @app.WorkspaceNotes = @json.from_json(
        restarted.call(@app.set_thread_state.name(), request.to_json()),
      )
      assert_eq(reply.documents[0].threads[0].state, Open)
    })
    let events = notes.note_events()
    assert_eq(events.length(), 3)
    let ids = events.map(event => event.event_id())
    assert_true(ids[2] > ids[1])
    assert_true(ids[1] > ids[0])
  })
}

///|
async test "one identifier source serves each workspace and starts after the largest identifier of the logs" {
  with_notes(async fn(notes) {
    // The clock is at 1970, so only the logs give the order.
    notes.clock.val = 1000L
    notes.write("a.md", "# A\n")
    notes.write(
      ".mission-control/resources.jsonl",
      binding_line(
        "urn:mc:event:01jf2m00000000000000000001",
        "urn:mc:res:01jf2p00000000000000000005",
        "a.md",
        fingerprint_of("# A\n"),
      ) +
      "\n",
    )
    let other = below(notes.folder, "other")
    @fs.mkdir(other)
    write_below(other, "b.md", "# B\n")
    let workspace_b = add_workspace(notes.app, other)
    notes.add(document("a.md"), "In A") |> ignore
    let in_b : @app.AddNote = {
      workspace: workspace_b,
      target: document("b.md"),
      text: "In B",
    }
    notes.call(@app.add_note, in_b) |> ignore
    let seed = @resource.ResourceId("urn:mc:res:01jf2p00000000000000000005").ulid()
    let a_ids = notes.note_events().map(event => event.event_id().ulid())
    let b_log = @fs.read_file(
      below(below(other, ".mission-control"), "notes.jsonl"),
    ).text()
    let b_ids = @resource.read_note_log(b_log)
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
  with_notes(async fn(notes) {
    notes.write("a.md", "# A\n")
    notes.write(
      ".mission-control/resources.jsonl",
      binding_line(
        "urn:mc:event:7zzzzzzzzzzzzzzzzzzzzzzzzz",
        "urn:mc:res:01jf2p00000000000000000005",
        "a.md",
        fingerprint_of("# A\n"),
      ) +
      "\n",
    )
    let before = notes.snapshot()
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document("a.md"),
      text: "Note",
    }
    assert_true(notes.refusal(@app.add_note, request).contains("identifier"))
    assert_eq(notes.snapshot(), before)
  })
  with_notes(async fn(notes) {
    notes.write("a.md", "# A\n")
    // More than 48 bits.
    notes.clock.val = 281_474_976_710_656L
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document("a.md"),
      text: "Note",
    }
    assert_true(notes.refusal(@app.add_note, request).contains("clock"))
    assert_eq(notes.meta("notes.jsonl"), "<none>")
  })
  with_notes(
    async fn(notes) {
      notes.write("a.md", "# A\n")
      let request : @app.AddNote = {
        workspace: notes.workspace,
        target: document("a.md"),
        text: "Note",
      }
      assert_true(
        notes.refusal(@app.add_note, request).contains("random bytes"),
      )
      assert_eq(notes.meta("notes.jsonl"), "<none>")
    },
    random=_ => None,
  )
}

// The limits.

///|
async test "a log larger than 16 MiB is reported and stops each write" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let added = notes.add(document(proposal_path), "Note")
    let thread = added.documents[0].threads[0].id()
    let resource = notes.bindings()[0].resource().to_text()
    let large = "x".repeat(16 * 1024 * 1024 + 1)
    notes.write(".mission-control/notes.jsonl", large)
    let reply = notes.list()
    assert_eq(reply.documents.length(), 0)
    assert_true(
      reply.problems
      .iter()
      .any(problem => problem.contains("larger than 16 MiB")),
    )
    let add : @app.AddNote = {
      workspace: notes.workspace,
      target: document(proposal_path),
      text: "Note",
    }
    assert_true(notes.refusal(@app.add_note, add).contains("16 MiB"))
    let state : @app.SetThreadState = {
      workspace: notes.workspace,
      thread,
      state: Resolved,
    }
    assert_true(notes.refusal(@app.set_thread_state, state).contains("16 MiB"))
    let attach : @app.AttachResource = {
      workspace: notes.workspace,
      resource: @app.ResourceId(resource),
      path: proposal_path,
    }
    assert_true(notes.refusal(@app.attach_resource, attach).contains("16 MiB"))
    assert_eq(notes.bindings().length(), 1)
  })
}

///|
async test "a document larger than 2 MiB is refused" {
  with_notes(async fn(notes) {
    let large = "a".repeat(2 * 1024 * 1024 + 1)
    notes.write("large.md", large)
    // At the limit, the document is accepted.
    notes.write("limit.md", "a".repeat(2 * 1024 * 1024))
    let read : @app.ReadDocumentText = {
      workspace: notes.workspace,
      path: "large.md",
    }
    assert_true(notes.refusal(@app.read_document_text, read).contains("2 MiB"))
    for target in [document("large.md"), range_of("large.md", large, "aaa")] {
      let request : @app.AddNote = {
        workspace: notes.workspace,
        target,
        text: "Note",
      }
      assert_true(notes.refusal(@app.add_note, request).contains("2 MiB"))
    }
    assert_eq(notes.meta("notes.jsonl"), "<none>")
    let at_limit : @app.DocumentText = notes.call(@app.read_document_text, {
      workspace: notes.workspace,
      path: "limit.md",
    })
    assert_eq(at_limit.text.length(), 2 * 1024 * 1024)
  })
}

///|
async test "the text of a document has no byte order mark, LF line ends and replacement characters" {
  with_notes(async fn(notes) {
    let bytes = b"\xEF\xBB\xBF# Proposal\r\n\r\nThe score \xFF SHALL be at least 80.\r\n"
    @fs.write_file(notes.at("doc.md"), bytes)
    let before = notes.snapshot()
    let reply : @app.DocumentText = notes.call(@app.read_document_text, {
      workspace: notes.workspace,
      path: "doc.md",
    })
    let expected = "# Proposal\n\nThe score \u{FFFD} SHALL be at least 80.\n"
    assert_eq(reply.text, expected)
    assert_eq(reply.fingerprint, fingerprint_of(expected))
    assert_true(reply.fingerprint.has_prefix("fnv1a64:"))
    assert_eq(notes.snapshot(), before)
  })
}

///|
async test "two notes at the same time each get one line" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    @async.with_task_group(fn(group) {
      for text in ["First note", "Second note", "Third note"] {
        group.spawn_bg(async fn() {
          notes.add(document(proposal_path), text) |> ignore
        })
      }
    })
    let read = @resource.read_note_log(notes.meta("notes.jsonl"))
    assert_eq(read.events().length(), 3)
    assert_eq(read.problems().length(), 0)
    assert_eq(lines_of(notes.meta("notes.jsonl")).length(), 3)
    // The first command made the resource, and the others used it.
    assert_eq(notes.bindings().length(), 1)
    assert_eq(notes.list().documents[0].threads.length(), 3)
  })
}

// The actor.

///|
async test "the actor of a note comes from the Git address of the workspace" {
  with_notes(
    async fn(notes) {
      notes.write(proposal_path, proposal_text)
      let reply = notes.add(document(proposal_path), "Note")
      assert_eq(reply.documents[0].threads[0].root.by, "human:ana@example.org")
      assert_eq(
        notes.bindings()[0].envelope().by().to_text(),
        "human:ana@example.org",
      )
    },
    git=true,
    email=Some("  ana@example.org "),
  )
}

///|
async test "the actor is human:local for an address that is not valid and outside Git" {
  with_notes(
    async fn(notes) {
      notes.write(proposal_path, proposal_text)
      let reply = notes.add(document(proposal_path), "Note")
      assert_eq(reply.documents[0].threads[0].root.by, "human:local")
    },
    git=true,
    email=Some("Ana <ana@example.org>"),
  )
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let reply = notes.add(document(proposal_path), "Note")
    assert_eq(reply.documents[0].threads[0].root.by, "human:local")
  })
}

// The repair of the bindings.

///|
async test "a range note follows its archived proposal, and the list writes nothing" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let target = range_of(proposal_path, proposal_text, "SHALL be at least 80")
    notes.add(target, "Is this floor too strict?") |> ignore
    // A different part of the proposal changes, and the change is archived.
    let edited = proposal_text.replace(old="None.", new="Some impact.")
    notes.write(proposal_path, edited)
    write_below(notes.root, archived_path, edited)
    @fs.remove(notes.at(proposal_path))
    @fs.rmdir(notes.at("openspec/changes/add-thing"))
    let before = notes.snapshot()
    let reply = notes.list()
    assert_eq(notes.snapshot(), before)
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
  with_notes(async fn(notes) {
    // 04:36 UTC on 2026-12-07 is 22:36 on 2026-12-06 at UTC-6.
    notes.clock.val = (@resource.Timestamp("2026-12-07T04:36:00.000Z") catch {
      _ => abort("a valid time")
    }).unix_ms()
    notes.write(proposal_path, proposal_text)
    notes.add(document(proposal_path), "Note") |> ignore
    let edited = proposal_text + "More.\n"
    write_below(notes.root, archived_path, edited)
    @fs.remove(notes.at(proposal_path))
    assert_eq(document_paths(notes.list()), [archived_path])
  })
}

///|
async test "a new change on the old path detaches the resource until a person attaches it" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    notes.add(document(proposal_path), "On the first change") |> ignore
    let resource = notes.bindings()[0].resource()
    // The change is archived, and a new change gets its name.
    write_below(notes.root, archived_path, proposal_text)
    notes.write(proposal_path, "# Add thing again\n")
    let reply = notes.list()
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].last_path, Some(proposal_path))
    // The order of the candidates is not part of the reply.
    let candidates = reply.detached[0].candidates.iter().collect()
    candidates.sort()
    assert_eq(candidates, [proposal_path, archived_path])
    let attached = notes.call(@app.attach_resource, {
      workspace: notes.workspace,
      resource: @app.ResourceId(resource.to_text()),
      path: archived_path,
    })
    assert_eq(document_paths(attached), [archived_path])
    let last = notes.bindings()[1]
    assert_eq(last.path().to_text(), archived_path)
    assert_eq(last.excluded().iter().map(path => path.to_text()).collect(), [
      proposal_path,
    ])
    // The new change is edited: the excluded path keeps the notes away.
    notes.write(proposal_path, "# Add thing again\n\nMore.\n")
    assert_eq(document_paths(notes.list()), [archived_path])
  })
}

///|
async test "a copy of a document does not take the notes when the first document is edited" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    notes.add(document(proposal_path), "On the first change") |> ignore
    notes.write("openspec/changes/add-other/proposal.md", proposal_text)
    notes.write(proposal_path, proposal_text + "Edited.\n")
    let reply = notes.list()
    assert_eq(document_paths(reply), [proposal_path])
    assert_eq(reply.detached.length(), 0)
  })
}

///|
async test "the search skips hidden folders, links and files larger than 2 MiB" {
  with_notes(async fn(notes) {
    notes.write("docs/guide.md", "# Guide\n")
    notes.add(document("docs/guide.md"), "Note") |> ignore
    @fs.remove(notes.at("docs/guide.md"))
    notes.write(".hidden/guide.md", "# Guide\n")
    notes.write("node_modules/guide.md", "# Guide\n")
    notes.write("large/guide.md", "# Guide\n" + "a".repeat(3 * 1024 * 1024))
    // A folder link to a folder with a copy.
    let outside = below(notes.folder, "outside")
    @fs.mkdir(outside)
    @fs.write_file(below(outside, "guide.md"), "# Guide\n")
    @fs.symlink(target=outside, notes.at("linked"))
    let reply = notes.list()
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].candidates.length(), 0)
    assert_eq(reply.problems.length(), 0)
    // A copy in a normal folder is the one candidate: a move.
    notes.write("moved/guide.md", "# Guide\n")
    assert_eq(document_paths(notes.list()), ["moved/guide.md"])
  })
}

///|
async test "the search does not follow a link to a file" {
  with_notes(async fn(notes) {
    notes.write("docs/guide.md", "# Guide\n")
    notes.add(document("docs/guide.md"), "Note") |> ignore
    let outside = below(notes.folder, "guide.md")
    @fs.write_file(outside, "# Guide\n")
    @fs.remove(notes.at("docs/guide.md"))
    guard file_link(outside, notes.at("docs/copy.md")) else { return }
    let reply = notes.list()
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].candidates.length(), 0)
  })
}

///|
async test "the search stops at its limits and keeps the files that it found" {
  let copies = async fn(notes : Notes) {
    notes.write("docs/guide.md", "# Guide\n")
    notes.add(document("docs/guide.md"), "Note") |> ignore
    @fs.remove(notes.at("docs/guide.md"))
    for folder in ["a", "b", "c"] {
      notes.write(folder + "/guide.md", "# Guide\n")
    }
  }
  let incomplete = (reply : @app.WorkspaceNotes) => {
    reply.problems.iter().any(problem => problem.contains("search"))
  }
  // The file limit: the search reads a and b, and stops at c.
  with_notes(
    async fn(notes) {
      copies(notes)
      let reply = notes.list()
      assert_eq(reply.detached.length(), 1)
      assert_eq(reply.detached[0].candidates.iter().collect(), [
        "a/guide.md", "b/guide.md",
      ])
      assert_true(incomplete(reply))
    },
    limits={ levels: 32, folders: 8192, files: 2, },
  )
  // The folder limit.
  with_notes(
    async fn(notes) {
      copies(notes)
      let reply = notes.list()
      assert_eq(reply.detached.length(), 1)
      assert_true(incomplete(reply))
    },
    limits={ levels: 32, folders: 2, files: 4096, },
  )
  // The level limit: a copy two levels down is not found, even when it is the
  // only copy.
  with_notes(
    async fn(notes) {
      notes.write("docs/guide.md", "# Guide\n")
      notes.add(document("docs/guide.md"), "Note") |> ignore
      @fs.remove(notes.at("docs/guide.md"))
      notes.write("a/b/guide.md", "# Guide\n")
      let reply = notes.list()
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
  with_notes(
    async fn(notes) {
      notes.write("docs/guide.md", "# Guide\n")
      notes.add(document("docs/guide.md"), "Note") |> ignore
      notes.write("docs/guide.md", "# Guide\n\nEdited.\n")
      let reply = notes.list()
      assert_eq(document_paths(reply), ["docs/guide.md"])
      assert_eq(reply.problems.length(), 0)
      @fs.remove(notes.at("docs/guide.md"))
      let reply = notes.list()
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
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    notes.add(document(proposal_path), "Note") |> ignore
    let logged = notes.bindings()[0].fingerprint()
    // The archive has a copy, but the relocators are not asked.
    write_below(notes.root, archived_path, proposal_text)
    notes.write(proposal_path, "a".repeat(2 * 1024 * 1024 + 1))
    let reply = notes.list()
    assert_eq(document_paths(reply), [proposal_path])
    assert_true(reply.problems.iter().any(problem => problem.contains("2 MiB")))
    // A write keeps the fingerprint of the log.
    notes.call(@app.set_thread_state, {
      workspace: notes.workspace,
      thread: reply.documents[0].threads[0].id(),
      state: Resolved,
    })
    |> ignore
    assert_eq(notes.bindings().length(), 1)
    assert_eq(notes.bindings()[0].fingerprint(), logged)
  })
}

// The commands.

///|
async test "list_workspace_notes of a workspace without notes writes nothing" {
  with_notes(async fn(notes) {
    let reply = notes.list()
    assert_eq(reply.workspace, notes.workspace.workspace)
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 0)
    assert_eq(reply.problems.length(), 0)
    assert_false(@fs.exists(notes.at(".mission-control")))
  })
}

///|
async test "add_note on a range makes the selectors from the text and writes the binding first" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let target = range_of(proposal_path, proposal_text, "SHALL be at least 80")
    let reply = notes.add(target, "Is this floor too strict?")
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
    // The binding of the resource and the note, one line each.
    let bindings = notes.bindings()
    assert_eq(bindings.length(), 1)
    assert_eq(bindings[0].path().to_text(), proposal_path)
    assert_eq(bindings[0].fingerprint().as_str(), fingerprint_of(proposal_text))
    let events = notes.note_events()
    assert_eq(events.length(), 1)
    guard events[0] is NoteAdded(_, note) &&
      note.target() is OnRange(source~, ..) else {
      fail("not a range note")
    }
    assert_eq(source, bindings[0].resource())
    // The binding event has the smaller identifier: it was made first.
    assert_true(bindings[0].event_id() < events[0].event_id())
  })
}

///|
async test "add_note refuses a wrong range, a changed text and a body that breaks a rule" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let start = proposal_text.find("SHALL").unwrap()
    let length = proposal_text.length()
    let ranges : Array[(Int32, Int32, String)] = [
      (start, start, ""),
      (-1, 3, "# A"),
      (length - 2, length + 2, "x"),
      (start, start + 20, "SHALL be at least 85"),
    ]
    let refused = async fn(target : @app.NoteTarget, text : String) {
      notes.refusal(@app.add_note, { workspace: notes.workspace, target, text, })
    }
    for range in ranges {
      refused(
        Range(path=proposal_path, start=range.0, end=range.1, exact=range.2),
        "Note",
      )
      |> ignore
    }
    let long_text = "a".repeat(5000)
    notes.write("long.md", long_text)
    refused(
      Range(path="long.md", start=0, end=4097, exact="a".repeat(4097)),
      "Note",
    )
    |> ignore
    for body in ["", "   \t\n ", "a".repeat(16385), "é".repeat(8193)] {
      assert_true(
        refused(document(proposal_path), body).contains("text of a note"),
      )
    }
    refused(
      Reply(note=@app.NoteId("urn:mc:note:01jf2m00000000000000000099")),
      "Note",
    )
    |> ignore
    // A note identifier that is a URN, but not a ULID.
    refused(Reply(note=@app.NoteId("urn:mc:note:not-a-ulid")), "Note") |> ignore
    assert_false(@fs.exists(notes.at(".mission-control")))
    // A range of 4096 code points and a body of 16384 bytes are accepted.
    notes.add(
      Range(path="long.md", start=0, end=4096, exact="a".repeat(4096)),
      "a".repeat(16384),
    )
    |> ignore
  })
}

///|
async test "replies and the state of a thread" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let first = notes.add(document(proposal_path), "Is this floor too strict?")
    let root = first.documents[0].threads[0].id()
    let replied = notes.add(Reply(note=root), "Let us lower it to 85.")
    let reply_id = replied.documents[0].threads[0].replies[0].id
    let nested = notes.add(Reply(note=reply_id), "Agreed.")
    let thread = nested.documents[0].threads[0]
    assert_eq(thread.notes().iter().map(note => note.text).collect(), [
      "Is this floor too strict?", "Let us lower it to 85.", "Agreed.",
    ])
    // The state of a thread takes only its first note.
    let before = notes.snapshot()
    for
      thread in [
        reply_id,
        @app.NoteId("urn:mc:note:01jf2m00000000000000000099"),
      ] {
      notes.refusal(@app.set_thread_state, {
        workspace: notes.workspace,
        thread,
        state: Resolved,
      })
      |> ignore
    }
    assert_eq(notes.snapshot(), before)
    let resolved = notes.call(@app.set_thread_state, {
      workspace: notes.workspace,
      thread: root,
      state: Resolved,
    })
    assert_eq(resolved.documents[0].threads[0].state, Resolved)
    assert_eq(resolved.open_thread_count(), 0)
    let reopened = notes.call(@app.set_thread_state, {
      workspace: notes.workspace,
      thread: root,
      state: Open,
    })
    assert_eq(reopened.documents[0].threads[0].state, Open)
  })
}

///|
async test "a thread without a binding is detached without a last path and can be attached" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let resource = "urn:mc:res:01jf2k00000000000000000001"
    notes.write(
      ".mission-control/notes.jsonl",
      note_line(
        "urn:mc:event:01jf2m00000000000000000001", "urn:mc:note:01jf2m00000000000000000003",
        resource, "Is this floor too strict?",
      ) +
      "\n",
    )
    let reply = notes.list()
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].last_path, None)
    assert_eq(reply.detached[0].candidates.length(), 0)
    assert_eq(reply.problems.length(), 1)
    let attached = notes.call(@app.attach_resource, {
      workspace: notes.workspace,
      resource: @app.ResourceId(resource),
      path: proposal_path,
    })
    assert_eq(document_paths(attached), [proposal_path])
    assert_eq(attached.problems.length(), 0)
    assert_eq(notes.bindings()[0].excluded().length(), 0)
  })
}

///|
async test "attach_resource refuses an unknown, a bound or a missing resource and a wrong path" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    notes.add(document(proposal_path), "Note") |> ignore
    let bound = notes.bindings()[0].resource().to_text()
    notes.write("large.md", "a".repeat(2 * 1024 * 1024 + 1))
    let before = notes.snapshot()
    let attach = async fn(resource : String, path : String) {
      notes.refusal(@app.attach_resource, {
        workspace: notes.workspace,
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
    @fs.remove(notes.at(proposal_path))
    for
      path in [
        "openspec/changes/add-thing/Proposal.md", "missing.md", "large.md", "../x.md",
      ] {
      attach(bound, path) |> ignore
    }
    assert_eq(notes.snapshot(), before)
  })
}

///|
async test "a write appends a pending repair before its own event" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let added = notes.add(document(proposal_path), "Note")
    let thread = added.documents[0].threads[0].id()
    write_below(notes.root, archived_path, proposal_text)
    @fs.remove(notes.at(proposal_path))
    notes.call(@app.set_thread_state, {
      workspace: notes.workspace,
      thread,
      state: Resolved,
    })
    |> ignore
    let bindings = notes.bindings()
    assert_eq(bindings.length(), 2)
    assert_eq(bindings[1].path().to_text(), archived_path)
    assert_eq(bindings[1].resource(), bindings[0].resource())
    let events = notes.note_events()
    assert_true(bindings[1].event_id() < events[1].event_id())
    // A file that changed in place gets its new fingerprint with the next
    // write.
    let edited = proposal_text + "Edited.\n"
    notes.write(archived_path, edited)
    notes.add(Reply(note=thread), "Reply") |> ignore
    let bindings = notes.bindings()
    assert_eq(bindings.length(), 3)
    assert_eq(bindings[2].fingerprint().as_str(), fingerprint_of(edited))
  })
}

///|
async test "a resource without threads is not in the reply" {
  with_notes(async fn(notes) {
    notes.write("a.md", "# A\n")
    notes.write(
      ".mission-control/resources.jsonl",
      binding_line(
        "urn:mc:event:01jf2p00000000000000000001",
        "urn:mc:res:01jf2k00000000000000000001",
        "a.md",
        fingerprint_of("# A\n"),
      ) +
      "\n",
    )
    let reply = notes.list()
    assert_eq(reply.documents.length(), 0)
    assert_eq(reply.detached.length(), 0)
    assert_eq(reply.problems.length(), 0)
  })
}

///|
async test "two resources on one document show all notes, and a new note uses the smallest" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    let fingerprint = fingerprint_of(proposal_text)
    let small = "urn:mc:res:01jf2k00000000000000000001"
    let large = "urn:mc:res:01jf2m00000000000000000009"
    notes.write(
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
    notes.write(
      ".mission-control/notes.jsonl",
      note_line(
        "urn:mc:event:01jf2q00000000000000000001", "urn:mc:note:01jf2q00000000000000000003",
        large, "From branch B",
      ) +
      "\n" +
      note_line(
        "urn:mc:event:01jf2q00000000000000000002", "urn:mc:note:01jf2q00000000000000000004",
        small, "From branch A",
      ) +
      "\n",
    )
    let reply = notes.add(document(proposal_path), "New note")
    assert_eq(reply.documents.length(), 1)
    assert_eq(reply.documents[0].threads.length(), 3)
    let events = notes.note_events()
    guard events[2] is NoteAdded(_, note) && note.target() is OnResource(target) else {
      fail("not a note on a document")
    }
    assert_eq(target.to_text(), small)
  })
}

///|
async test "two resources at one path each use the time of their own binding for the archive" {
  with_notes(async fn(notes) {
    let logged = fingerprint_of(proposal_text)
    let older = "urn:mc:res:01jf2k00000000000000000001"
    let newer = "urn:mc:res:01jf2m00000000000000000009"
    notes.write(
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
    notes.write(
      ".mission-control/notes.jsonl",
      note_line(
        "urn:mc:event:01jf2q00000000000000000001", "urn:mc:note:01jf2q00000000000000000003",
        older, "On the older binding",
      ) +
      "\n" +
      note_line(
        "urn:mc:event:01jf2q00000000000000000002", "urn:mc:note:01jf2q00000000000000000004",
        newer, "On the newer binding",
      ) +
      "\n",
    )
    // The archive of 2026-12-06 can hold the document of the older binding,
    // and it is more than one day before the newer binding.
    write_below(notes.root, archived_path, proposal_text)
    notes.write(proposal_path, "# Add thing again\n")
    let reply = notes.list()
    assert_eq(document_paths(reply), [proposal_path])
    assert_eq(reply.detached.length(), 1)
    assert_eq(reply.detached[0].resource.to_string(), older)
  })
}

///|
async test "the search reads the names of a folder in lexical order" {
  with_notes(
    async fn(notes) {
      notes.write("docs/guide.md", "# Guide\n")
      notes.add(document("docs/guide.md"), "Note") |> ignore
      @fs.remove(notes.at("docs/guide.md"))
      // `z.md` is shorter than `aa.md`, and sorts after it.
      notes.write("z.md", "# Guide\n")
      notes.write("aa.md", "# Guide\n")
      let reply = notes.list()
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
  // The note log.
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    notes.write(".mission-control/notes.jsonl", near_limit(""))
    let before = notes.snapshot()
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document(proposal_path),
      text: "Note",
    }
    let refusal = notes.refusal(@app.add_note, request)
    assert_true(refusal.contains("notes.jsonl"))
    assert_true(refusal.contains("16 MiB"))
    assert_eq(notes.snapshot(), before)
  })
  // The binding log.
  with_notes(async fn(notes) {
    notes.write("a.md", "# A\n")
    notes.write("b.md", "# B\n")
    notes.write(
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
    let before = notes.snapshot()
    let request : @app.AddNote = {
      workspace: notes.workspace,
      target: document("b.md"),
      text: "Note",
    }
    let refusal = notes.refusal(@app.add_note, request)
    assert_true(refusal.contains("resources.jsonl"))
    assert_true(refusal.contains("16 MiB"))
    assert_eq(notes.snapshot(), before)
  })
}

///|
async test "identifiers start after the largest identifier of a losing duplicate record" {
  with_notes(async fn(notes) {
    // The clock is at 1970, so only the logs give the order.
    notes.clock.val = 1000L
    let resource = "urn:mc:res:01jf2k00000000000000000001"
    let event = "urn:mc:event:01jf2m00000000000000000001"
    let root = "urn:mc:note:01jf2m00000000000000000003"
    let larger = "urn:mc:note:01jf2z00000000000000000003"
    // Two records with one event identifier. The line with the larger note
    // identifier sorts later, so the reader drops it.
    notes.write(
      ".mission-control/notes.jsonl",
      note_line(event, root, resource, "Kept") +
      "\n" +
      note_line(event, larger, resource, "Dropped") +
      "\n",
    )
    notes.add(Reply(note=@app.NoteId(root)), "A reply") |> ignore
    let dropped = @resource.NoteId(larger).ulid()
    let added = notes
      .note_events()
      .filter(found => found.event_id().to_text() != event)
    assert_eq(added.length(), 1)
    guard added[0] is NoteAdded(envelope, note) else { fail("not a note") }
    assert_true(envelope.event().ulid() > dropped)
    assert_true(note.id().ulid() > dropped)
  })
}

///|
async test "a log that starts with a byte order mark keeps its first line" {
  with_notes(async fn(notes) {
    notes.write(proposal_path, proposal_text)
    notes.add(document(proposal_path), "Is this floor too strict?") |> ignore
    // An editor saved each log with a byte order mark.
    for name in ["notes.jsonl", "resources.jsonl"] {
      let text = notes.meta(name)
      notes.write(".mission-control/" + name, "\u{FEFF}" + text)
    }
    let reply = notes.list()
    assert_eq(document_paths(reply), [proposal_path])
    assert_eq(reply.documents[0].threads.length(), 1)
    assert_eq(reply.detached.length(), 0)
    assert_eq(reply.problems, [])
  })
}

///|
async test "a change of only the case of an extension is a move" {
  with_notes(async fn(notes) {
    notes.write("docs/Guide.MD", "# Guide\n")
    notes.add(document("docs/Guide.MD"), "Note on the guide") |> ignore
    @fs.rename(notes.at("docs/Guide.MD"), notes.at("docs/Guide.md"))
    let reply = notes.list()
    assert_eq(document_paths(reply), ["docs/Guide.md"])
    assert_eq(reply.detached.length(), 0)
    assert_eq(reply.problems, [])
  })
}

///|
async test "a path through a folder link out of the workspace tells nothing of the files there" {
  // A folder link: a symbolic link on Linux and macOS, and a junction on
  // Windows, which needs no privilege.
  with_notes(async fn(notes) {
    let outside = below(notes.folder, "outside")
    @fs.mkdir(outside)
    @fs.write_file(below(outside, "secret.md"), "# Secret\n")
    @fs.mkdir(below(outside, "folder"))
    @fs.write_file(below(below(outside, "folder"), "deeper.md"), "# Deeper\n")
    @fs.symlink(target=outside, notes.at("escape"))
    notes.write("docs/real.md", "# Real\n")
    @fs.symlink(target=notes.at("docs"), notes.at("linked"))
    // A file, another spelling, a missing file, a folder, and a file below a
    // folder: each gives the same refusal.
    for
      path in [
        "escape/secret.md", "escape/Secret.md", "escape/missing.md", "escape/folder",
        "escape/folder/deeper.md", "escape/missing/deeper.md",
      ] {
      let expected = "Refused to access outside workspace root: \{path} escapes workspace."
      let read : @app.ReadDocumentText = { workspace: notes.workspace, path, }
      assert_eq(notes.refusal(@app.read_document_text, read), expected)
      let add : @app.AddNote = {
        workspace: notes.workspace,
        target: document(path),
        text: "Note",
      }
      assert_eq(notes.refusal(@app.add_note, add), expected)
    }
    // The listings that the relocators use do not read the folder outside.
    let paths = NotesPaths(@core.FolderPath(notes.root, test_platform()))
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
async test "a document whose path is longer than 256 characters takes notes and can move" {
  let folder = "a".repeat(70)
  let long = [folder, folder, folder, folder, "guide.md"].join("/")
  let moved = [folder, folder, folder, "b".repeat(70), "guide.md"].join("/")
  assert_true(long.length() > 256)
  with_notes(async fn(notes) {
    // Windows makes a path longer than 260 characters only when long paths
    // are on for the machine (error 3 or 206 otherwise). Linux and macOS run
    // the test.
    notes.write(long, "# Guide\n") catch {
      @os_error.OSError(3 | 206, ..) if @async.platform is Windows => {
        println(
          "skip: Windows refused a path longer than 260 characters; the test of a long path runs on Linux and macOS",
        )
        return
      }
      error => raise error
    }
    let reply = notes.add(document(long), "Note on a deep guide")
    assert_eq(document_paths(reply), [long])
    let read : @app.DocumentText = notes.call(@app.read_document_text, {
      workspace: notes.workspace,
      path: long,
    })
    assert_eq(read.text, "# Guide\n")
    // The file moves to another folder with a long path: the search finds it.
    notes.write(moved, "# Guide\n")
    @fs.remove(notes.at(long))
    let reply = notes.list()
    assert_eq(document_paths(reply), [moved])
    assert_eq(reply.problems, [])
  })
}
