// Read-only server RPC handler for consolidated state store status (`STORE-1`, `STORE-2`).

///|
/// Inspects consolidated `[state_store]` configuration, disjoint stream
/// namespaces, reserved governance capacity quotas, and any configuration
/// conflict diagnostics for one workspace without modifying Git refs or files.
async fn App::state_store_status(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WireStateStoreStatus raise Refusal {
  let ws_root = self.resolve_workspace_root(target)
  let files = answer(
    @core.read_workspace_layered_config_files(ws_root),
    self.machine,
  )
  let cfg = @core.parse_workspace_state_store_config(files[:])
  {
    workspace: target,
    enabled: cfg.is_configured(),
    branch: cfg.branch,
    namespaces: [
      @state_store.StateNamespace::Workflow.prefix(),
      @state_store.StateNamespace::Attest.prefix(),
      @state_store.StateNamespace::Flags.prefix(),
      @state_store.StateNamespace::Release.prefix(),
      @state_store.StateNamespace::Factory.prefix(),
    ],
    limits: {
      max_files: @state_store.eventing_git_max_files,
      max_blob_bytes: @state_store.eventing_git_max_blob_bytes,
      max_total_bytes: @state_store.eventing_git_max_total_bytes,
      governance_reserved_files: @state_store.governance_reserved_files,
      governance_reserved_bytes: @state_store.governance_reserved_bytes,
      non_governance_max_files: @state_store.non_governance_max_files,
      non_governance_max_bytes: @state_store.non_governance_max_bytes,
      warning_percent: @state_store.capacity_warning_percent,
    },
    problems: cfg.problems,
  }
}
