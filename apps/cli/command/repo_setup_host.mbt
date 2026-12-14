///|
/// Health of one managed repository bundle (`factory` or `openspec`) reported
/// to `mission-control doctor`.
#derive(Eq, Debug)
pub(all) enum RepoBundleCheckState {
  NotInstalled
  Healthy(String)
  Outdated(String)
  MissingProfile(String)
  InterruptedInstall(String)
  CorruptLock(String)
  Broken(ReadOnlyArray[String])
  SymlinkBlocked(String)
}

///|
/// Health of `.gitattributes` LF rules reported to `mission-control doctor`.
#derive(Eq, Debug)
pub(all) enum RepoGitattributesState {
  NotRequired
  Healthy
  MissingRules(ReadOnlyArray[String])
  SymlinkBlocked(String)
}

///|
/// Read-only snapshot of a directory's managed repository setup health.
#derive(Eq, Debug)
pub(all) struct RepoSetupSnapshot {
  factory : RepoBundleCheckState
  openspec : RepoBundleCheckState
  gitattributes : RepoGitattributesState
  has_crlf_drift : Bool
}

///|
/// A clean snapshot representing an uninitialized directory with no managed
/// locks.
pub fn RepoSetupSnapshot::uninitialized() -> RepoSetupSnapshot {
  {
    factory: NotInstalled,
    openspec: NotInstalled,
    gitattributes: NotRequired,
    has_crlf_drift: false,
  }
}

///|
/// Repair strictness selected by `mission-control doctor --fix [--force]`.
#derive(Eq, Debug)
pub(all) enum RepoRepairMode {
  Safe
  Force
}

///|
/// Outcome of repairing a directory's broken managed setup.
#derive(Eq, Debug)
pub(all) struct RepoSetupRepairOutcome {
  repaired_actions : ReadOnlyArray[String]
  refusals : ReadOnlyArray[String]
  local_edit_paths : ReadOnlyArray[String]
  after : RepoSetupSnapshot
}

///|
/// Host port for inspecting and repairing managed repository setup without
/// introducing filesystem I/O into the pure `apps/cli/command` package.
pub(open) trait RepoSetupHost {
  async fn inspect_repo(Self, String) -> RepoSetupSnapshot noraise
  async fn repair_repo(Self, String, RepoRepairMode) -> RepoSetupRepairOutcome noraise
}

///|
/// Default no-op `RepoSetupHost` for in-memory command tests that do not test
/// repository bundle setup.
pub(all) struct NoopRepoSetupHost {}

///|
pub impl RepoSetupHost for NoopRepoSetupHost with fn inspect_repo(_self, _dir) {
  RepoSetupSnapshot::uninitialized()
}

///|
pub impl RepoSetupHost for NoopRepoSetupHost with fn repair_repo(
  _self,
  _dir,
  _mode,
) {
  {
    repaired_actions: [],
    refusals: [],
    local_edit_paths: [],
    after: RepoSetupSnapshot::uninitialized(),
  }
}
