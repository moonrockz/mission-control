// Fixture: non-compliant hub handler calling analysis helpers directly.

async fn App::list_workspace_intent(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceIntent raise Refusal {
  let loaded = load_workspace_rule_plans(paths, listings, dictionary=empty_dict)
  ignore(loaded)
}
