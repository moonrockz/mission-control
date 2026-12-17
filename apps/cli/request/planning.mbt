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
