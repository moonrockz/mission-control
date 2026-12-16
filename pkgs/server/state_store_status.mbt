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
  let problems : Array[String] = cfg.problems.iter().collect()
  // Read-only local capacity inspection (`STORE-2`, P2-4): emit >= 75%
  // advisory warnings naming current usage, limit, and epoch rollover guidance.
  if cfg.is_configured() {
    if cfg.branch is Some(wire_branch) {
      let journal = self.workflow_ledger.git_journal()
      if journal.adapter_available() is Ok(_) {
        match
          (Ok(@workflow_ledger.JournalBranchName(wire_branch.to_string())) catch {
            _ => Err(())
          }) {
          Ok(branch) =>
            match
              (Ok(journal.published(repo_dir=ws_root, branch~)) catch {
                err => Err(err)
              }) {
              Ok(snap) => {
                let usage = estimate_snapshot_journal_usage(
                  snap,
                  branch=branch.as_str(),
                )
                let report = @state_store.evaluate_capacity(usage)
                if report.status is Warning(warnings~) {
                  for w in warnings {
                    let metric_name = match w.metric {
                      Files => "files"
                      BlobBytes => "largest_blob_bytes"
                      TotalBytes => "total_bytes"
                    }
                    problems.push(
                      "Capacity warning (\{metric_name}): \{w.used}/\{w.limit} (\{w.percent}%); plan an owner-attested epoch rollover (for example `__mission-control_v2__`) without rewriting history.",
                    )
                  }
                }
              }
              Err(_) => ()
            }
          Err(_) => ()
        }
      }
    }
  }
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
    problems: ReadOnlyArray::from_array(problems),
  }
}
