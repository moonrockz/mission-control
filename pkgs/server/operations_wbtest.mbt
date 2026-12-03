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
  stops : Ref[Int32]
}

///|
fn millis(value : Int64) -> @app.UnixMillis raise {
  @app.UnixMillis::UnixMillis(value)
}

///|
/// Runs a test with a new app. Its clock gives 1000, 1001, 1002 and so on.
async fn with_case(run : async (Case) -> Unit) -> Unit {
  with_folder("mc-app-", async fn(folder) {
    let platform = test_platform()
    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(platform, home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let events : Array[(String, Json)] = []
    let stops = Ref(0)
    let mut time = 999L
    let app = App(
      instance,
      @contracts.Version::Version("1.2.3"),
      @core.ProjectList::empty(),
      publish=(name, payload) => events.push((name, payload)),
      stop=() => stops.val += 1,
      now=() => {
        time += 1L
        millis(time) catch {
          _ => abort("not a time")
        }
      },
    )
    run({ app, folder, file: instance.projects(), events, stops, })
  })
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
  self.call(@app.add_project, { path, })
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
    let added = case.add(docs + "/../docs/")
    let project : @app.Project = {
      id: @app.ProjectId::ProjectId(1),
      name: "docs",
      parent: None,
      path: docs,
      folder: Present,
      added: millis(1000L),
      opened: None,
    }
    assert_eq(added, { project, addition: New, })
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
    assert_eq(again, { project: first.project, addition: AlreadyListed, })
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
    // A new project does not get the ID of the removed one.
    assert_eq(case.add(docs).project.id.to_int(), 2)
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
async test "an unknown project is a refusal" {
  with_case(async fn(case) {
    case.add(case.make("docs")) |> ignore
    case.events.clear()
    let id = @app.ProjectId::ProjectId(9)
    let text = "No project has the ID 9."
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
    assert_eq(
      bad_request_of(case, "open_project", 0),
      "the project ID 0 is less than 1",
    )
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
    assert_eq(
      projects.map(project => project.id.to_int()),
      Array::makei(20, i => i + 1),
    )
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
    assert_eq(case.add(docs).project.id.to_int(), 1)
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
      "projects.json",
    ])
  })
}

///|
async test "on Windows a cancelled call completes a write that started" {
  guard @async.platform is Windows else { return }
  with_case(async fn(case) {
    let docs = case.make("docs")
    // The write cannot end while a folder is at the path of the file.
    @fs.mkdir(case.file)
    @async.with_task_group(async fn(group) {
      let call = group.spawn(
        async fn() { case.add(docs) |> ignore },
        allow_failure=true,
      )
      while !@fs.exists(case.file + ".new-1") {
        @async.sleep(1)
      }
      call.cancel()
      @async.sleep(50)
      @fs.rmdir(case.file)
    })
    let projects = case.list()
    assert_eq(projects.map(project => project.path), [docs])
    assert_eq(case.saved().describe(_ => Present), projects)
    assert_eq(case.events, [("projects_changed", ToJson::to_json(projects))])
  })
}
