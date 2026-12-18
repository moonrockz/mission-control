// Server-side AI agent authoring actions: pre-turn lossless-UTF-8 base
// snapshots, action-specific context packing + live `FindingRef` resolution,
// physical `real_path` containment + action write-scope enforcement,
// real-workspace post-turn overlay verification, shared `rule_plan.mbt`
// policy/fixture hydration, git-aware pre/post checkout manifest diffs with
// changed-file verification, canonical cross-instance workspace lockfile
// coordination, exclusive-create (`O_EXCL`) atomic proposal application with
// segment-by-segment containment-checked `mkdir`, and automatic + retry
// idempotent crash recovery (`AUTH-1`..`AUTH-4`).

///|
/// Maximum per-file size read during fallback non-git checkout manifest scans
/// (2 MiB) so binary blobs never exhaust memory.
let max_manifest_file_bytes : Int64 = 2_097_152L

///|
/// Maximum number of files captured in a checkout manifest before returning
/// `ManifestScanStatus::Truncated`.
let max_manifest_file_count : Int32 = 2000

///|
/// Maximum milliseconds to wait for the cross-instance workspace apply lock.
let workspace_apply_lock_timeout_ms : Int32 = 10_000

///|
fn proposal_admission_to_dto(
  a : @agents_core.ProposalAdmissionState,
) -> @app.ProposalAdmissionStateDto {
  match a {
    PendingVerification => PendingVerification
    Eligible => Eligible
    BlockedByVerification(reason) => BlockedByVerification(reason~)
    Applying => Applying
    Applied => Applied
    Stale => Stale
    Superseded => Superseded
  }
}

///|
fn proposal_admission_from_dto(
  a : @app.ProposalAdmissionStateDto,
) -> @agents_core.ProposalAdmissionState {
  match a {
    PendingVerification => PendingVerification
    Eligible => Eligible
    BlockedByVerification(reason~) => BlockedByVerification(reason)
    Applying => Applying
    Applied => Applied
    Stale => Stale
    Superseded => Superseded
  }
}

///|
fn verification_status_to_dto(
  s : @agents_core.VerificationStatus,
) -> @app.AgentVerificationStatusDto {
  match s {
    Passed => Passed
    PassedWithWarnings => PassedWithWarnings
    Failed => Failed
  }
}

///|
fn verification_status_from_dto(
  s : @app.AgentVerificationStatusDto,
) -> @agents_core.VerificationStatus {
  match s {
    Passed => Passed
    PassedWithWarnings => PassedWithWarnings
    Failed => Failed
  }
}

///|
fn verification_domain_to_dto(
  d : @agents_core.VerificationDomain,
) -> @app.AgentVerificationDomainDto {
  match d {
    Okf => Okf
    Ears => Ears
    Rdf => Rdf
    Rego => Rego
    Rubric => Rubric
  }
}

///|
fn verification_domain_from_dto(
  d : @app.AgentVerificationDomainDto,
) -> @agents_core.VerificationDomain {
  match d {
    Okf => Okf
    Ears => Ears
    Rdf => Rdf
    Rego => Rego
    Rubric => Rubric
  }
}

///|
fn verification_report_to_dto(
  r : @agents_core.VerificationReport,
) -> @app.AgentVerificationReportDto {
  let checks : Array[@app.AgentVerificationCheckDto] = []
  for c in r.checks() {
    checks.push({
      id: c.id(),
      domain: verification_domain_to_dto(c.domain()),
      status: verification_status_to_dto(c.status()),
      message: c.message(),
      path: c.path(),
    })
  }
  let score_delta : @app.AgentScoreDeltaDto? = match r.score_delta() {
    Some(sd) =>
      Some({
        before: sd.before().to_string(),
        after: sd.after().to_string(),
        delta: sd.delta().to_string(),
        resolved_findings: sd.resolved_findings().to_int(),
        new_findings: sd.new_findings().to_int(),
      })
    None => None
  }
  { status: verification_status_to_dto(r.status()), checks, score_delta, }
}

///|
/// Converts a wire verification report DTO into a validated domain
/// `VerificationReport`, raising `Refusal` if any check or decimal score delta
/// is malformed (never silently dropping invalid checks).
fn verification_report_from_dto(
  r : @app.AgentVerificationReportDto,
) -> @agents_core.VerificationReport raise Refusal {
  let checks : Array[@agents_core.VerificationCheck] = []
  for c in r.checks {
    let vc = @agents_core.VerificationCheck(
      id=c.id,
      domain=verification_domain_from_dto(c.domain),
      status=verification_status_from_dto(c.status),
      message=c.message,
      path=c.path,
    ) catch {
      err =>
        raise Refusal(
          "Invalid verification check '\{c.id}': \{@debug.to_string(err)}",
        )
    }
    checks.push(vc)
  }
  let score_delta : @agents_core.ScoreDelta? = match r.score_delta {
    Some(sd) => {
      let before = @numerics.Decimal(sd.before) catch {
        err =>
          raise Refusal(
            "Invalid before score decimal '\{sd.before}': \{@debug.to_string(err)}",
          )
      }
      let after = @numerics.Decimal(sd.after) catch {
        err =>
          raise Refusal(
            "Invalid after score decimal '\{sd.after}': \{@debug.to_string(err)}",
          )
      }
      let _ = @numerics.Decimal(sd.delta) catch {
        err =>
          raise Refusal(
            "Invalid score delta decimal '\{sd.delta}': \{@debug.to_string(err)}",
          )
      }
      let resolved = @agents_core.NonNegCount(sd.resolved_findings) catch {
        err =>
          raise Refusal(
            "Invalid resolved_findings count: \{@debug.to_string(err)}",
          )
      }
      let added = @agents_core.NonNegCount(sd.new_findings) catch {
        err =>
          raise Refusal("Invalid new_findings count: \{@debug.to_string(err)}")
      }
      let sd_val = @agents_core.ScoreDelta(
        before~,
        after~,
        resolved_findings=resolved,
        new_findings=added,
      ) catch {
        err =>
          raise Refusal(
            "Invalid score delta arithmetic: \{@debug.to_string(err)}",
          )
      }
      Some(sd_val)
    }
    None => None
  }
  @agents_core.VerificationReport(
    status=verification_status_from_dto(r.status),
    checks=ReadOnlyArray::from_array(checks),
    score_delta~,
  )
}

///|
fn proposal_to_dto(p : @agents_core.Proposal) -> @app.AgentProposalDto {
  {
    proposal_id: p.proposal_id().as_string(),
    turn_id: p.turn_id().as_string(),
    target_path: p.target_path(),
    base_fingerprint: p.base_fingerprint(),
    content_digest: p.content_digest(),
    summary: p.summary(),
    proposed_content: p.proposed_content(),
    admission: proposal_admission_to_dto(p.admission()),
  }
}

///|
fn target_workspace_id_of_dto(target : @app.AgentActionTargetDto) -> String {
  match target {
    WorkspaceTarget(workspace_id~)
    | DocumentPath(workspace_id~, ..)
    | ResourceTarget(workspace_id~, ..)
    | PartRange(workspace_id~, ..)
    | FindingRef(workspace_id~, ..)
    | DictionaryTarget(workspace_id~, ..)
    | RulePackTarget(workspace_id~, ..) => workspace_id
    ProductForm(form) => form.workspace.workspace.to_string()
  }
}

///|
fn subject_ref_from_target_dto(
  target : @app.AgentActionTargetDto,
  workspace_id : String,
) -> @agents_core.SubjectRef raise Refusal {
  match target {
    WorkspaceTarget(..) => Workspace(workspace_id~)
    DocumentPath(path~, ..) => DocumentPath(workspace_id~, path~)
    ResourceTarget(resource_id~, ..) => ResourceId(workspace_id~, resource_id~)
    PartRange(path~, part_id~, ..) => PartRange(workspace_id~, path~, part_id~)
    FindingRef(
      document_path~,
      document_fingerprint~,
      rule_id~,
      part_id_or_ordinal~,
      occurrence_index~,
      ..
    ) => {
      let occ = @agents_core.NonNegCount(occurrence_index) catch {
        err =>
          raise Refusal(
            "Invalid occurrence_index in FindingRef: \{@debug.to_string(err)}",
          )
      }
      FindingRef(
        workspace_id~,
        document_path~,
        document_fingerprint~,
        rule_id~,
        part_id_or_ordinal~,
        occurrence_index=occ,
      )
    }
    DictionaryTarget(graph_id~, ..) =>
      DictionaryTarget(workspace_id~, graph_id~)
    RulePackTarget(pack_path~, ..) => RulePackTarget(workspace_id~, pack_path~)
    ProductForm(_) => Workspace(workspace_id~)
  }
}

///|
fn target_dto_from_subject_ref(
  target : @agents_core.SubjectRef,
) -> @app.AgentActionTargetDto {
  match target {
    Workspace(workspace_id~) => WorkspaceTarget(workspace_id~)
    DocumentPath(workspace_id~, path~) => DocumentPath(workspace_id~, path~)
    ResourceId(workspace_id~, resource_id~) =>
      ResourceTarget(workspace_id~, resource_id~)
    PartRange(workspace_id~, path~, part_id~) =>
      PartRange(workspace_id~, path~, part_id~)
    FindingRef(
      workspace_id~,
      document_path~,
      document_fingerprint~,
      rule_id~,
      part_id_or_ordinal~,
      occurrence_index~,
    ) =>
      FindingRef(
        workspace_id~,
        document_path~,
        document_fingerprint~,
        rule_id~,
        part_id_or_ordinal~,
        occurrence_index=occurrence_index.to_int(),
      )
    DictionaryTarget(workspace_id~, graph_id~) =>
      DictionaryTarget(workspace_id~, graph_id~)
    RulePackTarget(workspace_id~, pack_path~) =>
      RulePackTarget(workspace_id~, pack_path~)
  }
}

///|
/// The canonical workspace-relative file path for the writable local workspace
/// Data Dictionary graph (`urn:mc:dict:local`).
let local_dictionary_rel_path : String = ".mission-control/dictionary/local.ttl"

///|
/// The canonical graph identity for the writable in-tree workspace dictionary.
let local_dictionary_graph_id : String = "urn:mc:dict:local"

///|
/// Resolves the authorized relative workspace file path for a subject target.
///
/// For `DictionaryTarget(graph_id~)`:
/// - `None`, empty string, or `"urn:mc:dict:local"` resolves to
///   `.mission-control/dictionary/local.ttl` (provided the local graph is not
///   marked `ReadOnly` in `dict`).
/// - Any other graph identity containing `:` (such as a mounted dictionary URN
///   `urn:mc:dict:mount:<name>`, a read-only knowledge bundle graph URN, an
///   unknown IRI, or a Windows ADS path) is explicitly refused instead of being
///   silently retargeted to `.mission-control/dictionary/local.ttl`.
/// - Relative paths without `:` are returned verbatim for standard path and
///   scope validation.
fn resolve_authorized_rel_path_of_subject(
  target : @agents_core.SubjectRef,
  dict~ : @app.WorkspaceDictionary? = None,
) -> Result[String, String] {
  match target {
    DocumentPath(path~, ..) => Ok(path)
    PartRange(path~, ..) => Ok(path)
    FindingRef(document_path~, ..) => Ok(document_path)
    DictionaryTarget(graph_id~, ..) =>
      match graph_id {
        None => Ok(local_dictionary_rel_path)
        Some(raw) => {
          let trimmed = raw.trim().to_owned()
          if trimmed.is_empty() || trimmed == local_dictionary_graph_id {
            if dict is Some(d) {
              for g in d.graphs {
                if g.id == local_dictionary_graph_id && g.access is ReadOnly {
                  return Err(
                    "Dictionary graph '\{g.name}' ('\{g.id}') is read-only and cannot be targeted by AuthorDataDictionary.",
                  )
                }
              }
            }
            Ok(local_dictionary_rel_path)
          } else if trimmed.contains(":") {
            if dict is Some(d) {
              for g in d.graphs {
                if g.id == trimmed {
                  if g.access is ReadOnly {
                    return Err(
                      "Dictionary graph '\{g.name}' ('\{g.id}') is read-only and cannot be targeted by AuthorDataDictionary.",
                    )
                  }
                  return Err(
                    "Dictionary graph '\{g.name}' ('\{g.id}') is not the writable in-workspace local dictionary ('\{local_dictionary_graph_id}') and cannot be targeted by AuthorDataDictionary.",
                  )
                }
              }
            }
            Err(
              "Dictionary graph '\{trimmed}' is not a writable local workspace dictionary graph. Target '\{local_dictionary_graph_id}' or a workspace-relative Turtle file under '.mission-control/dictionary/'.",
            )
          } else {
            Ok(trimmed)
          }
        }
      }
    RulePackTarget(pack_path~, ..) => Ok(pack_path)
    Workspace(..) | ResourceId(..) =>
      Err("Session target does not authorize a concrete writable file path.")
  }
}

///|
fn parent_rel_of(rel_path : String) -> String? {
  match rel_path.rev_find("/") {
    Some(idx) if idx > 0 => Some(rel_path[:idx].to_owned())
    _ => None
  }
}

///|
/// Verifies physical `real_path` containment of `rel_path` inside `ws_folder`.
/// Checks every existing ancestor directory AND rejects symlinks at the target
/// path itself (preventing symlink escapes and parent symlink swap attacks).
async fn verify_physical_workspace_target(
  ws_folder : @core.FolderPath,
  rel_path : String,
) -> Result[(@core.AuthoringRelPath, String, @core.FolderPath), String] noraise {
  let platform = ws_folder.platform()
  let clean_rel = @core.AuthoringRelPath(rel_path, platform) catch {
    err => return Err(err.message())
  }
  let root_real_str = @fs.realpath(ws_folder.to_string()) catch {
    err =>
      return Err(
        "Could not resolve workspace root physical path: \{reason_of(err)}",
      )
  }
  let root_real = @core.FolderPath(root_real_str, platform) catch {
    _ => return Err("Workspace physical root '\{root_real_str}' is invalid.")
  }
  let segs = clean_rel.as_str().split("/").map(s => s.to_owned()).collect()
  let mut cur_fp = ws_folder
  for i = 0; i < segs.length() - 1; i = i + 1 {
    cur_fp = @core.FolderPath::resolve(segs[i], cur_fp) catch {
      _ =>
        return Err(
          "Refused target '\{clean_rel.as_str()}': invalid parent path segment '\{segs[i]}'.",
        )
    }
    let cur_str = cur_fp.to_string()
    let exists = @fs.exists(cur_str) catch { _ => false }
    if exists {
      let k = @fs.kind(cur_str, follow_symlink=false) catch {
        err =>
          return Err(
            "Could not inspect parent directory '\{cur_str}': \{reason_of(err)}",
          )
      }
      if k is SymLink {
        return Err(
          "Refused target '\{clean_rel.as_str()}': parent path segment '\{segs[i]}' is a symlink.",
        )
      }
      let p_real_str = @fs.realpath(cur_str) catch {
        err =>
          return Err(
            "Could not resolve physical parent directory '\{cur_str}': \{reason_of(err)}",
          )
      }
      let p_real = @core.FolderPath(p_real_str, platform) catch {
        _ => return Err("Physical parent path '\{p_real_str}' is invalid.")
      }
      if !@core.is_physical_path_within_root(root_real, p_real) {
        return Err(
          "Refused target '\{clean_rel.as_str()}': physical parent escapes workspace root.",
        )
      }
    }
  }
  let target_fp = @core.FolderPath::resolve(clean_rel.as_str(), ws_folder) catch {
    _ =>
      return Err("Refused target '\{clean_rel.as_str()}': invalid target path.")
  }
  let target_abs = target_fp.to_string()
  let target_exists = @fs.exists(target_abs) catch { _ => false }
  if target_exists {
    let tk = @fs.kind(target_abs, follow_symlink=false) catch {
      err =>
        return Err(
          "Could not inspect target file '\{clean_rel.as_str()}': \{reason_of(err)}",
        )
    }
    if tk is SymLink {
      return Err(
        "Refused target '\{clean_rel.as_str()}': target path is a symlink.",
      )
    }
    if !(tk is Regular) {
      return Err(
        "Refused target '\{clean_rel.as_str()}': target path is not a regular file.",
      )
    }
    let t_real_str = @fs.realpath(target_abs) catch {
      err =>
        return Err(
          "Could not resolve physical target path '\{clean_rel.as_str()}': \{reason_of(err)}",
        )
    }
    let t_real = @core.FolderPath(t_real_str, platform) catch {
      _ => return Err("Physical target path '\{t_real_str}' is invalid.")
    }
    if !@core.is_physical_path_within_root(root_real, t_real) {
      return Err(
        "Refused target '\{clean_rel.as_str()}': physical file path escapes workspace root.",
      )
    }
  }
  Ok((clean_rel, target_abs, root_real))
}

///|
/// Creates missing parent directories one segment at a time inside `ws_folder`,
/// verifying physical symlink containment BEFORE creating or traversing each
/// directory so a swapped parent symlink can never create directories outside
/// the workspace root.
async fn ensure_contained_parent_dirs(
  ws_folder : @core.FolderPath,
  clean_rel : @core.AuthoringRelPath,
  root_real : @core.FolderPath,
) -> Result[Unit, String] noraise {
  let platform = ws_folder.platform()
  let segs = clean_rel.as_str().split("/").map(s => s.to_owned()).collect()
  let mut cur_fp = ws_folder
  for i = 0; i < segs.length() - 1; i = i + 1 {
    cur_fp = @core.FolderPath::resolve(segs[i], cur_fp) catch {
      _ =>
        return Err(
          "Refused parent directory segment '\{segs[i]}' for '\{clean_rel.as_str()}'.",
        )
    }
    let cur_str = cur_fp.to_string()
    let exists = @fs.exists(cur_str) catch { _ => false }
    if exists {
      let k = @fs.kind(cur_str, follow_symlink=false) catch {
        err => return Err("Could not inspect '\{cur_str}': \{reason_of(err)}")
      }
      if k is SymLink || !(k is Directory) {
        return Err(
          "Refused parent segment '\{segs[i]}': path is a symlink or non-directory.",
        )
      }
      let p_real_str = @fs.realpath(cur_str) catch {
        err => return Err("Could not resolve '\{cur_str}': \{reason_of(err)}")
      }
      let p_real = @core.FolderPath(p_real_str, platform) catch {
        _ => return Err("Invalid physical parent path '\{p_real_str}'.")
      }
      if !@core.is_physical_path_within_root(root_real, p_real) {
        return Err(
          "Refused parent segment '\{segs[i]}': physical directory escapes workspace root.",
        )
      }
    } else {
      @fs.mkdir(cur_str, recursive=false, allow_exist=true) catch {
        err =>
          return Err(
            "Could not create directory '\{cur_str}': \{reason_of(err)}",
          )
      }
      let p_real_str = @fs.realpath(cur_str) catch {
        err =>
          return Err(
            "Could not verify created directory '\{cur_str}': \{reason_of(err)}",
          )
      }
      let p_real = @core.FolderPath(p_real_str, platform) catch {
        _ => return Err("Invalid physical directory path '\{p_real_str}'.")
      }
      if !@core.is_physical_path_within_root(root_real, p_real) {
        return Err(
          "Refused created directory '\{segs[i]}': escapes workspace root.",
        )
      }
    }
  }
  Ok(())
}

///|
/// Frozen real-workspace scoring & rule-plan snapshot captured before a turn
/// so post-turn document and Rego verification match on-disk `read_scorecard`
/// and `read_rule_plan` coherently.
priv struct FrozenWorkspaceEvalSnapshot {
  workspace_id : @app.WorkspaceId
  loaded : LoadedWorkspaceRulePlans
  overlay_bundles : ReadOnlyArray[@core.OverlayBundleSnapshot]
  intent : @app.WorkspaceIntent
  dict : @app.WorkspaceDictionary
  workflow : @core.WorkspaceWorkflow
  rule_plan_limits : @core.RulePlanLimits
}

///|
/// Metadata captured before launching an authoring or direct-write turn so
/// post-turn verification uses the exact frozen pre-turn snapshot.
priv struct AuthoringTurnSnapshot {
  action : @core.AuthoringAction
  workspace_id : @app.WorkspaceId
  ws_folder : @core.FolderPath
  ws_real_root : @core.FolderPath
  authorized_target_rel : @core.AuthoringRelPath?
  base_fingerprint : String?
  before_text : String?
  pre_manifest : (Map[String, String], @core.ManifestScanStatus)?
  had_worktree_binding : Bool
  is_isolated_worktree : Bool
  workspace_eval : FrozenWorkspaceEvalSnapshot?
  /// The milestone and the list of work of a `link-work` turn.
  link_work : LinkWorkSnapshot?
  /// The project, known work, and active links of a `repair-records` turn.
  repair_records : RepairRecordsSnapshot?
}

///|
/// What a `link-work` turn can suggest. The list is from the start of the turn.
priv struct LinkWorkSnapshot {
  milestone_id : @app.WireMilestoneId
  title : String
  listed : ReadOnlyArray[@app.LinkCandidate]
}

///|
/// Checks whether `dir` is inside a Git worktree and, if so, lists all tracked
/// and non-ignored untracked paths (`git ls-files --cached --others --exclude-standard -z`).
async fn git_non_ignored_rel_paths(dir : String) -> Array[String]? noraise {
  let env : Map[String, String] = Map([
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", "/dev/null"),
  ])
  let (code, stdout_data, _) = @process.collect_output(
    "git",
    ["-C", dir, "ls-files", "--cached", "--others", "--exclude-standard", "-z"],
    extra_env=env,
    inherit_env=true,
    no_console_window=true,
  ) catch {
    _ => return None
  }
  if code != 0 {
    return None
  }
  let text = @utf8.decode_lossy(stdout_data.binary())
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for raw in text.split("\u{0000}") {
    let p = raw.to_owned()
    if !p.is_empty() && !seen.contains(p) {
      seen[p] = true
      out.push(p)
    }
  }
  Some(out)
}

///|
/// Runs `git status --porcelain=v1 -z -uall` in a freshly created isolated
/// worktree to obtain exact turn changes relative to `HEAD` without picking up
/// dirty or untracked files from the main checkout.
async fn git_fresh_worktree_changes(
  worktree_dir : String,
  platform : @core.Platform,
) -> Array[@core.ManifestFileChange]? noraise {
  let env : Map[String, String] = Map([
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", "/dev/null"),
  ])
  let (code, stdout_data, _) = @process.collect_output(
    "git",
    ["-C", worktree_dir, "status", "--porcelain=v1", "-z", "-uall"],
    extra_env=env,
    inherit_env=true,
    no_console_window=true,
  ) catch {
    _ => return None
  }
  if code != 0 {
    return None
  }
  let wt_fp = @core.FolderPath(worktree_dir, platform) catch {
    _ => return None
  }
  let text = @utf8.decode_lossy(stdout_data.binary())
  let tokens : Array[String] = []
  for raw in text.split("\u{0000}") {
    let t = raw.to_owned()
    if !t.is_empty() {
      tokens.push(t)
    }
  }
  let changes : Array[@core.ManifestFileChange] = []
  let mut idx = 0
  while idx < tokens.length() {
    let entry = tokens[idx]
    idx += 1
    if entry.length() < 4 {
      continue
    }
    let xy = entry[:2].to_owned()
    let path = entry[3:].to_owned()
    let fp_of = async fn(rel : String) -> String noraise {
      let full = @core.FolderPath::resolve(rel, wt_fp) catch {
        _ => return "fnv1a64:0000000000000000:0"
      }
      let sz = @fs.file_size(full.to_string()) catch {
        _ => return "fnv1a64:0000000000000000:0"
      }
      if sz > max_manifest_file_bytes {
        return "size:\{sz}"
      }
      let b = @fs.read_file(full.to_string()).binary() catch {
        _ => return "fnv1a64:0000000000000000:0"
      }
      @core.raw_byte_fingerprint(b)
    }
    if xy.contains("R") && idx < tokens.length() {
      let from_path = tokens[idx]
      idx += 1
      let fp = fp_of(path)
      changes.push(Renamed(from_path~, to_path=path, fingerprint=fp))
    } else if xy == "??" || xy.contains("A") {
      let fp = fp_of(path)
      changes.push(Added(path~, fingerprint=fp))
    } else if xy.contains("D") {
      changes.push(Deleted(path~, fingerprint="deleted"))
    } else {
      let fp = fp_of(path)
      changes.push(
        Modified(path~, before_fingerprint="head", after_fingerprint=fp),
      )
    }
  }
  Some(changes)
}

///|
/// Captures a bounded checkout file manifest (`relative_path -> fingerprint`),
/// preferring `git ls-files --cached --others --exclude-standard -z` so ignored
/// build directories (`_build`, `node_modules`) are never scanned, enforcing a
/// per-file size cap, and returning explicit `ManifestScanStatus::Truncated`
/// if `max_files` is reached.
async fn capture_checkout_manifest(
  root_dir : String,
  platform : @core.Platform,
  max_files~ : Int32 = max_manifest_file_count,
) -> (Map[String, String], @core.ManifestScanStatus) noraise {
  let manifest : Map[String, String] = Map([])
  let root_fp = @core.FolderPath(root_dir, platform) catch {
    _ => return (manifest, Complete)
  }
  let mut status : @core.ManifestScanStatus = Complete
  match git_non_ignored_rel_paths(root_dir) {
    Some(rel_paths) => {
      let mut count = 0
      for rel in rel_paths {
        if count >= max_files {
          status = Truncated(limit=max_files)
          break
        }
        let full_fp = @core.FolderPath::resolve(rel, root_fp) catch {
          _ => continue
        }
        let full = full_fp.to_string()
        let k = @fs.kind(full, follow_symlink=false) catch { _ => continue }
        if !(k is Regular) {
          continue
        }
        let sz = @fs.file_size(full) catch { _ => continue }
        if sz > max_manifest_file_bytes {
          manifest[rel] = "size:\{sz}"
        } else {
          let bytes = @fs.read_file(full).binary() catch { _ => continue }
          manifest[rel] = @core.raw_byte_fingerprint(bytes)
        }
        count += 1
      }
      return (manifest, status)
    }
    None => ()
  }
  // Fallback bounded walk for non-git workspaces (skips `.git`, `_build`, `node_modules`, `target`).
  let count : Ref[Int32] = Ref(0)
  let truncated : Ref[Bool] = Ref(false)
  let stack : Array[(String, String)] = [(root_dir, "")]
  while !stack.is_empty() && !truncated.val {
    guard stack.pop() is Some((abs_dir, rel_prefix)) else { break }
    let entries = @fs.readdir(abs_dir, include_hidden=true, sort=true) catch {
      _ => continue
    }
    for name in entries {
      if name == ".git" ||
        name == "." ||
        name == ".." ||
        name == "_build" ||
        name == "node_modules" ||
        name == "target" {
        continue
      }
      if count.val >= max_files {
        truncated.val = true
        break
      }
      let child_rel = if rel_prefix.is_empty() {
        name
      } else {
        "\{rel_prefix}/\{name}"
      }
      let child_fp = @core.FolderPath::resolve(child_rel, root_fp) catch {
        _ => continue
      }
      let child_abs = child_fp.to_string()
      let k = @fs.kind(child_abs, follow_symlink=false) catch { _ => continue }
      match k {
        Directory => stack.push((child_abs, child_rel))
        Regular => {
          let sz = @fs.file_size(child_abs) catch { _ => continue }
          if sz > max_manifest_file_bytes {
            manifest[child_rel] = "size:\{sz}"
          } else {
            let bytes = @fs.read_file(child_abs).binary() catch {
              _ => continue
            }
            manifest[child_rel] = @core.raw_byte_fingerprint(bytes)
          }
          count.val += 1
        }
        _ => ()
      }
    }
  }
  if truncated.val {
    status = Truncated(limit=max_files)
  }
  (manifest, status)
}

///|
/// Builds a frozen real-workspace rule-plan, bundle, intent, dictionary, and
/// workflow snapshot using the exact `load_workspace_rule_plans` +
/// `evaluate_all_scorecards` machinery.
async fn App::freeze_workspace_eval_snapshot(
  self : App,
  ws_id : @app.WorkspaceId,
  ws_folder : @core.FolderPath,
) -> FrozenWorkspaceEvalSnapshot raise Refusal {
  let paths = CommentsPaths(ws_folder)
  let listings = Listings(paths)
  let empty_dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let loaded_base = load_workspace_rule_plans(
    paths,
    listings,
    dictionary=empty_dict,
    limits=self.classifier_limits.val,
    on_policy_file_read?=self.on_policy_file_read.val,
    extensions=self.extensions,
  )
  let shared_views = self.prebuild_request_views(ws_id, loaded_base)
  let adapter_ctx = make_server_intent_adapter_context(
    ws_id,
    loaded_base,
    shared_views~,
  )
  let adapters : Array[&@intent.IntentAdapter] = [
    @core.OpenSpecIntentAdapter(context=adapter_ctx) as &@intent.IntentAdapter,
  ]
  let intent = answer(
    @core.inspect_workspace_intent(ws_id, ws_folder, adapters~),
    self.machine,
  )
  let loaded_dict = self.read_dictionary_for_folder(ws_id, ws_folder, intent)
  let dict = loaded_dict.dictionary
  let workflow = read_workspace_workflow(paths, listings)
  let dictionary = @core.DictionaryProfile::of_workspace(dict, intent)
  let planning = if loaded_base.uses_planning() {
    let sources = self.sources_for_folder(ws_id, ws_folder)
    let products = answer(
      @core.load_workspace_product_bundles(
        ws_folder,
        sources,
        types=loaded_dict.types,
      ),
      self.machine,
    )
    Some(
      products.planning_workspace(run_dir=folder => {
        @core.workspace_run_dir(ws_folder, folder)
      }),
    )
  } else {
    None
  }
  let loaded = loaded_base.with_dictionary(
    dictionary,
    types=loaded_dict.types,
    planning?,
  )
  let overlay_bundles : Array[@core.OverlayBundleSnapshot] = []
  for b in loaded.bundles {
    let files : Array[(String, String)] = []
    for doc in b.bundle.documents() {
      files.push((doc.store_path().to_string(), doc.text()))
    }
    overlay_bundles.push(
      @core.OverlayBundleSnapshot(
        root_rel=b.root_rel,
        label=b.bundle.label().to_string(),
        files=files[:],
        plan=b.plan,
      ),
    )
  }
  {
    workspace_id: ws_id,
    loaded,
    overlay_bundles: ReadOnlyArray::from_array(overlay_bundles),
    intent,
    dict,
    workflow,
    rule_plan_limits: self.rule_plan_limits.val,
  }
}

///|
/// The sources that the server finds for a folder.
async fn App::sources_for_folder(
  self : App,
  ws_id : @app.WorkspaceId,
  ws_folder : @core.FolderPath,
) -> @core.DomainWorkspaceSources noraise {
  let cfg = answer(
    @core.load_workspace_mounts(Some(ws_id), Some(ws_folder), self.host_env),
    self.machine,
  )
  answer(
    @core.compose_workspace_sources(
      ws_id,
      ws_folder,
      self.source_adapters,
      self.mount_providers,
      cfg.mounts,
      cfg.source_problems(),
      plan=cfg.plan,
    ),
    self.machine,
  )
}

///|
/// Reads workspace dictionary graphs directly from `ws_folder` (works for both
/// registered project workspaces and standalone CLI folder paths), including
/// configured mounts so mounted/read-only graph identities are accurately known.
async fn App::read_dictionary_for_folder(
  self : App,
  ws_id : @app.WorkspaceId,
  ws_folder : @core.FolderPath,
  intent : @app.WorkspaceIntent,
) -> @core.LoadedDictionary noraise {
  let composed = self.sources_for_folder(ws_id, ws_folder)
  answer(
    @core.load_workspace_dictionary(ws_id, ws_folder, composed, intent),
    self.machine,
  )
}

///|
/// Evaluates the pre-turn scorecard for one document inside a frozen snapshot.
fn evaluate_frozen_document_scorecard(
  snap : FrozenWorkspaceEvalSnapshot,
  rel_path : String,
  raw_text : String,
) -> @app.ScorecardReply? {
  let eval_res : Result[@core.WorkspaceScorecards, @scoring.ScoringError] = Ok(
    @core.evaluate_workspace_scorecards(
      workspace=snap.workspace_id,
      intent=snap.intent,
      dict=snap.dict,
      workflow=snap.workflow,
      root_plan=snap.loaded.root_plan,
      bundles=snap.loaded.bundles[:],
      stray_docs=[(rel_path, raw_text)],
      lexicon?=snap.loaded.lexicon,
      limits=snap.loaded.limits,
      root_extra_problems=snap.loaded.root_extra_problems[:],
    ),
  ) catch {
    err => Err(err)
  }
  match eval_res {
    Ok(sc) => sc.doc_replies.get(rel_path)
    Err(_) => None
  }
}

///|
fn extract_markdown_outline(text : String) -> Array[String] {
  let out : Array[String] = []
  for raw_line in text.split("\n") {
    let trimmed = raw_line.trim().to_owned()
    if trimmed.has_prefix("#") {
      out.push(trimmed)
    }
  }
  out
}

///|
/// Prepares action-specific bounded context and freezes the pre-turn
/// lossless-UTF-8 raw-byte base snapshot and real workspace evaluation snapshot
/// before spawning an authoring or direct-write turn.
async fn App::prepare_authoring_turn(
  self : App,
  action : @core.AuthoringAction,
  target : @agents_core.SubjectRef,
  target_dto : @app.AgentActionTargetDto,
  prompt : @agents_core.PromptText,
  workspace_id_str : String,
  ws_folder : @core.FolderPath,
  mutation_policy : @agents_core.MutationPolicy,
  worktree_binding : @agents_core.WorktreeBinding?,
  advisory_paths : Array[@core.FolderPath],
  allow_finding_refresh~ : Bool = false,
) -> (@agents_core.ContextPacket, AuthoringTurnSnapshot) raise Refusal {
  let ws_id = @app.WorkspaceId(workspace_id_str) catch {
    _ => @core.workspace_id_of(ws_folder)
  }
  let platform = ws_folder.platform()
  let ws_real_str = @fs.realpath(ws_folder.to_string()) catch {
    err =>
      raise Refusal(
        "Could not resolve physical workspace root: \{reason_of(err)}",
      )
  }
  let ws_real_root = @core.FolderPath(ws_real_str, platform) catch {
    _ => raise Refusal("Workspace physical root '\{ws_real_str}' is invalid.")
  }
  // Fail closed on read-only actions BEFORE capturing a checkout manifest so
  // refused write-policy calls never scan or hash workspace files.
  if action == LinkWork && mutation_policy != ReadOnly {
    raise Refusal(
      "The action 'link-work' is read-only. Start it with the policy ReadOnly.",
    )
  }
  if action == RepairRecords && mutation_policy != ReadOnly {
    raise Refusal(
      "The action 'repair-records' is read-only. Start it with the policy ReadOnly.",
    )
  }
  // Pre-turn checkout manifest:
  // - WorkspaceWrite: capture from `ws_folder`
  // - IsolatedWorktree with existing binding: capture from `wb.checkout_root()`
  // - IsolatedWorktree on turn 1 (fresh worktree not yet created): capture from `ws_folder`
  //   as non-git fallback; for git worktrees post-turn uses `git status` on the fresh worktree.
  let pre_manifest : (Map[String, String], @core.ManifestScanStatus)? = match
    mutation_policy {
    WorkspaceWrite =>
      Some(capture_checkout_manifest(ws_folder.to_string(), platform))
    IsolatedWorktree =>
      match worktree_binding {
        Some(wb) =>
          Some(capture_checkout_manifest(wb.checkout_root(), platform))
        None => Some(capture_checkout_manifest(ws_folder.to_string(), platform))
      }
    ReadOnly => None
  }
  if action == General {
    let bytes = @utf8.encode(prompt.as_string()).length()
    let limit = @agents_core.ByteBudget::default().to_int()
    if bytes > limit {
      raise Refusal("Agent prompt exceeds the \{limit}-byte context budget.")
    }
    let ctx = @agents_core.ContextPacket(
      action_id=@agents_core.ActionId::general(),
      target~,
      prompt~,
      serialized_bytes=bytes,
    )
    return (
      ctx,
      {
        action,
        workspace_id: ws_id,
        ws_folder,
        ws_real_root,
        authorized_target_rel: None,
        base_fingerprint: None,
        before_text: None,
        pre_manifest,
        had_worktree_binding: worktree_binding is Some(_),
        is_isolated_worktree: mutation_policy == IsolatedWorktree,
        workspace_eval: None,
        link_work: None,
        repair_records: None,
      },
    )
  }
  if !action.supports_target(target_dto) {
    raise Refusal(
      "Action '\{action.as_id()}' does not support target kind \{@debug.to_string(@core.agent_action_target_kind(target_dto))}.",
    )
  }
  if action == LinkWork {
    if mutation_policy != ReadOnly {
      raise Refusal(
        "The action 'link-work' is read-only. Start it with the policy ReadOnly.",
      )
    }
    let (context, link_work) = self.prepare_link_work_turn(
      target, prompt, workspace_id_str,
    )
    return (
      context,
      {
        action,
        workspace_id: ws_id,
        ws_folder,
        ws_real_root,
        authorized_target_rel: None,
        base_fingerprint: None,
        before_text: None,
        pre_manifest: None,
        had_worktree_binding: false,
        is_isolated_worktree: false,
        workspace_eval: None,
        link_work: Some(link_work),
        repair_records: None,
      },
    )
  }
  if action == RepairRecords {
    if mutation_policy != ReadOnly {
      raise Refusal(
        "The action 'repair-records' is read-only. Start it with the policy ReadOnly.",
      )
    }
    let (context, repair_records) = self.prepare_repair_records_turn(
      target, prompt, workspace_id_str,
    )
    return (
      context,
      {
        action,
        workspace_id: ws_id,
        ws_folder,
        ws_real_root,
        authorized_target_rel: None,
        base_fingerprint: None,
        before_text: None,
        pre_manifest: None,
        had_worktree_binding: false,
        is_isolated_worktree: false,
        workspace_eval: None,
        link_work: None,
        repair_records: Some(repair_records),
      },
    )
  }
  let raw_rel = match resolve_authorized_rel_path_of_subject(target) {
    Ok(rel) => rel
    Err(reason) => {
      // For DictionaryTarget URN refusals, resolve workspace dictionary graphs
      // so the refusal names the actual read-only or mounted graph if known.
      if target is DictionaryTarget(..) {
        let frozen_for_err = self.freeze_workspace_eval_snapshot(
          ws_id, ws_folder,
        )
        match
          resolve_authorized_rel_path_of_subject(
            target,
            dict=Some(frozen_for_err.dict),
          ) {
          Ok(_) => raise Refusal(reason)
          Err(detailed) => raise Refusal(detailed)
        }
      }
      raise Refusal(reason)
    }
  }
  let (clean_rel, target_abs, verified_root) = match
    verify_physical_workspace_target(ws_folder, raw_rel) {
    Ok(triple) => triple
    Err(reason) => raise Refusal(reason)
  }
  // Freeze pre-turn raw-byte fingerprint and verify lossless UTF-8 if target exists.
  let mut base_fp : String? = None
  let mut before_text : String? = None
  let exists = @fs.exists(target_abs) catch { _ => false }
  if exists {
    let raw_bytes = @fs.read_file(target_abs).binary() catch {
      err =>
        raise Refusal(
          "Could not read authoring target '\{clean_rel.as_str()}': \{reason_of(err)}",
        )
    }
    guard @core.decode_lossless_utf8(raw_bytes) is Some(utf8_text) else {
      raise Refusal(
        "Refused authoring target '\{clean_rel.as_str()}': file is not valid lossless UTF-8.",
      )
    }
    base_fp = Some(@core.raw_byte_fingerprint(raw_bytes))
    before_text = Some(utf8_text)
  }
  let frozen_eval = self.freeze_workspace_eval_snapshot(ws_id, ws_folder)
  if target is DictionaryTarget(..) {
    match
      resolve_authorized_rel_path_of_subject(
        target,
        dict=Some(frozen_eval.dict),
      ) {
      Ok(_) => ()
      Err(reason) => raise Refusal(reason)
    }
  }
  let extra_sections : Array[@core.ContextSection] = []
  if !advisory_paths.is_empty() {
    let lines = advisory_paths.map(p => "- \{p.to_string()}").join("\n")
    extra_sections.push(
      @core.ContextSection(name="Advisory Workspace Paths", content=lines),
    )
  }
  let include_schema = mutation_policy == ReadOnly
  let packed = match action {
    AuthorDocument => {
      let doc_text = before_text.unwrap_or("")
      let outline = extract_markdown_outline(doc_text)
      let findings_summary = match
        evaluate_frozen_document_scorecard(
          frozen_eval,
          clean_rel.as_str(),
          doc_text,
        ) {
        Some(sc) =>
          sc.findings
          .iter()
          .map(f => "- [\{f.rule}] \{f.message} (-\{f.points.to_string()} pts)")
          .collect()
          .join("\n")
        None => ""
      }
      @core.pack_document_context(
        target=target_dto,
        target_rel_path=clean_rel,
        prompt=prompt.as_string(),
        document_content=doc_text,
        outline=outline[:],
        active_rules_summary="Workspace OKF, EARS, and Rubric rules are active.",
        current_findings_summary=findings_summary,
        extra_sections=extra_sections[:],
        include_proposal_schema=include_schema,
      ) catch {
        err => raise Refusal(err.message())
      }
    }
    ResolveFindings => {
      guard target_dto
        is FindingRef(
          workspace_id=target_ws,
          document_path~,
          document_fingerprint~,
          rule_id~,
          part_id_or_ordinal~,
          occurrence_index~,
        ) else {
        raise Refusal("ResolveFindings requires a FindingRef target.")
      }
      // Verify FindingRef fingerprint matches frozen on-disk target on initial
      // session starts. For explicit follow-up / rebase turns on an existing
      // session (`allow_finding_refresh == true`), re-evaluate against the
      // latest on-disk file so "Rebase draft on latest file" and post-apply
      // follow-ups can proceed cleanly.
      guard base_fp is Some(actual_fp) && before_text is Some(doc_text) else {
        raise Refusal(
          "FindingRef target '\{clean_rel.as_str()}' does not exist on disk.",
        )
      }
      let fingerprint_stale = !document_fingerprint.is_empty() &&
        document_fingerprint != actual_fp
      if fingerprint_stale && !allow_finding_refresh {
        raise Refusal(
          "Stale FindingRef for '\{clean_rel.as_str()}': expected fingerprint '\{document_fingerprint}', found '\{actual_fp}'.",
        )
      }
      guard evaluate_frozen_document_scorecard(
          frozen_eval,
          clean_rel.as_str(),
          doc_text,
        )
        is Some(sc) else {
        raise Refusal(
          "Could not evaluate workspace scorecard for FindingRef target '\{clean_rel.as_str()}'.",
        )
      }
      let refreshed_target : @app.AgentActionTargetDto = if fingerprint_stale {
        FindingRef(
          workspace_id=target_ws,
          document_path~,
          document_fingerprint=actual_fp,
          rule_id~,
          part_id_or_ordinal~,
          occurrence_index~,
        )
      } else {
        target_dto
      }
      match
        @core.resolve_finding_ref_in_scorecard(
          sc,
          doc_text,
          rule_id~,
          part_id_or_ordinal~,
          occurrence_index~,
        ) {
        Some(resolved_finding) =>
          @core.pack_resolve_findings_context(
            target=refreshed_target,
            target_rel_path=clean_rel,
            prompt=prompt.as_string(),
            finding=resolved_finding,
            full_document=doc_text,
            extra_sections=extra_sections[:],
            include_proposal_schema=include_schema,
          ) catch {
            err => raise Refusal(err.message())
          }
        None =>
          if allow_finding_refresh {
            let outline = extract_markdown_outline(doc_text)
            let findings_summary = sc.findings
              .iter()
              .map(f => {
                "- [\{f.rule}] \{f.message} (-\{f.points.to_string()} pts)"
              })
              .collect()
              .join("\n")
            @core.pack_document_context(
              target=DocumentPath(
                workspace_id=target_ws,
                path=clean_rel.as_str(),
              ),
              target_rel_path=clean_rel,
              prompt=prompt.as_string(),
              document_content=doc_text,
              outline=outline[:],
              active_rules_summary="Original finding (\{rule_id}) changed or was resolved on the latest file; rebase against current workspace OKF, EARS, and Rubric rules.",
              current_findings_summary=findings_summary,
              extra_sections=extra_sections[:],
              include_proposal_schema=include_schema,
            ) catch {
              err => raise Refusal(err.message())
            }
          } else {
            raise Refusal(
              "FindingRef (\{rule_id}, \{part_id_or_ordinal}, #\{occurrence_index}) was not found in '\{clean_rel.as_str()}'.",
            )
          }
      }
    }
    AuthorDataDictionary => {
      let vocab_summary = frozen_eval.dict.concepts
        .iter()
        .take(50)
        .map(c => "- \{c.pref_label} (\{c.iri})")
        .collect()
        .join("\n")
      let prose_summary = frozen_eval.dict.findings
        .iter()
        .take(30)
        .map(f => {
          "- [\{f.kind}] \{f.term} -> \{f.suggested_label} (\{f.document_path})"
        })
        .collect()
        .join("\n")
      @core.pack_dictionary_context(
        target=target_dto,
        target_rel_path=clean_rel,
        prompt=prompt.as_string(),
        rdf_content=before_text.unwrap_or(""),
        vocabulary_summary=vocab_summary,
        prose_audit_summary=prose_summary,
        extra_sections=extra_sections[:],
        include_proposal_schema=include_schema,
      ) catch {
        err => raise Refusal(err.message())
      }
    }
    AuthorRegoRule => {
      let layers_summary = "Root bundles: \{frozen_eval.loaded.bundles.length()}, policy files: \{frozen_eval.loaded.root_file_metas.length()}"
      @core.pack_rego_rule_context(
        target=target_dto,
        target_rel_path=clean_rel,
        prompt=prompt.as_string(),
        policy_content=before_text.unwrap_or(""),
        rule_plan_layers_summary=layers_summary,
        extra_sections=extra_sections[:],
        include_proposal_schema=include_schema,
      ) catch {
        err => raise Refusal(err.message())
      }
    }
    General | AssistForm | LinkWork | RepairRecords =>
      abort("General, AssistForm, LinkWork and RepairRecords are handled above")
  }
  let action_id = @agents_core.ActionId(action.as_id()) catch {
    err => raise Refusal("Invalid action id: \{@debug.to_string(err)}")
  }
  let context = @agents_core.ContextPacket(
    action_id~,
    target~,
    prompt~,
    system_context=packed.system_context(),
    serialized_bytes=packed.used_bytes(),
    omitted_sections=packed.omitted_sections(),
    output_schema=packed.output_schema(),
  )
  (
    context,
    {
      action,
      workspace_id: ws_id,
      ws_folder,
      ws_real_root: verified_root,
      authorized_target_rel: Some(clean_rel),
      base_fingerprint: base_fp,
      before_text,
      pre_manifest,
      had_worktree_binding: worktree_binding is Some(_),
      is_isolated_worktree: mutation_policy == IsolatedWorktree,
      workspace_eval: Some(frozen_eval),
      link_work: None,
      repair_records: None,
    },
  )
}

///|
/// Looks up any ADMIT-1 admission refusal recorded for `target_rel` in the
/// frozen `LoadedWorkspaceRulePlans`.
fn find_frozen_admission_refusal(
  loaded : LoadedWorkspaceRulePlans,
  target_rel : String,
) -> String? {
  for pair in loaded.root_file_metas {
    let p = match pair.0 {
      PreparedRead(path~, ..)
      | PreparedTooLarge(path~, ..)
      | PreparedUnreadable(path~, ..) => path
    }
    if p == target_rel {
      return pair.1
    }
  }
  for _, bmeta in loaded.bundle_rule_metas {
    for pair in bmeta.file_metas {
      let p = match pair.0 {
        PreparedRead(path~, ..)
        | PreparedTooLarge(path~, ..)
        | PreparedUnreadable(path~, ..) => path
      }
      if p == target_rel {
        return pair.1
      }
    }
  }
  None
}

///|
/// Hydrates an overlaid Rego/YAML rule-pack file using the exact shared
/// `rule_plan.mbt` loader (`hydrate_policy_file_input`, `@packs.max_policy_file_bytes`,
/// `RulePlanLimits`, `FixtureReadBudget`, and ADMIT-1 admission refusals).
async fn verify_rego_overlay_with_shared_loader(
  rel_path : String,
  proposed_content : String,
  ws_folder : @core.FolderPath,
  ws_real_root : @core.FolderPath,
  frozen_eval : FrozenWorkspaceEvalSnapshot?,
) -> @core.AuthoringVerificationOutcome noraise {
  let is_rego = rel_path.to_lower().has_suffix(".rego")
  let content_bytes = @utf8.encode(proposed_content).length().to_int64()
  let limit_bytes = @packs.max_policy_file_bytes
  let limits = match frozen_eval {
    Some(fe) => fe.rule_plan_limits
    None => @core.RulePlanLimits::default()
  }
  let admission_refusal = match frozen_eval {
    Some(fe) => find_frozen_admission_refusal(fe.loaded, rel_path)
    None => None
  }
  let meta : PreparedPolicyFileMeta = if content_bytes > limit_bytes {
    PreparedTooLarge(
      path=rel_path,
      is_rego~,
      size_bytes=content_bytes,
      limit_bytes~,
    )
  } else {
    PreparedRead(
      path=rel_path,
      is_rego~,
      raw_text=proposed_content,
      base_root=ws_folder,
      required_root=ws_real_root,
    )
  }
  let budget : FixtureReadBudget = {
    files_read: 0,
    dirs_scanned: 0,
    bytes_read: 0L,
  }
  let policy_input = hydrate_policy_file_input(
    meta, admission_refusal, limits, budget,
  )
  @core.verify_rego_rule_overlay(policy_input)
}

///|
/// Runs the appropriate pure domain verifier for a single proposed file overlay.
async fn run_single_file_domain_verifier(
  snapshot : AuthoringTurnSnapshot,
  rel_path : String,
  proposed_content : String,
  eval_root : @core.FolderPath,
  eval_real_root : @core.FolderPath,
) -> @core.AuthoringVerificationOutcome noraise {
  match snapshot.action {
    AuthorDocument | ResolveFindings =>
      match snapshot.workspace_eval {
        Some(fe) =>
          @core.verify_document_overlay(
            workspace=fe.workspace_id,
            target_rel_path=rel_path,
            proposed_content~,
            root_plan=fe.loaded.root_plan,
            bundles=fe.overlay_bundles[:],
            before_stray_text=snapshot.before_text,
            intent=fe.intent,
            dict=fe.dict,
            workflow=fe.workflow,
            lexicon?=fe.loaded.lexicon,
            platform=eval_root.platform(),
          )
        None => {
          let msg = "Missing frozen workspace evaluation snapshot for document verification."
          {
            report: {
              status: Failed,
              checks: [
                {
                  id: "okf.snapshot_missing",
                  domain: Okf,
                  status: Failed,
                  message: msg,
                  path: Some(rel_path),
                },
              ],
              score_delta: None,
            },
            admission: BlockedByVerification(reason=msg),
          }
        }
      }
    AuthorDataDictionary => {
      let intent : @app.WorkspaceIntent = match snapshot.workspace_eval {
        Some(fe) => fe.intent
        None =>
          {
            workspace: snapshot.workspace_id,
            items: [],
            specs: [],
            diagnostics: [],
          }
      }
      @core.verify_data_dictionary_overlay(
        target_rel_path=rel_path,
        proposed_content~,
        intent~,
        platform=eval_root.platform(),
      )
    }
    AuthorRegoRule =>
      verify_rego_overlay_with_shared_loader(
        rel_path,
        proposed_content,
        eval_root,
        eval_real_root,
        snapshot.workspace_eval,
      )
    General | AssistForm | LinkWork | RepairRecords => {
      let msg = "Action 'general' does not have a ReadOnly proposal domain verifier."
      {
        report: {
          status: Failed,
          checks: [
            {
              id: "action.unsupported",
              domain: Okf,
              status: Failed,
              message: msg,
              path: Some(rel_path),
            },
          ],
          score_delta: None,
        },
        admission: BlockedByVerification(reason=msg),
      }
    }
  }
}

///|
/// Executes post-turn authoring verification (either `ReadOnly` single-file
/// proposal extraction + real-workspace overlay verification or `WorkspaceWrite`
/// / `IsolatedWorktree` manifest diff + changed-file verification) and commits
/// `ProposalRecorded` / `VerificationAttached` to the session stream.
async fn run_post_turn_authoring_verification(
  snapshot : AuthoringTurnSnapshot,
  turn_id : @agents_core.TurnId,
  mutation_policy : @agents_core.MutationPolicy,
  outcome : @agents_core.TurnOutcome,
  commit : async (@agents_core.SessionCommand) -> Unit,
) -> Unit {
  if !(outcome.status() is Completed) {
    return
  }
  let platform = snapshot.ws_folder.platform()
  // Branch 1: Direct-write (`WorkspaceWrite` / `IsolatedWorktree`) manifest diff
  // + action verifier on changed files in `effective_working_dir`.
  match mutation_policy {
    WorkspaceWrite | IsolatedWorktree => {
      let effective_root = match outcome.effective_working_dir() {
        Some(ewd) => ewd.as_string()
        None =>
          match outcome.worktree_binding() {
            Some(wb) => wb.checkout_root()
            None => snapshot.ws_folder.to_string()
          }
      }
      let origin : @core.ManifestOrigin = if snapshot.is_isolated_worktree {
        IsolatedWorktreeChanges
      } else {
        ObservedWorkspaceChanges
      }
      let diff : @core.CheckoutManifestDiff? = if snapshot.is_isolated_worktree &&
        !snapshot.had_worktree_binding {
        match git_fresh_worktree_changes(effective_root, platform) {
          Some(git_changes) =>
            Some(
              @core.CheckoutManifestDiff(
                origin~,
                status=Complete,
                changes=git_changes[:],
              ),
            )
          None =>
            match snapshot.pre_manifest {
              Some((pre, pre_status)) => {
                let (post, post_status) = capture_checkout_manifest(
                  effective_root, platform,
                )
                let combined_status = match (pre_status, post_status) {
                  (Truncated(limit~), _) => @core.Truncated(limit~)
                  (_, Truncated(limit~)) => @core.Truncated(limit~)
                  _ => Complete
                }
                Some(
                  @core.diff_checkout_manifests(
                    pre,
                    post,
                    origin~,
                    status=combined_status,
                  ),
                )
              }
              None => None
            }
        }
      } else {
        match snapshot.pre_manifest {
          Some((pre, pre_status)) => {
            let (post, post_status) = capture_checkout_manifest(
              effective_root, platform,
            )
            let combined_status = match (pre_status, post_status) {
              (Truncated(limit~), _) => @core.Truncated(limit~)
              (_, Truncated(limit~)) => @core.Truncated(limit~)
              _ => Complete
            }
            Some(
              @core.diff_checkout_manifests(
                pre,
                post,
                origin~,
                status=combined_status,
              ),
            )
          }
          None => None
        }
      }
      if diff is Some(d) {
        let checks : Array[@app.AgentVerificationCheckDto] = []
        let mut status : @app.AgentVerificationStatusDto = Passed
        match d.status() {
          Truncated(limit~) => {
            status = PassedWithWarnings
            checks.push({
              id: "workspace.manifest_truncated",
              domain: Okf,
              status: PassedWithWarnings,
              message: "Checkout manifest scan reached limit of \{limit} files; some files may not be reflected.",
              path: None,
            })
          }
          Complete => ()
        }
        checks.push({
          id: "workspace.manifest_diff",
          domain: Okf,
          status: Passed,
          message: "\{d.label()}: \{d.changes().length()} file(s) changed.",
          path: None,
        })
        let changed_paths : Array[String] = []
        for ch in d.changes() {
          let (p, desc, readable) = match ch {
            Added(path~, ..) => (path, "Added untracked file '\{path}'.", true)
            Modified(path~, ..) => (path, "Modified file '\{path}'.", true)
            Deleted(path~, ..) => (path, "Deleted file '\{path}'.", false)
            Renamed(from_path~, to_path~, ..) =>
              (to_path, "Renamed '\{from_path}' -> '\{to_path}'.", true)
          }
          checks.push({
            id: "workspace.changed_file",
            domain: Okf,
            status: Passed,
            message: desc,
            path: Some(p),
          })
          if readable {
            changed_paths.push(p)
          }
        }
        // Run the action's pure verifier against changed files in the effective checkout!
        if snapshot.action != General {
          let eff_fp = @core.FolderPath(effective_root, platform) catch {
            _ => snapshot.ws_folder
          }
          let eff_real = match
            (Some(
              @core.FolderPath(
                @fs.realpath(effective_root) catch {
                  _ => effective_root
                },
                platform,
              ),
            ) catch {
              _ => None
            }) {
            Some(fp) => fp
            None => snapshot.ws_real_root
          }
          let action_domain : @app.AgentVerificationDomainDto = match
            snapshot.action {
            AuthorDataDictionary => Rdf
            AuthorRegoRule => Rego
            _ => Okf
          }
          for rel in changed_paths {
            let full = @core.FolderPath::resolve(rel, eff_fp) catch {
              _ => {
                checks.push({
                  id: "workspace.file_resolve",
                  domain: action_domain,
                  status: Failed,
                  message: "Changed file '\{rel}' could not be resolved inside the effective checkout for domain verification.",
                  path: Some(rel),
                })
                status = Failed
                continue
              }
            }
            let raw = @fs.read_file(full.to_string()).binary() catch {
              err => {
                checks.push({
                  id: "workspace.file_read",
                  domain: action_domain,
                  status: Failed,
                  message: "Changed file '\{rel}' could not be read for domain verification: \{reason_of(err)}",
                  path: Some(rel),
                })
                status = Failed
                continue
              }
            }
            guard @core.decode_lossless_utf8(raw) is Some(text) else {
              checks.push({
                id: "workspace.file_utf8",
                domain: action_domain,
                status: Failed,
                message: "Changed file '\{rel}' is not valid lossless UTF-8 and could not undergo domain verification.",
                path: Some(rel),
              })
              status = Failed
              continue
            }
            let verified = run_single_file_domain_verifier(
              snapshot, rel, text, eff_fp, eff_real,
            )
            for vc in verified.report.checks {
              checks.push(vc)
            }
            match verified.report.status {
              Failed => status = Failed
              PassedWithWarnings if status == Passed =>
                status = PassedWithWarnings
              _ => ()
            }
          }
        }
        let report_dto : @app.AgentVerificationReportDto = {
          status,
          checks,
          score_delta: None,
        }
        commit(
          AttachVerification(
            turn_id~,
            proposal_id=None,
            report=verification_report_from_dto(report_dto),
            admission=None,
          ),
        )
      }
      return
    }
    ReadOnly => ()
  }
  // Branch 2: ReadOnly authoring action proposal extraction + real-workspace overlay verification.
  guard snapshot.action != General &&
    snapshot.authorized_target_rel is Some(authorized_rel) else {
    return
  }
  let extracted = @core.extract_single_file_proposal(
    outcome.structured_output(),
    outcome.answer(),
    platform~,
  ) catch {
    err => {
      let report_dto : @app.AgentVerificationReportDto = {
        status: Failed,
        checks: [
          {
            id: "proposal.parse_failed",
            domain: Okf,
            status: Failed,
            message: "ProposalParseFailed: \{err.message()}",
            path: Some(authorized_rel.as_str()),
          },
        ],
        score_delta: None,
      }
      commit(
        AttachVerification(
          turn_id~,
          proposal_id=None,
          report=verification_report_from_dto(report_dto),
          admission=None,
        ),
      )
      return
    }
  }
  let proposal_id = @agents_core.ProposalId("prop-\{turn_id.as_string()}") catch {
    _ => abort("generated proposal id is valid")
  }
  let extracted_rel = extracted.path().as_str()
  let proposal = @agents_core.Proposal(
    proposal_id~,
    turn_id~,
    target_path=extracted_rel,
    base_fingerprint=snapshot.base_fingerprint,
    content_digest=extracted.content_digest(),
    summary=extracted.summary(),
    proposed_content=extracted.content(),
    admission=PendingVerification,
  ) catch {
    err => {
      let msg = "Invalid proposal fields: \{@debug.to_string(err)}"
      let report_dto : @app.AgentVerificationReportDto = {
        status: Failed,
        checks: [
          {
            id: "proposal.invalid",
            domain: Okf,
            status: Failed,
            message: msg,
            path: Some(extracted_rel),
          },
        ],
        score_delta: None,
      }
      commit(
        AttachVerification(
          turn_id~,
          proposal_id=None,
          report=verification_report_from_dto(report_dto),
          admission=None,
        ),
      )
      return
    }
  }
  commit(RecordProposal(turn_id~, proposal~))
  // Enforce action scope + physical containment before verifying or admitting.
  let scope_err : @core.ScopeError? = try {
    ignore(
      @core.check_proposal_in_action_scope(
        snapshot.action,
        authorized_rel,
        extracted_rel,
        platform,
      ),
    )
    None
  } catch {
    err => Some(err)
  }
  if scope_err is Some(err) {
    let reason = err.message()
    let report_dto : @app.AgentVerificationReportDto = {
      status: Failed,
      checks: [
        {
          id: "proposal.scope",
          domain: Okf,
          status: Failed,
          message: reason,
          path: Some(extracted_rel),
        },
      ],
      score_delta: None,
    }
    commit(
      AttachVerification(
        turn_id~,
        proposal_id=Some(proposal_id),
        report=verification_report_from_dto(report_dto),
        admission=Some(BlockedByVerification(reason)),
      ),
    )
    return
  }
  match verify_physical_workspace_target(snapshot.ws_folder, extracted_rel) {
    Err(reason) => {
      let report_dto : @app.AgentVerificationReportDto = {
        status: Failed,
        checks: [
          {
            id: "proposal.containment",
            domain: Okf,
            status: Failed,
            message: reason,
            path: Some(extracted_rel),
          },
        ],
        score_delta: None,
      }
      commit(
        AttachVerification(
          turn_id~,
          proposal_id=Some(proposal_id),
          report=verification_report_from_dto(report_dto),
          admission=Some(BlockedByVerification(reason)),
        ),
      )
      return
    }
    Ok(_) => ()
  }
  let verified = run_single_file_domain_verifier(
    snapshot,
    extracted_rel,
    extracted.content(),
    snapshot.ws_folder,
    snapshot.ws_real_root,
  )
  commit(
    AttachVerification(
      turn_id~,
      proposal_id=Some(proposal_id),
      report=verification_report_from_dto(verified.report),
      admission=Some(proposal_admission_from_dto(verified.admission)),
    ),
  )
}

///|
/// Acquires the canonical cross-instance advisory lockfile for a workspace's
/// physical `realpath` root with a bounded timeout using the unified workspace
/// lock helper shared between agent authoring and intent sync.
async fn[T] with_workspace_apply_lock(
  service : AgentService,
  ws_folder : @core.FolderPath,
  body : async () -> T raise Refusal,
) -> Result[T, String] raise Refusal {
  let wrapped : Result[Result[T, Refusal], String] = with_canonical_workspace_locks(
    service.workspace_apply_locks,
    service.folder.base().locks(),
    [ws_folder],
    index_path=None,
    timeout_ms=workspace_apply_lock_timeout_ms,
    async fn() noraise { Ok(body()) catch { err => Err(err) } },
  )
  match wrapped {
    Ok(Ok(val)) => Ok(val)
    Ok(Err(err)) => raise err
    Err(lock_err) => Err(lock_err)
  }
}

///|
/// Reconciles any proposal left in `Applying` after a simulated or real server
/// crash right between atomic rename and `ProposalApplied` commit. If the
/// target file on disk already matches `proposal.content_digest()`, commits
/// `CompleteProposalApply` idempotently under the canonical workspace lockfile.
async fn App::reconcile_applying_proposals(
  self : App,
  store : @jsonl_core.JsonlStore[PrivateOsFileSystem],
  sid : String,
  initial_loaded : LoadedSession,
) -> LoadedSession raise Refusal {
  let mut has_applying = false
  for turn in initial_loaded.transcript.turns() {
    for p in turn.proposals() {
      if p.admission() == Applying {
        has_applying = true
        break
      }
    }
  }
  if !has_applying {
    return initial_loaded
  }
  let raw_ws = workspace_id_of_target(initial_loaded.state.target())
  let (_, ws_folder) = self.resolve_agent_workspace(raw_ws)
  match
    with_workspace_apply_lock(self.agents, ws_folder, async fn() raise Refusal {
      let mut current = self.agents.load_session(store, sid)
      for turn in current.transcript.turns() {
        for p in turn.proposals() {
          if p.admission() != Applying {
            continue
          }
          match verify_physical_workspace_target(ws_folder, p.target_path()) {
            Ok((_, target_abs, _)) => {
              let exists = @fs.exists(target_abs) catch { _ => false }
              if exists {
                let raw_bytes = @fs.read_file(target_abs).binary() catch {
                  _ => continue
                }
                let fp = @core.raw_byte_fingerprint(raw_bytes)
                if fp == p.content_digest() {
                  let (next_l, _) = self.agents.commit_command(
                    store,
                    sid,
                    current,
                    CompleteProposalApply(
                      turn_id=turn.turn_id(),
                      proposal_id=p.proposal_id(),
                      applied_fingerprint=fp,
                    ),
                  )
                  current = next_l
                }
              }
            }
            Err(_) => ()
          }
        }
      }
      current
    }) {
    Ok(reconciled) => reconciled
    Err(_) => initial_loaded
  }
}

///|
async fn App::list_agent_actions(
  self : App,
  request : @app.ListAgentActionsRequest,
) -> Array[@app.AgentActionDescriptorDto] raise Refusal {
  if request.workspace_id is Some(raw) {
    ignore(self.resolve_agent_workspace(raw))
  }
  @core.builtin_agent_actions()
}

///|
/// Re-verifies physical workspace containment, lossless UTF-8 encoding, and
/// exact raw-byte SHA-256 fingerprint immediately before publishing a staged
/// proposal file. Returns `Some(reply)` if publication must be refused.
async fn verify_pre_publish_containment_and_fingerprint(
  ws_folder : @core.FolderPath,
  rel_path : String,
  target_abs : String,
  base_fingerprint : String?,
  expected_fingerprint : String?,
) -> @app.ApplyAgentProposalReply? noraise {
  match verify_physical_workspace_target(ws_folder, rel_path) {
    Ok(_) => ()
    Err(reason) => return Some(OutOfScope(target_path=rel_path, reason~))
  }
  let exists_now = @fs.exists(target_abs) catch { _ => false }
  let current_fp_now : String? = if exists_now {
    let raw_bytes = @fs.read_file(target_abs).binary() catch {
      err =>
        return Some(
          ApplyFailed(
            reason="Could not re-read target file '\{rel_path}' before publish: \{reason_of(err)}",
          ),
        )
    }
    let fp = @core.raw_byte_fingerprint(raw_bytes)
    if @core.decode_lossless_utf8(raw_bytes) is None {
      return Some(
        StaleConflict(
          target_path=rel_path,
          expected_fingerprint=base_fingerprint,
          current_fingerprint=Some(fp),
          reason="Target file on disk is no longer valid lossless UTF-8.",
        ),
      )
    }
    Some(fp)
  } else {
    None
  }
  if expected_fingerprint is Some(exp) {
    if base_fingerprint != Some(exp) || current_fp_now != Some(exp) {
      return Some(
        StaleConflict(
          target_path=rel_path,
          expected_fingerprint=Some(exp),
          current_fingerprint=current_fp_now,
          reason="Target file changed on disk while staging the proposal.",
        ),
      )
    }
  }
  if base_fingerprint != current_fp_now {
    return Some(
      StaleConflict(
        target_path=rel_path,
        expected_fingerprint=base_fingerprint,
        current_fingerprint=current_fp_now,
        reason="Target file changed on disk while staging the proposal.",
      ),
    )
  }
  None
}

///|
/// Atomically applies one verified `ReadOnly` single-file agent proposal under
/// canonical cross-instance workspace lockfile coordination, action write-scope
/// + physical containment enforcement, lossless UTF-8 raw-byte fingerprint
/// verification, exclusive sibling staging (`O_EXCL`), segment-by-segment
/// containment-checked parent creation, and `ProposalApplyStarted` -> atomic
/// rename -> `ProposalApplied` idempotent crash recovery.
async fn App::apply_agent_proposal(
  self : App,
  request : @app.ApplyAgentProposalRequest,
) -> @app.ApplyAgentProposalReply {
  let sid = request.session_id
  require_live_session(sid)
  let tid = @agents_core.TurnId(request.turn_id) catch {
    _ => return NotFound(reason="Invalid turn_id '\{request.turn_id}'.")
  }
  let pid = @agents_core.ProposalId(request.proposal_id) catch {
    _ => return NotFound(reason="Invalid proposal_id '\{request.proposal_id}'.")
  }
  let store = self.agents.ensure_store()
  let lock = self.agents.session_lock(sid)
  lock.acquire()
  defer lock.release()
  let mut loaded = self.agents.load_session(store, sid)
  if loaded.version is None {
    return NotFound(reason="Agent session '\{sid}' was not found.")
  }
  if loaded.state.action_id().as_string() == "assist-form" {
    return OutOfScope(
      target_path="",
      reason="Action 'assist-form' does not produce file proposals and cannot be applied through apply_agent_proposal.",
    )
  }
  match self.agents.reconcile_ownership(store, sid, loaded) {
    LiveForeign(other) =>
      raise AgentOwnedByOtherInstance(
        instance_id=other,
        message="Session '\{sid}' is owned by running instance '\{other}'.",
      )
    Recovered(next_l) => loaded = next_l
    LiveLocal | NotRunning => ()
  }
  guard loaded.state.find_proposal(tid, pid) is Some(proposal) else {
    return NotFound(
      reason="Proposal '\{request.proposal_id}' on turn '\{request.turn_id}' was not found.",
    )
  }
  let raw_ws = workspace_id_of_target(loaded.state.target())
  let (ws_id, ws_folder) = self.resolve_agent_workspace(raw_ws)
  let platform = ws_folder.platform()
  let action = match
    @core.AuthoringAction::parse(loaded.state.action_id().as_string()) {
    Some(a) => a
    None =>
      return OutOfScope(
        target_path=proposal.target_path(),
        reason="Unknown session authoring action '\{loaded.state.action_id().as_string()}'.",
      )
  }
  // Check action scope & physical containment BEFORE admission state so an
  // out-of-scope proposal ALWAYS returns typed `OutOfScope` (never `BlockedByVerification`).
  let authorized_rel = match loaded.state.target() {
    Some(subj) =>
      match resolve_authorized_rel_path_of_subject(subj) {
        Ok(raw) =>
          @core.AuthoringRelPath(raw, platform) catch {
            err =>
              return OutOfScope(
                target_path=proposal.target_path(),
                reason=err.message(),
              )
          }
        Err(reason) =>
          return OutOfScope(target_path=proposal.target_path(), reason~)
      }
    None =>
      return OutOfScope(
        target_path=proposal.target_path(),
        reason="Session has no bound authoring target.",
      )
  }
  let scoped_rel = @core.check_proposal_in_action_scope(
    action,
    authorized_rel,
    proposal.target_path(),
    platform,
  ) catch {
    err =>
      return OutOfScope(
        target_path=proposal.target_path(),
        reason=err.message(),
      )
  }
  // Fast-path admission check before acquiring workspace lockfile.
  match proposal.admission() {
    Applied =>
      return AlreadyApplied(
        proposal_id=request.proposal_id,
        target_path=scoped_rel.as_str(),
      )
    PendingVerification =>
      return BlockedByVerification(
        proposal_id=request.proposal_id,
        reason="Verification has not completed yet (PendingVerification).",
      )
    BlockedByVerification(reason) =>
      return BlockedByVerification(proposal_id=request.proposal_id, reason~)
    Stale =>
      return StaleConflict(
        target_path=scoped_rel.as_str(),
        expected_fingerprint=proposal.base_fingerprint(),
        current_fingerprint=None,
        reason="Proposal is already marked Stale.",
      )
    Superseded =>
      return StaleConflict(
        target_path=scoped_rel.as_str(),
        expected_fingerprint=proposal.base_fingerprint(),
        current_fingerprint=None,
        reason="Proposal was superseded by a newer proposal.",
      )
    Eligible | Applying => ()
  }
  // Acquire canonical cross-instance workspace lockfile for serialized check + atomic apply.
  let lock_res = with_workspace_apply_lock(self.agents, ws_folder, async fn() raise Refusal {
    // Reload session under the workspace lockfile in case a peer instance just applied it!
    loaded = self.agents.load_session(store, sid)
    guard loaded.state.find_proposal(tid, pid) is Some(fresh_proposal) else {
      return @app.ApplyAgentProposalReply::NotFound(
        reason="Proposal '\{request.proposal_id}' was not found after lock acquisition.",
      )
    }
    match fresh_proposal.admission() {
      Applied =>
        return AlreadyApplied(
          proposal_id=request.proposal_id,
          target_path=scoped_rel.as_str(),
        )
      PendingVerification =>
        return BlockedByVerification(
          proposal_id=request.proposal_id,
          reason="Verification has not completed yet.",
        )
      BlockedByVerification(reason) =>
        return BlockedByVerification(proposal_id=request.proposal_id, reason~)
      Stale | Superseded =>
        return StaleConflict(
          target_path=scoped_rel.as_str(),
          expected_fingerprint=fresh_proposal.base_fingerprint(),
          current_fingerprint=None,
          reason="Proposal is no longer eligible for apply.",
        )
      Eligible | Applying => ()
    }
    // Physical containment check under workspace lockfile.
    let (clean_rel, target_abs, root_real) = match
      verify_physical_workspace_target(ws_folder, scoped_rel.as_str()) {
      Ok(triple) => triple
      Err(reason) => return OutOfScope(target_path=scoped_rel.as_str(), reason~)
    }
    // Read current target bytes (if present) and check fingerprint + lossless UTF-8.
    let mut current_fp : String? = None
    let mut target_mode : Int32 = config_file_mode
    let target_exists = @fs.exists(target_abs) catch { _ => false }
    if target_exists {
      let raw_bytes = @fs.read_file(target_abs).binary() catch {
        err =>
          return ApplyFailed(
            reason="Could not read target file '\{clean_rel.as_str()}': \{reason_of(err)}",
          )
      }
      if !(@async.platform is Windows) {
        let is_exec = @fs.can_execute(target_abs) catch { _ => false }
        if is_exec {
          target_mode = 0o755
        }
      }
      let fp = @core.raw_byte_fingerprint(raw_bytes)
      current_fp = Some(fp)
      // Idempotent crash recovery: if a prior attempt crashed right between
      // atomic rename and `ProposalApplied` append, `admission == Applying`
      // and the on-disk file already matches `content_digest`!
      if fresh_proposal.admission() == Applying &&
        fp == fresh_proposal.content_digest() {
        ignore(
          self.agents.commit_command(
            store,
            sid,
            loaded,
            CompleteProposalApply(
              turn_id=tid,
              proposal_id=pid,
              applied_fingerprint=fp,
            ),
          ),
        )
        self.states.known.remove(ws_folder.to_string())
        return Applied(
          session_id=sid,
          turn_id=request.turn_id,
          proposal_id=request.proposal_id,
          target_path=clean_rel.as_str(),
          applied_fingerprint=fp,
        )
      }
      if @core.decode_lossless_utf8(raw_bytes) is None {
        return StaleConflict(
          target_path=clean_rel.as_str(),
          expected_fingerprint=fresh_proposal.base_fingerprint(),
          current_fingerprint=current_fp,
          reason="Target file on disk is no longer valid lossless UTF-8.",
        )
      }
    }
    if request.expected_fingerprint is Some(exp) {
      if fresh_proposal.base_fingerprint() != Some(exp) ||
        current_fp != Some(exp) {
        return StaleConflict(
          target_path=clean_rel.as_str(),
          expected_fingerprint=Some(exp),
          current_fingerprint=current_fp,
          reason="Target file fingerprint does not match expected pre-turn snapshot.",
        )
      }
    }
    if fresh_proposal.base_fingerprint() != current_fp {
      return StaleConflict(
        target_path=clean_rel.as_str(),
        expected_fingerprint=fresh_proposal.base_fingerprint(),
        current_fingerprint=current_fp,
        reason="Target file changed on disk since the pre-turn base snapshot.",
      )
    }
    // Create missing parent directories segment-by-segment under physical
    // containment BEFORE committing `ProposalApplyStarted`!
    if parent_rel_of(clean_rel.as_str()) is Some(_) {
      match ensure_contained_parent_dirs(ws_folder, clean_rel, root_real) {
        Ok(_) => ()
        Err(reason) =>
          return OutOfScope(target_path=clean_rel.as_str(), reason~)
      }
    }
    match verify_physical_workspace_target(ws_folder, clean_rel.as_str()) {
      Ok(_) => ()
      Err(reason) => return OutOfScope(target_path=clean_rel.as_str(), reason~)
    }
    let proposed_bytes = @utf8.encode(fresh_proposal.proposed_content())
    // Exclusive sibling creation (`O_EXCL` / `CreateNew`) so a symlink planted
    // at any `<target>.new-<n>` name is NEVER followed or truncated!
    let (staged_path, staged_file) = create_beside_with_mode(
      target_abs, target_mode,
    ) catch {
      err =>
        return ApplyFailed(
          reason="Failed creating exclusive staged proposal file: \{reason_of(err)}",
        )
    }
    let mut renamed = false
    errdefer (if !renamed { remove_made(staged_path) catch { _ => () } })
    let write_ok : Result[Unit, String] = try {
      defer staged_file.close()
      staged_file.write(proposed_bytes)
      Ok(())
    } catch {
      err =>
        Err(
          "Failed writing staged proposal file '\{staged_path}': \{reason_of(err)}",
        )
    }
    if write_ok is Err(reason) {
      remove_made(staged_path) catch {
        _ => ()
      }
      return ApplyFailed(reason~)
    }
    // Optional white-box test hook to simulate concurrent external edits
    // occurring while staging completes, right before pre-publish verification.
    if self.agents.after_proposal_staged_hook.val is Some(hook) {
      hook(clean_rel.as_str())
    }
    // Re-check physical containment AND on-disk target fingerprint immediately
    // before committing `StartProposalApply` and publishing via `replace_file`
    // so external edits during mkdir/staging/event-append cannot be overwritten.
    match
      verify_pre_publish_containment_and_fingerprint(
        ws_folder,
        clean_rel.as_str(),
        target_abs,
        fresh_proposal.base_fingerprint(),
        request.expected_fingerprint,
      ) {
      None => ()
      Some(refusal_reply) => {
        remove_made(staged_path) catch {
          _ => ()
        }
        return refusal_reply
      }
    }
    // Commit ProposalApplyStarted immediately before the atomic rename.
    if fresh_proposal.admission() == Eligible {
      let (after_start, _) = self.agents.commit_command(
        store,
        sid,
        loaded,
        StartProposalApply(
          turn_id=tid,
          proposal_id=pid,
          target_path=clean_rel.as_str(),
          content_digest=fresh_proposal.content_digest(),
        ),
      )
      loaded = after_start
      // Re-verify immediately before `replace_file` after the store append.
      match
        verify_pre_publish_containment_and_fingerprint(
          ws_folder,
          clean_rel.as_str(),
          target_abs,
          fresh_proposal.base_fingerprint(),
          request.expected_fingerprint,
        ) {
        None => ()
        Some(refusal_reply) => {
          remove_made(staged_path) catch {
            _ => ()
          }
          return refusal_reply
        }
      }
    }
    replace_file(staged_path, target_abs) catch {
      err => {
        remove_made(staged_path) catch {
          _ => ()
        }
        return ApplyFailed(reason="Atomic rename failed: \{reason_of(err)}")
      }
    }
    renamed = true
    if (Some(@app.WorkspaceId(ws_id)) catch { _ => None }) is Some(wid) {
      self.bump_workspace_generation(wid)
    }
    // Optional white-box test hook to inject a simulated crash right between
    // atomic rename and committing `ProposalApplied`.
    if self.agents.after_proposal_rename_hook.val is Some(hook) {
      hook(clean_rel.as_str())
    }
    let applied_fp = @core.raw_byte_fingerprint(proposed_bytes)
    ignore(
      self.agents.commit_command(
        store,
        sid,
        loaded,
        CompleteProposalApply(
          turn_id=tid,
          proposal_id=pid,
          applied_fingerprint=applied_fp,
        ),
      ),
    )
    // Invalidate folder state cache and notify connected views.
    self.states.known.remove(ws_folder.to_string())
    self.record_diagnostic(
      source=ServerLifecycle,
      severity=Info,
      name="agent_proposal_applied",
      summary="Applied agent proposal '\{request.proposal_id}' to '\{clean_rel.as_str()}' and invalidated workspace caches.",
    )
    Applied(
      session_id=sid,
      turn_id=request.turn_id,
      proposal_id=request.proposal_id,
      target_path=clean_rel.as_str(),
      applied_fingerprint=applied_fp,
    )
  })
  match lock_res {
    Ok(reply) => reply
    Err(reason) => ApplyFailed(reason~)
  }
}
