///|
/// Parses the options of a `project` command, and its argument if there is one.
fn parse_project(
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
fn parse_project_add(args : ArrayView[String]) -> Request raise UsageError {
  match parse_project(args) {
    (Some(folder), request) => ProjectAdd(TargetPath(folder), request)
    (None, _) => raise MissingArgument("FOLDER")
  }
}

///|
fn parse_project_remove(args : ArrayView[String]) -> Request raise UsageError {
  match parse_project(args) {
    (Some(project), request) => ProjectRemove(project, request)
    (None, _) => raise MissingArgument("PROJECT")
  }
}

///|
fn parse_project_show(args : ArrayView[String]) -> Request raise UsageError {
  let (project, request) = parse_project(args)
  ProjectShow(project, request)
}
