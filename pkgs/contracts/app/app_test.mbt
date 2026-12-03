///|
/// The rule that a text breaks, or `None` for a valid instance name.
fn broken_rule(text : String) -> @app.InstanceNameRule? {
  try @app.InstanceName::InstanceName(text) catch {
    InvalidInstanceName(text=refused, rule~) => {
      guard refused == text else { abort("the error names \{refused}") }
      Some(rule)
    }
  } noraise {
    _ => None
  }
}

///|
/// Checks the exact JSON text of a value, and that the text gives the value
/// again, as it does when the server writes it and the UI reads it.
fn[T : Eq + Debug + ToJson + @json.FromJson] assert_json(
  value : T,
  text : String,
) -> Unit raise {
  assert_eq(@json.to_json(value).stringify(), text)
  let read : T = @json.from_json(@json.parse(text))
  assert_eq(read, value)
}

///|
/// True when the JSON text is not a value of the type.
fn[T : @json.FromJson] refuses(
  text : String,
  _type_of : (T) -> Unit,
) -> Bool raise {
  let json = @json.parse(text)
  try {
    let _ : T = @json.from_json(json)
  } catch {
    _ => true
  } noraise {
    _ => false
  }
}

///|
fn research() -> @app.Project raise {
  {
    id: @app.ProjectId::ProjectId(1),
    name: "research",
    parent: None,
    path: "/code/research",
    folder: Present,
    added: @app.UnixMillis::UnixMillis(1764720000000L),
    opened: None,
  }
}

///|
/// A project with each optional field.
fn docs() -> @app.Project raise {
  {
    id: @app.ProjectId::ProjectId(2),
    name: "docs",
    parent: Some("work"),
    path: "/work/docs",
    folder: Missing,
    added: @app.UnixMillis::UnixMillis(0L),
    opened: Some(@app.UnixMillis::UnixMillis(1764720000001L)),
  }
}

///|
let research_json : String =
  #|{"id":1,"name":"research","path":"/code/research","folder":"present","added":"1764720000000"}

///|
let docs_json : String =
  #|{"id":2,"name":"docs","parent":"work","path":"/work/docs","folder":"missing","added":"0","opened":"1764720000001"}

///|
test "instance name rules" {
  for good in ["a", "z9", "a-", "review-42", "a".repeat(32)] {
    assert_eq(@app.InstanceName::InstanceName(good).to_string(), good)
  }
  for text in ["", "a".repeat(33)] {
    assert_eq(broken_rule(text), Some(Length), msg=text)
  }
  for text in ["4a", "-a", "Stable", "../stable", "é", "{a"] {
    assert_eq(broken_rule(text), Some(FirstCharacter), msg=text)
  }
  for text in ["a_b", "aB", "a b", "a/b", "a.b", "aé", "a{", "a:"] {
    assert_eq(broken_rule(text), Some(Characters), msg=text)
  }
}

///|
test "the length of an instance name is a number of characters" {
  // 20 characters, 40 UTF-16 code units.
  assert_eq(broken_rule("😀".repeat(20)), Some(FirstCharacter))
}

///|
test "instance names that are always valid" {
  for
    item in [
      (@contracts.Channel::Stable, "stable"),
      (Insiders, "insiders"),
      (Nightly, "nightly"),
    ] {
    let (channel, text) = item
    let name = @app.InstanceName::of_channel(channel)
    assert_eq(name.to_string(), text)
    assert_eq(@app.InstanceName::InstanceName(text), name)
  }
  assert_eq(@app.InstanceName::InstanceName("dev"), @app.InstanceName::dev())
}

///|
test "the command that opens a view names each instance that is not stable" {
  let stable = @app.InstanceName("stable")
  let other = @app.InstanceName("review-42")
  inspect(
    @app.Surface::Browser.open_command(stable),
    content="mission-control web",
  )
  inspect(
    @app.Surface::Desktop.open_command(stable),
    content="mission-control desktop",
  )
  inspect(
    @app.Surface::Browser.open_command(other),
    content="mission-control web --instance review-42",
  )
  inspect(
    @app.Surface::Desktop.open_command(other),
    content="mission-control desktop --instance review-42",
  )
}

///|
test "project IDs start at 1" {
  assert_eq(@app.ProjectId::ProjectId(1).to_int(), 1)
  assert_eq(@app.ProjectId::ProjectId(2147483647).to_int(), 2147483647)
  for value in [0, -1] {
    let refused = try @app.ProjectId::ProjectId(value) catch {
      error => Some(error)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(BelowOne(value)))
  }
}

///|
test "times start at 0" {
  assert_eq(@app.UnixMillis::UnixMillis(0L).to_int64(), 0L)
  let refused = try @app.UnixMillis::UnixMillis(-1L) catch {
    error => Some(error)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(BelowZero(-1L)))
}

///|
test "JSON of values with rules" {
  assert_json(@app.InstanceName::InstanceName("review-42"), "\"review-42\"")
  assert_json(@app.ProjectId::ProjectId(3), "3")
  // A JSON number cannot hold each time without a change, so a time is a text.
  assert_json(
    @app.UnixMillis::UnixMillis(9223372036854775807L),
    "\"9223372036854775807\"",
  )
  for text in ["\"../x\"", "\"\"", "1", "null"] {
    assert_true(refuses(text, (_ : @app.InstanceName) => ()), msg=text)
  }
  for text in ["0", "-1", "1.5", "2147483648", "\"1\""] {
    assert_true(refuses(text, (_ : @app.ProjectId) => ()), msg=text)
  }
  for text in ["\"-1\"", "\"x\"", "0"] {
    assert_true(refuses(text, (_ : @app.UnixMillis) => ()), msg=text)
  }
}

///|
test "the JSON error names the place, the input and the rule" {
  let json = @json.parse("{\"instance\":\"../x\",\"version\":\"1.2.3\"}")
  let message = try {
    let _ : @app.AppInfo = @json.from_json(json)
  } catch {
    @json.JsonDecodeError((path, message)) => "\{path}: \{message}"
  } noraise {
    _ => "no error"
  }
  inspect(
    message,
    content="/instance: the instance name \"../x\" does not start with a lower-case letter",
  )
}

///|
test "JSON of fixed sets of cases" {
  assert_json(@app.Surface::Browser, "\"browser\"")
  assert_json(@app.Surface::Desktop, "\"desktop\"")
  assert_json(@app.FolderState::Present, "\"present\"")
  assert_json(@app.FolderState::Missing, "\"missing\"")
  assert_json(@app.Addition::New, "\"new\"")
  assert_json(@app.Addition::AlreadyListed, "\"already_listed\"")
  assert_json(@app.InstanceNameRule::Length, "\"length\"")
  assert_json(@app.InstanceNameRule::FirstCharacter, "\"first_character\"")
  assert_json(@app.InstanceNameRule::Characters, "\"characters\"")
  for text in ["\"Desktop\"", "\"phone\"", "0"] {
    assert_true(refuses(text, (_ : @app.Surface) => ()), msg=text)
  }
}

///|
test "JSON of each request, reply and payload" {
  assert_json(@proton_contract.EmptyRequest::{ }, "{}")
  assert_json(
    @app.AppInfo::{
      instance: @app.InstanceName::of_channel(Nightly),
      version: @contracts.Version::Version("1.20.3"),
    },
    "{\"instance\":\"nightly\",\"version\":\"1.20.3\"}",
  )
  assert_json(
    @app.AddProject::{ path: "../a b&c#é", },
    "{\"path\":\"../a b&c#é\"}",
  )
  assert_json(research(), research_json)
  assert_json(docs(), docs_json)
  assert_json([research(), docs()], "[\{research_json},\{docs_json}]")
  assert_json(
    @app.AddedProject::{ project: research(), addition: AlreadyListed, },
    "{\"project\":\{research_json},\"addition\":\"already_listed\"}",
  )
  assert_json(
    @app.ShownProject::{
      project: @app.ProjectId::ProjectId(2),
      surface: Desktop,
    },
    "{\"project\":2,\"surface\":\"desktop\"}",
  )
  assert_json(@app.Stopping::{ }, "{}")
  assert_json(
    @app.ChosenFolder::{ path: Some("/code"), },
    "{\"path\":\"/code\"}",
  )
  assert_json(@app.ChosenFolder::{ path: None, }, "{}")
}

///|
test "JSON of errors" {
  assert_json(
    @app.InstanceNameError::InvalidInstanceName(text="4a", rule=FirstCharacter),
    "[\"InvalidInstanceName\",{\"text\":\"4a\",\"rule\":\"first_character\"}]",
  )
  assert_json(@app.ProjectIdError::BelowOne(0), "[\"BelowOne\",0]")
  assert_json(@app.UnixMillisError::BelowZero(-1L), "[\"BelowZero\",\"-1\"]")
}

///|
test "an optional field can be null" {
  let chosen : @app.ChosenFolder = @json.from_json(
    @json.parse("{\"path\":null}"),
  )
  assert_eq(chosen, { path: None, })
  let project : @app.Project = @json.from_json(
    @json.parse(
      (
        #|{"id":1,"name":"research","parent":null,"path":"/code/research","folder":"present","added":"1764720000000","opened":null}
      ),
    ),
  )
  assert_eq(project, research())
}

///|
test "a field that is not optional must have a value" {
  for
    text in [
      "{\"name\":\"a\",\"path\":\"/a\",\"folder\":\"present\",\"added\":\"0\"}",
      "{\"id\":null,\"name\":\"a\",\"path\":\"/a\",\"folder\":\"present\",\"added\":\"0\"}",
      "{\"id\":0,\"name\":\"a\",\"path\":\"/a\",\"folder\":\"present\",\"added\":\"0\"}",
      "{\"id\":1,\"name\":\"a\",\"path\":\"/a\",\"folder\":\"present\",\"added\":\"0\",\"opened\":\"-1\"}",
      "[]",
    ] {
    assert_true(refuses(text, (_ : @app.Project) => ()), msg=text)
  }
  assert_true(refuses("[]", (_ : @app.ChosenFolder) => ()))
  assert_true(refuses("{}", (_ : @app.AddProject) => ()))
}

///|
test "names of the commands and events" {
  assert_eq(@app.server_commands.iter().collect(), [
    "app_info", "list_projects", "add_project", "open_project", "remove_project",
    "show_project", "stop_app",
  ])
  assert_eq(@app.app_info.name(), "app_info")
  assert_eq(@app.list_projects.name(), "list_projects")
  assert_eq(@app.add_project.name(), "add_project")
  assert_eq(@app.open_project.name(), "open_project")
  assert_eq(@app.remove_project.name(), "remove_project")
  assert_eq(@app.show_project.name(), "show_project")
  assert_eq(@app.stop_app.name(), "stop_app")
  assert_eq(@app.choose_folder.name(), "choose_folder")
  assert_eq(@app.projects_changed.name(), "projects_changed")
  assert_eq(@app.project_shown.name(), "project_shown")
  assert_eq(@app.app_stopping.name(), "app_stopping")
}

///|
test "the wire name is the name that Proton uses" {
  assert_eq(@app.wire_name("add_project"), "app:add_project")
  assert_eq(
    @app.wire_name(@app.add_project.name()),
    @app.add_project.contract_route().operation_name(),
  )
  assert_eq(
    @app.wire_name(@app.projects_changed.name()),
    @app.projects_changed.contract_route().operation_name(),
  )
}
