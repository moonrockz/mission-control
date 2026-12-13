///|
/// Input source for `mission-control decision evaluate`: mutually exclusive
/// between a running workspace (`--workspace <ref>`) and local stdin (`--stdin`).
#derive(Eq, Debug)
pub(all) enum DecisionEvaluateSource {
  WorkspaceSource(
    workspace_ref~ : String,
    item~ : String?,
    instance~ : @app.InstanceName?,
  )
  StdinInput(policy~ : String?)
}

///|
/// Parsed `mission-control decision evaluate` request.
#derive(Eq, Debug)
pub(all) struct DecisionEvaluateRequest {
  source : DecisionEvaluateSource
  format : OutputFormat
}

///|
/// Parsed `mission-control decision replay` request.
#derive(Eq, Debug)
pub(all) struct DecisionReplayRequest {
  policy : String?
  format : OutputFormat
}

///|
fn parse_decision_evaluate(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut workspace_ref : String? = None
  let mut use_stdin = false
  let mut item : String? = None
  let mut policy : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--workspace" => {
        let v = r.value(arg, inline).trim().to_owned()
        if v.is_empty() {
          raise InvalidValue(arg, v, "expected a workspace reference")
        }
        workspace_ref = Some(v)
      }
      "--stdin" => {
        guard inline is None else {
          raise InvalidValue(arg, inline.unwrap(), "this flag takes no value")
        }
        use_stdin = true
      }
      "--item" => {
        let v = r.value(arg, inline).trim().to_owned()
        if v.is_empty() {
          raise InvalidValue(arg, v, "expected an intent item slug")
        }
        item = Some(v)
      }
      "--policy" => {
        let v = r.value(arg, inline).trim().to_owned()
        if v.is_empty() {
          raise InvalidValue(arg, v, "expected a Rego policy file path")
        }
        policy = Some(v)
      }
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  match (workspace_ref, use_stdin) {
    (Some(_), true) => raise Conflict("--workspace", "--stdin")
    (None, false) => raise MissingArgument("--workspace REF or --stdin")
    (Some(ws), false) => {
      if policy is Some(_) {
        raise Conflict("--workspace", "--policy")
      }
      DecisionEvaluate({
        source: WorkspaceSource(workspace_ref=ws, item~, instance~),
        format,
      })
    }
    (None, true) => {
      if item is Some(_) {
        raise Conflict("--stdin", "--item")
      }
      if instance is Some(_) {
        raise Conflict("--stdin", "--instance")
      }
      DecisionEvaluate({ source: StdinInput(policy~), format, })
    }
  }
}

///|
fn parse_decision_replay(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut policy : String? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--policy" => {
        let v = r.value(arg, inline).trim().to_owned()
        if v.is_empty() {
          raise InvalidValue(arg, v, "expected a Rego policy file path")
        }
        policy = Some(v)
      }
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  DecisionReplay({ policy, format, })
}

///|
pub extend DecisionEvaluateSource with Eq::{not_equal, equal}

///|
pub extend DecisionEvaluateSource with @debug.Debug::{to_repr}

///|
pub extend DecisionEvaluateRequest with Eq::{not_equal, equal}

///|
pub extend DecisionEvaluateRequest with @debug.Debug::{to_repr}

///|
pub extend DecisionReplayRequest with Eq::{not_equal, equal}

///|
pub extend DecisionReplayRequest with @debug.Debug::{to_repr}
