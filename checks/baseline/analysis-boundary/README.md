# Analysis boundary

Checks the hub/worker analysis boundary in `pkgs/server/` (BND-1, P2-1).
It verifies two invariants:

1. No hub handler file in `pkgs/server/` calls workspace-scaling analysis
   helpers (`load_workspace_rule_plans`, `prebuild_request_views`,
   `evaluate_all_scorecards`, `inspect_workspace_intent`,
   `inspect_workspace_dictionary`, or `inspect_workspace_knowledge`) directly
   outside the allowed engine/cache/executor files (`analysis_cache.mbt`,
   `analysis_executor.mbt`, `scorecards.mbt`) and the documented in-process
   agent snapshot exception (`agents_authoring.mbt`).
2. `pkgs/server/operations.mbt` routes all nine workspace-scaling RPCs
   (`list_workspace_intent`, `list_workspace_dictionary`,
   `evaluate_workspace_sdlc`, `read_scorecard`, `read_resource_view`,
   `read_rule_plan`, `list_workspace_knowledge`, `list_products`, and
   `list_workspace_problems`) through `on_analysis`.

Run from the repository root with `mise run checks` or `mise run validate:factory`.
