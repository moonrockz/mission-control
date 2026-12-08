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
/// Parse the output of `git rev-parse --local-env-vars` into non-empty names.
pub fn parse_git_local_env_vars(
  exit_code : Int32,
  stdout : String,
) -> Result[ReadOnlyArray[String], String] {
  if exit_code != 0 {
    return Err(
      "git rev-parse --local-env-vars failed with exit code \{exit_code}",
    )
  }
  let names = stdout
    .split("\n")
    .map(s => s.trim().to_owned())
    .filter(s => !s.is_empty())
    .collect()
  if names.is_empty() {
    return Err("git rev-parse --local-env-vars returned no variable names")
  }
  Ok(ReadOnlyArray::from_array(names))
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
  let normalized : Array[String] = match host {
    Posix => local_names.iter().collect()
    Windows => local_names.iter().map(s => s.to_upper()).collect()
  }
  let filtered : Map[String, String] = Map([])
  for key, value in inherited {
    let probe = match host {
      Posix => key
      Windows => key.to_upper()
    }
    if !normalized.contains(probe) {
      filtered[key] = value
    }
  }
  filtered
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
