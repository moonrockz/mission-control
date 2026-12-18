///|
#derive(Eq, Debug)
pub(all) struct PlanningCreateGitHubRequest {
  milestone : String
  repository : String
  title : String?
  description : String?
  due : String?
  confirm : String?
  project : String?
  instance : InstanceRequest
}

///|
pub extend PlanningCreateGitHubRequest with Eq::{equal, not_equal}

///|
pub extend PlanningCreateGitHubRequest with @debug.Debug::{to_repr}

///|
fn parse_planning_create_github(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project = None
  let mut instance = None
  let mut milestone = None
  let mut repository = None
  let mut title = None
  let mut description = None
  let mut due = None
  let mut confirm = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--repo" => repository = Some(r.value(arg, inline))
      "--title" => title = Some(r.value(arg, inline))
      "--description" => description = Some(r.value(arg, inline))
      "--due" => due = Some(r.value(arg, inline))
      "--confirm" => confirm = Some(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if milestone is None => milestone = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard milestone is Some(milestone) else { raise MissingArgument("MILESTONE") }
  guard repository is Some(repository) else {
    raise MissingArgument("--repo OWNER/NAME")
  }
  PlanningCreateGitHub({
    milestone,
    repository,
    title,
    description,
    due,
    confirm,
    project,
    instance: { instance, format: Text, },
  })
}
