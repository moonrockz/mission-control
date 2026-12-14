///|
/// Real filesystem implementation of `@command.RepoSetupHost` using the shared
/// symlink-guarded `moonrockz/openspec-ext/host` engine.
priv struct MachineRepoSetupHost {}

///|
fn map_bundle_health(
  health : @openspec_host.BundleHealth,
) -> @command.RepoBundleCheckState {
  match health {
    NotInstalled => NotInstalled
    Healthy(writer~, version~) => Healthy("\{writer} \{version}")
    Outdated(recorded~, expected~) =>
      Outdated("locked at \{recorded}; current bundle is \{expected}")
    MissingProfile(msg) => MissingProfile(msg)
    InterruptedInstall(msg) => InterruptedInstall(msg)
    CorruptLock(msg) => CorruptLock(msg)
    Broken(problems) => Broken(problems)
    SymlinkBlocked(msg) => SymlinkBlocked(msg)
  }
}

///|
fn map_gitattributes_health(
  health : @openspec_host.GitattributesHealth,
) -> @command.RepoGitattributesState {
  match health {
    NotRequired => NotRequired
    Healthy => Healthy
    MissingRules(lines) => MissingRules(lines)
    SymlinkBlocked(msg) => SymlinkBlocked(msg)
  }
}

///|
fn map_repo_diagnostic(
  diag : @openspec_host.RepoSetupDiagnostic,
) -> @command.RepoSetupSnapshot {
  {
    factory: map_bundle_health(diag.factory),
    openspec: map_bundle_health(diag.openspec),
    gitattributes: map_gitattributes_health(diag.gitattributes),
    has_crlf_drift: diag.has_crlf_drift,
  }
}

///|
impl @command.RepoSetupHost for MachineRepoSetupHost with fn inspect_repo(
  _self,
  dir,
) {
  let repo = @openspec_ext.RepositoryPath(dir) catch {
    _ => return @command.RepoSetupSnapshot::uninitialized()
  }
  let diag = @openspec_host.inspect_repo_setup(repo) catch {
    err =>
      return {
        factory: CorruptLock("Could not inspect repository setup: \{err}"),
        openspec: NotInstalled,
        gitattributes: NotRequired,
        has_crlf_drift: false,
      }
  }
  map_repo_diagnostic(diag)
}

///|
impl @command.RepoSetupHost for MachineRepoSetupHost with fn repair_repo(
  _self,
  dir,
  mode,
) {
  let repo = @openspec_ext.RepositoryPath(dir) catch {
    err =>
      return {
        repaired_actions: [],
        refusals: ["Invalid repository directory: \{err}"],
        local_edit_paths: [],
        after: @command.RepoSetupSnapshot::uninitialized(),
      }
  }
  let policy : @openspec_bundle.InstallPolicy = match mode {
    Safe => SafeRepair
    Force => ForceRepair
  }
  let result = @openspec_host.repair_repo_setup(repo, policy) catch {
    err =>
      return {
        repaired_actions: [],
        refusals: ["Repository repair failed: \{err}"],
        local_edit_paths: [],
        after: @command.RepoSetupSnapshot::uninitialized(),
      }
  }
  {
    repaired_actions: result.repaired_actions,
    refusals: result.refusals,
    local_edit_paths: result.local_edit_paths,
    after: map_repo_diagnostic(result.diagnostic),
  }
}
