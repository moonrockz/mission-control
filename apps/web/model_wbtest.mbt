///|
/// A server in memory. It keeps each call until the test answers it.
priv struct TestApp {
  calls : Array[TestCall]
}

///|
priv struct TestCall {
  route : String
  request : String
  success : (String) -> Unit
  failure : (@proton_client.ClientFailure) -> Unit
}

///|
fn TestApp::client(self : TestApp) -> @proton_client.Client {
  @proton_client.Client(
    invoke=(route, request, success, failure) => {
      self.calls.push({ route, request, success, failure, })
      () => ()
    },
    subscribe=(_, _) => () => (),
  )
}

///|
/// A view with its server. Each message and each call that it causes is complete
/// when a function of the view returns.
priv struct TestView {
  app : TestApp
  mut model : Model
  /// What the model asked of the page, and not of the server.
  page : Array[Effect]
}

///|
fn TestView::TestView(
  surface~ : @app.Surface = Browser,
  instance~ : @app.InstanceName = @app.InstanceName::of_channel(Stable),
  primary_sidebar~ : PrimarySidebar = Shown,
  window~ : WindowSize = Wide,
) -> TestView {
  {
    app: { calls: [], },
    model: Model::Model(surface~, instance~, primary_sidebar~, window~),
    page: [],
  }
}

///|
fn TestView::send(self : TestView, msg : Msg) -> Unit {
  let (model, effects) = step(self.model, msg)
  self.model = model
  for effect in effects {
    match effect {
      Call(call) => call.start(self.app.client(), msg => self.send(msg))
      // The desktop app is also in memory, and the routes have different names.
      ChooseFolder => ask_folder(self.app.client(), msg => self.send(msg))
      effect => self.page.push(effect)
    }
  }
}

///|
/// The oldest call of the command that has no answer.
fn TestView::take(self : TestView, command : String) -> TestCall raise {
  let index = self.app.calls.search_by(call => {
    call.route == @app.wire_name(command)
  })
  guard index is Some(index) else { fail("the view did not call \{command}") }
  self.app.calls.remove(index)
}

///|
fn[T : ToJson] TestView::reply(
  self : TestView,
  command : String,
  value : T,
) -> Unit raise {
  (self.take(command).success)(value.to_json().stringify())
}

///|
/// The server refuses the oldest call of the command, with a text for the user.
fn TestView::refuse(
  self : TestView,
  command : String,
  text : String,
) -> Unit raise {
  (self.take(command).failure)(
    RemoteFailure(code="refused", message=text, detail=None),
  )
}

///|
fn TestView::lose(self : TestView, command : String) -> Unit raise {
  (self.take(command).failure)(
    TransportFailure(
      message="the connection to Mission Control ended before the reply",
    ),
  )
}

///|
/// The names of the calls that have no answer.
fn TestView::waiting(self : TestView) -> Array[String] {
  self.app.calls.map(call => call.route)
}

///|
/// What the view asked of the page since the last look.
fn TestView::take_page(self : TestView) -> Array[Effect] {
  let effects = self.page.copy()
  self.page.clear()
  effects
}

///|
fn id(value : Int32) -> @app.ProjectId raise {
  @app.ProjectId::ProjectId(value)
}

///|
fn project(
  value : Int32,
  path : String,
  folder~ : @app.FolderState = Present,
) -> @app.Project raise {
  {
    id: id(value),
    name: path.split("/").last().unwrap().to_owned(),
    parent: None,
    path,
    folder,
    added: @app.UnixMillis::UnixMillis(0),
    opened: None,
  }
}

///|
fn info(instance~ : String = "stable") -> @app.AppInfo raise {
  {
    instance: @app.InstanceName::InstanceName(instance),
    version: @contracts.Version::Version("0.5.0"),
  }
}

///|
/// A connected view with the projects `research` (1) and `docs` (2). The page did
/// nothing yet and the server has no call to answer.
fn connected_view(surface~ : @app.Surface = Browser) -> TestView raise {
  let view = TestView(surface~)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  view.reply("list_projects", [
    project(1, "/code/research"),
    project(2, "/work/docs"),
  ])
  view.take_page() |> ignore
  view
}

///|
test "a view reads the instance and the projects after each connection" {
  let view = TestView()
  assert_eq(view.model.connection, Connecting)
  view.send(ConnectionChanged(Connecting))
  assert_eq(view.waiting(), [])
  assert_true(view.model.projects is None)
  view.send(ConnectionChanged(Connected))
  assert_eq(view.waiting(), ["app:app_info", "app:list_projects"])
  view.reply("app_info", info(instance="nightly"))
  view.reply("list_projects", [project(1, "/code/research")])
  assert_eq(view.model.info, Some(info(instance="nightly")))
  assert_eq(view.model.projects, Some([project(1, "/code/research")]))
  // The server does not repeat the events that the view missed.
  view.send(ConnectionChanged(Reconnecting))
  assert_eq(view.model.projects, Some([project(1, "/code/research")]))
  assert_eq(view.waiting(), [])
  view.send(ConnectionChanged(Connected))
  assert_eq(view.waiting(), ["app:app_info", "app:list_projects"])
}

///|
test "a view has the name of its instance before it connects, if it is not stable" {
  let nightly = TestView(instance=@app.InstanceName("nightly"))
  assert_eq(nightly.model.other_instance(), Some("nightly"))
  assert_eq(TestView().model.other_instance(), None)
}

///|
test "a new list replaces the list" {
  let view = connected_view()
  view.send(ProjectsListed([project(3, "/code/new")]))
  assert_eq(view.model.projects, Some([project(3, "/code/new")]))
}

///|
test "an open project is in the address, and the server records the time" {
  let view = connected_view()
  view.send(ActionChosen(OpenProject(project(2, "/work/docs"))))
  assert_eq(view.model.open_project(), Some(project(2, "/work/docs")))
  assert_eq(view.take_page(), [PushHash(Some(id(2)))])
  assert_eq(view.take("open_project").request, "2")
  // The browser reports the new address.
  view.send(HashChanged(Some(id(2))))
  view.send(ActionChosen(OpenProject(project(2, "/work/docs"))))
  assert_eq(view.take_page(), [])
  assert_eq(view.waiting(), [])
}

///|
test "the address of the page opens a project" {
  let view = TestView()
  view.send(HashChanged(Some(id(2))))
  assert_true(view.model.open_project() is None)
  view.send(ConnectionChanged(Connected))
  view.reply("app_info", info())
  view.reply("list_projects", [project(2, "/work/docs")])
  assert_eq(view.model.open_project(), Some(project(2, "/work/docs")))
  // The program that gave the link did the record.
  assert_eq(view.waiting(), [])
  // The user goes back in the history of the browser, and forward.
  // The main area then has no button to remove a project.
  view.send(HashChanged(None))
  assert_true(view.model.open is None)
  view.send(HashChanged(Some(id(2))))
  assert_eq(view.waiting(), ["app:open_project"])
  assert_eq(view.take_page(), [KeepFocus])
}

///|
test "a project that is not in the list is no open project and no failure" {
  let view = connected_view()
  view.send(HashChanged(Some(id(99))))
  assert_true(view.model.open_project() is None)
  assert_eq(view.waiting(), [])
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  view.reply("open_project", project(1, "/code/research"))
  view.send(ProjectsListed([project(2, "/work/docs")]))
  assert_true(view.model.open_project() is None)
  assert_eq(view.model.open, Some(id(1)))
  assert_true(view.model.notice is None)
}

///|
test "a project opens with no connection, and nothing is recorded" {
  let view = connected_view()
  view.send(ConnectionChanged(Reconnecting))
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  assert_eq(view.model.open_project(), Some(project(1, "/code/research")))
  assert_eq(view.waiting(), [])
}

///|
test "only a view of the same kind shows the project of a program" {
  let rows : Array[(@app.Surface, @app.ProjectId?)] = [
    (Browser, None),
    (Desktop, Some(id(2))),
  ]
  for row in rows {
    let (surface, expected) = row
    let view = connected_view(surface~)
    view.send(ProjectShown({ project: id(2), surface: Desktop, }))
    assert_eq(view.model.open, expected)
    assert_eq(
      view.take_page(),
      if expected is None {
        []
      } else {
        [PushHash(expected)]
      },
    )
    assert_eq(view.waiting(), [])
  }
}

///|
test "a refused path keeps the text and shows the message of the server" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  assert_eq(view.take_page(), [ShowDialog(AddElement)])
  view.send(PathTyped("/code/reserch"))
  view.send(AddSubmitted)
  assert_eq(view.model.dialog, AddDialog(path="/code/reserch", state=Sending))
  // A second click, or text that the browser sends late, changes nothing.
  view.send(AddSubmitted)
  view.send(PathTyped("/code/r"))
  assert_eq(view.waiting(), ["app:add_project"])
  view.refuse("add_project", "The folder /code/reserch does not exist.")
  assert_eq(
    view.model.dialog,
    AddDialog(
      path="/code/reserch",
      state=Refused("The folder /code/reserch does not exist."),
    ),
  )
  // The button has the focus, if the user sent the path with it.
  assert_eq(view.take_page(), [FocusPath])
  view.send(PathTyped("/code/research"))
  assert_eq(view.model.dialog, AddDialog(path="/code/research", state=Typing))
}

///|
test "a path with no text is not sent" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  view.send(AddSubmitted)
  view.send(PathTyped("  "))
  view.send(AddSubmitted)
  assert_eq(view.waiting(), [])
  assert_eq(view.model.dialog, AddDialog(path="  ", state=Typing))
}

///|
test "a path is not sent with no connection" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/code/new"))
  view.send(ConnectionChanged(Reconnecting))
  view.send(AddSubmitted)
  assert_eq(view.waiting(), [])
  assert_eq(view.model.dialog, AddDialog(path="/code/new", state=Typing))
}

///|
test "an added project opens, and the dialog closes" {
  let view = connected_view()
  let added = project(3, "/code/new")
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/code/new"))
  view.send(AddSubmitted)
  view.take_page() |> ignore
  let reply : @app.AddedProject = { project: added, addition: New, }
  let call = view.take("add_project")
  assert_eq(call.request, "{\"path\":\"/code/new\"}")
  (call.success)(reply.to_json().stringify())
  assert_eq(view.model.dialog, NoDialog)
  // The button that opened the dialog can be gone: the empty page had it.
  assert_eq(view.take_page(), [
    HideDialog(AddElement),
    KeepFocus,
    PushHash(Some(id(3))),
  ])
  // The event with the new list can come after the reply.
  assert_eq(view.model.open_project(), Some(added))
  assert_eq(view.waiting(), ["app:open_project"])
}

///|
test "a path that the list has opens that project" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/work/docs/"))
  view.send(AddSubmitted)
  let reply : @app.AddedProject = {
    project: project(2, "/work/docs", folder=Missing),
    addition: AlreadyListed,
  }
  view.reply("add_project", reply)
  assert_eq(
    view.model.projects,
    Some([
      project(1, "/code/research"),
      project(2, "/work/docs", folder=Missing),
    ]),
  )
  assert_eq(view.model.open, Some(id(2)))
}

///|
test "an answer for a closed dialog changes nothing" {
  let reply : @app.AddedProject = {
    project: project(3, "/code/new"),
    addition: New,
  }
  let answers : Array[(TestView) -> Unit raise] = [
    view => view.reply("add_project", reply),
    view => view.refuse("add_project", "The folder is not there."),
  ]
  for answer in answers {
    let view = connected_view()
    view.send(ActionChosen(AddProject))
    view.send(PathTyped("/code/new"))
    view.send(AddSubmitted)
    view.send(CloseDialog)
    assert_eq(view.model.dialog, NoDialog)
    view.send(ActionChosen(AddProject))
    view.send(PathTyped("/other"))
    let before = view.model
    answer(view)
    assert_eq(view.model, before)
  }
}

///|
test "a lost connection keeps the text of the path" {
  let view = connected_view()
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/code/new"))
  view.send(AddSubmitted)
  view.send(ConnectionChanged(Reconnecting))
  view.lose("add_project")
  guard view.model.dialog is AddDialog(path~, state=Refused(error)) else {
    fail("the dialog is \{@debug.to_string(view.model.dialog)}")
  }
  assert_eq(path, "/code/new")
  assert_true(error.contains("the connection to Mission Control ended"))
}

///|
/// A desktop view that shows the dialog with this text of the user and waits for the
/// folder dialog of the system.
fn browsing_view(text : String) -> TestView raise {
  let view = connected_view(surface=Desktop)
  view.send(ActionChosen(AddProject))
  view.send(PathTyped(text))
  view.take_page() |> ignore
  view.send(BrowseChosen)
  assert_eq(view.waiting(), ["app:choose_folder"])
  assert_eq(view.model.dialog, AddDialog(path=text, state=Browsing))
  view
}

///|
test "a folder that the user selects in a window is the path" {
  let view = browsing_view("/old")
  // The user cannot open a second folder dialog, change the text or send it.
  view.send(BrowseChosen)
  view.send(PathTyped("/other"))
  view.send(AddSubmitted)
  assert_eq(view.waiting(), ["app:choose_folder"])
  let chosen : @app.ChosenFolder = { path: Some("/code/docs"), }
  view.reply("choose_folder", chosen)
  assert_eq(view.model.dialog, AddDialog(path="/code/docs", state=Typing))
  assert_eq(view.take_page(), [FocusPath])
  // The user decides when the server gets the path.
  assert_eq(view.waiting(), [])
  view.send(AddSubmitted)
  assert_eq(view.waiting(), ["app:add_project"])
}

///|
test "a folder dialog that the user cancels keeps the text" {
  let view = browsing_view("/code/rese")
  let cancelled : @app.ChosenFolder = { path: None, }
  view.reply("choose_folder", cancelled)
  assert_eq(view.model.dialog, AddDialog(path="/code/rese", state=Typing))
  assert_eq(view.take_page(), [FocusPath])
}

///|
test "a folder dialog that does not open gives the reason and keeps the text" {
  let view = browsing_view("/code/rese")
  view.refuse("choose_folder", "The window is closed.")
  assert_eq(
    view.model.dialog,
    AddDialog(path="/code/rese", state=Refused("The window is closed.")),
  )
  assert_eq(view.take_page(), [FocusPath])
  // The user can try it again.
  view.send(BrowseChosen)
  assert_eq(view.waiting(), ["app:choose_folder"])
}

///|
test "a folder for a closed dialog changes nothing" {
  let view = browsing_view("")
  view.send(CloseDialog)
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/new"))
  view.take_page() |> ignore
  let chosen : @app.ChosenFolder = { path: Some("/code/docs"), }
  view.reply("choose_folder", chosen)
  assert_eq(view.model.dialog, AddDialog(path="/new", state=Typing))
  assert_eq(view.take_page(), [])
}

///|
test "a browser view does not ask for a folder dialog" {
  let view = connected_view(surface=Browser)
  view.send(ActionChosen(AddProject))
  view.send(BrowseChosen)
  assert_eq(view.waiting(), [])
  assert_eq(view.model.dialog, Dialog::add())
}

///|
test "one dialog is open at a time" {
  let view = connected_view()
  view.send(ActionChosen(StopApp))
  // The dialog is over each control.
  view.send(ActionChosen(AddProject))
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  assert_true(view.model.open is None)
  assert_eq(view.model.dialog, ConfirmStop)
  assert_eq(view.take_page(), [ShowDialog(StopElement)])
  view.send(CloseDialog)
  // The browser also reports the end of the dialog.
  view.send(DialogClosed(StopElement))
  assert_eq(view.model.dialog, NoDialog)
  // The control that had the focus before the dialog can be gone.
  assert_eq(view.take_page(), [HideDialog(StopElement), KeepFocus])
  assert_eq(view.waiting(), [])
}

///|
test "a removed project leaves the list and the address" {
  let view = connected_view()
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  view.reply("open_project", project(1, "/code/research"))
  view.take_page() |> ignore
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  assert_eq(view.model.open, Some(id(1)))
  let call = view.take("remove_project")
  assert_eq(call.request, "1")
  (call.success)(project(1, "/code/research").to_json().stringify())
  assert_eq(view.model.projects, Some([project(2, "/work/docs")]))
  assert_true(view.model.open is None)
  assert_eq(view.take_page(), [ReplaceHash(None), KeepFocus])
}

///|
test "the focus stays in the page when a control of the list goes away" {
  let view = connected_view()
  let both = view.model.projects.unwrap()
  // The time of a project changed, or a program added one.
  view.send(ProjectsListed(both))
  view.send(
    ProjectsListed(ReadOnlyArray::from_array([..both, project(3, "/code/new")])),
  )
  assert_eq(view.take_page(), [])
  view.send(ProjectsListed(both))
  assert_eq(view.take_page(), [KeepFocus])
  view.send(ProjectsListed([]))
  assert_eq(view.take_page(), [KeepFocus])
  // The empty page had a button.
  view.send(ProjectsListed([]))
  assert_eq(view.take_page(), [])
  view.send(ProjectsListed(both))
  assert_eq(view.take_page(), [KeepFocus])
}

///|
test "the focus stays in the page when a different project opens" {
  // Each project has its own button that removes it.
  let shown = connected_view()
  let address = connected_view()
  for view in [shown, address] {
    view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
    assert_eq(view.take_page(), [PushHash(Some(id(1)))])
  }
  shown.send(ProjectShown({ project: id(2), surface: Browser, }))
  assert_eq(shown.take_page(), [PushHash(Some(id(2))), KeepFocus])
  address.send(HashChanged(Some(id(2))))
  assert_eq(address.take_page(), [KeepFocus])
}

///|
test "the focus stays in the page when the rows have a new order" {
  let view = connected_view()
  let research = project(1, "/code/research")
  let docs = project(2, "/work/docs")
  view.send(ProjectsListed([docs, research]))
  assert_eq(view.take_page(), [KeepFocus])
  view.send(ProjectsListed([docs, research, project(3, "/code/new")]))
  assert_eq(view.take_page(), [])
}

///|
test "a second request to remove a project shows no failure" {
  let view = connected_view()
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  view.reply("remove_project", project(1, "/code/research"))
  view.refuse("remove_project", "No project has the ID 1.")
  assert_true(view.model.notice is None)
}

///|
test "a refused call shows the message of the server until the user closes it" {
  let view = connected_view()
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  view.refuse("remove_project", "The project list is not saved.")
  assert_eq(view.model.notice, Some("The project list is not saved."))
  assert_eq(view.model.projects.unwrap().length(), 2)
  view.send(NoticeDismissed)
  assert_true(view.model.notice is None)
  assert_eq(view.take_page(), [KeepFocus])
  view.send(ActionChosen(OpenProject(project(1, "/code/research"))))
  view.refuse("open_project", "The project list is not saved.")
  assert_eq(view.model.notice, Some("The project list is not saved."))
  // A dialog can give the focus back to the button that closes the message.
  view.send(ActionChosen(StopApp))
  view.send(CloseDialog)
  assert_true(view.model.notice is Some(_))
  // The next command of the user starts with no old message.
  view.take_page() |> ignore
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  assert_true(view.model.notice is None)
  assert_eq(view.take_page(), [KeepFocus])
}

///|
test "the next stop or the next project starts with no old message" {
  let view = connected_view()
  view.send(CallFailed(RemoteFailure(code="x", message="Old", detail=None)))
  view.send(ActionChosen(StopApp))
  view.send(StopConfirmed)
  assert_true(view.model.notice is None)
  view.refuse("stop_app", "Not now.")
  view.send(ActionChosen(AddProject))
  view.send(PathTyped("/code/new"))
  view.send(AddSubmitted)
  let reply : @app.AddedProject = {
    project: project(3, "/code/new"),
    addition: New,
  }
  view.reply("add_project", reply)
  assert_true(view.model.notice is None)
}

///|
test "a call that a lost connection ends shows no message" {
  // The status bar shows the loss.
  let view = connected_view()
  view.send(ActionChosen(RemoveProject(project(1, "/code/research"))))
  view.send(ConnectionChanged(Reconnecting))
  view.lose("remove_project")
  assert_true(view.model.notice is None)
}

///|
test "a confirmed stop stops Mission Control" {
  let view = connected_view()
  // Only the dialog can confirm.
  view.send(StopConfirmed)
  assert_eq(view.waiting(), [])
  view.send(ActionChosen(StopApp))
  view.send(StopConfirmed)
  assert_eq(view.model.dialog, NoDialog)
  assert_eq(view.waiting(), ["app:stop_app"])
  view.take_page() |> ignore
  view.reply("stop_app", @app.Stopping::{ })
  assert_eq(view.model.connection, Stopped)
  assert_eq(view.take_page(), [EndConnection, KeepFocus])
  // The event comes also.
  view.send(AppStopping)
  assert_eq(view.take_page(), [])
}

///|
test "a stop is not sent with no connection" {
  let view = connected_view()
  view.send(ActionChosen(StopApp))
  view.send(ConnectionChanged(Reconnecting))
  view.send(StopConfirmed)
  assert_eq(view.waiting(), [])
  assert_eq(view.model.dialog, ConfirmStop)
}

///|
test "the stop of the server is not a failure of the stop call" {
  let view = connected_view()
  view.send(ActionChosen(StopApp))
  view.send(StopConfirmed)
  view.send(AppStopping)
  assert_eq(view.model.connection, Stopped)
  view.lose("stop_app")
  assert_true(view.model.notice is None)
}

///|
test "a refused stop shows the message" {
  let view = connected_view()
  view.send(ActionChosen(StopApp))
  view.send(StopConfirmed)
  view.refuse("stop_app", "Not now.")
  assert_eq(view.model.connection, Connected)
  assert_eq(view.model.notice, Some("Not now."))
}

///|
test "a view that ended closes its dialog and does not change" {
  // Only the connection knows of a restart, and it ended before it told the view.
  let closed : Array[Effect] = [HideDialog(AddElement), KeepFocus]
  let ends : Array[(Msg, ConnectionState, Array[Effect])] = [
    (AppStopping, Stopped, [EndConnection, ..closed]),
    (ConnectionChanged(Stopped), Stopped, closed),
    (ConnectionChanged(Restarted), Restarted, closed),
  ]
  for row in ends {
    let (msg, state, effects) = row
    let view = connected_view()
    view.send(ActionChosen(AddProject))
    view.take_page() |> ignore
    view.send(msg)
    assert_eq(view.model.connection, state)
    assert_eq(view.model.dialog, NoDialog)
    assert_eq(view.take_page(), effects)
    let ended = view.model
    view.send(ConnectionChanged(Reconnecting))
    view.send(ConnectionChanged(Connected))
    view.send(ActionChosen(StopApp))
    view.send(AppStopping)
    assert_eq(view.model, ended)
    assert_eq(view.take_page(), [])
    assert_eq(view.waiting(), [])
  }
}

///|
test "a page that cannot connect shows the reason" {
  let view = TestView()
  view.send(ConnectionFailed("the URL is not correct"))
  assert_eq(view.model.notice, Some("the URL is not correct"))
}

///|
test "data that the view does not know gives a message and keeps the list" {
  let view = connected_view()
  view.send(ConnectionChanged(Connected))
  view.reply("list_projects", "no list")
  assert_eq(view.model.projects.unwrap().length(), 2)
  assert_true(
    view.model.notice is Some(text) &&
    text.has_prefix("Mission Control sent data"),
  )
}

///|
test "the user hides and shows the primary sidebar, and the browser keeps it" {
  let view = TestView()
  assert_eq(view.model.primary_sidebar, Shown)
  for state in [PrimarySidebar::Hidden, Shown] {
    view.send(ActionChosen(SetPrimarySidebar(state)))
    assert_eq(view.model.primary_sidebar, state)
    assert_eq(view.take_page(), [
      StorePrimarySidebar(state),
      FocusPrimarySidebarControl(state),
    ])
    // A second click before the page changes.
    view.send(ActionChosen(SetPrimarySidebar(state)))
    assert_eq(view.model.primary_sidebar, state)
    assert_eq(view.take_page(), [])
  }
  assert_eq(view.waiting(), [])
}

///|
test "a view starts with the state that the browser kept" {
  assert_eq(
    TestView(primary_sidebar=Hidden).model.primary_sidebar,
    PrimarySidebar::Hidden,
  )
}

///|
test "a small window keeps the state of the primary sidebar for a wide one" {
  let view = TestView(primary_sidebar=Hidden)
  view.send(WindowResized(Small))
  // The page can be older than the window.
  view.send(ActionChosen(SetPrimarySidebar(Shown)))
  assert_eq(view.model.primary_sidebar, PrimarySidebar::Hidden)
  assert_eq(view.take_page(), [])
  view.send(WindowResized(Wide))
  assert_eq(view.model.primary_sidebar, PrimarySidebar::Hidden)
  view.send(ActionChosen(SetPrimarySidebar(Shown)))
  assert_eq(view.model.primary_sidebar, PrimarySidebar::Shown)
}

///|
test "the text of the browser for the primary sidebar" {
  for state in [PrimarySidebar::Shown, Hidden] {
    assert_eq(PrimarySidebar::of_stored(state.stored()), state)
  }
  assert_eq(PrimarySidebar::of_stored("hidden"), Hidden)
  for text in ["", "shown", "Hidden", " hidden", "hidden ", "true", "{}"] {
    assert_eq(PrimarySidebar::of_stored(text), Shown)
  }
}

///|
test "the project of an address" {
  assert_eq(project_of_hash("#/projects/3"), Some(id(3)))
  assert_eq(project_of_hash("#/projects/2147483647"), Some(id(2147483647)))
  for
    text in [
      "", "#", "#/", "#/x", "#/projects", "#/projects/", "#/projects/0", "#/projects/-1",
      "#/projects/+3", "#/projects/03", "#/projects/3/x", "#/projects/3 ", "#/projects/2147483648",
      "#/projects/99999999999999999999", "/projects/3",
    ] {
    assert_eq(project_of_hash(text), None)
  }
  assert_eq(hash_of_project(Some(id(3))), "#/projects/3")
  assert_eq(project_of_hash(hash_of_project(None)), None)
}
