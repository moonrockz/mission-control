///|
/// Pure cross-platform path, storage, and Git environment helpers for the
/// `mission-control-tools factory` command group.

///|
/// Host environment matching policy: Git environment variable names are
/// case-insensitive on Windows and case-sensitive on POSIX systems.
#derive(Eq, @debug.Debug)
pub(all) enum EnvHost {
  Posix
  Windows
}

///|
fn EnvHost::to_git_env(self : EnvHost) -> @git_env.EnvHost {
  match self {
    Posix => Posix
    Windows => Windows
  }
}

///|
/// Parse the output of `git rev-parse --local-env-vars` into non-empty names.
pub fn parse_git_local_env_vars(
  exit_code : Int32,
  stdout : String,
) -> Result[ReadOnlyArray[String], String] {
  @git_env.parse_git_local_env_vars(exit_code, stdout)
}

///|
/// Strip repository-local `GIT_*` environment variables so ledger Git commands
/// run safely even when invoked inside a Git hook context (`GIT_DIR`,
/// `GIT_INDEX_FILE`, etc.). Matching is case-insensitive on Windows.
pub fn filter_git_local_env(
  inherited : Map[String, String],
  local_names : ReadOnlyArray[String],
  host : EnvHost,
) -> Map[String, String] {
  @git_env.filter_git_local_env(inherited, local_names, host.to_git_env())
}

///|
/// Build the portable Git prefix arguments for a dedicated ledger worktree:
/// `-C <worktree>` plus an isolated empty `-c core.hooksPath=<empty_hooks_dir>`
/// so repository product hooks (such as `lefthook`) never execute inside the
/// orphan ledger checkout.
pub fn ledger_git_prefix_args(
  worktree_path : String,
  empty_hooks_dir : String,
) -> ReadOnlyArray[String] {
  ["-C", worktree_path, "-c", "core.hooksPath=\{empty_hooks_dir}"]
}

///|
/// Relative path of a change's `SingleLog` JSONL file beneath `<store-root>`.
/// Because `ChangeId` is already validated lowercase kebab-case without dots,
/// slashes, or reserved Windows device names, this path is portable across
/// Linux, macOS, and Windows.
pub fn change_log_relative_path(change_id : @factory.ChangeId) -> String {
  "changes/\{change_id.as_string()}/events.jsonl"
}

///|
/// Relative directory path for one change beneath `<store-root>`.
pub fn change_dir_relative_path(change_id : @factory.ChangeId) -> String {
  "changes/\{change_id.as_string()}"
}

///|
/// Validate that a canonical target path stays strictly inside a canonical
/// `changes/` root directory without escaping via symlinks or traversal.
/// On POSIX, literal backslashes are ordinary filename characters and are NOT
/// treated as path separators; on Windows, both `\` and `/` are separators and
/// drive/path comparisons are case-insensitive.
pub fn is_path_contained_in(
  canonical_root : String,
  canonical_target : String,
  host : EnvHost,
) -> Bool {
  if canonical_root.contains("\u{0}") || canonical_target.contains("\u{0}") {
    return false
  }
  let norm_root = normalize_canonical_path(canonical_root, host)
  let norm_target = normalize_canonical_path(canonical_target, host)
  if norm_root.is_empty() || norm_target.is_empty() {
    return false
  }
  if has_dotdot_component(norm_root) || has_dotdot_component(norm_target) {
    return false
  }
  if norm_target == norm_root {
    return true
  }
  let prefix = if norm_root.has_suffix("/") {
    norm_root
  } else {
    norm_root + "/"
  }
  norm_target.has_prefix(prefix)
}

///|
fn has_dotdot_component(path : String) -> Bool {
  for segment in path.split("/") {
    if segment == ".." {
      return true
    }
  }
  false
}

///|
fn normalize_canonical_path(path : String, host : EnvHost) -> String {
  let sep_norm = match host {
    Posix => path
    Windows => path.replace_all(old="\\", new="/")
  }
  let mut trimmed = sep_norm
  while trimmed.length() > 1 && trimmed.has_suffix("/") {
    trimmed = trimmed[:trimmed.length() - 1].to_owned()
  }
  match host {
    Posix => trimmed
    Windows => trimmed.to_lower()
  }
}

///|
/// Parse a `--input-digest <check=digest>` argument into a typed pair.
pub fn parse_input_digest_override(
  raw : String,
) -> Result[(@factory.CheckName, @factory.InputDigest), String] {
  guard raw.find("=") is Some(eq_idx) else {
    return Err("expected <check>=<digest>, found '\{raw}'")
  }
  let raw_check = raw[:eq_idx].to_owned()
  let raw_digest = raw[eq_idx + 1:].to_owned()
  let check = @factory.CheckName(raw_check) catch {
    err => return Err("invalid check name in --input-digest '\{raw}': \{err}")
  }
  let digest = @factory.InputDigest(raw_digest) catch {
    err => return Err("invalid digest in --input-digest '\{raw}': \{err}")
  }
  Ok((check, digest))
}

///|
/// Format a typed `FactoryRejection` with its canonical constructor name so
/// CLI stderr output and automated callers can match rejections reliably.
pub fn format_factory_rejection(
  rejection : @factory.FactoryRejection,
) -> String {
  match rejection {
    ChangeNotOpen => "ChangeNotOpen: change is not open"
    ChangeAlreadyOpen => "ChangeAlreadyOpen: change is already open"
    ChangeAlreadyClosed => "ChangeAlreadyClosed: change is already closed"
    DuplicateReviewId(review_id~) =>
      "DuplicateReviewId: review '\{review_id}' already recorded"
    DuplicateFindingId(finding_id~) =>
      "DuplicateFindingId: finding '\{finding_id}' already exists"
    DuplicateEvidenceId(evidence_id~) =>
      "DuplicateEvidenceId: evidence '\{evidence_id}' already exists"
    DuplicateSituationId(situation_id~) =>
      "DuplicateSituationId: situation '\{situation_id}' already exists"
    DuplicateExceptionId(exception_id~) =>
      "DuplicateExceptionId: exception '\{exception_id}' already exists"
    ReviewBudgetReached(kind~, scope_id~) => {
      let label = match kind {
        Adversarial => "adversarial"
        Code => "code"
      }
      "ReviewBudgetReached: \{label} review budget exhausted for scope '\{scope_id}'"
    }
    UnauthorizedOwner(owner~) =>
      "UnauthorizedOwner: owner '\{owner}' is not authorized by policy"
    FindingNotFound(finding_id~) =>
      "FindingNotFound: finding '\{finding_id}' does not exist"
    FindingAlreadyClosed(finding_id~) =>
      "FindingAlreadyClosed: finding '\{finding_id}' is already closed"
    EvidenceNotFound(evidence_id~) =>
      "EvidenceNotFound: evidence '\{evidence_id}' does not exist"
    EvidenceDidNotPass(evidence_id~) =>
      "EvidenceDidNotPass: evidence '\{evidence_id}' did not pass"
    EvidenceDoesNotAddressFinding(finding_id~, evidence_id~) =>
      "EvidenceDoesNotAddressFinding: evidence '\{evidence_id}' does not address finding '\{finding_id}'"
    EvidenceDoesNotAddressSituation(situation_id~, evidence_id~) =>
      "EvidenceDoesNotAddressSituation: evidence '\{evidence_id}' does not address situation '\{situation_id}'"
    CheckMismatch(expected~, actual~) =>
      "CheckMismatch: expected check '\{expected}', got '\{actual}'"
    InsufficientEvidenceKind(finding_id~, evidence_id~) =>
      "InsufficientEvidenceKind: evidence '\{evidence_id}' does not satisfy required evidence kind for finding '\{finding_id}'"
    MissingReproductionReference(finding_id~, evidence_id~) =>
      "MissingReproductionReference: finding '\{finding_id}' requires prior behavioral reproduction on evidence '\{evidence_id}'"
    InvalidReproductionReference(reproduction_id~) =>
      "InvalidReproductionReference: reproduction evidence '\{reproduction_id}' is missing or not a failed behavioral run"
    StaleEvidence(evidence_id~, check_name~, recorded_digest~, current_digest~) =>
      "StaleEvidence: evidence '\{evidence_id}' for '\{check_name}' recorded on '\{recorded_digest}', current digest is '\{current_digest}'"
    SupersededEvidence(evidence_id~, check_name~) =>
      "SupersededEvidence: evidence '\{evidence_id}' for '\{check_name}' was superseded by a later non-passing result"
    UnknownCurrentInputs(check_name~) =>
      "UnknownCurrentInputs: current input digest unavailable for check '\{check_name}'"
    SituationNotFound(situation_id~) =>
      "SituationNotFound: situation '\{situation_id}' does not exist"
    SituationAlreadyResolved(situation_id~) =>
      "SituationAlreadyResolved: situation '\{situation_id}' is already resolved"
    ManualLoopEscalationNotAllowed(situation_id~) =>
      "ManualLoopEscalationNotAllowed: NonConvergingLoop on '\{situation_id}' may only be emitted atomically by RecordAttempt"
    LoopBlockedUntilInputsChange(situation_id~, input_digest~) =>
      "LoopBlockedUntilInputsChange: situation '\{situation_id}' is loop-blocked until inputs change from '\{input_digest}'"
    BlockerRequiresEvidenceOrWaiver(situation_id~) =>
      "BlockerRequiresEvidenceOrWaiver: blocker situation '\{situation_id}' requires passing evidence or owner waiver"
    ExceptionNotFound(exception_id~) =>
      "ExceptionNotFound: exception '\{exception_id}' does not exist"
    ExceptionAlreadyInvalidated(exception_id~) =>
      "ExceptionAlreadyInvalidated: exception '\{exception_id}' is already permanently invalidated"
    ExceptionRequiresIndependentApprover(authorized_by~, author_actor~) =>
      "ExceptionRequiresIndependentApprover: approver '\{authorized_by}' must be distinct from author '\{author_actor}'"
    InvalidExceptionExpiry(recorded_at_ms~, expires_at_ms~) =>
      "InvalidExceptionExpiry: expires_at_ms (\{expires_at_ms}) must be greater than recorded_at_ms (\{recorded_at_ms})"
  }
}

///|
/// Format a typed `StreamMergeConflict` for `factory sync` stderr output.
pub fn format_merge_conflict(conflict : @factory.StreamMergeConflict) -> String {
  match conflict {
    DuplicateEventIdInInput(event_id~) =>
      "DuplicateEventIdInInput: duplicate event id '\{event_id}' inside one stream"
    ConflictingEventIdPayload(event_id~) =>
      "ConflictingEventIdPayload: event id '\{event_id}' carries different payloads across streams"
    OrderCycle(event_id~) =>
      "OrderCycle: streams disagree on relative ordering involving event id '\{event_id}'"
    InvariantViolation(event_id~, rejection~) =>
      "InvariantViolation at '\{event_id}': \{format_factory_rejection(rejection)}"
    LoopThresholdCrossedWithoutEscalation(
      event_id~,
      situation_id~,
      input_digest~,
    ) =>
      "LoopThresholdCrossedWithoutEscalation at '\{event_id}': situation '\{situation_id}' crossed loop threshold on '\{input_digest}' without atomic escalation"
  }
}

///|
/// Return whether `path` is an absolute path for `host` (POSIX `/...`,
/// Windows drive-letter `C:\...` / `C:/...`, or Windows UNC `\\server\share` /
/// `//server/share`).
pub fn is_absolute_path(path : String, host : EnvHost) -> Bool {
  if path.is_empty() {
    return false
  }
  match host {
    Posix => path.has_prefix("/")
    Windows => {
      if path.has_prefix("\\\\") || path.has_prefix("//") {
        return true
      }
      if path.length() >= 3 {
        let drive = path[0].to_int()
        let is_alpha = (drive >= 'A'.to_int() && drive <= 'Z'.to_int()) ||
          (drive >= 'a'.to_int() && drive <= 'z'.to_int())
        if is_alpha && path[1] == ':' && (path[2] == '\\' || path[2] == '/') {
          return true
        }
      }
      false
    }
  }
}

///|
/// Resolve a configured store path (`--store-path`) against `repo_root` using
/// platform-aware absolute/UNC path rules.
pub fn resolve_store_path(
  repo_root : String,
  raw_path : String,
  host : EnvHost,
) -> String {
  if is_absolute_path(raw_path, host) {
    raw_path
  } else {
    let sep = match host {
      Posix => "/"
      Windows => "\\"
    }
    let trimmed_root = if repo_root.has_suffix("/") ||
      (host is Windows && repo_root.has_suffix("\\")) {
      repo_root[:repo_root.length() - 1].to_owned()
    } else {
      repo_root
    }
    trimmed_root + sep + raw_path
  }
}

///|
/// Canonicalize a repository-relative exclusion path (stripping leading `./`,
/// collapsing duplicate `/`, stripping trailing `/`, rejecting empty or `..`).
pub fn canonicalize_relative_path(raw : String, host : EnvHost) -> String? {
  let slashed = match host {
    Posix => raw
    Windows => raw.replace_all(old="\\", new="/")
  }
  let parts : Array[String] = []
  for seg in slashed.split("/") {
    let s = seg.to_owned()
    if s.is_empty() || s == "." {
      continue
    }
    if s == ".." {
      if parts.is_empty() {
        return None
      }
      ignore(parts.pop())
    } else {
      parts.push(s)
    }
  }
  if parts.is_empty() {
    None
  } else {
    Some(parts.join("/"))
  }
}

///|
/// If `store_root` lies strictly inside `repo_root`, return its canonical
/// forward-slash relative path (for Git pathspec exclusion during input-digest
/// computation, handling both `ledger` and `./ledger` identically).
pub fn relative_path_within_repo(
  repo_root : String,
  store_root : String,
  host : EnvHost,
) -> String? {
  let norm_repo = normalize_canonical_path(repo_root, host)
  let raw_slashed = match host {
    Posix => store_root
    Windows => store_root.replace_all(old="\\", new="/")
  }
  // Canonicalize dot segments before comparing containment so `/repo/./ledger`
  // matches `/repo/ledger`.
  let canon_store = collapse_dot_segments(raw_slashed)
  if !is_path_contained_in(norm_repo, canon_store, host) {
    return None
  }
  let norm_store = normalize_canonical_path(canon_store, host)
  if norm_store == norm_repo {
    return None
  }
  let prefix_len = if norm_repo.has_suffix("/") {
    norm_repo.length()
  } else {
    norm_repo.length() + 1
  }
  let mut trimmed = canon_store
  while trimmed.length() > 1 && trimmed.has_suffix("/") {
    trimmed = trimmed[:trimmed.length() - 1].to_owned()
  }
  if prefix_len >= trimmed.length() {
    return None
  }
  canonicalize_relative_path(trimmed[prefix_len:].to_owned(), Posix)
}

///|
fn collapse_dot_segments(path : String) -> String {
  let leading_double = path.has_prefix("//")
  let leading_single = !leading_double && path.has_prefix("/")
  let parts : Array[String] = []
  for seg in path.split("/") {
    let s = seg.to_owned()
    if s.is_empty() || s == "." {
      continue
    }
    if s == ".." && !parts.is_empty() && parts[parts.length() - 1] != ".." {
      ignore(parts.pop())
    } else {
      parts.push(s)
    }
  }
  let body = parts.join("/")
  if leading_double {
    "//" + body
  } else if leading_single {
    "/" + body
  } else {
    body
  }
}

///|
/// Verify that every tracked path in a Git tree belongs exclusively to a
/// dedicated factory-ledger branch (never an empty unrelated branch or a
/// product branch such as `main` or `release`). Requires `.factory-ledger` or
/// at least one valid `changes/<change-id>/events.jsonl`, and rejects any
/// non-ledger file.
pub fn is_ledger_branch_tree(tracked_paths : ReadOnlyArray[String]) -> Bool {
  if tracked_paths.is_empty() {
    return false
  }
  let mut has_marker_or_change = false
  for path in tracked_paths {
    if path == ".factory-ledger" {
      has_marker_or_change = true
      continue
    }
    if path == ".gitignore" {
      continue
    }
    if path.has_prefix("changes/") {
      let rest = path[8:].to_owned()
      let parts = rest.split("/").map(s => s.to_owned()).collect()
      if parts.length() == 2 &&
        (parts[1] == "events.jsonl" || parts[1] == "manifest.json") {
        let valid_id = try {
          ignore(@factory.ChangeId(parts[0]))
          true
        } catch {
          _ => false
        }
        if valid_id {
          if parts[1] == "events.jsonl" {
            has_marker_or_change = true
          }
          continue
        }
      }
    }
    return false
  }
  has_marker_or_change
}

///|
/// Verify that an append-only remote sequence `remote_events` preserves every
/// committed event in `local_events` (same EventIds and identical payloads in
/// exact relative order) before allowing a fast-forward adoption (HAR-3).
pub fn remote_preserves_local_events(
  local_events : ReadOnlyArray[@factory.IdentifiedEvent],
  remote_events : ReadOnlyArray[@factory.IdentifiedEvent],
) -> Bool {
  if local_events.length() > remote_events.length() {
    return false
  }
  let mut r_idx = 0
  for local_item in local_events {
    let mut matched = false
    while r_idx < remote_events.length() {
      let remote_item = remote_events[r_idx]
      r_idx += 1
      if remote_item.event_id() == local_item.event_id() {
        if remote_item.event() != local_item.event() {
          return false
        }
        matched = true
        break
      }
    }
    if !matched {
      return false
    }
  }
  true
}

///|
/// Inspect the machine-readable stdout of `git push --porcelain` and return
/// `true` when Git reported a rejected ref update (`!\t...`), independent of
/// OS/Git locale settings.
pub fn is_porcelain_push_rejected(porcelain_stdout : String) -> Bool {
  for line in porcelain_stdout.split("\n") {
    if line.has_prefix("!\t") {
      return true
    }
  }
  false
}
