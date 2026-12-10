// Fixture: compliant hub handler that routes through AnalysisExecutor.

async fn App::list_workspace_intent(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceIntent raise Refusal {
  self.analysis_executor().list_workspace_intent(target)
}
