// Server-side AI agent authoring actions: pre-turn lossless-UTF-8 base
// snapshots, physical `real_path` containment + action scope enforcement,
// post-turn overlay verification, pre/post checkout manifest diffs,
// cross-instance workspace lockfile coordination, and single-file atomic
// proposal application with idempotent crash recovery (`AUTH-1`..`AUTH-4`).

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
  let score_delta : @app.AgentScoreDeltaDto? = r
    .score_delta()
    .map(sd => {
      before: sd.before().to_string(),
      after: sd.after().to_string(),
      delta: sd.delta().to_string(),
      resolved_findings: sd.resolved_findings().to_int(),
      new_findings: sd.new_findings().to_int(),
    })
  { status: verification_status_to_dto(r.status()), checks, score_delta, }
}

///|
fn verification_report_from_dto(
  r : @app.AgentVerificationReportDto,
) -> @agents_core.VerificationReport {
  let checks : Array[@agents_core.VerificationCheck] = []
  for c in r.checks {
    let chk = @agents_core.VerificationCheck(
      id=c.id,
      domain=verification_domain_from_dto(c.domain),
      status=verification_status_from_dto(c.status),
      message=c.message,
      path=c.path,
    ) catch {
      _ => continue
    }
    checks.push(chk)
  }
  let score_delta : @agents_core.ScoreDelta? = match r.score_delta {
    Some(sd) =>
      try {
        let before = @numerics.Decimal(sd.before)
        let after = @numerics.Decimal(sd.after)
        let rf = @agents_core.NonNegCount(sd.resolved_findings)
        let nf = @agents_core.NonNegCount(sd.new_findings)
        Some(
          @agents_core.ScoreDelta(
            before~,
            after~,
            resolved_findings=rf,
            new_findings=nf,
          ),
        )
      } catch {
        _ => None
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
fn authorized_rel_path_of_subject(target : @agents_core.SubjectRef) -> String? {
  match target {
    DocumentPath(path~, ..) => Some(path)
    PartRange(path~, ..) => Some(path)
    FindingRef(document_path~, ..) => Some(document_path)
    DictionaryTarget(graph_id~, ..) =>
      match graph_id {
        Some(raw) if !raw.contains("://") && !raw.trim().is_empty() =>
          Some(raw.trim().to_owned())
        _ => Some(".mission-control/dictionary/local.ttl")
      }
    RulePackTarget(pack_path~, ..) => Some(pack_path)
    Workspace(..) | ResourceId(..) => None
  }
}

///|
fn join_relative_to_folder(
  ws_folder : @core.FolderPath,
  rel_path : String,
) -> @core.FolderPath raise Refusal {
  @core.FolderPath::resolve(rel_path, ws_folder) catch {
    err =>
      raise Refusal(
        "Invalid relative workspace path '\{rel_path}': \{@debug.to_string(err)}",
      )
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
) -> Result[(String, String), String] noraise {
  let clean_rel = @core.validate_authoring_relative_path(rel_path) catch {
    err => return Err(err.message())
  }
  let platform = ws_folder.platform()
  let root_real_str = @fs.realpath(ws_folder.to_string()) catch {
    err =>
      return Err(
        "Could not resolve workspace root physical path: \{reason_of(err)}",
      )
  }
  let root_real = @core.FolderPath(root_real_str, platform) catch {
    _ => return Err("Workspace physical root '\{root_real_str}' is invalid.")
  }
  // Walk each parent directory segment from root downward so even missing leaf
  // parents are checked against physical symlinks.
  let segs = clean_rel.split("/").map(s => s.to_owned()).collect()
  let mut cur_fp = ws_folder
  for i = 0; i < segs.length() - 1; i = i + 1 {
    cur_fp = @core.FolderPath::resolve(segs[i], cur_fp) catch {
      _ =>
        return Err(
          "Refused target '\{clean_rel}': invalid parent path segment '\{segs[i]}'.",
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
          "Refused target '\{clean_rel}': parent path segment '\{segs[i]}' is a symlink.",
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
          "Refused target '\{clean_rel}': physical parent escapes workspace root.",
        )
      }
    }
  }
  let target_fp = @core.FolderPath::resolve(clean_rel, ws_folder) catch {
    _ => return Err("Refused target '\{clean_rel}': invalid target path.")
  }
  let target_abs = target_fp.to_string()
  let target_exists = @fs.exists(target_abs) catch { _ => false }
  if target_exists {
    let tk = @fs.kind(target_abs, follow_symlink=false) catch {
      err =>
        return Err(
          "Could not inspect target file '\{clean_rel}': \{reason_of(err)}",
        )
    }
    if tk is SymLink {
      return Err("Refused target '\{clean_rel}': target path is a symlink.")
    }
    if !(tk is Regular) {
      return Err(
        "Refused target '\{clean_rel}': target path is not a regular file.",
      )
    }
    let t_real_str = @fs.realpath(target_abs) catch {
      err =>
        return Err(
          "Could not resolve physical target path '\{clean_rel}': \{reason_of(err)}",
        )
    }
    let t_real = @core.FolderPath(t_real_str, platform) catch {
      _ => return Err("Physical target path '\{t_real_str}' is invalid.")
    }
    if !@core.is_physical_path_within_root(root_real, t_real) {
      return Err(
        "Refused target '\{clean_rel}': physical file path escapes workspace root.",
      )
    }
  }
  Ok((clean_rel, target_abs))
}

///|
/// Metadata captured before launching an authoring or direct-write turn so
/// post-turn verification uses the exact frozen pre-turn snapshot.
priv struct AuthoringTurnSnapshot {
  action_id : String
  workspace_id : String
  ws_folder : @core.FolderPath
  authorized_target_rel : String?
  base_fingerprint : String?
  before_text : String?
  pre_manifest : Map[String, String]?
  is_isolated_worktree : Bool
}

///|
/// Walks a checkout directory (skipping `.git` and symlinks) and computes
/// `relative_path -> raw_byte_fingerprint` for every regular file up to
/// `max_files` files.
async fn capture_checkout_manifest(
  root_dir : String,
  max_files~ : Int32 = 2000,
) -> Map[String, String] noraise {
  let out : Map[String, String] = Map([])
  let stack : Array[(String, String)] = [(root_dir, "")]
  while !stack.is_empty() && out.length() < max_files {
    let (dir_abs, rel_prefix) = stack.pop().unwrap()
    let entries = @fs.readdir(
      dir_abs,
      include_hidden=true,
      include_special=false,
      sort=true,
    ) catch {
      _ => continue
    }
    for name in entries {
      if out.length() >= max_files {
        break
      }
      if name == ".git" {
        continue
      }
      let child_abs = if dir_abs.has_suffix("/") || dir_abs.has_suffix("\\") {
        "\{dir_abs}\{name}"
      } else {
        "\{dir_abs}/\{name}"
      }
      let child_rel = if rel_prefix.is_empty() {
        name
      } else {
        "\{rel_prefix}/\{name}"
      }
      let k = @fs.kind(child_abs, follow_symlink=false) catch { _ => continue }
      match k {
        Directory => stack.push((child_abs, child_rel))
        Regular => {
          let bytes = @fs.read_file(child_abs).binary() catch { _ => continue }
          out[child_rel] = @core.raw_byte_fingerprint(bytes)
        }
        _ => ()
      }
    }
  }
  out
}

///|
/// Prepares bounded context and freezes the pre-turn lossless-UTF-8 raw-byte
/// base snapshot before spawning an authoring or direct-write turn.
async fn prepare_authoring_turn(
  action_id : String,
  target : @agents_core.SubjectRef,
  target_dto : @app.AgentActionTargetDto,
  prompt : @agents_core.PromptText,
  workspace_id : String,
  ws_folder : @core.FolderPath,
  mutation_policy : @agents_core.MutationPolicy,
  advisory_paths : Array[@core.FolderPath],
) -> (@agents_core.ContextPacket, AuthoringTurnSnapshot) raise Refusal {
  let is_authoring = action_id != @core.agent_action_general
  let pre_manifest : Map[String, String]? = match mutation_policy {
    WorkspaceWrite | IsolatedWorktree =>
      Some(capture_checkout_manifest(ws_folder.to_string()))
    ReadOnly => None
  }
  if !is_authoring {
    let ctx = build_context_packet(prompt, workspace_id, advisory_paths)
    return (
      ctx,
      {
        action_id,
        workspace_id,
        ws_folder,
        authorized_target_rel: None,
        base_fingerprint: None,
        before_text: None,
        pre_manifest,
        is_isolated_worktree: mutation_policy == IsolatedWorktree,
      },
    )
  }
  guard @core.find_builtin_agent_action(action_id) is Some(_) else {
    raise Refusal("Unknown agent authoring action '\{action_id}'.")
  }
  if !@core.action_supports_target(action_id, target_dto) {
    raise Refusal(
      "Action '\{action_id}' does not support target kind \{@debug.to_string(@core.agent_action_target_kind(target_dto))}.",
    )
  }
  guard authorized_rel_path_of_subject(target) is Some(raw_rel) else {
    raise Refusal(
      "Action '\{action_id}' requires a concrete writable workspace file target.",
    )
  }
  let (clean_rel, target_abs) = match
    verify_physical_workspace_target(ws_folder, raw_rel) {
    Ok(pair) => pair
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
          "Could not read authoring target '\{clean_rel}': \{reason_of(err)}",
        )
    }
    guard @core.decode_lossless_utf8(raw_bytes) is Some(utf8_text) else {
      raise Refusal(
        "Refused authoring target '\{clean_rel}': file is not valid lossless UTF-8.",
      )
    }
    base_fp = Some(@core.raw_byte_fingerprint(raw_bytes))
    before_text = Some(utf8_text)
  }
  let required_content = match before_text {
    Some(t) => t
    None => "(new file at \{clean_rel})"
  }
  let optional_sections : Array[@core.ContextSection] = []
  if !advisory_paths.is_empty() {
    let lines = advisory_paths.map(p => "- \{p.to_string()}").join("\n")
    optional_sections.push({ name: "advisory-context-paths", content: lines, })
  }
  let packed = @core.pack_authoring_context({
    action_id,
    target: target_dto,
    target_rel_path: clean_rel,
    prompt: prompt.as_string(),
    required_content,
    optional_sections: ReadOnlyArray::from_array(optional_sections),
    budget_bytes: @core.default_authoring_context_budget_bytes,
    include_proposal_schema: mutation_policy == ReadOnly,
  }) catch {
    err => raise Refusal(err.message())
  }
  let act_id = @agents_core.ActionId(action_id) catch {
    err => raise Refusal("Invalid action_id: \{@debug.to_string(err)}")
  }
  let ctx = @agents_core.ContextPacket(
    action_id=act_id,
    target~,
    prompt~,
    system_context=packed.system_context,
    output_schema=packed.output_schema,
  )
  (
    ctx,
    {
      action_id,
      workspace_id,
      ws_folder,
      authorized_target_rel: Some(clean_rel),
      base_fingerprint: base_fp,
      before_text,
      pre_manifest,
      is_isolated_worktree: mutation_policy == IsolatedWorktree,
    },
  )
}

///|
fn companion_test_rel_for(rego_rel : String) -> String? {
  if rego_rel.has_suffix(".rego") && !rego_rel.has_suffix("_test.rego") {
    let stem = rego_rel[:rego_rel.length() - 5].to_owned()
    Some("\{stem}_test.rego")
  } else {
    None
  }
}

///|
/// Executes post-turn authoring verification (either `ReadOnly` single-file
/// proposal extraction + overlay verification or `WorkspaceWrite` /
/// `IsolatedWorktree` pre/post manifest diff) and commits `ProposalRecorded` /
/// `VerificationAttached` to the session stream.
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
  let ws_id = @app.WorkspaceId(snapshot.workspace_id) catch {
    _ =>
      @app.WorkspaceId("urn:mc:ws:agent-00000000") catch {
        _ => abort("fallback workspace id is valid")
      }
  }
  // Branch 1: Direct-write (`WorkspaceWrite` / `IsolatedWorktree`) manifest diff
  match mutation_policy {
    WorkspaceWrite | IsolatedWorktree => {
      if snapshot.pre_manifest is Some(pre) {
        let effective_root = match outcome.effective_working_dir() {
          Some(ewd) => ewd.as_string()
          None =>
            match outcome.worktree_binding() {
              Some(wb) => wb.checkout_root()
              None => snapshot.ws_folder.to_string()
            }
        }
        let post = capture_checkout_manifest(effective_root)
        let diff = @core.diff_checkout_manifests(
          pre,
          post,
          is_isolated_worktree=snapshot.is_isolated_worktree,
        )
        let checks : Array[@app.AgentVerificationCheckDto] = [
          {
            id: "workspace.manifest_diff",
            domain: Okf,
            status: Passed,
            message: "\{diff.label}: \{diff.changes.length()} file change(s) isolated from pre-existing workspace state.",
            path: None,
          },
        ]
        for ch in diff.changes {
          let (p, desc) = match ch {
            Added(path~, ..) => (path, "Added untracked file '\{path}'.")
            Modified(path~, ..) => (path, "Modified file '\{path}'.")
            Deleted(path~, ..) => (path, "Deleted file '\{path}'.")
            Renamed(from_path~, to_path~, ..) =>
              (to_path, "Renamed '\{from_path}' -> '\{to_path}'.")
          }
          checks.push({
            id: "workspace.changed_file",
            domain: Okf,
            status: Passed,
            message: desc,
            path: Some(p),
          })
        }
        let report_dto : @app.AgentVerificationReportDto = {
          status: Passed,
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
  // Branch 2: ReadOnly authoring action proposal extraction + domain overlay verification
  guard snapshot.action_id != @core.agent_action_general &&
    snapshot.authorized_target_rel is Some(authorized_rel) else {
    return
  }
  let extracted = @core.extract_single_file_proposal(
    outcome.structured_output(),
    outcome.answer(),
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
            path: Some(authorized_rel),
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
  let proposal = @agents_core.Proposal(
    proposal_id~,
    turn_id~,
    target_path=extracted.path,
    base_fingerprint=snapshot.base_fingerprint,
    content_digest=extracted.content_digest,
    summary=extracted.summary,
    proposed_content=extracted.content,
    admission=PendingVerification,
  ) catch {
    _ => return
  }
  commit(RecordProposal(turn_id~, proposal~))
  // Enforce action scope + physical containment before verifying or admitting.
  match
    @core.check_proposal_in_action_scope(
      snapshot.action_id,
      authorized_rel,
      extracted.path,
      snapshot.ws_folder.platform(),
    ) {
    Err(reason) => {
      let report_dto : @app.AgentVerificationReportDto = {
        status: Failed,
        checks: [
          {
            id: "proposal.scope",
            domain: Okf,
            status: Failed,
            message: "OutOfScope: \{reason}",
            path: Some(extracted.path),
          },
        ],
        score_delta: None,
      }
      commit(
        AttachVerification(
          turn_id~,
          proposal_id=Some(proposal_id),
          report=verification_report_from_dto(report_dto),
          admission=Some(BlockedByVerification("OutOfScope: \{reason}")),
        ),
      )
      return
    }
    Ok(_) => ()
  }
  match verify_physical_workspace_target(snapshot.ws_folder, extracted.path) {
    Err(reason) => {
      let report_dto : @app.AgentVerificationReportDto = {
        status: Failed,
        checks: [
          {
            id: "proposal.containment",
            domain: Okf,
            status: Failed,
            message: "OutOfScope: \{reason}",
            path: Some(extracted.path),
          },
        ],
        score_delta: None,
      }
      commit(
        AttachVerification(
          turn_id~,
          proposal_id=Some(proposal_id),
          report=verification_report_from_dto(report_dto),
          admission=Some(BlockedByVerification("OutOfScope: \{reason}")),
        ),
      )
      return
    }
    Ok(_) => ()
  }
  // Dispatch to the exact pure domain verifier for this authoring action.
  let verified : @core.AuthoringVerificationOutcome = match snapshot.action_id {
    "author-document" | "resolve-findings" => {
      let dict_prof = @core.DictionaryProfile(findings=[], audited_paths=[])
      let openspec = @openspec.OpenSpecProfile()
      let policy = @core.build_server_policy_layer(
        @packs.KbSettings::empty(),
        openspec~,
        dictionary=dict_prof,
      )
      let root_plan = @packs.RulePlan::merge(
        [@okf.okf_v03_conformance(), @okf.advisory()],
        policy,
        [],
      )
      let bundles : Array[@core.OverlayBundleSnapshot] = if extracted.path.has_prefix(
          "openspec/",
        ) {
        let before_files : Array[(String, String)] = match
          snapshot.before_text {
          Some(bt) => [(extracted.path, bt)]
          None => []
        }
        [
          @core.OverlayBundleSnapshot(
            root_rel="openspec",
            label="openspec",
            files=before_files[:],
            plan=root_plan,
          ),
        ]
      } else {
        []
      }
      @core.verify_document_overlay(
        workspace=ws_id,
        target_rel_path=extracted.path,
        proposed_content=extracted.content,
        root_plan~,
        bundles=bundles[:],
        before_stray_text=snapshot.before_text,
      )
    }
    "author-data-dictionary" => {
      let intent : @app.WorkspaceIntent = {
        workspace: ws_id,
        items: [],
        specs: [],
        diagnostics: [],
      }
      @core.verify_data_dictionary_overlay(
        target_rel_path=extracted.path,
        proposed_content=extracted.content,
        intent~,
      )
    }
    "author-rego-rule" => {
      let is_rego = extracted.path.to_lower().has_suffix(".rego")
      let content_bytes = @utf8.encode(extracted.content).length().to_int64()
      let limit_bytes = 262_144L
      let policy_input : @core.PolicyFileInput = if content_bytes > limit_bytes {
        TooLarge(
          path=extracted.path,
          is_rego~,
          size_bytes=content_bytes,
          limit_bytes~,
        )
      } else {
        let companion : @core.CompanionRegoTest = if is_rego {
          match companion_test_rel_for(extracted.path) {
            Some(test_rel) =>
              match
                verify_physical_workspace_target(snapshot.ws_folder, test_rel) {
                Ok((_, test_abs)) => {
                  let exists = @fs.exists(test_abs) catch { _ => false }
                  if exists {
                    let raw_t = @fs.read_file(test_abs).binary() catch {
                      _ => b""
                    }
                    if raw_t.length().to_int64() > limit_bytes {
                      Refused(
                        path=test_rel,
                        reason="companion test file exceeds 262,144 byte limit",
                      )
                    } else {
                      match @core.decode_lossless_utf8(raw_t) {
                        Some(txt) => Loaded(path=test_rel, raw_text=txt)
                        None =>
                          Refused(
                            path=test_rel,
                            reason="companion test file is not valid UTF-8",
                          )
                      }
                    }
                  } else {
                    Absent
                  }
                }
                Err(msg) => Refused(path=test_rel, reason=msg)
              }
            None => Absent
          }
        } else {
          Absent
        }
        Read(
          path=extracted.path,
          is_rego~,
          raw_text=extracted.content,
          admission_refusal=None,
          fixtures=[],
          companion_rego_test=companion,
        )
      }
      @core.verify_rego_rule_overlay(policy_input)
    }
    _ =>
      {
        report: {
          status: Failed,
          checks: [
            {
              id: "action.unsupported",
              domain: Okf,
              status: Failed,
              message: "Unsupported authoring action '\{snapshot.action_id}'.",
              path: Some(extracted.path),
            },
          ],
          score_delta: None,
        },
        admission: BlockedByVerification(
          reason="Unsupported authoring action '\{snapshot.action_id}'.",
        ),
      }
  }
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
/// Acquires the cross-instance advisory lockfile for a workspace root so
/// participating Mission Control instances serialize single-file proposal
/// applies cleanly.
async fn[T] with_workspace_apply_lock(
  service : AgentService,
  ws_folder : @core.FolderPath,
  body : async () -> T,
) -> T {
  let ws_key = @core.raw_byte_fingerprint(@utf8.encode(ws_folder.to_string()))
  let in_proc_lock = match service.workspace_apply_locks.get(ws_key) {
    Some(m) => m
    None => {
      let m = @async.Mutex()
      service.workspace_apply_locks[ws_key] = m
      m
    }
  }
  in_proc_lock.acquire()
  defer in_proc_lock.release()
  let locks_dir = service.folder.base().locks().to_string()
  @fs.mkdir(
    locks_dir,
    recursive=true,
    allow_exist=true,
    permission=private_folder_mode,
  ) catch {
    _ => ()
  }
  let safe_key = ws_key.replace_all(old=":", new="-")
  let lock_path = "\{locks_dir}/agent-ws-\{safe_key}.lock"
  let lock_file = @fs.open(
    lock_path,
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=private_file_mode,
  )
  defer lock_file.close()
  lock_file.lock(Exclusive)
  defer lock_file.unlock()
  body()
}

///|
fn App::list_agent_actions(
  self : App,
  request : @app.ListAgentActionsRequest,
) -> Array[@app.AgentActionDescriptorDto] raise Refusal {
  if request.workspace_id is Some(raw) {
    ignore(self.resolve_agent_workspace(raw))
  }
  @core.builtin_agent_actions()
}

///|
/// Atomically applies one verified `ReadOnly` single-file agent proposal under
/// cross-instance workspace lockfile coordination, physical containment,
/// lossless UTF-8 raw-byte fingerprint verification, and `ProposalApplyStarted`
/// -> atomic sibling rename -> `ProposalApplied` idempotent crash recovery.
async fn App::apply_agent_proposal(
  self : App,
  request : @app.ApplyAgentProposalRequest,
) -> @app.ApplyAgentProposalReply {
  let sid = request.session_id
  let tid = @agents_core.TurnId(request.turn_id) catch {
    _ => return NotFound(reason="Invalid turn_id '\{request.turn_id}'.")
  }
  let pid = @agents_core.ProposalId(request.proposal_id) catch {
    _ => return NotFound(reason="Invalid proposal_id '\{request.proposal_id}'.")
  }
  let store = self.agents.ensure_store()
  let sess_lock = self.agents.session_lock(sid)
  sess_lock.acquire()
  defer sess_lock.release()
  let mut loaded = self.agents.load_session(store, sid)
  if loaded.version is None {
    return NotFound(reason="Agent session '\{sid}' was not found.")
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
      reason="Proposal '\{request.proposal_id}' not found on turn '\{request.turn_id}'.",
    )
  }
  let target_rel = proposal.target_path()
  match proposal.admission() {
    Applied =>
      return AlreadyApplied(
        proposal_id=request.proposal_id,
        target_path=target_rel,
      )
    PendingVerification =>
      return BlockedByVerification(
        proposal_id=request.proposal_id,
        reason="Proposal verification has not completed yet.",
      )
    BlockedByVerification(reason) =>
      return BlockedByVerification(proposal_id=request.proposal_id, reason~)
    Stale | Superseded =>
      return StaleConflict(
        target_path=target_rel,
        expected_fingerprint=proposal.base_fingerprint(),
        current_fingerprint=None,
        reason="Proposal is no longer eligible (stale or superseded).",
      )
    Eligible | Applying => ()
  }
  let raw_ws = workspace_id_of_target(loaded.state.target())
  let (_, ws_folder) = self.resolve_agent_workspace(raw_ws)
  let action_id = loaded.state.action_id().as_string()
  let authorized_rel = match loaded.state.target() {
    Some(subj) => authorized_rel_path_of_subject(subj)
    None => None
  }
  match authorized_rel {
    Some(auth_rel) =>
      match
        @core.check_proposal_in_action_scope(
          action_id,
          auth_rel,
          target_rel,
          ws_folder.platform(),
        ) {
        Ok(_) => ()
        Err(reason) => return OutOfScope(target_path=target_rel, reason~)
      }
    None =>
      return OutOfScope(
        target_path=target_rel,
        reason="Session target does not authorize single-file proposal apply.",
      )
  }
  with_workspace_apply_lock(self.agents, ws_folder, async fn() -> @app.ApplyAgentProposalReply {
    // Re-load session inside workspace lock in case another instance applied it first.
    loaded = self.agents.load_session(store, sid)
    guard loaded.state.find_proposal(tid, pid) is Some(fresh_proposal) else {
      return NotFound(reason="Proposal '\{request.proposal_id}' was not found.")
    }
    if fresh_proposal.admission() == Applied {
      return AlreadyApplied(
        proposal_id=request.proposal_id,
        target_path=target_rel,
      )
    }
    let (clean_rel, target_abs) = match
      verify_physical_workspace_target(ws_folder, target_rel) {
      Ok(pair) => pair
      Err(reason) => return OutOfScope(target_path=target_rel, reason~)
    }
    // Read current file bytes (if present) for crash recovery & staleness check.
    let target_exists = @fs.exists(target_abs) catch { _ => false }
    let current_fp : String? = if target_exists {
      let cur_bytes = @fs.read_file(target_abs).binary() catch {
        err =>
          return StaleConflict(
            target_path=clean_rel,
            expected_fingerprint=fresh_proposal.base_fingerprint(),
            current_fingerprint=None,
            reason="Could not read target file on disk: \{reason_of(err)}",
          )
      }
      if @core.decode_lossless_utf8(cur_bytes) is None {
        return StaleConflict(
          target_path=clean_rel,
          expected_fingerprint=fresh_proposal.base_fingerprint(),
          current_fingerprint=None,
          reason="Target file on disk is not valid lossless UTF-8.",
        )
      }
      Some(@core.raw_byte_fingerprint(cur_bytes))
    } else {
      None
    }
    // Crash-recovery path: if `ProposalApplyStarted` was committed before a crash
    // and the file on disk ALREADY matches `content_digest`, finalize
    // `ProposalApplied` idempotently without rewriting the file!
    if fresh_proposal.admission() == Applying {
      if current_fp == Some(fresh_proposal.content_digest()) {
        ignore(
          self.agents.commit_command(
            store,
            sid,
            loaded,
            CompleteProposalApply(
              turn_id=tid,
              proposal_id=pid,
              applied_fingerprint=fresh_proposal.content_digest(),
            ),
          ),
        )
        return Applied(
          session_id=sid,
          turn_id=request.turn_id,
          proposal_id=request.proposal_id,
          target_path=clean_rel,
          applied_fingerprint=fresh_proposal.content_digest(),
        )
      }
    }
    // Verify caller-supplied expected_fingerprint AND pre-turn base_fingerprint.
    if request.expected_fingerprint is Some(exp) {
      if fresh_proposal.base_fingerprint() != Some(exp) ||
        current_fp != Some(exp) {
        return StaleConflict(
          target_path=clean_rel,
          expected_fingerprint=Some(exp),
          current_fingerprint=current_fp,
          reason="Target file fingerprint does not match expected pre-turn snapshot.",
        )
      }
    }
    if fresh_proposal.base_fingerprint() != current_fp {
      return StaleConflict(
        target_path=clean_rel,
        expected_fingerprint=fresh_proposal.base_fingerprint(),
        current_fingerprint=current_fp,
        reason="Target file changed on disk since the pre-turn base snapshot.",
      )
    }
    // Commit ProposalApplyStarted before touching the target file (if not already Applying).
    if fresh_proposal.admission() == Eligible {
      let (after_start, _) = self.agents.commit_command(
        store,
        sid,
        loaded,
        StartProposalApply(
          turn_id=tid,
          proposal_id=pid,
          target_path=clean_rel,
          content_digest=fresh_proposal.content_digest(),
        ),
      )
      loaded = after_start
    }
    // Ensure parent directory exists inside workspace and re-verify physical containment
    // immediately before staging & renaming.
    if parent_rel_of(clean_rel) is Some(p_rel) {
      let p_abs = join_relative_to_folder(ws_folder, p_rel).to_string()
      @fs.mkdir(p_abs, recursive=true, allow_exist=true) catch {
        err =>
          return OutOfScope(
            target_path=clean_rel,
            reason="Could not create parent directory: \{reason_of(err)}",
          )
      }
    }
    match verify_physical_workspace_target(ws_folder, clean_rel) {
      Ok(_) => ()
      Err(reason) => return OutOfScope(target_path=clean_rel, reason~)
    }
    let proposed_bytes = @utf8.encode(fresh_proposal.proposed_content())
    let seq_num = self.agents.event_seq_counter + 1L
    self.agents.event_seq_counter = seq_num
    let tmp_abs = "\{target_abs}.mc-apply-\{seq_num}.tmp"
    let mut renamed = false
    errdefer (if !renamed {
      @async.protect_from_cancel(() => {
        @fs.remove(tmp_abs, allow_missing=true) catch {
          _ => ()
        }
      }) catch {
        _ => ()
      }
    })
    @fs.write_file(tmp_abs, proposed_bytes, create_mode=CreateOrTruncate) catch {
      err =>
        return StaleConflict(
          target_path=clean_rel,
          expected_fingerprint=fresh_proposal.base_fingerprint(),
          current_fingerprint=current_fp,
          reason="Failed writing staged proposal file: \{reason_of(err)}",
        )
    }
    // Final pre-rename containment check against parent symlink swaps.
    match verify_physical_workspace_target(ws_folder, clean_rel) {
      Ok(_) => ()
      Err(reason) => {
        @fs.remove(tmp_abs, allow_missing=true) catch {
          _ => ()
        }
        return OutOfScope(target_path=clean_rel, reason~)
      }
    }
    replace_file(tmp_abs, target_abs) catch {
      err =>
        return StaleConflict(
          target_path=clean_rel,
          expected_fingerprint=fresh_proposal.base_fingerprint(),
          current_fingerprint=current_fp,
          reason="Atomic rename failed: \{reason_of(err)}",
        )
    }
    renamed = true
    // Optional white-box test hook to inject a simulated crash right between
    // atomic rename and committing `ProposalApplied`.
    if self.agents.after_proposal_rename_hook.val is Some(hook) {
      hook(clean_rel)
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
    self.states.known.remove(ws_folder.to_string())
    self.record_diagnostic(
      source=ServerLifecycle,
      severity=Info,
      name="agent_proposal_applied",
      summary="Applied agent proposal '\{request.proposal_id}' to '\{clean_rel}' and invalidated workspace caches.",
    )
    Applied(
      session_id=sid,
      turn_id=request.turn_id,
      proposal_id=request.proposal_id,
      target_path=clean_rel,
      applied_fingerprint=applied_fp,
    )
  })
}
