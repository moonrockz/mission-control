///|
fn parse_workflow_list(args : ArrayView[String]) -> Request raise UsageError {
  let (project, request) = parse_single_argument(args)
  WorkflowList(project, request)
}

///|
fn parse_workflow_show(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut name : String? = None
  let mut project : String? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if name is None => name = Some(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard name is Some(name) else { raise MissingArgument("NAME") }
  WorkflowShow({ name, project, instance: { instance, format, }, })
}

///|
fn parse_workflow_validate(
  args : ArrayView[String],
) -> Request raise UsageError {
  let (project, request) = parse_single_argument(args)
  WorkflowValidate(project, request)
}

///|
fn parse_workflow_effective(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut preset : String? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--preset" => preset = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  WorkflowEffective({ project, preset, instance: { instance, format, }, })
}
