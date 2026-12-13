///|
/// Identifies an in-flight or displayed read-only workspace source request.
#derive(Eq, Debug)
pub(all) struct SourceRequest {
  /// Target workspace holding the requested file.
  workspace : @app.WorkspaceRef
  /// Workspace-relative path of the file to read.
  path : String
  /// Optional 1-based line number reported by the originating finding or problem.
  line : Int32?
  /// Monotonic request generation used to drop stale replies.
  generation : Int32
}

///|
pub extend SourceRequest with Eq::{equal, not_equal}

///|
pub extend SourceRequest with @debug.Debug::{to_repr}

///|
/// Adapts a `WireRuleFinding` belonging to rule `name` into a `WireProblem` so
/// Findings and Problems share the same destination resolution and line jumps.
pub fn finding_problem(
  name : String,
  f : @app.WireRuleFinding,
) -> @app.WireProblem? {
  let severity : @app.WireFindingSeverity = match f.severity {
    Error => Error
    Warning => Warning
    Info => Info
  }
  Some(
    @app.WireProblem(
      severity~,
      source=Rule(rule=name),
      subject=f.subject,
      line?=f.line,
      message=@app.ProblemMessage::cut(f.message),
    ),
  ) catch {
    _ => None
  }
}
