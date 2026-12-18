///|
/// Request for `mission-control planning list [<project>]`.
#derive(Eq, Debug)
pub(all) struct PlanningListRequest {
  project : String?
  /// The name or the path of one roadmap.
  roadmap : String?
  /// A built-in or a declared type.
  type_name : String?
  /// The scope of the ledger that gives the work and the results.
  scope : @app.WireReportScope
  instance : InstanceRequest
}

///|
pub extend PlanningListRequest with Eq::{not_equal, equal}

///|
pub extend PlanningListRequest with @debug.Debug::{to_repr}

///|
fn parse_planning_list(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project = None
  let mut roadmap = None
  let mut type_name = None
  let mut scope : @app.WireReportScope = Private
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--roadmap" => roadmap = Some(r.value(arg, inline))
      "--type" => type_name = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  PlanningList({
    project,
    roadmap,
    type_name,
    scope,
    instance: { instance, format, },
  })
}

///|
/// Request for `mission-control planning map` or `planning unmap`.
#derive(Eq, Debug)
pub(all) struct PlanningMapRequest {
  /// Identifier or document name of the milestone.
  milestone : String
  /// Addresses to add (for `map`) or remove (for `unmap`).
  addresses : ReadOnlyArray[String]
  /// Optional project selector.
  project : String?
  /// Fingerprint from an earlier preview; when present, writes the change.
  expected_fingerprint : String?
  /// True for `planning unmap`, false for `planning map`.
  remove : Bool
  instance : InstanceRequest
}

///|
pub extend PlanningMapRequest with Eq::{not_equal, equal}

///|
pub extend PlanningMapRequest with @debug.Debug::{to_repr}

///|
fn parse_planning_map(
  args : ArrayView[String],
  remove~ : Bool,
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let positional : Array[String] = []
  let mut project = None
  let mut expected_fingerprint = None
  let mut instance = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--expected-fingerprint" =>
        expected_fingerprint = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => positional.push(arg)
    }
  }
  guard positional is [milestone, .. rest] else {
    raise MissingArgument("MILESTONE")
  }
  guard !rest.is_empty() else { raise MissingArgument("ADDRESS") }
  let req : PlanningMapRequest = {
    milestone,
    addresses: ReadOnlyArray::from_array(rest.to_owned()),
    project,
    expected_fingerprint,
    remove,
    instance: { instance, format: Text, },
  }
  if remove {
    PlanningUnmap(req)
  } else {
    PlanningMap(req)
  }
}

///|
/// Request for `mission-control planning counterparts [<project>] [--from <place>]`.
#derive(Eq, Debug)
pub(all) struct PlanningCounterpartsRequest {
  project : String?
  /// A place of a platform, such as `<owner>/<name>` for GitHub.
  from : String?
  instance : InstanceRequest
}

///|
pub extend PlanningCounterpartsRequest with Eq::{not_equal, equal}

///|
pub extend PlanningCounterpartsRequest with @debug.Debug::{to_repr}

///|
fn parse_planning_counterparts(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project = None
  let mut from = None
  let mut instance = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--from" => from = Some(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  PlanningCounterparts({ project, from, instance: { instance, format: Text, }, })
}
