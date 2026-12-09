///|
fn name(text : String) -> @app.InstanceName {
  @app.InstanceName::InstanceName(text) catch {
    _ => abort("not an instance name: \{text}")
  }
}

///|
fn folder(text : String) -> @core.FolderPath {
  @core.FolderPath::FolderPath(text, Windows) catch {
    _ => abort("not a folder path: \{text}")
  }
}

///|
fn argument_error(args : Array[String]) -> @desktop.ArgumentError? {
  try {
    ignore(@desktop.DesktopCommand::parse(args, Windows))
    None
  } catch {
    error => Some(error)
  }
}

///|
test "the app opens a window" {
  let dev = Some(name("dev"))
  let path = Some(folder("C:\\a b"))
  let cases : Array[(Array[String], @app.InstanceName?, @core.FolderPath?)] = [
    ([], None, None),
    (["--instance", "dev"], dev, None),
    (["--folder", "C:\\a b"], None, path),
    (["--instance", "dev", "--folder", "C:\\a b"], dev, path),
    (["--folder", "C:\\a b", "--instance", "dev"], dev, path),
  ]
  for case in cases {
    let (args, instance, folder) = case
    assert_eq(
      @desktop.DesktopCommand::parse(args, Windows),
      OpenWindow(instance~, folder~),
    )
  }
}

///|
test "the app runs the server of an instance" {
  assert_eq(
    @desktop.DesktopCommand::parse(["serve", "--instance", "dev"], Windows),
    Serve(name("dev")),
  )
  assert_eq(
    @desktop.DesktopCommand::parse(["__analysis-worker"], Windows),
    AnalysisWorker,
  )
  assert_eq(
    argument_error(["__analysis-worker", "--instance", "dev"]),
    Some(UnknownArgument("--instance")),
  )
}

///|
test "the platform gives the rules of a folder" {
  let path = @core.FolderPath::FolderPath("/code/docs", Linux)
  assert_eq(
    @desktop.DesktopCommand::parse(["--folder", "/code/docs"], Linux),
    OpenWindow(instance=None, folder=Some(path)),
  )
}

///|
test "the app refuses wrong arguments" {
  let cases : Array[(Array[String], @desktop.ArgumentError)] = [
    (["--port", "1"], UnknownArgument("--port")),
    (["C:\\code"], UnknownArgument("C:\\code")),
    (["--instance", "dev", "serve"], UnknownArgument("serve")),
    (["--instance"], MissingValue(Instance)),
    (["--instance", "dev", "--folder"], MissingValue(Folder)),
    (["--instance", "--folder", "C:\\a"], MissingValue(Instance)),
    (["--instance", "dev", "--instance", "dev"], RepeatedOption(Instance)),
    (["--folder", "C:\\a", "--folder", "C:\\b"], RepeatedOption(Folder)),
    (
      ["--instance", "../x"],
      WrongInstance(InvalidInstanceName(text="../x", rule=FirstCharacter)),
    ),
    (["--folder", "docs"], WrongFolder(RelativePath("docs"))),
    (["--folder", ""], WrongFolder(EmptyPath)),
    (["serve"], MissingInstance),
    (
      ["serve", "--instance", "dev", "--folder", "C:\\a"],
      UnknownArgument("--folder"),
    ),
    (
      ["serve", "--instance", "Dev"],
      WrongInstance(InvalidInstanceName(text="Dev", rule=FirstCharacter)),
    ),
  ]
  for case in cases {
    let (args, error) = case
    assert_eq(argument_error(args), Some(error))
  }
}

///|
test "the arguments of a command give the command" {
  let commands : Array[@desktop.DesktopCommand] = [
    AnalysisWorker,
    Serve(name("review-42")),
    OpenWindow(instance=None, folder=None),
    OpenWindow(instance=Some(name("dev")), folder=Some(folder("C:\\a b"))),
  ]
  for command in commands {
    assert_eq(
      @desktop.DesktopCommand::parse(command.to_arguments(), Windows),
      command,
    )
  }
}

///|
test "a message names the argument that is wrong" {
  let cases = [
    (["--port", "1"], "--port"),
    (["--instance"], "--instance"),
    (["--folder", "C:\\a", "--folder", "C:\\b"], "--folder"),
    (["--instance", "../x"], "../x"),
    (["--folder", "docs"], "docs"),
    (["--folder", ""], "--folder"),
    (["serve"], "--instance"),
  ]
  for case in cases {
    let (args, text) = case
    let message = argument_error(args).unwrap().message()
    assert_true(message.contains(text), msg=message)
  }
}
