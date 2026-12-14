///|
/// Map contract factory agent ID to the shared factory bundle domain type.
fn to_bundle_agent(agent : @app.FactoryAgentId) -> @factory_bundle.Agent {
  match agent {
    Claude => Claude
    Codex => Codex
    Cursor => Cursor
    GithubCopilot => GithubCopilot
    Gemini => Gemini
    Grok => Grok
    Opencode => Opencode
    Antigravity => Antigravity
    Muse => Muse
  }
}

///|
/// Map shared factory bundle agent to the contract wire DTO.
fn from_bundle_agent(agent : @factory_bundle.Agent) -> @app.FactoryAgentId {
  match agent {
    Claude => Claude
    Codex => Codex
    Cursor => Cursor
    GithubCopilot => GithubCopilot
    Gemini => Gemini
    Grok => Grok
    Opencode => Opencode
    Antigravity => Antigravity
    Muse => Muse
  }
}

///|
/// Map contract profile ID to the shared factory bundle profile.
fn to_bundle_profile(
  profile : @app.FactoryProfileId,
) -> @factory_bundle.Profile {
  match profile {
    Moonbit => Moonbit
    Scala3SbtKyo => Scala3SbtKyo
    Custom => Custom
  }
}

///|
/// Map shared factory bundle profile to the contract wire DTO.
fn from_bundle_profile(
  profile : @factory_bundle.Profile,
) -> @app.FactoryProfileId {
  match profile {
    Moonbit => Moonbit
    Scala3SbtKyo => Scala3SbtKyo
    Custom => Custom
  }
}

///|
/// Map contract OpenSpec schema ID to the shared extension schema name.
fn to_openspec_schema(
  schema : @app.OpenSpecSchemaId,
) -> @openspec_ext.SchemaName {
  match schema {
    MoonrockzDesign => MoonrockzDesign
    HtmlDesign => HtmlDesign
  }
}

///|
/// Map shared extension schema name to the contract wire DTO.
fn from_openspec_schema(
  schema : @openspec_ext.SchemaName,
) -> @app.OpenSpecSchemaId {
  match schema {
    MoonrockzDesign => MoonrockzDesign
    HtmlDesign => HtmlDesign
  }
}

///|
fn to_host_selection(
  sel : @app.RepoFactorySelection,
) -> @openspec_host.RepoSetupSelection {
  {
    agents: ReadOnlyArray::from_array(
      sel.agents.iter().map(to_bundle_agent).to_array(),
    ),
    profile: to_bundle_profile(sel.profile),
    openspec_schema: sel.openspec_schema.map(to_openspec_schema),
    update_gitattributes: sel.update_gitattributes,
    run_openspec_init: sel.run_openspec_init,
  }
}

///|
fn from_bundle_health(
  health : @openspec_host.BundleHealth,
) -> @app.RepoFactoryBundleState {
  match health {
    NotInstalled => NotInstalled
    Healthy(writer~, version~) => Healthy("\{writer} \{version}")
    Outdated(recorded~, expected~) =>
      Outdated("Locked at \{recorded}; update available (\{expected}).")
    MissingProfile(msg)
    | InterruptedInstall(msg)
    | CorruptLock(msg)
    | SymlinkBlocked(msg) => NeedsAttention([msg])
    Broken(problems) => NeedsAttention(problems)
  }
}

///|
fn from_gitattributes_health(
  health : @openspec_host.GitattributesHealth,
) -> @app.RepoFactoryBundleState {
  match health {
    NotRequired => NotInstalled
    Healthy => Healthy("LF rules configured")
    MissingRules(lines) =>
      NeedsAttention(
        ReadOnlyArray::from_array(
          lines.iter().map(l => "Missing .gitattributes rule: \{l}").to_array(),
        ),
      )
    SymlinkBlocked(msg) => NeedsAttention([msg])
  }
}

///|
fn to_contract_repo_status(
  diag : @openspec_host.RepoSetupDiagnostic,
) -> @app.RepoFactoryStatus {
  {
    factory: from_bundle_health(diag.factory),
    agents: ReadOnlyArray::from_array(
      diag.factory_agents.iter().map(from_bundle_agent).to_array(),
    ),
    profile: diag.factory_profile.map(from_bundle_profile),
    openspec: from_bundle_health(diag.openspec),
    openspec_schema: diag.openspec_schema.map(from_openspec_schema),
    gitattributes: from_gitattributes_health(diag.gitattributes),
  }
}

///|
fn to_contract_change(
  change : @openspec_host.RepoFileChange,
) -> @app.RepoFactoryFileChange {
  {
    path: change.path,
    kind: match change.kind {
      Create => AddFile
      Update => ReplaceFile
      Delete => RemoveFile
    },
  }
}

///|
/// Read-only inspection of a workspace's skills, factory bundle, OpenSpec
/// schema, and `.gitattributes` LF rules.
async fn App::inspect_workspace_factory(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.RepoFactoryStatus? noraise {
  let root = self.resolve_workspace_root(target) catch { _ => return None }
  let repo = @openspec_ext.RepositoryPath(root.to_string()) catch {
    _ => return None
  }
  let diag = @openspec_host.inspect_repo_setup(repo) catch {
    err =>
      return Some({
        factory: NeedsAttention(["Could not inspect repository setup: \{err}"]),
        agents: [],
        profile: None,
        openspec: NotInstalled,
        openspec_schema: None,
        gitattributes: NotInstalled,
      })
  }
  Some(to_contract_repo_status(diag))
}

///|
/// Compute a read-only, workspace-bound, digest-identified preview of
/// installing skills, factory tooling, optional OpenSpec schema, and
/// `.gitattributes` LF rules into `target`.
async fn App::preview_workspace_factory(
  self : App,
  target : @app.WorkspaceRef,
  selection : @app.RepoFactorySelection,
) -> @app.RepoFactoryPreview raise Refusal {
  let root = self.resolve_workspace_root(target)
  let repo = @openspec_ext.RepositoryPath(root.to_string()) catch {
    err => raise Refusal("Invalid repository path: \{err}")
  }
  let preview = @openspec_host.preview_repo_setup(
    repo,
    to_host_selection(selection),
  ) catch {
    err => raise Refusal("Could not preview repository setup: \{err}")
  }
  {
    target,
    selection,
    changes: ReadOnlyArray::from_array(
      preview.changes.iter().map(to_contract_change).to_array(),
    ),
    refusals: preview.refusals,
    notes: preview.notes,
    digest: preview.digest,
  }
}

///|
/// Apply a reviewed repository setup after verifying workspace identity and
/// preview digest across all bundles and `.gitattributes`.
async fn App::apply_workspace_factory(
  self : App,
  target : @app.WorkspaceRef,
  apply : @app.RepoFactoryApply,
) -> (@app.RepoFactoryStatus, String?) raise Refusal {
  guard apply.target == target else {
    raise Refusal(
      "The repository changed. Reopen setup and review the preview again.",
    )
  }
  let root = self.resolve_workspace_root(target)
  let repo = @openspec_ext.RepositoryPath(root.to_string()) catch {
    err => raise Refusal("Invalid repository path: \{err}")
  }
  let applied = @openspec_host.apply_repo_setup(
    repo,
    to_host_selection(apply.selection),
    apply.preview_digest,
  ) catch {
    err => raise Refusal(err.message())
  }
  (to_contract_repo_status(applied.diagnostic), applied.openspec_init_notice)
}
