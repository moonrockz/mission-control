///|
let no_request : @proton_contract.EmptyRequest = @proton_contract.EmptyRequest::{
}

///|
/// An app with its own instance folder, and what it gave to the outside.
priv struct Case {
  app : App
  /// The folder of the case. The projects of a test are in it.
  folder : String
  /// The path of the project file.
  file : String
  /// The events that the app published.
  events : Array[(String, Json)]
  /// The kinds of the views that are connected.
  views : Array[@app.Surface]
  stops : Ref[Int32]
  /// The folder checks of the app.
  checks : Checks
}

///|
fn millis(value : Int64) -> @app.UnixMillis raise {
  @app.UnixMillis::UnixMillis(value)
}

///|
/// Runs a test with a new app. Its clock gives 1000, 1001, 1002 and so on.
///
/// The limit for the state of a folder is long. `moonbitlang/async` measures time with
/// the clock of the system, so with a short limit a step of that clock, or a pause of the
/// machine, makes a folder `Missing` that is there. Only a test with a held folder has a
/// short limit.
async fn with_case(
  run : async (Case) -> Unit,
  limit~ : Duration = Duration(60_000),
  fixture_timeout_ms? : Int32,
) -> Unit {
  let run_in_folder = async fn(folder : String) {
    let platform = test_platform()
    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(platform, home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let events : Array[(String, Json)] = []
    let views : Array[@app.Surface] = []
    let stops = Ref(0)
    let mut time = 999L
    let checks = Checks()
    @async.with_task_group(async fn(group) {
      let app = App(
        instance,
        @contracts.Version::Version("1.2.3"),
        @core.ProjectList::empty(),
        states=FolderStates(group, check=folder => checks.check(folder), limit~),
        machine=FakeMachine::FakeMachine() as &Machine,
        publish=(name, payload) => events.push((name, payload)),
        has_view=surface => views.contains(surface),
        stop=() => stops.val += 1,
        now=() => {
          time += 1L
          millis(time) catch {
            _ => abort("not a time")
          }
        },
      )
      run({
        app,
        folder,
        file: instance.projects(),
        events,
        views,
        stops,
        checks,
      })
    })
  }
  with_limited_folder("mc-app-", run_in_folder, fixture_timeout_ms?)
}

///|
/// Makes a folder in the folder of the case, and gives its path.
async fn Case::make(self : Case, name : String) -> String {
  let path = below(self.folder, name)
  @fs.mkdir(path)
  path
}

///|
/// Calls a command as a client does, with the types of the contract.
async fn[Req : ToJson, Res : @json.FromJson] Case::call(
  self : Case,
  command : @proton_contract.Command[Req, Res],
  request : Req,
) -> Res {
  @json.from_json(self.app.call(command.name(), request.to_json()))
}

///|
async fn Case::add(self : Case, path : String) -> @app.AddedProject {
  self.call(@app.add_project, { path, title: None, caption: None, })
}

///|
async fn Case::list(self : Case) -> Array[@app.Project] {
  self.call(@app.list_projects, no_request)
}

///|
/// The list that is in the project file.
async fn Case::saved(self : Case) -> @core.ProjectList {
  @core.ProjectList::of_file_text(
    @fs.read_file(self.file).text(),
    test_platform(),
  )
}

///|
/// The names of the events.
fn Case::event_names(self : Case) -> Array[String] {
  self.events.map(event => event.0)
}

///|
/// The text of the request error of a call.
async fn bad_request_of(case : Case, name : String, request : Json) -> String {
  ignore(case.app.call(name, request)) catch {
    BadRequest(text) => return text
    error => fail("not a bad request: \{error}")
  }
  fail("no error")
}

///|
async test "the app has the commands of the contract" {
  with_case(case => {
    assert_eq(case.app.operation_names(), @app.server_commands.iter().collect())
  })
}

///|
async test "app_info gives the instance and the version" {
  with_case(async fn(case) {
    let info = case.call(@app.app_info, no_request)
    assert_eq(info.instance, @app.InstanceName::dev())
    assert_eq(info.version.to_string(), "1.2.3")
  })
}

///|
async test "add_project saves the canonical path and publishes the list one time" {
  with_case(async fn(case) {
    let docs = case.make("docs")
    let docs_path = @core.FolderPath::FolderPath(docs, test_platform())
    let added = case.add(docs + "/../docs/")
    let expected_id = @core.project_id_of(Folder(docs_path))
    let expected_ws = @core.workspace_id_of(docs_path)
    let project : @app.Project = {
      id: expected_id,
      name: "docs",
      title: @app.ProjectTitle::ProjectTitle("docs"),
      caption: None,
      demo: false,
      registration: None,
      parent: None,
      path: docs,
      backend: @app.BackendId::folder(),
      folder: Present,
      added: millis(1000L),
      opened: None,
    }
    assert_eq(added, {
      project,
      addition: New,
      target: WorkspaceRoot(expected_ws),
    })
    assert_eq(case.list(), [project])
    assert_eq(case.saved().describe(_ => Present), [project])
    assert_eq(case.events, [("projects_changed", ToJson::to_json([project]))])
  })
}

///|
async test "a listed folder changes nothing" {
  with_case(async fn(case) {
    let docs = case.make("docs")
    let first = case.add(docs)
    case.events.clear()
    // Without the file, a write is easy to see.
    @fs.remove(case.file)
    let again = case.add(docs + "/")
    assert_eq(again, {
      project: first.project,
      addition: AlreadyListed,
      target: first.target,
    })
    assert_eq(case.events.length(), 0)
    assert_false(@fs.exists(case.file))
    assert_eq(case.list().length(), 1)
  })
}

///|
async test "a refused folder keeps the list as it is" {
  with_case(async fn(case) {
    let nope = below(case.folder, "nope")
    let notes = below(case.folder, "notes.txt")
    @fs.write_file(notes, "notes")
    let refused = async fn(path) {
      refusal_of(async fn() { case.add(path) |> ignore })
    }
    assert_eq(refused(nope), "\{nope} does not exist")
    assert_eq(refused(notes), "\{notes} is not a folder")
    assert_eq(refused("docs"), "Use a full path. docs is relative.")
    assert_eq(case.list().length(), 0)
    assert_eq(case.events.length(), 0)
    assert_false(@fs.exists(case.file))
  })
}

///|
async test "open_project saves the time and publishes the list" {
  with_case(async fn(case) {
    let id = case.add(case.make("docs")).project.id
    case.events.clear()
    let opened = case.call(@app.open_project, id)
    assert_eq(opened.opened, Some(millis(1001L)))
    assert_eq(case.list(), [opened])
    assert_eq(case.saved().describe(_ => Present), [opened])
    assert_eq(case.events, [("projects_changed", ToJson::to_json([opened]))])
  })
}

///|
async test "remove_project gives the project and keeps the folder and its files" {
  with_case(async fn(case) {
    let docs = case.make("docs")
    let note = below(docs, "note.md")
    @fs.write_file(note, "# Note")
    let added = case.add(docs).project
    case.events.clear()
    assert_eq(case.call(@app.remove_project, added.id), added)
    assert_eq(case.list().length(), 0)
    assert_eq(case.saved().entries().length(), 0)
    assert_eq(case.events, [("projects_changed", Json::array([]))])
    assert_eq(@fs.read_file(note).text(), "# Note")
    // Removing and re-adding the same folder preserves its deterministic URN ID.
    assert_eq(case.add(docs).project.id, added.id)
  })
}

///|
async test "show_project gives the project and publishes it for the surface" {
  with_case(async fn(case) {
    let project = case.add(case.make("docs")).project
    case.events.clear()
    let shown : @app.ShownProject = { project: project.id, surface: Desktop, }
    assert_eq(case.call(@app.show_project, shown), project)
    assert_eq(case.events, [("project_shown", shown.to_json())])
  })
}

///|
async test "a project waits only for a window, and only when none is connected" {
  with_case(async fn(case) {
    let show = async fn(project : @app.Project, surface : @app.Surface) {
      ignore(case.call(@app.show_project, { project: project.id, surface, }))
    }
    let docs = case.add(case.make("docs")).project
    let notes = case.add(case.make("notes")).project
    // A view of a browser opens with its own link.
    show(docs, Browser)
    assert_eq(case.app.greeting(Desktop), None)
    case.views.push(Browser)
    show(docs, Desktop)
    // The last call wins.
    show(notes, Desktop)
    assert_eq(case.app.greeting(Browser), None)
    assert_eq(
      case.app.greeting(Desktop),
      Some({ project: notes.id, surface: Desktop, }),
    )
    assert_eq(case.app.greeting(Desktop), None)
    case.views.push(Desktop)
    show(docs, Desktop)
    assert_eq(case.app.greeting(Desktop), None)
  })
}

///|
async test "an unknown project is a refusal" {
  with_case(async fn(case) {
    case.add(case.make("docs")) |> ignore
    case.events.clear()
    let id = @app.ProjectId::ProjectId("urn:mc:proj:missing-00000009")
    let text = "No project has the ID urn:mc:proj:missing-00000009."
    assert_eq(
      refusal_of(async fn() { case.call(@app.open_project, id) |> ignore }),
      text,
    )
    assert_eq(
      refusal_of(async fn() { case.call(@app.remove_project, id) |> ignore }),
      text,
    )
    assert_eq(
      refusal_of(async fn() {
        case.call(@app.show_project, { project: id, surface: Browser, })
        |> ignore
      }),
      text,
    )
    assert_eq(case.events.length(), 0)
  })
}

///|
async test "list_projects reads the state of each folder at that moment" {
  with_case(async fn(case) {
    let docs = case.make("docs")
    let notes = case.make("notes")
    let gone = case.make("gone")
    for path in [docs, notes, gone] {
      case.add(path) |> ignore
    }
    let states = async fn() { case.list().map(project => project.folder) }
    assert_eq(states(), [Present, Present, Present])
    @fs.rmdir(gone)
    @fs.rmdir(notes)
    // A file is not the folder.
    @fs.write_file(notes, "")
    assert_eq(states(), [Present, Missing, Missing])
    @fs.mkdir(gone)
    assert_eq(states(), [Present, Missing, Present])
  })
}

///|
async test "stop_app publishes the stop and calls stop one time" {
  with_case(async fn(case) {
    assert_eq(case.call(@app.stop_app, no_request), @app.Stopping::{ })
    assert_eq(case.stops.val, 1)
    assert_eq(case.events, [("app_stopping", Json::empty_object())])
    // A second view can ask for the stop before the server ends.
    assert_eq(case.call(@app.stop_app, no_request), @app.Stopping::{ })
    assert_eq(case.stops.val, 1)
    assert_eq(case.events.length(), 1)
  })
}

///|
async test "a command that the app does not have is unknown" {
  with_case(async fn(case) {
    for name in ["nope", "", "app:app_info", "choose_folder"] {
      let unknown = try case.app.call(name, Json::empty_object()) catch {
        UnknownCommand(text) => text
        error => fail("not an unknown command: \{error}")
      } noraise {
        _ => fail("\{name} is a command")
      }
      assert_eq(unknown, name)
    }
  })
}

///|
async test "a request with the wrong shape is a bad request" {
  with_case(async fn(case) {
    let wrong_path = bad_request_of(case, "add_project", { "path": 1 })
    assert_true(wrong_path.contains("/path"), msg=wrong_path)
    let no_path = bad_request_of(case, "add_project", {})
    assert_true(no_path.contains("path"), msg=no_path)
    let bad_id = bad_request_of(case, "open_project", "not-a-urn")
    assert_true(bad_id.contains("urn:mc:proj:"), msg=bad_id)
    let no_object = bad_request_of(case, "list_projects", "x")
    assert_true(no_object.length() > 0)
    assert_eq(case.events.length(), 0)
  })
}

///|
async test "calls at the same time keep each project" {
  with_case(async fn(case) {
    let paths = []
    for i in 1..<=20 {
      paths.push(case.make("project-\{i}"))
    }
    @async.with_task_group(group => {
      for path in paths {
        group.spawn_bg(async fn() { case.add(path) |> ignore })
      }
    })
    let projects = case.list()
    let sorted = (texts : Array[String]) => {
      texts.sort()
      texts
    }
    assert_eq(sorted(projects.map(project => project.path)), sorted(paths))
    assert_eq(projects.length(), 20)
    assert_eq(case.saved().describe(_ => Present), projects)
    // Each event has one more project, and the last one has the complete list.
    assert_eq(case.events.length(), 20)
    for i, event in case.events {
      let payload : Array[@app.Project] = @json.from_json(event.1)
      assert_eq(payload, projects[:i + 1].iter().collect())
    }
  })
}

///|
async test "a write that fails changes nothing and names the file" {
  with_case(async fn(case) {
    let docs = case.make("docs")
    // A folder at the path of the file stops the write.
    @fs.mkdir(case.file)
    let text = refusal_of(async fn() { case.add(docs) |> ignore })
    assert_true(
      text.has_prefix("The project list is not saved in \{case.file}: "),
      msg=text,
    )
    assert_false(text.contains("OSError"), msg=text)
    assert_eq(case.list().length(), 0)
    assert_eq(case.events.length(), 0)
    @fs.rmdir(case.file)
    assert_true(
      case.add(docs).project.id.to_string().has_prefix("urn:mc:proj:docs-"),
    )
    assert_eq(case.event_names(), ["projects_changed"])
  })
}

///|
async test "a cancelled call leaves the list, the file and the event equal" {
  with_case(async fn(case) {
    let mut cancelled = 0
    for i in 0..<60 {
      let path = case.make("project-\{i}")
      let done = @async.with_timeout_opt(i % 6, async fn() {
        case.add(path) |> ignore
      })
      if done is None {
        cancelled += 1
      }
      let projects = case.list()
      let saved = if @fs.exists(case.file) {
        case.saved().describe(_ => Present)
      } else {
        []
      }
      assert_eq(saved, projects)
      if case.events.last() is Some((_, payload)) {
        assert_eq(payload, ToJson::to_json(projects))
      }
    }
    assert_true(cancelled > 0)
    assert_eq(names_in(below(case.folder, "home/instances/dev")), [
      "projects.toml",
    ])
  })
}

///|
async test "on Windows a cancelled call completes a write that started" {
  guard @async.platform is Windows else { return }
  with_case(async fn(case) {
    let docs = case.make("docs")
    let ready = below(case.folder, "ready")
    let release = below(case.folder, "release")
    // Start from a valid empty list so `save_registrations` can read `case.file`,
    // while another process holds it open with `FileShare.Read` so `replace_file`
    // retries until the handle closes.
    @fs.write_file(case.file, @core.ProjectList::empty().to_file_text())
    let script =
      $|$file = [IO.File]::Open('\{case.file}', 'Open', 'Read', 'Read')
      $|try {
      $|  [IO.File]::WriteAllText('\{ready}', '')
      $|  while (-not [IO.File]::Exists('\{release}')) { Start-Sleep -Milliseconds 5 }
      $|} finally {
      $|  $file.Close()
      $|}
    @async.with_task_group(async fn(group) {
      let holder = group.spawn(async fn() {
        @process.run(
          "powershell.exe",
          ["-NoProfile", "-NonInteractive", "-Command", script],
          no_console_window=true,
        )
        |> ignore
      })
      defer @async.protect_from_cancel(async fn() noraise {
        @fs.write_file(release, "") catch {
          _ => ()
        }
      })
      @async.with_timeout(20_000, async fn() {
        while !@fs.exists(ready) {
          @async.sleep(5)
        }
      })
      let call = group.spawn(
        async fn() { case.add(docs) |> ignore },
        allow_failure=true,
      )
      @async.with_timeout(5000, async fn() {
        while !@fs.exists(case.file + ".new-1") {
          @async.sleep(1)
        }
      })
      call.cancel()
      @async.sleep(50)
      @fs.write_file(release, "")
      holder.wait() |> ignore
    })
    let projects = case.list()
    assert_eq(projects.map(project => project.path), [docs])
    assert_eq(case.saved().describe(_ => Present), projects)
    assert_eq(case.events, [("projects_changed", ToJson::to_json(projects))])
  })
}

///|
/// The time of an action in milliseconds.
async fn time_of(run : async () -> Unit) -> Int64 {
  let start = @async.now()
  run()
  @async.now() - start
}

///|
/// The projects that an event of `projects_changed` has.
fn Case::projects_in(self : Case, index : Int32) -> Array[@app.Project] raise {
  assert_eq(self.events[index].0, "projects_changed")
  @json.from_json(self.events[index].1)
}

///|
async test "a folder that does not answer stops no project command" {
  with_case(limit=Duration(200), async fn(case) {
    let docs = case.make("docs")
    let held = case.make("held")
    case.add(docs) |> ignore
    let held_id = case.add(held).project.id
    case.checks.held.insert(held)
    let mut states = []
    let time = time_of(async fn() {
      states = case.list().map(project => project.folder)
    })
    assert_eq(states, [Present, Missing])
    assert_true(time >= 150L && time < 5000L, msg="\{time} ms")
    let new = case.make("new")
    let time = time_of(async fn() {
      assert_eq(case.add(new).project.folder, Present)
      let removed = case.call(@app.remove_project, held_id)
      assert_eq(removed.path, held)
      assert_eq(removed.folder, Missing)
    })
    assert_true(time < 5000L, msg="\{time} ms")
    assert_eq(case.list().map(project => project.path), [docs, new])
  })
}

///|
async test "many calls start one read of a folder that does not answer" {
  with_case(limit=Duration(200), async fn(case) {
    let held = case.make("held")
    case.add(held) |> ignore
    case.checks.started.clear()
    case.checks.held.insert(held)
    @async.with_task_group(group => {
      for _ in 0..<10 {
        group.spawn_bg(async fn() {
          assert_eq(case.list().map(project => project.folder), [Missing])
        })
      }
    })
    case.add(case.make("new")) |> ignore
    case.list() |> ignore
    assert_eq(case.checks.started.filter(path => path == held), [held])
  })
}

///|
async test "a folder that the call checked is present, also while a read is late" {
  with_case(limit=Duration(200), async fn(case) {
    let held = case.make("held")
    case.add(held) |> ignore
    case.checks.held.insert(held)
    assert_eq(case.list()[0].folder, Missing)
    let again = case.add(held)
    assert_eq(again.addition, AlreadyListed)
    assert_eq(again.project.folder, Present)
  })
}

///|
async test "events have the order of the changes when a call waits for a folder" {
  with_case(limit=Duration(2000), async fn(case) {
    let held = case.make("held")
    let docs = case.add(case.make("docs")).project.id
    case.add(held) |> ignore
    case.list() |> ignore
    case.events.clear()
    case.checks.held.insert(held)
    let new = case.make("new")
    @async.with_task_group(async fn(group) {
      // This call waits for the held folder.
      group.spawn_bg(async fn() { case.add(new) |> ignore })
      while !case.checks.started.contains(held) || case.checks.running == 0 {
        @async.sleep(1)
      }
      // This call starts later and does not wait.
      case.call(@app.open_project, docs) |> ignore
      assert_eq(case.events.length(), 1)
    })
    assert_eq(case.events.length(), 2)
    let first = case.projects_in(0)
    assert_eq(first.map(project => project.name), ["docs", "held"])
    assert_true(first[0].opened is Some(_))
    // The last known state, because nothing waited for a new one.
    assert_eq(first[1].folder, Present)
    let second = case.projects_in(1)
    assert_eq(second.map(project => project.name), ["docs", "held", "new"])
    assert_eq(second[0].opened, first[0].opened)
    assert_eq(second[1].folder, Missing)
    assert_eq(case.saved().entries().length(), 3)
  })
}

///|
async test "open_project and show_project read the state of their project only" {
  with_case(async fn(case) {
    let docs = case.make("docs")
    let id = case.add(docs).project.id
    case.add(case.make("notes")) |> ignore
    case.checks.started.clear()
    case.call(@app.open_project, id) |> ignore
    assert_eq(case.checks.started, [docs])
    case.call(@app.show_project, { project: id, surface: Browser, }) |> ignore
    assert_eq(case.checks.started, [docs, docs])
    @fs.rmdir(docs)
    assert_eq(case.call(@app.open_project, id).folder, Missing)
  })
}

///|
async test "the first event has the state of each folder in a saved list" {
  with_case(async fn(case) {
    let id = case.add(case.make("docs")).project.id
    case.add(case.make("notes")) |> ignore
    // A new app with the saved list, as after a start of the server.
    let events : Array[(String, Json)] = []
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        case.saved(),
        states=FolderStates(group, check=folder_state),
        machine=FakeMachine::FakeMachine() as &Machine,
        publish=(name, payload) => events.push((name, payload)),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      app.call(@app.open_project.name(), id.to_json()) |> ignore
    })
    let projects : Array[@app.Project] = @json.from_json(events[0].1)
    assert_eq(projects.map(project => project.folder), [Present, Present])
  })
}

///|
async test "no folder state is read while a call changes the list" {
  with_case(async fn(case) {
    let paths = [case.make("docs"), case.make("notes")]
    let mut reads = 0
    @async.with_task_group(async fn(group) {
      let lock : Ref[@async.Mutex?] = Ref(None)
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states=FolderStates(group, check=folder => {
          reads += 1
          guard! lock.val is Some(lock)
          guard lock.try_acquire() else { return Missing }
          lock.release()
          folder_state(folder)
        }),
        machine=FakeMachine::FakeMachine() as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      lock.val = Some(app.lock)
      let call = async fn(name : String, request : Json) {
        app.call(name, request).stringify()
      }
      let added : @app.AddedProject = @json.from_json(
        app.call("add_project", { "path": Json::string(paths[0]) }),
      )
      call("add_project", { "path": Json::string(paths[1]) }) |> ignore
      let first_id = added.project.id.to_json()
      for
        answer in [
          call("list_projects", Json::empty_object()),
          call("open_project", first_id),
          call("show_project", { "project": first_id, "surface": "Browser" }),
          call("remove_project", first_id),
        ] {
        assert_false(answer.contains("Missing"), msg=answer)
      }
    })
    assert_true(reads > 0)
  })
}

///|
async test "open_workspace refreshes unknown folders after restart before publishing" {
  with_case(async fn(case) {
    let docs = case.make("docs")
    let notes = case.make("notes")
    let docs_added = case.add(docs)
    case.add(notes) |> ignore
    guard docs_added.target is WorkspaceRoot(docs_ws) else {
      fail("expected workspace root target")
    }
    let events : Array[(String, Json)] = []
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        case.saved(),
        states=FolderStates(group, check=folder_state),
        machine=FakeMachine::FakeMachine() as &Machine,
        publish=(name, payload) => events.push((name, payload)),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let req : @app.WorkspaceRef = {
        project: docs_added.project.id,
        workspace: docs_ws,
      }
      app.call(@app.open_workspace.name(), req.to_json()) |> ignore
    })
    assert_eq(events[0].0, "projects_changed")
    let projects : Array[@app.Project] = @json.from_json(events[0].1)
    assert_eq(projects.map(project => project.folder), [Present, Present])
  })
}

///|
async test "list_workspaces ignores unregistered checkout roots and never saves on read" {
  with_case(async fn(case) {
    let notes = case.make("notes")
    let repo_root = case.make("repo")
    let repo_store = below(repo_root, ".git")
    @fs.mkdir(repo_store)
    let linked = case.make("repo-feature")
    let platform = test_platform()
    let store_path = @core.FolderPath::FolderPath(repo_store, platform)
    let root_path = @core.FolderPath::FolderPath(repo_root, platform)
    let linked_path = @core.FolderPath::FolderPath(linked, platform)
    let sha = "1111111111111111111111111111111111111111"
    // Persist a list with a plain folder and a Git repo remembering only the main checkout.
    let (list1, _, _) = @core.ProjectList::empty().admit(
      PlainFolder(
        @core.ValidatedFolder::of_path(
          @core.FolderPath::FolderPath(notes, platform),
        ),
      ),
      title=@app.ProjectTitle::ProjectTitle("notes"),
      caption=None,
      millis(1000L),
    )
    let (list2, admission, _) = list1.admit(
      Checkout(backend=@app.BackendId::git(), store=store_path, root=root_path),
      title=@app.ProjectTitle::ProjectTitle("repo"),
      caption=None,
      millis(1001L),
    )
    let repo_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let calls = []
    let events : Array[(String, Json)] = []
    @async.with_task_group(async fn(group) {
      let machine = FakeMachine::FakeMachine(
        on_run=call => {
          calls.push(call)
          Exited(
            code=0,
            stdout="\{root_path.to_string()}\n\{store_path.to_string()}\n\{store_path.to_string()}\n\{sha}\nrefs/heads/main\n",
            stderr="",
          )
        },
        on_look=_ => Folder,
      )
      let app = App(
        case.app.folder,
        case.app.version,
        list2,
        states=FolderStates(group, check=folder_state),
        machine=machine as &Machine,
        publish=(name, payload) => events.push((name, payload)),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      app.call(@app.list_workspaces.name(), repo_id.to_json()) |> ignore
    })
    assert_eq(events.map(e => e.0), ["workspaces_changed"])
    let event : @app.WorkspacesChanged = @json.from_json(events[0].1)
    guard event.workspaces is Populated(set) else {
      fail("registered root missing")
    }
    assert_eq(set.length(), 1)
    assert_eq(calls.length(), 1)
    assert_false(calls[0].args.contains("worktree"))
    assert_false(calls[0].cwd.same_folder(linked_path))
    assert_false(@fs.exists(case.file))
  })
}

///|
async test "list_workspaces publishes workspaces_changed on branch or availability changes without rewriting projects.toml" {
  with_case(async fn(case) {
    let repo_root = case.make("repo")
    let repo_store = below(repo_root, ".git")
    @fs.mkdir(repo_store)
    let platform = test_platform()
    let store_path = @core.FolderPath::FolderPath(repo_store, platform)
    let root_path = @core.FolderPath::FolderPath(repo_root, platform)
    let sha = "1111111111111111111111111111111111111111"
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      Checkout(backend=@app.BackendId::git(), store=store_path, root=root_path),
      title=@app.ProjectTitle::ProjectTitle("repo"),
      caption=None,
      millis(1000L),
    )
    let repo_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let branch = Ref("main")
    let store_present = Ref(true)
    let events : Array[(String, Json)] = []
    @async.with_task_group(async fn(group) {
      let machine = FakeMachine::FakeMachine(
        on_run=call => {
          let stdout = if call.args.contains("--show-toplevel") {
            "\{root_path.to_string()}\n\{store_path.to_string()}\n\{store_path.to_string()}\n\{sha}\nrefs/heads/\{branch.val}\n"
          } else if call.args.contains("symbolic-ref") {
            "refs/heads/\{branch.val}\n"
          } else {
            sha
          }
          Exited(code=0, stdout~, stderr="")
        },
        on_look=path => {
          if path.same_folder(store_path) && !store_present.val {
            Missing
          } else {
            Folder
          }
        },
      )
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=machine as &Machine,
        publish=(name, payload) => events.push((name, payload)),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      // Initial observation caches state and publishes once without persisting.
      app.call(@app.list_workspaces.name(), repo_id.to_json()) |> ignore
      assert_eq(events.map(e => e.0), ["workspaces_changed"])
      assert_false(@fs.exists(case.file))
      // Repeated identical observation does not republish.
      events.clear()
      app.call(@app.list_workspaces.name(), repo_id.to_json()) |> ignore
      assert_eq(events.length(), 0)
      // Branch switch without root change publishes workspaces_changed without writing file.
      branch.val = "feat/billing"
      app.call(@app.list_workspaces.name(), repo_id.to_json()) |> ignore
      assert_eq(events.map(e => e.0), ["workspaces_changed"])
      assert_false(@fs.exists(case.file))
      // Transition to Unavailable also publishes workspaces_changed.
      events.clear()
      store_present.val = false
      app.call(@app.list_workspaces.name(), repo_id.to_json()) |> ignore
      assert_eq(events.map(e => e.0), ["workspaces_changed"])
    })
  })
}

///|
async test "list_workspace_sources composes real in-tree and configured mounts and refuses unknown IDs" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("payments")
    @fs.mkdir(below(ws_dir, "openspec"))
    let shared_dir = below(ws_dir, "shared")
    @fs.mkdir(shared_dir)
    @fs.mkdir(below(shared_dir, "glossary"))
    let org_kb = case.make("org-kb")
    let user_cfg_dir = case.make("user-cfg")
    @fs.write_file(
      below(user_cfg_dir, "mission-control.toml"),
      (
        $|[workspace.mounts.org-kb]
        $|kind = "folder"
        $|role = "knowledge-base"
        $|path = "\{org_kb.replace_all(old="\\", new="\\\\")}"
        $|
      ),
    )
    @fs.write_file(
      below(ws_dir, "mission-control.toml"),
      (
        #|[workspace.mounts.glossary]
        #|kind = "folder"
        #|role = "dictionary"
        #|path = "shared/glossary"
        #|
        #|[workspace.mounts.escape]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "../secrets"
      ),
    )
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("payments"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: None,
      user_config_dir: Some(
        @core.FolderPath::FolderPath(user_cfg_dir, platform),
      ),
      env_vars: [],
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let req : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      let reply : @app.WorkspaceSources = @json.from_json(
        app.call(@app.list_workspace_sources.name(), req.to_json()),
      )
      assert_eq(reply.workspace, ws_id)
      assert_eq(reply.problems.length(), 0)
      assert_true(
        reply.sources
        .iter()
        .any(s => {
          s is InTree(src) &&
          src.name.to_string() == "openspec" &&
          src.status == Available
        }),
      )
      assert_true(
        reply.sources
        .iter()
        .any(s => {
          s is Mounted(Resolved(m)) &&
          m.name.to_string() == "org-kb" &&
          m.status == Available
        }),
      )
      assert_true(
        reply.sources
        .iter()
        .any(s => {
          s is Mounted(Resolved(m)) &&
          m.name.to_string() == "glossary" &&
          m.status == Available
        }),
      )
      assert_true(
        reply.sources
        .iter()
        .any(s => {
          s is Mounted(Refused(m)) &&
          m.name.to_string() == "escape" &&
          m.reason is InvalidPath(InvalidTreePath(rule=PathTraversal, ..))
        }),
      )
      // Unknown workspace URN is refused naming the URN.
      let unknown_ws = @app.WorkspaceId::WorkspaceId("urn:mc:ws:nope-deadbeef")
      let bad_ws_req : @app.WorkspaceRef = {
        project: proj_id,
        workspace: unknown_ws,
      }
      let ws_err : Result[Json, Error] = Ok(
        app.call(@app.list_workspace_sources.name(), bad_ws_req.to_json()),
      ) catch {
        err => Err(err)
      }
      guard ws_err is Err(Refusal(msg)) else {
        fail("expected Refusal for unknown workspace")
      }
      assert_true(msg.contains("urn:mc:ws:nope-deadbeef"))
      // Unknown project URN is refused naming the URN.
      let unknown_proj = @app.ProjectId::ProjectId("urn:mc:proj:nope-deadbeef")
      let bad_proj_req : @app.WorkspaceRef = {
        project: unknown_proj,
        workspace: ws_id,
      }
      let proj_err : Result[Json, Error] = Ok(
        app.call(@app.list_workspace_sources.name(), bad_proj_req.to_json()),
      ) catch {
        err => Err(err)
      }
      guard proj_err is Err(Refusal(pmsg)) else {
        fail("expected Refusal for unknown project")
      }
      assert_true(pmsg.contains("urn:mc:proj:nope-deadbeef"))
    })
  })
}

///|
async test "list_workspace_sources returns bundle sources with kind and strategies" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("payments")
    let finance = below(below(ws_dir, "kb"), "finance")
    @fs.mkdir(below(ws_dir, "kb"))
    @fs.mkdir(finance)
    @fs.write_file(
      below(finance, "index.md"),
      (
        #|---
        #|okf_version: "0.3"
        #|---
        #|# Finance
      ),
    )
    @fs.mkdir(below(ws_dir, "glossary"))
    @fs.write_file(
      below(ws_dir, "mission-control.toml"),
      (
        #|[workspace.bundles.glossary]
        #|path = "glossary"
      ),
    )
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("payments"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: None,
      user_config_dir: None,
      env_vars: [],
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let req : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      let reply : @app.WorkspaceSources = @json.from_json(
        app.call(@app.list_workspace_sources.name(), req.to_json()),
      )
      assert_eq(reply.problems.length(), 0)
      assert_true(
        reply.sources
        .iter()
        .any(s => {
          s is Bundle(b) &&
          b.location.key() == "kb/finance" &&
          b.kind == Okf(version="0.3") &&
          b.found_by == [@app.StrategyId::okf_scan()] &&
          b.status == Available
        }),
      )
      assert_true(
        reply.sources
        .iter()
        .any(s => {
          s is Bundle(b) &&
          b.location.key() == "glossary" &&
          b.kind == Folder &&
          b.found_by == [@app.StrategyId::declared()]
        }),
      )
    })
  })
}

///|
async test "list_workspace_sources skips in-tree discovery and returns trusted mounts when workspace is missing" {
  with_case(async fn(case) {
    let platform = test_platform()
    let missing_dir = below(case.folder, "vanished")
    let org_kb = case.make("org-kb")
    @fs.write_file(
      below(org_kb, "index.md"),
      (
        #|---
        #|okf_version: "0.3"
        #|---
      ),
    )
    let user_cfg_dir = case.make("user-cfg")
    @fs.write_file(
      below(user_cfg_dir, "mission-control.toml"),
      (
        $|[workspace.mounts.org-kb]
        $|kind = "folder"
        $|role = "knowledge-base"
        $|path = "\{org_kb.replace_all(old="\\", new="\\\\")}"
        $|
      ),
    )
    let ws_path = @core.FolderPath::FolderPath(missing_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("vanished"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: None,
      user_config_dir: Some(
        @core.FolderPath::FolderPath(user_cfg_dir, platform),
      ),
      env_vars: [],
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let req : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      let reply : @app.WorkspaceSources = @json.from_json(
        app.call(@app.list_workspace_sources.name(), req.to_json()),
      )
      assert_false(reply.sources.iter().any(s => s is InTree(_)))
      assert_true(
        reply.sources
        .iter()
        .any(s => {
          s is Mounted(Resolved(m)) &&
          m.name.to_string() == "org-kb" &&
          m.status == Available
        }),
      )
      // A missing workspace still reports the bundles of an available mount.
      assert_true(
        reply.sources
        .iter()
        .any(s => {
          s is Bundle(b) &&
          b.container is Mount(_) &&
          b.location == Root &&
          b.kind == Okf(version="0.3")
        }),
      )
      assert_false(
        reply.sources
        .iter()
        .any(s => s is Bundle(b) && b.container == Workspace),
      )
    })
  })
}

///|
async test "list_workspace_intent parses live openspec changes and specs from disk" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("live-intent")
    let os_dir = below(ws_dir, "openspec")
    let changes_dir = below(os_dir, "changes")
    let chg_dir = below(changes_dir, "add-live-audit")
    let specs_sub = below(chg_dir, "specs")
    let audit_spec = below(specs_sub, "audit")
    let main_specs = below(os_dir, "specs")
    let cli_spec = below(main_specs, "cli")
    @fs.mkdir(os_dir)
    @fs.mkdir(changes_dir)
    @fs.mkdir(chg_dir)
    @fs.mkdir(specs_sub)
    @fs.mkdir(audit_spec)
    @fs.mkdir(main_specs)
    @fs.mkdir(cli_spec)
    @fs.write_file(
      below(chg_dir, "proposal.md"),
      "# Change Proposal: Live Audit Trail\n\nRecord real workspace changes.\n",
    )
    @fs.write_file(
      below(chg_dir, "design.md"),
      "# Design: Live Audit\n\nPure event log.\n",
    )
    @fs.write_file(
      below(audit_spec, "spec.md"),
      "# Audit Spec\n\n## ADDED Requirements\n\n### Requirement: Log mutations\nThe server SHALL log mutations.\n\n#### Scenario: Mutation logged\n- **WHEN** a user edits a document\n- **THEN** an entry is written\n",
    )
    @fs.write_file(
      below(chg_dir, "tasks.md"),
      "# Tasks\n\n- [x] 1.1 Add core type\n- [ ] 1.2 Add UI view\n",
    )
    @fs.write_file(
      below(cli_spec, "spec.md"),
      "# CLI Spec\n\n## Requirements\n\n### Requirement: Help\nThe CLI SHALL print help.\n",
    )
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("live-intent"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let req : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      let reply : @app.WorkspaceIntent = @json.from_json(
        app.call(@app.list_workspace_intent.name(), req.to_json()),
      )
      assert_eq(reply.workspace, ws_id)
      assert_eq(reply.items.length(), 1)
      let item = reply.items[0]
      assert_eq(item.slug, "add-live-audit")
      assert_eq(item.title, "Live Audit Trail")
      assert_eq(item.stage, "implement")
      assert_eq(item.task_progress.completed, 1)
      assert_eq(item.task_progress.total, 2)
      assert_eq(item.packet.documents.length(), 4)
      assert_eq(reply.specs.length(), 1)
      assert_eq(reply.specs[0].title, "CLI Spec")
    })
  })
}

///|
async test "list_workspace_dictionary and add_dictionary_concept persist Turtle and audit prose" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("live-dict")
    let org_dict = case.make("org-dict")
    @fs.write_file(
      below(org_dict, "org.ttl"),
      (
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
        #|@prefix org: <https://org.example/dict/> .
        #|org:pan a skos:Concept ;
        #|  skos:prefLabel "Credit Card Number (PAN)" ;
        #|  skos:definition "Primary Account Number." .
        #|org:cc-old a skos:Concept ;
        #|  skos:prefLabel "CC#" ;
        #|  owl:deprecated true ;
        #|  skos:related org:pan .
      ),
    )
    let user_cfg_dir = case.make("user-cfg")
    @fs.write_file(
      below(user_cfg_dir, "mission-control.toml"),
      (
        $|[workspace.mounts.org-dict]
        $|kind = "folder"
        $|role = "dictionary"
        $|path = "\{org_dict.replace_all(old="\\", new="\\\\")}"
        $|
      ),
    )
    let chg_dir = below(below(below(ws_dir, "openspec"), "changes"), "redact")
    @fs.mkdir(below(ws_dir, "openspec"))
    @fs.mkdir(below(below(ws_dir, "openspec"), "changes"))
    @fs.mkdir(chg_dir)
    @fs.write_file(
      below(chg_dir, "proposal.md"),
      "# Redact Logs\n\nNever print raw CC# values.\n",
    )
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("live-dict"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: None,
      user_config_dir: Some(
        @core.FolderPath::FolderPath(user_cfg_dir, platform),
      ),
      env_vars: [],
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      let initial : @app.WorkspaceDictionary = @json.from_json(
        app.call(@app.list_workspace_dictionary.name(), ws_ref.to_json()),
      )
      assert_eq(
        initial.graphs.iter().filter(g => g.origin != Intrinsic).count(),
        1,
      )
      assert_eq(initial.graphs[0].access, ReadOnly)
      assert_eq(
        initial.concepts.iter().filter(c => c.origin != Intrinsic).count(),
        2,
      )
      assert_eq(initial.findings.length(), 1)
      assert_eq(initial.findings[0].term, "CC#")
      // Add a new local concept and verify it persists to .mission-control/dictionary/local.ttl.
      let add_req : @app.AddDictionaryConcept = {
        workspace: ws_ref,
        pref_label: "Merchant Account",
        definition: "Settlement account for a registered merchant.",
        alt_labels: ["Merchant ID"],
      }
      let after_add : @app.WorkspaceDictionary = @json.from_json(
        app.call(@app.add_dictionary_concept.name(), add_req.to_json()),
      )
      assert_eq(
        after_add.graphs.iter().filter(g => g.origin != Intrinsic).count(),
        2,
      )
      assert_eq(
        after_add.concepts.iter().filter(c => c.origin != Intrinsic).count(),
        3,
      )
      assert_true(
        after_add.concepts.iter().any(c => c.pref_label == "Merchant Account"),
      )
      assert_true(
        @fs.exists(
          below(
            below(below(ws_dir, ".mission-control"), "dictionary"),
            "local.ttl",
          ),
        ),
      )
    })
  })
}

///|
async test "evaluate_workspace_sdlc and save_workspace_workflow evaluate Rego gates and persist workflow.toml" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("live-sdlc")
    let chg_dir = below(
      below(below(ws_dir, "openspec"), "changes"),
      "add-audit",
    )
    @fs.mkdir(below(ws_dir, "openspec"))
    @fs.mkdir(below(below(ws_dir, "openspec"), "changes"))
    @fs.mkdir(chg_dir)
    @fs.write_file(
      below(chg_dir, "proposal.md"),
      "# Add Audit\n\nRecord every event cleanly.\n\nDetails line.\n",
    )
    @fs.write_file(
      below(chg_dir, "design.md"),
      "# Design\n\nPure event log.\n\nDetails line.\n",
    )
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("live-sdlc"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      let eval1 : @app.WorkspaceSdlc = @json.from_json(
        app.call(@app.evaluate_workspace_sdlc.name(), ws_ref.to_json()),
      )
      let d100 = @numerics.Decimal::from_int(100)
      assert_eq(eval1.rollup_outcome, Scored(score=d100, grade=A))
      assert_eq(eval1.evaluations.length(), 1)
      assert_true(eval1.evaluations[0].gates_passed)

      // Persist workflow.toml with regulated preset and floor 92.
      let save_req : @app.SaveWorkspaceWorkflow = {
        workspace: ws_ref,
        preset: "regulated-bpmn-v1",
        min_scorecard: 92,
        require_security_gate: true,
      }
      let eval2 : @app.WorkspaceSdlc = @json.from_json(
        app.call(@app.save_workspace_workflow.name(), save_req.to_json()),
      )
      assert_eq(eval2.workflow.preset, "regulated-bpmn-v1")
      assert_eq(eval2.workflow.min_scorecard, 92)
      assert_true(eval2.workflow.require_security_gate)
      assert_true(
        @fs.exists(below(below(ws_dir, ".mission-control"), "workflow.toml")),
      )
    })
  })
}

///|
/// The text of the workflow settings file of the workspace folder.
async fn saved_workflow_settings(ws_dir : String) -> String {
  @fs.read_file(below(below(ws_dir, ".mission-control"), "workflow.toml")).text()
}

///|
async test "save_workspace_workflow: preset that is a pack of the workspace" {
  with_workspace_app(
    "save-pack-preset",
    async fn(ws_dir) { write_below(ws_dir, wf_team_file, wf_team_strict_pack) },
    async fn(app, ws_ref, ws_dir) {
      let reply = app.save_workspace_workflow({
        workspace: ws_ref,
        preset: "team-strict",
        min_scorecard: 85,
        require_security_gate: false,
      })
      assert_true(
        saved_workflow_settings(ws_dir).contains("preset = \"team-strict\""),
      )
      assert_eq(reply.workflow.preset, "team-strict")
      assert_eq(reply.effective_workflow.name.to_string(), "team-strict")
      assert_eq(reply.effective_workflow.problems.length(), 0)
    },
  )
}

///|
async test "save_workspace_workflow: preset that no pack has" {
  with_workspace_app(
    "save-no-such-flow",
    async fn(ws_dir) {
      write_below(ws_dir, wf_team_file, wf_team_strict_pack)
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"team-strict\"\nmin_scorecard = 70\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let before = saved_workflow_settings(ws_dir)
      let refusal = try {
        let _ = app.save_workspace_workflow({
          workspace: ws_ref,
          preset: "no-such-flow",
          min_scorecard: 85,
          require_security_gate: false,
        })
        ""
      } catch {
        Refusal(message) => message
      }
      assert_true(refusal.contains("no-such-flow"))
      assert_eq(saved_workflow_settings(ws_dir), before)
      // The name of a pack that does not parse is not a valid preset.
      write_below(
        ws_dir, ".mission-control/workflows/broken.yaml", "workflow: broken-flow\nextends: [\n",
      )
      let broken = try {
        let _ = app.save_workspace_workflow({
          workspace: ws_ref,
          preset: "broken-flow",
          min_scorecard: 85,
          require_security_gate: false,
        })
        ""
      } catch {
        Refusal(message) => message
      }
      assert_true(broken.contains("broken-flow"))
      assert_eq(saved_workflow_settings(ws_dir), before)
    },
  )
}

///|
async test "save_workspace_workflow: pack of the workspace with a project configuration that the server cannot read" {
  with_workspace_app(
    "save-config-unreadable",
    async fn(ws_dir) {
      write_below(ws_dir, "mission-control.toml", "workflow = 1\n")
      write_below(
        ws_dir, ".mission-control/workflows/loose.yaml", wf_team_loose_pack,
      )
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\nmin_scorecard = 70\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let before = saved_workflow_settings(ws_dir)
      let refusal = try {
        let _ = app.save_workspace_workflow({
          workspace: ws_ref,
          preset: "team-loose",
          min_scorecard: 85,
          require_security_gate: false,
        })
        ""
      } catch {
        Refusal(message) => message
      }
      assert_true(refusal.contains("team-loose"))
      assert_eq(saved_workflow_settings(ws_dir), before)
      // Without the file, the server accepts the pack of the workspace.
      @fs.remove(below(ws_dir, "mission-control.toml"))
      let reply = app.save_workspace_workflow({
        workspace: ws_ref,
        preset: "team-loose",
        min_scorecard: 85,
        require_security_gate: false,
      })
      assert_eq(reply.effective_workflow.name.to_string(), "team-loose")
      assert_eq(reply.effective_workflow.problems.length(), 0)
    },
  )
}

///|
async test "save_workspace_workflow: setting that a layer refuses" {
  with_workspace_app(
    "save-refused-setting",
    async fn(ws_dir) {
      write_below(
        ws_dir, "mission-control.toml", "[workflow]\nuse = [\"policies/delivery.yaml\"]\n",
      )
      write_below(ws_dir, "policies/delivery.yaml", wf_delivery_policy_pack)
    },
    async fn(app, ws_ref, ws_dir) {
      let reply = app.save_workspace_workflow({
        workspace: ws_ref,
        preset: "openspec-sdlc-v1",
        min_scorecard: 60,
        require_security_gate: false,
      })
      // The file has the setting, and the reply shows the refused step.
      assert_true(
        saved_workflow_settings(ws_dir).contains("min_scorecard = 60"),
      )
      assert_eq(reply.workflow.min_scorecard, 60)
      assert_eq(reply.effective_workflow.score_floor.value.to_int(), 90)
      assert_eq(wf_problem_codes(reply.effective_workflow), ["OverrideRefused"])
      let steps = reply.effective_workflow.score_floor.steps
      assert_eq(steps[steps.length() - 1], {
        layer: Workspace,
        source: Setting(
          file=".mission-control/workflow.toml",
          key="min_scorecard",
        ),
        change: ScoreFloorSet(@app.WireScoreFloor::WireScoreFloor(60)),
        result: Refused(NotOverridable),
      })
    },
  )
}

///|
async test "create_workspace, rename_workspace, reset_workspace, and delete_workspace manage real Git worktrees" {
  with_case(async fn(case) {
    let repo_dir = case.make("lifecycle-repo")
    init_repository(repo_dir)
    @fs.write_file(below(repo_dir, "README.md"), "# Lifecycle Repo\n")
    run_git(repo_dir, ["add", "README.md"])
    run_git(repo_dir, ["commit", "-m", "init"])
    let wt_dir = below(case.folder, "lifecycle-wt")
    @async.with_task_group(async fn(group) {
      let events : Array[(String, Json)] = []
      let app = App(
        case.app.folder,
        case.app.version,
        @core.ProjectList::empty(),
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        publish=(name, payload) => events.push((name, payload)),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let add_req : @app.AddProject = {
        path: repo_dir,
        title: None,
        caption: None,
      }
      let added : @app.AddedProject = @json.from_json(
        app.call(@app.add_project.name(), add_req.to_json()),
      )
      let proj_id = added.project.id
      // Create linked worktree on feat/billing.
      let create_req : @app.CreateWorkspace = {
        project: proj_id,
        path: wt_dir,
        branch: "feat/billing",
        start_point: None,
      }
      let created : @app.WorkspaceMutation = @json.from_json(
        app.call(@app.create_workspace.name(), create_req.to_json()),
      )
      assert_eq(created.action, "create")
      guard created.workspace is Some(wt_id) else {
        fail("expected created workspace ID")
      }
      // Rename branch to feat/billing-v2.
      let rename_req : @app.RenameWorkspace = {
        workspace: { project: proj_id, workspace: wt_id, },
        new_branch: "feat/billing-v2",
      }
      let renamed : @app.WorkspaceMutation = @json.from_json(
        app.call(@app.rename_workspace.name(), rename_req.to_json()),
      )
      assert_eq(renamed.action, "rename")
      // Dirty reset without hard=true is refused.
      @fs.write_file(below(wt_dir, "README.md"), "# Dirty Edit\n")
      let soft_reset : @app.ResetWorkspace = {
        workspace: { project: proj_id, workspace: wt_id, },
        target: None,
        hard: false,
      }
      let refused_soft : Result[Json, Error] = Ok(
        app.call(@app.reset_workspace.name(), soft_reset.to_json()),
      ) catch {
        err => Err(err)
      }
      assert_true(refused_soft is Err(Refusal(_)))
      // Hard reset succeeds and restores file.
      let hard_reset : @app.ResetWorkspace = {
        workspace: { project: proj_id, workspace: wt_id, },
        target: None,
        hard: true,
      }
      let reset_ok : @app.WorkspaceMutation = @json.from_json(
        app.call(@app.reset_workspace.name(), hard_reset.to_json()),
      )
      assert_eq(reset_ok.action, "reset")
      // Opening the linked worktree makes it most-recently-opened, yet deleting the
      // primary checkout and the new default must both be refused.
      let open_wt : @app.WorkspaceRef = { project: proj_id, workspace: wt_id, }
      ignore(app.call(@app.open_workspace.name(), open_wt.to_json()))
      // Deleting the default/primary workspace is refused.
      guard reset_ok.workspaces is Populated(set) else {
        fail("expected Populated workspaces")
      }
      let primary_id = set.workspaces()[0].id
      let bad_del : @app.DeleteWorkspace = {
        workspace: { project: proj_id, workspace: primary_id, },
        force: false,
      }
      let refused_default : Result[Json, Error] = Ok(
        app.call(@app.delete_workspace.name(), bad_del.to_json()),
      ) catch {
        err => Err(err)
      }
      assert_true(refused_default is Err(Refusal(_)))
      // The linked checkout becomes eligible only after opening another workspace.
      let del_req : @app.DeleteWorkspace = {
        workspace: { project: proj_id, workspace: wt_id, },
        force: false,
      }
      let refused_open = try {
        ignore(app.call(@app.delete_workspace.name(), del_req.to_json()))
        false
      } catch {
        Refusal(_) => true
        error => raise error
      }
      assert_true(refused_open)
      let primary : @app.WorkspaceRef = {
        project: proj_id,
        workspace: primary_id,
      }
      ignore(app.call(@app.open_workspace.name(), primary.to_json()))
      let deleted : @app.WorkspaceMutation = @json.from_json(
        app.call(@app.delete_workspace.name(), del_req.to_json()),
      )
      assert_eq(deleted.action, "delete")
      assert_true(events.iter().any(e => e.0 == "workspaces_changed"))
    })
  })
}

///|
/// Writes a file below `root` and makes the folders above it.
async fn write_below(root : String, rel : String, text : String) -> Unit {
  let mut folder = root
  let parts = rel.split("/").collect()
  for i in 0..<(parts.length() - 1) {
    folder = below(folder, parts[i].to_owned())
    @fs.mkdir(folder, allow_exist=true)
  }
  @fs.write_file(below(folder, parts[parts.length() - 1].to_owned()), text)
}

///|
/// Admits the folder `ws_dir` as a project and gives `run` an app over the
/// real file system with the reference of that workspace. `config_text` is the
/// user configuration file, if there is one.
async fn with_dictionary_app(
  case : Case,
  ws_dir : String,
  config_text : String?,
  run : async (App, @app.WorkspaceRef) -> Unit,
) -> Unit {
  let platform = test_platform()
  let user_cfg_dir = case.make("user-cfg")
  if config_text is Some(text) {
    @fs.write_file(below(user_cfg_dir, "mission-control.toml"), text)
  }
  let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
  let ws_id = @core.workspace_id_of(ws_path)
  let (list1, admission, _) = @core.ProjectList::empty().admit(
    PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
    title=@app.ProjectTitle::ProjectTitle("bundle-dict"),
    caption=None,
    millis(1000L),
  )
  let proj_id = match admission {
    Added(entry, _) | Existing(entry, _) => entry.id
  }
  let host_env : @core.HostEnv = {
    platform,
    system_config_dir: None,
    user_config_dir: Some(@core.FolderPath::FolderPath(user_cfg_dir, platform)),
    env_vars: [],
  }
  @async.with_task_group(async fn(group) {
    let app = App(
      case.app.folder,
      case.app.version,
      list1,
      states=FolderStates(group, check=folder_state),
      machine=RealMachine::RealMachine(group) as &Machine,
      host_env~,
      publish=(_, _) => (),
      has_view=_ => false,
      stop=() => (),
      now=case.app.now,
    )
    run(app, { project: proj_id, workspace: ws_id, })
  })
}

///|
fn graph_named(
  dict : @app.WorkspaceDictionary,
  name : String,
) -> @app.WireDictionaryGraph raise {
  match dict.graphs.iter().find_first(g => g.name == name) {
    Some(graph) => graph
    None => fail("no graph \{name}")
  }
}

///|
fn concept_labels_in(
  dict : @app.WorkspaceDictionary,
  graph : @app.WireDictionaryGraph,
) -> Array[String] {
  let labels = dict.concepts
    .iter()
    .filter(c => c.graph_id == graph.id)
    .map(c => c.pref_label)
    .collect()
  labels.sort_by((a, b) => a.lexical_compare(b))
  labels
}

///|
async test "list_workspace_dictionary loads bundle graphs from real folders" {
  with_case(async fn(case) {
    let ws_dir = case.make("bundle-dict")
    let org_kb = case.make("org-kb")
    let ttl = (name : String, kind : String) => {
      "@prefix owl: <http://www.w3.org/2002/07/owl#> .\n@prefix skos: <http://www.w3.org/2004/02/skos/core#> .\n@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n<https://example.org/t/\{name}> a \{kind} ; rdfs:label \"\{name}\" .\n"
    }
    let okf_index = "---\nokf_version: \"0.3\"\n---\n# Index\n"
    // OKF bundle at depth with Turtle, TriG and RDF/XML files.
    write_below(ws_dir, "kb/finance/index.md", okf_index)
    write_below(ws_dir, "kb/finance/glossary.ttl", ttl("Loan", "owl:Class"))
    write_below(
      ws_dir, "kb/finance/lending.trig", "@prefix owl: <http://www.w3.org/2002/07/owl#> .\n@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n<https://example.org/lending> {\n  <https://example.org/t/Mortgage> a owl:Class ; rdfs:label \"Mortgage\" .\n}\n",
    )
    write_below(
      ws_dir, "kb/finance/fibo/FND/Terms.rdf", "<?xml version=\"1.0\"?>\n<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:rdfs=\"http://www.w3.org/2000/01/rdf-schema#\" xmlns:owl=\"http://www.w3.org/2002/07/owl#\">\n  <owl:Class rdf:about=\"https://example.org/t/Currency\"><rdfs:label>Currency</rdfs:label></owl:Class>\n</rdf:RDF>\n",
    )
    write_below(
      ws_dir,
      "kb/finance/node_modules/pkg/skipped.ttl",
      ttl("Skipped", "owl:Class"),
    )
    // Declared folder bundle that contains the OKF bundle `docs/kb`.
    write_below(ws_dir, "docs/overview.ttl", ttl("Overview", "owl:Class"))
    write_below(ws_dir, "docs/kb/index.md", okf_index)
    write_below(ws_dir, "docs/kb/inner.ttl", ttl("Inner", "owl:ObjectProperty"))
    write_below(
      ws_dir, "mission-control.toml", "[workspace.bundles.docs]\npath = \"docs\"\n",
    )
    // Root bundle of a knowledge base mount.
    write_below(org_kb, "index.md", okf_index)
    write_below(org_kb, "vocab/org.ttl", ttl("Team", "skos:Concept"))
    let org_path = org_kb.replace_all(old="\\", new="\\\\")
    let config =
      $|[workspace.mounts.org-kb]
      $|kind = "folder"
      $|role = "knowledge-base"
      $|access = "read-write"
      $|path = "\{org_path}"
      $|
    with_dictionary_app(case, ws_dir, Some(config), async fn(app, ws_ref) {
      let dict : @app.WorkspaceDictionary = @json.from_json(
        app.call(@app.list_workspace_dictionary.name(), ws_ref.to_json()),
      )
      assert_eq(dict.problems, [])
      let finance = graph_named(dict, "kb/finance")
      assert_eq(finance.access, ReadOnly)
      assert_eq(finance.concept_count, 3)
      assert_eq(concept_labels_in(dict, finance), [
        "Currency", "Loan", "Mortgage",
      ])
      let docs = graph_named(dict, "docs")
      assert_eq(docs.access, ReadOnly)
      assert_eq(concept_labels_in(dict, docs), ["Overview"])
      let inner = graph_named(dict, "docs/kb")
      assert_eq(inner.access, ReadOnly)
      assert_eq(concept_labels_in(dict, inner), ["Inner"])
      let mounted = graph_named(dict, "org-kb:.")
      assert_eq(mounted.access, ReadWrite)
      assert_eq(concept_labels_in(dict, mounted), ["Team"])
      assert_eq(
        dict.graphs.iter().filter(g => g.origin != Intrinsic).count(),
        4,
      )
      assert_false(dict.concepts.iter().any(c => c.pref_label == "Skipped"))
      let mortgage = dict.concepts
        .iter()
        .find_first(c => c.pref_label == "Mortgage")
        .unwrap()
      assert_eq(mortgage.kind, Class)
      assert_eq(mortgage.source_graph, Some("https://example.org/lending"))
      let loan = dict.concepts
        .iter()
        .find_first(c => c.pref_label == "Loan")
        .unwrap()
      assert_eq(loan.source_graph, None)
      let inner_term = dict.concepts
        .iter()
        .find_first(c => c.pref_label == "Inner")
        .unwrap()
      assert_eq(inner_term.kind, Property)
      let team = dict.concepts
        .iter()
        .find_first(c => c.iri == "https://example.org/t/Team")
        .unwrap()
      assert_eq(team.pref_label, "Team")
      assert_true(
        dict.concepts
        .iter()
        .any(c => c.iri == "urn:mc:vocab#Team" && c.kind == Class),
      )
      assert_eq(team.kind, Concept)
      assert_eq(team.access, ReadWrite)
    })
  })
}

///|
async test "dictionary of 3000 terms" {
  with_case(async fn(case) {
    let ws_dir = case.make("big-dict")
    let text = StringBuilder()
    text.write_string(
      "@prefix owl: <http://www.w3.org/2002/07/owl#> .\n@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n@prefix ex: <https://example.org/t/> .\n",
    )
    for i in 0..<3000 {
      text.write_string(
        "ex:T\{i} a owl:Class ; rdfs:label \"Term \{i}\"@en ; rdfs:comment \"Meaning of term \{i}.\" .\n",
      )
    }
    write_below(
      ws_dir, "kb/big/index.md", "---\nokf_version: \"0.3\"\n---\n# Big\n",
    )
    write_below(ws_dir, "kb/big/terms.ttl", text.to_string())
    with_dictionary_app(case, ws_dir, None, async fn(app, ws_ref) {
      let mut reply : Json = Json::null()
      let elapsed = time_of(async fn() {
        reply = app.call(
          @app.list_workspace_dictionary.name(),
          ws_ref.to_json(),
        )
      })
      let size = @utf8.encode(reply.stringify()).length()
      println(
        "dictionary of 3000 terms: reply bytes = \{size}, elapsed ms = \{elapsed}",
      )
      let dict : @app.WorkspaceDictionary = @json.from_json(reply)
      assert_eq(dict.problems, [])
      assert_eq(
        dict.concepts.iter().filter(c => c.origin != Intrinsic).count(),
        3000,
      )
      assert_eq(
        dict.graphs.iter().filter(g => g.origin != Intrinsic).count(),
        1,
      )
    })
  })
}

///|
async test "list_diagnostics returns redacted RPC and event entries without self-recording loops" {
  with_folder("diagnostics", folder => {
    let platform = test_platform()
    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(platform, home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let pushed : Array[@app.DiagnosticEntry] = []
    let mut diag_time = 5_000L
    @async.with_task_group(async fn(group) {
      let app = App(
        instance,
        @contracts.Version::Version("1.2.3"),
        @core.ProjectList::empty(),
        states=FolderStates(group, check=_ => Present),
        machine=FakeMachine::FakeMachine() as &Machine,
        publish=(_, _) => (),
        publish_diagnostic=entry => pushed.push(entry),
        has_view=_ => false,
        view_count=() => 3,
        stop=() => (),
        now=() => millis(1_000L) catch { _ => abort("not a time") },
        diagnostic_now=Some(() => {
          diag_time += 7L
          millis(diag_time) catch {
            _ => abort("not a time")
          }
        }),
      )
      // Successful RPC records duration and pushes diagnostic_recorded.
      ignore(app.call(@app.list_projects.name(), no_request.to_json()))
      // Refused RPC records Warn with ok=false.
      let missing = below(folder, "missing-folder")
      let refused : Result[Json, Error] = Ok(
        app.call(
          @app.add_project.name(),
          @app.AddProject::{ path: missing, title: None, caption: None, }.to_json(),
        ),
      ) catch {
        err => Err(err)
      }
      assert_true(refused is Err(Refusal(_)))
      // Auth diagnostic records closed redacted tags.
      app.record_auth_diagnostic(CodeIssued(Browser))
      app.record_auth_diagnostic(LockedOut)
      // Calling list_diagnostics returns the snapshot without recording itself.
      let before_count = pushed.length()
      let snap1 : @app.DiagnosticsSnapshot = @json.from_json(
        app.call(@app.list_diagnostics.name(), no_request.to_json()),
      )
      let snap2 : @app.DiagnosticsSnapshot = @json.from_json(
        app.call(@app.list_diagnostics.name(), no_request.to_json()),
      )
      assert_eq(pushed.length(), before_count)
      assert_eq(snap1, snap2)
      assert_eq(snap1.active_views.to_int(), 3)
      assert_eq(snap1.capacity, @app.DiagnosticCapacity::default())
      assert_eq(snap1.entries.length(), before_count)
      assert_eq(snap1.entries[0].source, RpcCommand)
      assert_eq(snap1.entries[0].name.as_str(), "list_projects")
      assert_eq(
        snap1.entries[0].duration_ms.map(@app.DiagnosticDuration::to_int),
        Some(7),
      )
      assert_eq(snap1.entries[0].ok, true)
      assert_eq(snap1.entries[1].name.as_str(), "add_project")
      assert_eq(snap1.entries[1].severity, Warn)
      assert_eq(snap1.entries[1].ok, false)
      assert_eq(snap1.entries[2].name.as_str(), "code_issued")
      assert_eq(snap1.entries[3].name.as_str(), "code_locked_out")
      assert_eq(snap1.entries[3].severity, Error)
      assert_false(
        snap1.entries
        .iter()
        .any(e => {
          e.name.as_str() == "list_diagnostics" ||
          e.name.as_str() == "diagnostic_recorded"
        }),
      )
    })
  })
}

///|
async test "get_ui_config and save_ui_config persist across Global, User, and LocalProject scopes" {
  with_limited_folder("mc-uiconfig-", async fn(folder) {
    let platform = test_platform()
    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(platform, home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let sys_dir = @core.FolderPath(below(folder, "sys"), platform)
    let user_dir = @core.FolderPath(below(folder, "user"), platform)
    let proj_path = below(folder, "proj")
    @fs.mkdir(proj_path)
    // Pre-populate an existing setting in mission-control.toml to verify preservation.
    let proj_toml = below(proj_path, "mission-control.toml")
    write_config_file(
      proj_toml, "# Shared project config\n[logging]\nlevel = \"info\"\n",
    )
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: Some(sys_dir),
      user_config_dir: Some(user_dir),
      env_vars: [],
    }
    @async.with_task_group(async fn(group) {
      let real_machine = RealMachine::RealMachine(group)
      let app = App(
        instance,
        @contracts.Version::Version("1.2.3"),
        @core.ProjectList::empty(),
        states=FolderStates(group, limit=Duration(60_000)),
        machine=real_machine as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => millis(1000L) catch { _ => abort("time") },
      )
      let added : @app.AddedProject = @json.from_json(
        app.call(
          @app.add_project.name(),
          @app.AddProject::{ path: proj_path, title: None, caption: None, }.to_json(),
        ),
      )
      let ws_set : @app.ProjectWorkspaces = @json.from_json(
        app.call(@app.list_workspaces.name(), added.project.id.to_json()),
      )
      guard ws_set is Populated(populated) else { abort("expected workspace") }
      let ws_ref : @app.WorkspaceRef = {
        project: added.project.id,
        workspace: populated.workspaces()[0].id,
      }
      // Initial default -> LeftNav
      let initial : @app.WorkspaceUiConfig = @json.from_json(
        app.call(
          @app.get_ui_config.name(),
          @app.UiConfigRequest::{ workspace: Some(ws_ref), }.to_json(),
        ),
      )
      assert_eq(initial.nav_panel, LeftNav)
      assert_eq(initial.source_kind, Default)

      // Save Global -> RightSecondary
      let after_global : @app.WorkspaceUiConfig = @json.from_json(
        app.call(
          @app.save_ui_config.name(),
          @app.SaveUiConfigRequest::{
            workspace: Some(ws_ref),
            scope: Global,
            nav_panel: Some(RightSecondary),
            panels: Some({
              navigation: Secondary,
              inspector: Inspector,
              project: Secondary,
            }),
            dictionary: None,
          }.to_json(),
        ),
      )
      assert_eq(after_global.nav_panel, RightSecondary)
      assert_eq(after_global.panels.navigation, Secondary)
      assert_eq(after_global.source_kind, GlobalFile)

      // Save User -> RightNav (overrides Global)
      let after_user : @app.WorkspaceUiConfig = @json.from_json(
        app.call(
          @app.save_ui_config.name(),
          @app.SaveUiConfigRequest::{
            workspace: Some(ws_ref),
            scope: User,
            nav_panel: Some(RightNav),
            panels: Some({
              navigation: Inspector,
              inspector: Secondary,
              project: Navigation,
            }),
            dictionary: None,
          }.to_json(),
        ),
      )
      assert_eq(after_user.nav_panel, RightNav)
      assert_eq(after_user.panels, {
        navigation: Inspector,
        inspector: Secondary,
        project: Navigation,
      })
      assert_eq(after_user.source_kind, UserFile)

      // Save LocalProject -> custom [ui.panels] (overrides User and preserves [logging])
      let after_local : @app.WorkspaceUiConfig = @json.from_json(
        app.call(
          @app.save_ui_config.name(),
          @app.SaveUiConfigRequest::{
            workspace: Some(ws_ref),
            scope: LocalProject,
            nav_panel: Some(LeftNav),
            panels: Some({
              navigation: Navigation,
              inspector: Secondary,
              project: Secondary,
            }),
            dictionary: None,
          }.to_json(),
        ),
      )
      assert_eq(after_local.nav_panel, LeftNav)
      assert_eq(after_local.panels, {
        navigation: Navigation,
        inspector: Secondary,
        project: Secondary,
      })
      assert_eq(after_local.source_kind, ProjectFile)
      let saved_text = @fs.read_file(proj_toml).text()
      assert_true(saved_text.contains("[logging]"))
      assert_true(saved_text.contains("level = \"info\""))
      assert_true(saved_text.contains("[ui.panels]"))
      assert_true(saved_text.contains("navigation = \"navigation\""))
      assert_true(saved_text.contains("inspector = \"secondary\""))

      // list_config_files & save_config_file validate syntax and refresh effective_ui
      let listed : @app.WorkspaceConfigFiles = @json.from_json(
        app.call(
          @app.list_config_files.name(),
          @app.ListConfigFilesRequest::{ workspace: Some(ws_ref), }.to_json(),
        ),
      )
      assert_eq(listed.entries.length(), 4)
      assert_eq(listed.effective_ui.panels.inspector, Secondary)

      let bad_save : Result[Json, Error] = Ok(
        app.call(
          @app.save_config_file.name(),
          @app.SaveConfigFileRequest::{
            workspace: Some(ws_ref),
            scope: Project,
            content: "[ui.panels\nbroken",
          }.to_json(),
        ),
      ) catch {
        err => Err(err)
      }
      assert_true(bad_save is Err(Refusal(_)))

      let saved_raw : @app.WorkspaceConfigFiles = @json.from_json(
        app.call(
          @app.save_config_file.name(),
          @app.SaveConfigFileRequest::{
            workspace: Some(ws_ref),
            scope: Project,
            content: "[logging]\nlevel = \"info\"\n\n[ui.panels]\nnavigation = \"secondary\"\ninspector = \"inspector\"\nproject = \"secondary\"\n",
          }.to_json(),
        ),
      )
      assert_eq(saved_raw.effective_ui.panels.navigation, Secondary)
      assert_eq(saved_raw.effective_ui.panels.inspector, Inspector)
    })
  })
}

///|
/// The reply of `list_workspace_problems`, as a view gets it.
async fn call_problems(
  app : App,
  ws_ref : @app.WorkspaceRef,
) -> @app.WorkspaceProblems {
  @json.from_json(
    app.call(@app.list_workspace_problems.name(), ws_ref.to_json()),
  )
}

///|
/// One line for each problem of a reply: the severity, the source, the subject
/// and the line.
fn problem_rows(reply : @app.WorkspaceProblems) -> Array[String] {
  let rows = []
  for problem in reply.problems {
    let severity = match problem.severity {
      Error => "error"
      Warning => "warning"
      Info => "info"
    }
    let source = match problem.source {
      Rule(rule~) => rule
      RulePlan => "rule-plan"
      Configuration => "configuration"
      TermAudit => "term-audit"
      Workflow(code~) => "workflow:\{code.to_string()}"
    }
    let subject = match problem.subject {
      Document(path~) | PolicyFile(path~) | Configuration(path~) => path
      Other(label~) => label
    }
    let line = match problem.line {
      Some(line) => ":\{line}"
      None => ""
    }
    rows.push("\{severity} \{source} \{subject}\{line}")
  }
  rows
}

///|
/// Writes a file of a test workspace, and makes its folder first.
async fn write_workspace_file(
  ws_dir : String,
  path : String,
  text : String,
) -> Unit {
  let folder = match path.rev_find("/") {
    Some(end) => "\{ws_dir}/\{path[:end]}"
    None => ws_dir
  }
  @fs.mkdir(folder, permission=0o755, recursive=true, allow_exist=true)
  @fs.write_file("\{ws_dir}/\{path}", text, create_mode=CreateOrTruncate)
}

///|
/// A knowledge bundle `kb` with one concept. No check reports a problem for it.
async fn write_notes_bundle(ws_dir : String) -> Unit {
  write_workspace_file(
    ws_dir, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Notes\n---\n# Notes\n\n* [Term](term.md) - A term of the notes.\n",
  )
  write_workspace_file(
    ws_dir, "kb/term.md", "---\ntype: Concept\ntitle: Term\ndescription: A term of the notes.\n---\n# Term\n\nA term of the notes.\n",
  )
}

///|
/// The path of the spec delta of the change `add-status`.
let status_delta_path : String = "openspec/changes/add-status/specs/status/spec.md"

///|
/// Writes the change `add-status` of the running example. Line 14 of its spec
/// delta has `sentence`.
async fn write_status_change(
  ws_dir : String,
  sentence~ : String = "Status display SHALL show the value.",
) -> Unit {
  write_workspace_file(
    ws_dir, "openspec/changes/add-status/proposal.md", "# Add status\n\n## Why\n\nShow the workflow state.\n\n## What Changes\n\n- Status.\n",
  )
  let delta =
    #|# Spec Delta
    #|
    #|## Purpose
    #|
    #|Show the status of a workflow.
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Status
    #|WHEN a user opens a change, the server SHALL show the status of its workflow.
    #|
    #|The server SHALL show the status as text.
    #|
    #|SENTENCE
    #|
    #|#### Scenario: One
    #|- **WHEN** a user opens the change
    #|- **THEN** the server shows the status
    #|
  write_workspace_file(
    ws_dir,
    status_delta_path,
    delta.replace(old="SENTENCE", new=sentence),
  )
}

///|
/// The rows of a reply that are about a subject.
fn rows_about(
  reply : @app.WorkspaceProblems,
  subject : String,
) -> Array[String] {
  problem_rows(reply).filter(row => row.contains(" \{subject}"))
}

///|
async test "list_workspace_problems: request without a session" {
  with_server(async fn(_, running) {
    let call = "POST /control/call?command=list_workspace_problems&request=%7B%7D"
    let session = open_session(running)
    let wrong : Array[Array[(String, String)]] = [
      [],
      [("X-Mission-Control-Secret", "nope")],
      [session.cookie_header(), bearer(session.key)],
    ]
    for i, headers in wrong {
      assert_eq(send(running.port, call, headers~).status, 403, msg="case \{i}")
    }
    // The hub is the way of a view to the command. It needs the cookie and
    // the view key.
    let negotiate = "POST /hub/negotiate?negotiateVersion=1"
    assert_eq(send(running.port, negotiate).status, 403)
    assert_eq(
      send(running.port, negotiate, headers=[session.cookie_header()]).status,
      403,
    )
    assert_eq(
      send(running.port, negotiate, headers=[bearer(session.key)]).status,
      403,
    )
    // With the secret the server knows the command, and refuses the request
    // because it names no workspace.
    assert_eq(control(running, call).status, 400)
  })
}

///|
async test "list_workspace_problems: workspace with no problem" {
  with_workspace_app("problems-none", write_notes_bundle, async fn(
    app,
    ws_ref,
    _,
  ) {
    let reply = call_problems(app, ws_ref)
    assert_eq(reply.workspace, ws_ref.workspace)
    assert_eq(problem_rows(reply), [])
    assert_eq(reply.counts, @app.WireProblemCounts::zero())
    assert_eq(reply.omitted, 0)
  })
}

///|
async test "list_workspace_problems: Markdown file outside the bundles" {
  with_workspace_app(
    "problems-outside",
    async fn(ws_dir) {
      // Two bundles: `kb` and `openspec`.
      write_notes_bundle(ws_dir)
      write_status_change(ws_dir)
      write_workspace_file(
        ws_dir, "README.md", "# Readme\n\nSee [the guide](missing.md).\n",
      )
      write_workspace_file(ws_dir, "notes/todo.md", "# Todo\n")
    },
    async fn(app, ws_ref, _) {
      let reply = call_problems(app, ws_ref)
      // No rule reads the text of a file that is in no bundle. The list has
      // the file one time, and not its broken link. The validation of each
      // bundle reports the file again, and the list does not repeat it.
      assert_eq(rows_about(reply, "README.md"), [
        "warning stray-markdown README.md",
      ])
      assert_eq(rows_about(reply, "notes/todo.md"), [
        "warning stray-markdown notes/todo.md",
      ])
      assert_eq(
        problem_rows(reply)
        .filter(row => row.contains(" stray-markdown "))
        .length(),
        2,
      )
    },
  )
}

///|
async test "list_workspace_problems: OpenSpec-only workspace emits no stray-markdown or concept-missing-description" {
  with_workspace_app(
    "problems-openspec-only",
    async fn(ws_dir) {
      write_status_change(ws_dir)
      write_workspace_file(ws_dir, "README.md", "# Eventing Scala\n")
      write_workspace_file(ws_dir, "PORTING.md", "# Porting\n")
      write_workspace_file(ws_dir, ".agents/skills/mc/SKILL.md", "# Skill\n")
      write_workspace_file(ws_dir, ".beads/README.md", "# Beads\n")
    },
    async fn(app, ws_ref, _) {
      let reply = call_problems(app, ws_ref)
      let rows = problem_rows(reply)
      assert_eq(rows.filter(row => row.contains(" stray-markdown ")), [])
      assert_eq(
        rows.filter(row => row.contains(" concept-missing-description ")),
        [],
      )
      assert_true(
        rows.iter().any(row => row.contains(" openspec-requirement-not-ears ")),
      )
    },
  )
}

///|
async test "list_workspace_problems: OKF workspace skips hidden agent, tooling, and build directories" {
  with_workspace_app(
    "problems-skip-hidden-tooling",
    async fn(ws_dir) {
      write_notes_bundle(ws_dir)
      write_workspace_file(ws_dir, "README.md", "# Readme\n")
      for
        dir in [
          ".agents", ".claude", ".codex", ".cursor", ".gemini", ".grok", ".opencode",
          ".github", ".beads", ".bsp", ".bloop", ".metals",
        ] {
        write_workspace_file(ws_dir, "\{dir}/guide.md", "# Tooling\n")
      }
    },
    async fn(app, ws_ref, _) {
      let reply = call_problems(app, ws_ref)
      let stray_rows = problem_rows(reply).filter(row => {
        row.contains(" stray-markdown ")
      })
      assert_eq(stray_rows, ["warning stray-markdown README.md"])
    },
  )
}

///|
async test "list_workspace_problems: workspace with no document" {
  with_workspace_app(
    "problems-no-document",
    async fn(ws_dir) {
      write_workspace_file(
        ws_dir, "mission-control.toml", "[kb]\nuse = [\"rules/bad.yaml\"]\n",
      )
      write_workspace_file(ws_dir, "rules/bad.yaml", "rules:\n  - id: 3\n")
    },
    async fn(app, ws_ref, _) {
      let reply = call_problems(app, ws_ref)
      assert_eq(problem_rows(reply), [
        "error rule-pack-invalid rules/bad.yaml:1",
      ])
      assert_true(
        reply.problems[0].subject is PolicyFile(path="rules/bad.yaml"),
      )
      assert_eq(reply.counts.errors, 1)
    },
  )
}

///|
async test "list_workspace_problems: scoring error" {
  with_workspace_app(
    "problems-scoring-error",
    async fn(ws_dir) { write_status_change(ws_dir) },
    async fn(app, ws_ref, _) {
      app.scoring_error_hook.val = Some(_ => {
        Some(
          @scoring.ScoringError::Arithmetic(
            target="test",
            error=@numerics.DecimalError::DivisionByZero,
          ),
        )
      })
      let refusal = try {
        ignore(call_problems(app, ws_ref))
        None
      } catch {
        Refusal(text) => Some(text)
        error => fail("not a refusal: \{error}")
      }
      guard refusal is Some(text) else { fail("the server returned a list") }
      // The text of the refusal is the text of the scoring error.
      assert_true(text.contains("test"), msg=text)
      // The list comes back when the checks can run again.
      app.scoring_error_hook.val = None
      assert_true(call_problems(app, ws_ref).problems.length() > 0)
    },
  )
}

///|
async test "list_workspace_problems: problem that a user corrected" {
  with_workspace_app(
    "problems-corrected",
    async fn(ws_dir) { write_status_change(ws_dir) },
    async fn(app, ws_ref, ws_dir) {
      let not_ears = "warning openspec-requirement-not-ears \{status_delta_path}:14"
      let before = call_problems(app, ws_ref)
      assert_true(problem_rows(before).contains(not_ears))
      // A text editor writes the file. No command of the server changes it.
      write_status_change(
        ws_dir,
        sentence="WHEN a user opens a change, the server SHALL show the value.",
      )
      let after = call_problems(app, ws_ref)
      assert_false(
        problem_rows(after).any(row => {
          row.contains("openspec-requirement-not-ears")
        }),
      )
      assert_eq(after.counts.warnings, before.counts.warnings - 1)
    },
  )
}

///|
async test "list_workspace_problems: three kinds of problem of a real workspace" {
  with_workspace_app("problems-three-kinds", write_three_problem_kinds, async fn(
    app,
    ws_ref,
    _,
  ) {
    let reply = call_problems(app, ws_ref)
    let rows = problem_rows(reply)
    // The setting that names no rule: one problem of the rule plan. The
    // validation of the policy root and of each bundle report it again as a
    // finding, and the list does not repeat it.
    assert_eq(rows_about(reply, "mission-control.toml"), [
      "error rule-plan mission-control.toml",
    ])
    assert_false(rows.any(row => row.contains("validation-config")))
    // The deprecated term: one problem of the Prose Term Audit, and no
    // problem of the dictionary rule that reports the same term.
    assert_eq(rows.filter(row => row.contains(" term-audit ")), [
      "warning term-audit openspec/changes/add-status/proposal.md",
    ])
    assert_false(rows.any(row => row.contains(" dictionary-")))
    // The sentence that is not in EARS form.
    assert_true(
      rows.contains(
        "warning openspec-requirement-not-ears \{status_delta_path}:14",
      ),
    )
    assert_eq(reply.counts.errors, 1)
  })
}

///|
async test "list_workspace_problems: configuration file that does not parse" {
  with_workspace_app(
    "problems-bad-toml",
    async fn(ws_dir) {
      write_notes_bundle(ws_dir)
      write_workspace_file(ws_dir, "mission-control.toml", "[kb\nuse = 3\n")
    },
    async fn(app, ws_ref, ws_dir) {
      let reply = call_problems(app, ws_ref)
      // One problem for the file, and not a second one from the rule plan or
      // the workflow section reader.
      assert_eq(rows_about(reply, "mission-control.toml"), [
        "error configuration mission-control.toml",
      ])
      // The workflow policy cannot be read, so the fallback to the default
      // workflow is reported under the effective workflow name.
      assert_true(
        problem_rows(reply).contains(
          "error workflow:NotUsable openspec-sdlc-v1",
        ),
      )
      // The message names the file and has no path of the host.
      let config_problem = reply.problems
        .iter()
        .find_first(p => p.subject == Configuration(path="mission-control.toml"))
        .unwrap()
      let message = config_problem.message.as_str()
      assert_true(message.contains("mission-control.toml"), msg=message)
      let host_folder = ws_dir.replace_all(old="\\", new="/")
      assert_false(message.contains(ws_dir), msg=message)
      assert_false(message.contains(host_folder), msg=message)
    },
  )
}

///|
async test "list_workspace_problems: workflow pack problems appear with exact severity and relative paths" {
  with_workspace_app(
    "problems-workflow-packs",
    async fn(ws_dir) {
      write_notes_bundle(ws_dir)
      // Committed policy pins `org-strict` (score floor 90, not overridable).
      write_workspace_file(
        ws_dir, "policies/strict.yaml", "workflow: org-strict\nextends: regulated-bpmn-v1\nscore-floor: { value: 90, overridable: false }\n",
      )
      write_workspace_file(
        ws_dir, "mission-control.toml", "[workflow]\npreset = \"org-strict\"\nuse = [\"policies/strict.yaml\"]\n",
      )
      // Workspace tries to lower score floor (OverrideRefused -> Warning) and
      // has an invalid workflow pack file (PackInvalid -> Error).
      write_workspace_file(
        ws_dir, ".mission-control/workflow.toml", "min_scorecard = 60\n",
      )
      write_workspace_file(
        ws_dir, ".mission-control/workflows/broken.yaml", "workflow: broken\nextends: [\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let reply = call_problems(app, ws_ref)
      let rows = problem_rows(reply)
      assert_true(
        rows.contains(
          "error workflow:PackInvalid .mission-control/workflows/broken.yaml",
        ),
        msg=rows.join("\n"),
      )
      assert_true(
        rows.contains(
          "warning workflow:OverrideRefused .mission-control/workflow.toml",
        ),
        msg=rows.join("\n"),
      )
      // No host path leaks into workflow problem messages.
      let host_folder = ws_dir.replace_all(old="\\", new="/")
      for p in reply.problems {
        if p.source is Workflow(..) {
          let message = p.message.as_str()
          assert_false(message.contains(ws_dir), msg=message)
          assert_false(message.contains(host_folder), msg=message)
        }
      }
    },
  )
}

///|
async test "ADV-1: list_workspace_problems scrubs host paths from refused workflow packs, rule packs, and extensions" {
  let host = KeepingHost::{ modules: [], }
  with_workspace_app(
    "problems-outside-root",
    async fn(ws_dir) {
      write_notes_bundle(ws_dir)
      // Reference a rule pack outside the root, a workflow pack outside the
      // root, and a Wasm extension outside the root (used by a valid rule pack).
      write_workspace_file(
        ws_dir, "rules/ext.yaml", "pack: ext-demo\nrules:\n  - name: demo-check\n    select: { type: Concept }\n    extension: demo\n",
      )
      write_workspace_file(
        ws_dir, "mission-control.toml", "[kb]\nuse = [\"../outside.yaml\", \"rules/ext.yaml\"]\n\n[kb.extensions.demo]\nfile = \"../outside.wasm\"\n\n[workflow]\nuse = [\"../outside.yaml\"]\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let reply = call_problems(app, ws_ref)
      let rows = problem_rows(reply)
      assert_true(
        rows.contains("error workflow:PackInvalid ../outside.yaml"),
        msg=rows.join("\n"),
      )
      assert_true(
        rows.any(row => row.contains("rule-pack-invalid ../outside.yaml")),
        msg=rows.join("\n"),
      )
      assert_true(
        rows.any(row => row.contains("extension-unavailable")),
        msg=rows.join("\n"),
      )
      let serialized = reply.to_json().stringify()
      let host_forward = ws_dir.replace_all(old="\\", new="/")
      assert_false(serialized.contains(ws_dir), msg=serialized)
      assert_false(serialized.contains(host_forward), msg=serialized)
      let real_ws = @fs.realpath(ws_dir) catch { _ => ws_dir }
      let real_forward = real_ws.replace_all(old="\\", new="/")
      assert_false(serialized.contains(real_ws), msg=serialized)
      assert_false(serialized.contains(real_forward), msg=serialized)
    },
    extensions=ServerExtensions(
      permit=Allow,
      host=host as &@extension.ExtensionHost,
    ),
  )
}

///|
async test "registration tolerates Git configuration edits and rejects a replacement store at the same path" {
  with_case(async fn(case) {
    let root = case.make("same-path")
    init_repository(root)
    let store = @core.FolderPath(below(root, ".git"), test_platform())
    guard store_identity(store) is Some(initial) else {
      fail("Missing repository identity")
    }
    run_git(root, ["config", "core.autocrlf", "false"])
    guard store_identity(store) is Some(edited) else {
      fail("Missing repository after config edit")
    }
    assert_true(matching_store(initial, edited))
    @fs.rename(root, below(case.folder, "original"))
    let replacement = case.make("same-path")
    init_repository(replacement)
    guard store_identity(store) is Some(other) else {
      fail("Missing replacement")
    }
    assert_false(matching_store(initial, other))
  })
}

///|
async test "state_store_status reports consolidated branch, governance quota, and branch conflicts" {
  with_workspace_app(
    "state-store-proj",
    async fn(ws_dir) {
      write_workspace_file(ws_dir, "README.md", "# state-store\n")
    },
    async fn(app, ws, ws_dir) {
      let disabled : @app.WireStateStoreStatus = @json.from_json(
        app.call(@app.state_store_status.name(), ws.to_json()),
      )
      assert_false(disabled.enabled)
      assert_eq(disabled.branch, None)
      assert_eq(disabled.problems, [])
      assert_eq(disabled.limits.max_files, 1024)
      assert_eq(disabled.limits.governance_reserved_files, 64)
      assert_eq(disabled.limits.non_governance_max_files, 960)
      assert_eq(disabled.namespaces.iter().collect(), [
        "wf/", "attest/", "flags/", "release/", "factory/",
      ])

      write_workspace_file(
        ws_dir, "mission-control.toml", "[state_store]\nenabled = true\n",
      )
      let enabled : @app.WireStateStoreStatus = @json.from_json(
        app.call(@app.state_store_status.name(), ws.to_json()),
      )
      assert_true(enabled.enabled)
      assert_eq(
        enabled.branch.map(b => b.to_string()),
        Some("__mission-control__"),
      )
      assert_eq(enabled.problems, [])

      write_workspace_file(
        ws_dir, "mission-control.toml", "[state_store]\nenabled = true\n\n[workflow_ledger]\nenabled = true\nbranch = \"workflow-ledger\"\n",
      )
      let conflicted : @app.WireStateStoreStatus = @json.from_json(
        app.call(@app.state_store_status.name(), ws.to_json()),
      )
      assert_false(conflicted.enabled)
      assert_eq(conflicted.branch, None)
      assert_true(
        conflicted.problems
        .iter()
        .any(p => p.contains("ConflictingJournalBranchConfig")),
      )
    },
  )
}

///|
async test "ordinary app calls cannot contribute as a worker" {
  with_case(async fn(case) {
    let reason = refusal_of(async fn() {
      ignore(case.app.call(@app.contribute_feedback.name(), {}))
    })
    assert_eq(reason, "Use a permitted feedback tool call.")
  })
}
