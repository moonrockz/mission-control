// Unified server RPC handlers for first-class Mission Control Attestations
// (`attest_list`, `attest_show`, `attest_verify`, `attest_record`,
// `attest_revoke`, `attest_publish`) backing both the CLI and the Web UI
// (Task 3.4, `ATT-1`, `SEC-1`, `UI-1`).

///|
fn wire_attestation_rejection(
  reason : @state_store.AttestationRejectionReason,
) -> (String, String) {
  match reason {
    CanonicalDigestTampered =>
      (
        "CanonicalDigestTampered", "canonical_digest does not match attestation body",
      )
    UnsignedAttestationRefused =>
      (
        "UnsignedAttestationRefused", "unsigned attestations cannot satisfy gates",
      )
    UnrecognizedSignatureRefused(raw_tag~) =>
      (
        "UnrecognizedSignatureRefused",
        "unrecognized signature variant '\{raw_tag}' fails closed",
      )
    UnrecognizedScopeRefused(raw_tag~) =>
      (
        "UnrecognizedScopeRefused",
        "unrecognized scope variant '\{raw_tag}' fails closed",
      )
    NamespaceMismatch(expected~, actual~) =>
      (
        "NamespaceMismatch",
        "SSH signature namespace '\{actual}' does not match required '\{expected}'",
      )
    PrincipalMismatch(actor~, principal~) =>
      (
        "PrincipalMismatch",
        "SSH signature principal '\{principal}' does not match actor '\{actor}'",
      )
    UntrustedSigner(principal~) =>
      (
        "UntrustedSigner",
        "signer '\{principal}' is not trusted by origin/main:.config/mission-control-signers or lacks live repository admin authority",
      )
    SignatureVerificationFailed(detail~) =>
      ("SignatureVerificationFailed", detail)
    CiJobNotSucceeded(job_name~, detail~) =>
      ("CiJobNotSucceeded", "CI job '\{job_name}' did not succeed: \{detail}")
    AuthorityInsufficient(required~, actual~) =>
      (
        "AuthorityInsufficient",
        "authority role \{@debug.to_string(actual)} does not satisfy required \{@debug.to_string(required)}",
      )
    TargetMismatch => ("TargetMismatch", "attestation target does not match")
    ScopeMismatch => ("ScopeMismatch", "attestation scope does not match")
    DispositionMismatch =>
      ("DispositionMismatch", "attestation disposition is not allowed")
  }
}

///|
fn wire_attestation_status(
  status : @state_store.AttestationStatus,
) -> @app.WireAttestationStatus {
  match status {
    Active => Active
    Expired(expired_at_ms~) =>
      Expired(
        expired_at_ms=@app.UnixMillis(expired_at_ms) catch {
          _ => @app.UnixMillis::zero()
        },
      )
    Revoked(revoked_by~) =>
      Revoked(
        revoked_by=@app.WireAttestationId(revoked_by.as_str()) catch {
          _ => abort("validated AttestationId")
        },
      )
    Rejected(reason~) => {
      let (code, detail) = wire_attestation_rejection(reason)
      Rejected(code~, detail~)
    }
  }
}

///|
fn App::attestation_store(self : App) -> JsonlAttestationStore {
  JsonlAttestationStore(self.folder.attestations_dir())
}

///|
fn App::require_attestation_project(
  self : App,
  project : @app.ProjectId,
) -> Unit raise Refusal {
  match self.ensure_project_registered(project) {
    Ok(_) => ()
    Err(msg) => raise Refusal(msg)
  }
}

///|
fn App::attestation_publish_service(self : App) -> AttestationPublishService {
  AttestationPublishService(
    self.attestation_store(),
    self.workflow_ledger.git_journal(),
  )
}

///|
async fn App::resolve_state_store_branch(
  self : App,
  ws_root : @core.FolderPath,
) -> Result[@workflow_ledger.JournalBranchName, String] noraise {
  let files = answer(
    @core.read_workspace_layered_config_files(ws_root),
    self.machine,
  )
  let cfg = @core.parse_workspace_state_store_config(files[:])
  if !cfg.problems.is_empty() {
    return Err(cfg.problems.iter().collect().join("; "))
  }
  guard cfg.is_configured() && cfg.branch is Some(wire_branch) else {
    return Err(
      "Consolidated [state_store] is not enabled in mission-control.toml.",
    )
  }
  let branch = @workflow_ledger.JournalBranchName(wire_branch.to_string()) catch {
    err => return Err(err.message())
  }
  Ok(branch)
}

///|
/// Loads local + optionally published attestations and their source tags for a
/// registered project. Never modifies Git or disk.
async fn App::load_project_attestations(
  self : App,
  project : @app.ProjectId,
  include_published~ : Bool,
) -> (
  ReadOnlyArray[@state_store.Attestation],
  Map[@state_store.AttestationId, @app.WireAttestationSource],
  ReadOnlyArray[String],
) raise Refusal {
  let local_atts = self.attestation_store().read_all(project) catch {
      err => raise Refusal(err.message())
    }
  let merged : Array[@state_store.Attestation] = []
  let local_by_id : Map[@state_store.AttestationId, @state_store.Attestation] = Map([],
  )
  let sources : Map[@state_store.AttestationId, @app.WireAttestationSource] = Map([],
  )
  let warnings : Array[String] = []
  // Load published records first when `include_published` is true so an
  // unauthenticated local draft sharing an ID can never silently shadow a
  // published record (P1-2); surface any digest conflict explicitly.
  let seen_pub : Map[@state_store.AttestationId, @state_store.Sha256Digest] = Map([],
  )
  if include_published {
    match self.resolve_ledger_workspace(project, None) {
      Ok(ws) =>
        match self.resolve_state_store_branch(ws.root) {
          Ok(branch) => {
            let svc = self.attestation_publish_service()
            match
              (Ok(svc.read_published(repo_dir=ws.root, branch~)) catch {
                err => Err(err)
              }) {
              Ok((pub_atts, pub_warnings)) => {
                for w in pub_warnings {
                  warnings.push(w)
                }
                for att in pub_atts {
                  if !seen_pub.contains(att.id()) {
                    seen_pub[att.id()] = att.canonical_digest()
                    sources[att.id()] = Published
                    merged.push(att)
                  }
                }
              }
              Err(err) => warnings.push(err.message())
            }
          }
          Err(_) => ()
        }
      Err(_) => ()
    }
  }
  for att in local_atts {
    match seen_pub.get(att.id()) {
      Some(pub_digest) =>
        if pub_digest == att.canonical_digest() {
          sources[att.id()] = LocalAndPublished
        } else {
          warnings.push(
            "attestation '\{att.id().as_str()}' local digest (\{att.canonical_digest().as_str()}) conflicts with published digest (\{pub_digest.as_str()}); using published record",
          )
        }
      None =>
        if !local_by_id.contains(att.id()) {
          local_by_id[att.id()] = att
          sources[att.id()] = LocalOnly
          merged.push(att)
        }
    }
  }
  (
    ReadOnlyArray::from_array(merged),
    sources,
    ReadOnlyArray::from_array(warnings),
  )
}

///|
/// Verifies cryptographic proofs for every attestation in `atts` against
/// `origin/main:.config/mission-control-signers` when available, failing closed
/// whenever signers are absent or invalid. Also returns authenticated GitHub
/// job completion timestamps (`completed_at_ms`) for verified `CiRunJobRef`
/// attestations so callers never trust attacker-controlled `issued_at_ms`.
async fn App::verify_attestation_proofs_with_timestamps(
  self : App,
  project : @app.ProjectId,
  atts : ReadOnlyArray[@state_store.Attestation],
) -> (
  Map[@state_store.AttestationId, @state_store.AttestationRejectionReason?],
  Map[@state_store.AttestationId, Int64],
) noraise {
  let signer = default_ssh_attestation_signer()
  let ws_res : Result[@core.FolderPath, String] = match
    self.resolve_ledger_workspace(project, None) {
    Ok(ws) => Ok(ws.root)
    Err(reason) => Err(reason)
  }
  let signers_res : Result[String, String] = match ws_res {
    Ok(repo_dir) =>
      Ok(signer.read_origin_main_signers(repo_dir~)) catch {
        err => Err(err.message())
      }
    Err(reason) => Err(reason)
  }
  let ci_run_cache : Map[String, Result[(String, String, String?), String]] = Map([],
  )
  let authority_cache : Map[String, Result[String, String]] = Map([])
  let cache : Map[
    @state_store.AttestationId,
    @state_store.AttestationRejectionReason?,
  ] = Map([])
  let ci_timestamps : Map[@state_store.AttestationId, Int64] = Map([])
  for att in atts {
    let verdict : @state_store.AttestationRejectionReason? = match
      att.signature() {
      Unsigned => Some(UnsignedAttestationRefused)
      UnrecognizedSignature(raw_tag~) =>
        Some(UnrecognizedSignatureRefused(raw_tag~))
      SshSig(..) =>
        match signers_res {
          Err(detail) => Some(SignatureVerificationFailed(detail~))
          Ok(signers_content) => {
            let ssh_verdict = signer.verify(att~, signers_content~) catch {
              err => Some(SignatureVerificationFailed(detail=err.message()))
            }
            match ssh_verdict {
              Some(reason) => Some(reason)
              None =>
                match @state_store.github_login_from_actor(att.body().actor()) {
                  None =>
                    Some(
                      SignatureVerificationFailed(
                        detail="live authority verification requires a valid github:<login> principal, got `\{att.body().actor().as_str()}`",
                      ),
                    )
                  Some(github_login) =>
                    match ws_res {
                      Err(detail) => Some(SignatureVerificationFailed(detail~))
                      Ok(repo_dir) => {
                        let perm_res = match authority_cache.get(github_login) {
                          Some(cached) => cached
                          None => {
                            let res : Result[String, String] = Ok(
                              self.authority_verifier.val.fetch_collaborator_permission(
                                repo_dir~,
                                github_login~,
                              ),
                            ) catch {
                              err => Err(err.message())
                            }
                            authority_cache[github_login] = res
                            res
                          }
                        }
                        match perm_res {
                          Err(detail) =>
                            Some(
                              SignatureVerificationFailed(
                                detail="live actor authority verification failed: \{detail}",
                              ),
                            )
                          Ok(perm_json) =>
                            @state_store.verify_github_actor_authority_response(
                              perm_json,
                              actor=att.body().actor(),
                              claimed_role=att.body().authority_role(),
                            )
                        }
                      }
                    }
                }
            }
          }
        }
      CiRunJobRef(workflow_run_id~, job_name~, ..) =>
        match ws_res {
          Err(detail) =>
            Some(CiJobNotSucceeded(job_name=job_name.as_str(), detail~))
          Ok(repo_dir) => {
            let run_id_key = workflow_run_id.as_str()
            let fetched = match ci_run_cache.get(run_id_key) {
              Some(cached) => cached
              None => {
                let res : Result[(String, String, String?), String] = Ok(
                  self.ci_job_verifier.val.fetch_run_and_jobs(
                    repo_dir~,
                    workflow_run_id=run_id_key,
                  ),
                ) catch {
                  err => Err(err.message())
                }
                ci_run_cache[run_id_key] = res
                res
              }
            }
            match fetched {
              Err(detail) =>
                Some(CiJobNotSucceeded(job_name=job_name.as_str(), detail~))
              Ok((run_json, jobs_json, expected_repo)) =>
                match
                  @state_store.verify_ci_run_job_response_with_timestamp(
                    run_json,
                    jobs_json,
                    att~,
                    expected_repo~,
                  ) {
                  Ok(completed_at_ms) => {
                    ci_timestamps[att.id()] = completed_at_ms
                    None
                  }
                  Err(reason) => Some(reason)
                }
            }
          }
        }
    }
    cache[att.id()] = verdict
  }
  (cache, ci_timestamps)
}

///|
async fn App::verify_attestation_proofs(
  self : App,
  project : @app.ProjectId,
  atts : ReadOnlyArray[@state_store.Attestation],
) -> Map[@state_store.AttestationId, @state_store.AttestationRejectionReason?] noraise {
  self.verify_attestation_proofs_with_timestamps(project, atts).0
}

///|
fn missing_proof_rejection() -> @state_store.AttestationRejectionReason? {
  Some(
    @state_store.AttestationRejectionReason::SignatureVerificationFailed(
      detail="proof verification result missing",
    ),
  )
}

///|
async fn App::attest_list(
  self : App,
  req : @app.WireAttestListRequest,
) -> @app.WireAttestListReply raise Refusal {
  self.require_attestation_project(req.project)
  let include_published = req.include_published.unwrap_or(true)
  let (atts, sources, warnings) = self.load_project_attestations(
    req.project,
    include_published~,
  )
  let proofs = self.verify_attestation_proofs(req.project, atts)
  let now_ms = (self.now)().to_int64()
  let statuses = @state_store.evaluate_attestation_log(atts, now_ms~, verify_proof=att => {
    proofs.get(att.id()).unwrap_or(missing_proof_rejection())
  })
  let items : Array[@app.WireAttestationListItem] = []
  for att in atts {
    let source = sources.get(att.id()).unwrap_or(LocalOnly)
    let status = statuses
      .get(att.id())
      .map(wire_attestation_status)
      .unwrap_or(
        Rejected(code="Unknown", detail="attestation status unavailable"),
      )
    items.push({ attestation: att.to_wire(), source, status, })
  }
  { project: req.project, items: ReadOnlyArray::from_array(items), warnings, }
}

///|
async fn App::attest_show(
  self : App,
  req : @app.WireAttestShowRequest,
) -> @app.WireAttestShowReply raise Refusal {
  self.require_attestation_project(req.project)
  let target_id = @state_store.AttestationId(req.id.to_string()) catch {
    err => raise Refusal(err.message())
  }
  let (atts, sources, _) = self.load_project_attestations(
    req.project,
    include_published=true,
  )
  let mut found : @state_store.Attestation? = None
  for att in atts {
    if att.id() == target_id {
      found = Some(att)
      break
    }
  }
  guard found is Some(att) else {
    raise Refusal(
      "Attestation '\{req.id.to_string()}' not found in project '\{req.project.to_string()}'.",
    )
  }
  let proofs = self.verify_attestation_proofs(req.project, atts)
  let now_ms = (self.now)().to_int64()
  let statuses = @state_store.evaluate_attestation_log(atts, now_ms~, verify_proof=item => {
    proofs.get(item.id()).unwrap_or(None)
  })
  let status = statuses
    .get(target_id)
    .map(wire_attestation_status)
    .unwrap_or(
      Rejected(code="Unknown", detail="attestation status unavailable"),
    )
  {
    project: req.project,
    attestation: att.to_wire(),
    source: sources.get(target_id).unwrap_or(LocalOnly),
    status,
    signing_payload: att.signing_payload(),
  }
}

///|
async fn App::attest_verify(
  self : App,
  req : @app.WireAttestVerifyRequest,
) -> @app.WireAttestVerifyReply raise Refusal {
  self.require_attestation_project(req.project)
  let target_id = @state_store.AttestationId(req.id.to_string()) catch {
    err => raise Refusal(err.message())
  }
  let (atts, _, _) = self.load_project_attestations(
    req.project,
    include_published=true,
  )
  let mut found : @state_store.Attestation? = None
  for att in atts {
    if att.id() == target_id {
      found = Some(att)
      break
    }
  }
  guard found is Some(att) else {
    raise Refusal(
      "Attestation '\{req.id.to_string()}' not found in project '\{req.project.to_string()}'.",
    )
  }
  let proofs = self.verify_attestation_proofs(req.project, atts)
  let verified_at = req.now_ms.unwrap_or((self.now)())
  let statuses = @state_store.evaluate_attestation_log(
    atts,
    now_ms=verified_at.to_int64(),
    verify_proof=item => proofs.get(item.id()).unwrap_or(None),
  )
  let status = statuses
    .get(target_id)
    .map(wire_attestation_status)
    .unwrap_or(
      Rejected(code="Unknown", detail="attestation status unavailable"),
    )
  {
    project: req.project,
    id: req.id,
    canonical_digest: att.to_wire().canonical_digest,
    status,
    verified_at_ms: verified_at,
  }
}

///|
fn build_attestation_body_from_record_req(
  req : @app.WireAttestRecordRequest,
  issued_at_ms : Int64,
) -> @state_store.AttestationBody raise @state_store.AttestationError {
  let ev_refs : Array[@state_store.EvidenceRef] = []
  for r in req.evidence_refs {
    ev_refs.push(@state_store.EvidenceRef(r.to_string()))
  }
  let target : @state_store.AttestationTarget = match req.target {
    Commit(commit_sha~, version~) =>
      Commit(
        commit_sha=@state_store.GitCommitId(commit_sha.to_string()),
        version~,
      )
    Release(version~, commit_sha~, artifact_digest~) =>
      Release(
        version~,
        commit_sha=@state_store.GitCommitId(commit_sha.to_string()),
        artifact_digest=@state_store.Sha256Digest(artifact_digest.to_string()),
      )
    Artifact(artifact_name~, artifact_digest~, commit_sha~) => {
      let sha = match commit_sha {
        Some(s) => Some(@state_store.GitCommitId(s.to_string()))
        None => None
      }
      Artifact(
        artifact_name=@state_store.NonEmptyText(
          artifact_name.to_string(),
          field="artifact_name",
        ),
        artifact_digest=@state_store.Sha256Digest(artifact_digest.to_string()),
        commit_sha=sha,
      )
    }
  }
  let scope : @state_store.AttestationScope = match req.scope {
    SmokePlatform(platform~) =>
      SmokePlatform(
        platform=match platform {
          Macos => Macos
          Windows => Windows
          Linux => Linux
          LinuxArm64 => LinuxArm64
          DarwinX64 => DarwinX64
          WindowsArm64 => WindowsArm64
        },
      )
    Gate(gate~) =>
      Gate(
        gate=match gate {
          Browser => Browser
          Release => Release
          MooncakesPublish => MooncakesPublish
        },
      )
    ChannelPublish(channel~) => ChannelPublish(channel~)
    ChannelPromotion(from~, to~) => ChannelPromotion(from~, to~)
    FeatureFlag(flag_key~, rule_digest~) =>
      FeatureFlag(
        flag_key=@state_store.FlagKey(flag_key.to_string()),
        rule_digest=match rule_digest {
          Some(d) => Some(@state_store.Sha256Digest(d.to_string()))
          None => None
        },
      )
    Custom(namespace_name~, name~) =>
      Custom(
        namespace_name=@state_store.ScopeNamespace(namespace_name.to_string()),
        name=@state_store.ScopeName(name.to_string()),
      )
    UnrecognizedScope(raw_tag~) => UnrecognizedScope(raw_tag~)
  }
  let disposition : @state_store.AttestationDisposition = match
    req.disposition {
    Verified => Verified
    Waived => Waived
    Approved => Approved
    Failed => Failed
    Revoked(replaces~) =>
      Revoked(replaces=@state_store.AttestationId(replaces.to_string()))
  }
  @state_store.AttestationBody(
    id=@state_store.AttestationId(req.id.to_string()),
    actor=@state_store.ActorIdentity(req.actor.to_string()),
    authority_role=match req.authority_role {
      RepoAdmin => RepoAdmin
      ReleaseManager => ReleaseManager
      CiVerifier => CiVerifier
      SecurityOfficer => SecurityOfficer
    },
    target~,
    scope~,
    disposition~,
    policy_context=match req.policy_context {
      Pre1_0 => Pre1_0
      Production => Production
    },
    rationale=@state_store.AttestationRationale(req.rationale.to_string()),
    evidence_refs=ReadOnlyArray::from_array(ev_refs),
    issued_at_ms~,
    expires_at_ms=req.expires_at_ms.map(e => e.to_int64()),
  )
}

///|
/// Caller must hold `attestation_store().with_project_lock(req.project, ...)`.
async fn App::attest_record_unlocked(
  self : App,
  store : JsonlAttestationStore,
  req : @app.WireAttestRecordRequest,
) -> @app.WireAttestRecordReply raise Refusal {
  let issued_at_ms = (self.now)().to_int64()
  let body = build_attestation_body_from_record_req(req, issued_at_ms) catch {
    err => raise Refusal(err.message())
  }
  let mut att = @state_store.Attestation::create_unsigned(body) catch {
    err => raise Refusal(err.message())
  }
  if req.sign_key_path is Some(key_path) {
    let signer = default_ssh_attestation_signer()
    att = signer.sign(att~, key_path~) catch {
      err => raise Refusal(err.message())
    }
  }
  store.append_unlocked(req.project, att) catch {
    err => raise Refusal(err.message())
  }
  {
    project: req.project,
    attestation: att.to_wire(),
    signing_payload: att.signing_payload(),
  }
}

///|
async fn App::attest_record(
  self : App,
  req : @app.WireAttestRecordRequest,
) -> @app.WireAttestRecordReply raise Refusal {
  self.require_attestation_project(req.project)
  let store = self.attestation_store()
  store.with_project_lock(req.project, () => {
    self.attest_record_unlocked(store, req)
  })
}

///|
async fn App::attest_revoke(
  self : App,
  req : @app.WireAttestRevokeRequest,
) -> @app.WireAttestRecordReply raise Refusal {
  self.require_attestation_project(req.project)
  let replaces_id = @state_store.AttestationId(req.replaces.to_string()) catch {
    err => raise Refusal(err.message())
  }
  let store = self.attestation_store()
  store.with_project_lock(req.project, () => {
    let (atts, _, _) = self.load_project_attestations(
      req.project,
      include_published=true,
    )
    let mut target_att : @state_store.Attestation? = None
    for att in atts {
      if att.id() == replaces_id {
        target_att = Some(att)
        break
      }
    }
    guard target_att is Some(orig) else {
      raise Refusal(
        "Cannot revoke unknown attestation '\{req.replaces.to_string()}' in project '\{req.project.to_string()}'.",
      )
    }
    let orig_wire = orig.to_wire()
    self.attest_record_unlocked(store, {
      project: req.project,
      id: req.id,
      actor: req.actor,
      authority_role: req.authority_role,
      target: orig_wire.target,
      scope: orig_wire.scope,
      disposition: Revoked(replaces=req.replaces),
      policy_context: orig_wire.policy_context,
      rationale: req.rationale,
      evidence_refs: [],
      expires_at_ms: None,
      sign_key_path: req.sign_key_path,
    })
  })
}

///|
async fn App::attest_publish(
  self : App,
  req : @app.WireAttestPublishRequest,
) -> @app.WireAttestPublishReply raise Refusal {
  self.require_attestation_project(req.project)
  let ws = match self.resolve_ledger_workspace(req.project, None) {
    Ok(w) => w
    Err(reason) => raise Refusal(reason)
  }
  let branch = match self.resolve_state_store_branch(ws.root) {
    Ok(b) => b
    Err(reason) => raise Refusal(reason)
  }
  let svc = self.attestation_publish_service()
  match req.action {
    Preview(selected_ids~, allow_unsigned~) => {
      let domain_ids = match selected_ids {
        None => None
        Some(ids) => {
          let arr : Array[@state_store.AttestationId] = []
          for id in ids {
            arr.push(
              @state_store.AttestationId(id.to_string()) catch {
                err => raise Refusal(err.message())
              },
            )
          }
          Some(ReadOnlyArray::from_array(arr))
        }
      }
      let preview = svc.preview(
        project=req.project,
        repo_dir=ws.root,
        branch~,
        selected_ids=domain_ids,
        allow_unsigned~,
      ) catch {
        err => raise Refusal(err.message())
      }
      let excl : Array[@app.WireAttestPublishExclusion] = []
      for ex in preview.excluded {
        let (code, detail) = match ex.reason {
          PrivatePath(field~, detail~) => ("PrivatePath", "\{field}: \{detail}")
          AlreadyPublished =>
            ("AlreadyPublished", "already published on \{branch.as_str()}")
          UnsignedDraft =>
            ("UnsignedDraft", "unsigned local draft excluded from publication")
        }
        excl.push({
          id: @app.WireAttestationId(ex.id.as_str()) catch {
            _ => abort("validated AttestationId")
          },
          code,
          detail,
        })
      }
      {
        project: req.project,
        action: "preview",
        branch: preview.branch,
        eligible_ids: ReadOnlyArray::from_array(
          preview.eligible
          .iter()
          .map(a => {
            @app.WireAttestationId(a.id().as_str()) catch {
              _ => abort("validated AttestationId")
            }
          })
          .collect(),
        ),
        excluded: ReadOnlyArray::from_array(excl),
        target_streams: ReadOnlyArray::from_array(
          preview.target_streams.iter().map(s => s.as_str()).collect(),
        ),
        selection_digest: Some(
          @app.WireSha256Digest(preview.selection_digest.as_str()) catch {
            _ => abort("validated Sha256Digest")
          },
        ),
        published_count: 0,
        pending_batches: 0,
        outcome: "PreviewReady",
      }
    }
    Confirm(selection_digest~, selected_ids~, allow_unsigned~) => {
      let domain_digest = @state_store.Sha256Digest(
        selection_digest.to_string(),
      ) catch {
        err => raise Refusal(err.message())
      }
      let domain_ids = match selected_ids {
        None => None
        Some(ids) => {
          let arr : Array[@state_store.AttestationId] = []
          for id in ids {
            arr.push(
              @state_store.AttestationId(id.to_string()) catch {
                err => raise Refusal(err.message())
              },
            )
          }
          Some(ReadOnlyArray::from_array(arr))
        }
      }
      let receipt = svc.confirm(
        project=req.project,
        repo_dir=ws.root,
        branch~,
        expected_selection_digest=domain_digest,
        selected_ids=domain_ids,
        allow_unsigned~,
      ) catch {
        err => raise Refusal(err.message())
      }
      {
        project: req.project,
        action: "confirm",
        branch: receipt.branch,
        eligible_ids: [],
        excluded: [],
        target_streams: [],
        selection_digest: Some(selection_digest),
        published_count: receipt.published_count,
        pending_batches: receipt.queued_batches,
        outcome: "Confirmed",
      }
    }
    Sync(attempts~) => {
      let snap = svc.sync(
        repo_dir=ws.root,
        branch~,
        attempts=attempts.unwrap_or(4),
      ) catch {
        err => raise Refusal(err.message())
      }
      let (pub_atts, _) = decode_attestations_from_journal_history(
        snap.revision.history,
      )
      let outcome = match snap.outcome {
        Confirmed => "Confirmed"
        Deferred => "Deferred"
        Conflicted(_) => "Conflicted"
      }
      {
        project: req.project,
        action: "sync",
        branch: branch.as_str(),
        eligible_ids: [],
        excluded: [],
        target_streams: [],
        selection_digest: None,
        published_count: pub_atts.length(),
        pending_batches: snap.pending.length(),
        outcome,
      }
    }
    Status => {
      let (pub_atts, _) = svc.read_published(repo_dir=ws.root, branch~) catch {
        err => raise Refusal(err.message())
      }
      let pending = self.workflow_ledger
        .git_journal()
        .pending(repo_dir=ws.root, branch~) catch {
          err => raise Refusal(err.message())
        }
      {
        project: req.project,
        action: "status",
        branch: branch.as_str(),
        eligible_ids: [],
        excluded: [],
        target_streams: [],
        selection_digest: None,
        published_count: pub_atts.length(),
        pending_batches: pending.length(),
        outcome: "Ready",
      }
    }
  }
}
