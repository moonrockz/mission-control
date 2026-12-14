// Workspace Rego decision replay and DRY explanation RPC:
// `read_workspace_decision` (Wave 7 DEC-1..DEC-3).
//
// Obtains per-item `WireRegoGateFacts` exclusively via
// `self.analysis_executor().evaluate_workspace_sdlc(target)` so
// `checks/baseline/analysis-boundary/` passes without direct analysis calls.

///|
/// Reads per-item and workspace-level Rego decision replay evidence together
/// with optional workspace-confined DRY findings, snapshot-derived code-point
/// excerpts, and honest analyzer rubric contributions.
async fn App::read_workspace_decision(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceDecisionReport raise Refusal {
  let ws_root = self.resolve_workspace_root(target)
  let sdlc = self.analysis_executor().evaluate_workspace_sdlc(target)
  let intent = self.analysis_executor().list_workspace_intent(target)
  let reviews_inputs = self.load_reviews_inputs_with_catalog(ws_root)
  let paths = ReviewsHistoryPaths(ws_root)
  let (history, history_problems, _) = paths.read_history() catch {
    Refusal(msg) => ([], [msg], Some(msg))
  }
  let (dry_config, snapshot_opt, dry_load_problems) = answer(
    @core.load_workspace_dry_snapshot(ws_root),
    self.machine,
  )
  let dry_problems : Array[String] = []
  for p in dry_load_problems {
    dry_problems.push(p)
  }
  let dry_report : @app.DryDecisionSummary? = match snapshot_opt {
    None => None
    Some(text) =>
      match @core.assess_dry_snapshot_text(text) {
        Ok(summary) => Some(summary)
        Err(reason) => {
          dry_problems.push(reason)
          None
        }
      }
  }
  let now_ms = (self.now)().to_int64()
  @core.build_workspace_decision_report(
    target.workspace,
    sdlc,
    intent,
    reviews_inputs,
    history,
    history_problems,
    dry_config.has_configured_sources(),
    dry_report,
    ReadOnlyArray::from_array(dry_problems),
    now_ms,
  )
}
