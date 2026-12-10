///|
/// Parses the options of a `project` or `workspace` command, and its argument if there is
/// one.
fn parse_single_argument(
  args : ArrayView[String],
) -> (String?, InstanceRequest) raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut argument = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if argument is None => argument = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  (argument, { instance, format, })
}

///|
fn parse_project_title(
  option : String,
  value : String,
) -> @app.ProjectTitle raise UsageError {
  @app.ProjectTitle(value) catch {
    InvalidProjectTitle(rule~, ..) =>
      raise InvalidValue(
        option,
        value,
        match rule {
          Empty => "a title must not be empty"
          Padding => "a title must not have leading or trailing spaces"
          TooLong => "a title must be at most 120 characters"
          ControlCharacter => "a title must be a single line"
        },
      )
  }
}

///|
fn parse_project_caption(
  option : String,
  value : String,
) -> @app.ProjectCaption raise UsageError {
  @app.ProjectCaption(value) catch {
    InvalidProjectCaption(rule~, ..) =>
      raise InvalidValue(
        option,
        value,
        match rule {
          Empty => "a caption must not be empty"
          Padding => "a caption must not have leading or trailing spaces"
          TooLong => "a caption must be at most 240 characters"
          ControlCharacter => "a caption must be a single line"
        },
      )
  }
}

///|
fn parse_project_add(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut folder = None
  let mut title = None
  let mut caption = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--title" => title = Some(parse_project_title(arg, r.value(arg, inline)))
      "--caption" =>
        caption = Some(parse_project_caption(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if folder is None => folder = Some(TargetPath(arg))
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard folder is Some(folder) else { raise MissingArgument("FOLDER") }
  ProjectAdd({ folder, title, caption, instance: { instance, format, }, })
}

///|
fn parse_project_remove(args : ArrayView[String]) -> Request raise UsageError {
  match parse_single_argument(args) {
    (Some(project), request) => ProjectRemove(project, request)
    (None, _) => raise MissingArgument("PROJECT")
  }
}

///|
fn parse_project_show(args : ArrayView[String]) -> Request raise UsageError {
  let (project, request) = parse_single_argument(args)
  ProjectShow(project, request)
}

///|
fn parse_workspace_list(args : ArrayView[String]) -> Request raise UsageError {
  let (project, request) = parse_single_argument(args)
  WorkspaceList(project, request)
}

///|
fn parse_workspace_show(args : ArrayView[String]) -> Request raise UsageError {
  let (workspace, request) = parse_single_argument(args)
  WorkspaceShow(workspace, request)
}

///|
fn parse_workspace_sources(
  args : ArrayView[String],
) -> Request raise UsageError {
  let (workspace, request) = parse_single_argument(args)
  WorkspaceSources(workspace, request)
}

///|
fn parse_run_list(args : ArrayView[String]) -> Request raise UsageError {
  let (project, request) = parse_single_argument(args)
  RunList(project, request)
}

///|
fn parse_product_list(args : ArrayView[String]) -> Request raise UsageError {
  let (project, request) = parse_single_argument(args)
  ProductList(project, request)
}
