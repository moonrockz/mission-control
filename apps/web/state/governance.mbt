// Pure governance state, host-side SSH signing confirmation workflow,
// and feature flag / kill-switch transitions for Settings -> Attestations
// and Settings -> Feature Flags (Tasks 3.5 & 5.3).
//
// Security invariant: private SSH key material NEVER enters browser memory or
// browser state. `sign_key_path` carries only a host filesystem path forwarded
// to the server RPC after explicit payload/digest confirmation.

///|
/// Declarative server RPCs for Attestations, Release Channels, and Feature Flags.
#derive(Eq, Debug)
pub(all) enum GovernanceRpc {
  ListAttestations(@app.WireAttestListRequest)
  VerifyAttestation(@app.WireAttestVerifyRequest)
  RecordAttestation(@app.WireAttestRecordRequest)
  RevokeAttestation(@app.WireAttestRevokeRequest)
  ListFlags(@app.WireFlagListRequest)
  EvaluateFlag(@app.WireFlagEvaluateRequest)
  EnableFlag(@app.WireFlagEnableRequest)
  DisableFlag(@app.WireFlagDisableRequest)
  ReadReleaseStatus(@app.WireReleaseStatusRequest)
}

///|
pub extend GovernanceRpc with Eq::{equal, not_equal}

///|
pub extend GovernanceRpc with @debug.Debug::{to_repr}

///|
/// Loading state for governance RPC replies.
#derive(Eq, Debug)
pub(all) enum GovernanceLoad[T] {
  GovIdle
  GovLoading
  GovReady(T)
  GovFailed(String)
}

///|
/// Editable draft for authoring and host-signing an immutable attestation.
#derive(Eq, Debug)
pub(all) struct AttestationAuthorDraft {
  id : String
  actor : String
  authority_role : String
  target_kind : String
  commit_sha : String
  version : String
  artifact_digest : String
  scope : String
  disposition : String
  policy_context : String
  rationale : String
  sign_key_path : String
  digest_confirmed : Bool
  error : String?
}

///|
pub fn AttestationAuthorDraft::initial() -> AttestationAuthorDraft {
  {
    id: "",
    actor: "",
    authority_role: "repo-admin",
    target_kind: "commit",
    commit_sha: "",
    version: "",
    artifact_digest: "",
    scope: "smoke:macos",
    disposition: "verified",
    policy_context: "pre-1.0",
    rationale: "",
    sign_key_path: "",
    digest_confirmed: false,
    error: None,
  }
}

///|
pub extend AttestationAuthorDraft with Eq::{equal, not_equal}

///|
pub extend AttestationAuthorDraft with @debug.Debug::{to_repr}

///|
/// Editable draft for revoking an existing attestation via append-only `Revoked`.
#derive(Eq, Debug)
pub(all) struct AttestationRevokeDraft {
  replaces : String
  id : String
  actor : String
  rationale : String
  sign_key_path : String
  error : String?
}

///|
pub extend AttestationRevokeDraft with Eq::{equal, not_equal}

///|
pub extend AttestationRevokeDraft with @debug.Debug::{to_repr}

///|
/// Editable draft for enabling or kill-switching a feature flag.
#derive(Eq, Debug)
pub(all) struct FlagEditDraft {
  key : String
  channel : String
  platform : String
  min_version : String
  require_verified_release : Bool
  attestation_id : String
  kill_reason : String
  error : String?
}

///|
pub fn FlagEditDraft::initial() -> FlagEditDraft {
  {
    key: "",
    channel: "preview",
    platform: "",
    min_version: "",
    require_verified_release: true,
    attestation_id: "",
    kill_reason: "",
    error: None,
  }
}

///|
pub extend FlagEditDraft with Eq::{equal, not_equal}

///|
pub extend FlagEditDraft with @debug.Debug::{to_repr}

///|
/// Consolidated pure governance state inside `Model`.
#derive(Eq, Debug)
pub(all) struct GovernanceState {
  epoch : Int32
  attestations : GovernanceLoad[@app.WireAttestListReply]
  selected_attestation_id : String?
  verification : GovernanceLoad[@app.WireAttestVerifyReply]
  attest_busy : Bool
  attest_status : String?
  attest_draft : AttestationAuthorDraft
  revoke_draft : AttestationRevokeDraft?
  flags : GovernanceLoad[@app.WireFlagListReply]
  selected_flag_key : String?
  flag_evaluation : GovernanceLoad[@app.WireFlagEvaluateReply]
  flag_busy : Bool
  flag_status : String?
  flag_draft : FlagEditDraft
  release_status : GovernanceLoad[@app.WireReleaseStatusReply]
}

///|
pub fn GovernanceState::initial() -> GovernanceState {
  {
    epoch: 0,
    attestations: GovIdle,
    selected_attestation_id: None,
    verification: GovIdle,
    attest_busy: false,
    attest_status: None,
    attest_draft: AttestationAuthorDraft::initial(),
    revoke_draft: None,
    flags: GovIdle,
    selected_flag_key: None,
    flag_evaluation: GovIdle,
    flag_busy: false,
    flag_status: None,
    flag_draft: FlagEditDraft::initial(),
    release_status: GovIdle,
  }
}

///|
/// Clears all project-scoped governance data and advances `epoch` so any
/// in-flight RPC replies from the previous project (even after switching
/// A -> B -> A) are rejected when they arrive out of order.
pub fn GovernanceState::for_other_project(
  self : GovernanceState,
) -> GovernanceState {
  { ..GovernanceState::initial(), epoch: self.epoch + 1, }
}

///|
pub extend GovernanceState with Eq::{equal, not_equal}

///|
pub extend GovernanceState with @debug.Debug::{to_repr}

///|
#derive(Eq, Debug)
pub(all) enum AttestDraftField {
  AttestId
  AttestActor
  AttestRole
  AttestTargetKind
  AttestCommitSha
  AttestVersion
  AttestArtifactDigest
  AttestScope
  AttestDisposition
  AttestPolicy
  AttestRationale
  AttestSignKeyPath
}

///|
pub extend AttestDraftField with Eq::{equal, not_equal}

///|
pub extend AttestDraftField with @debug.Debug::{to_repr}

///|
#derive(Eq, Debug)
pub(all) enum RevokeDraftField {
  RevokeId
  RevokeActor
  RevokeRationale
  RevokeSignKeyPath
}

///|
pub extend RevokeDraftField with Eq::{equal, not_equal}

///|
pub extend RevokeDraftField with @debug.Debug::{to_repr}

///|
#derive(Eq, Debug)
pub(all) enum FlagDraftField {
  FlagKeyField
  FlagChannelField
  FlagPlatformField
  FlagMinVersionField
  FlagAttestationField
  FlagKillReasonField
}

///|
pub extend FlagDraftField with Eq::{equal, not_equal}

///|
pub extend FlagDraftField with @debug.Debug::{to_repr}

///|
/// Messages for Attestations and Feature Flags Web UI surfaces.
#derive(Eq, Debug)
pub(all) enum GovernanceMsg {
  RefreshAttestations
  AttestationsLoaded(
    Int32,
    @app.ProjectId,
    Result[@app.WireAttestListReply, String],
  )
  SelectAttestation(String)
  VerifyAttestation(String)
  AttestationVerified(
    Int32,
    @app.ProjectId,
    Result[@app.WireAttestVerifyReply, String],
  )
  UpdateAttestDraft(AttestDraftField, String)
  ToggleAttestDigestConfirmed
  SubmitAttestRecord
  AttestRecorded(
    Int32,
    @app.ProjectId,
    Result[@app.WireAttestRecordReply, String],
  )
  OpenRevokeDraft(String)
  CancelRevokeDraft
  UpdateRevokeDraft(RevokeDraftField, String)
  SubmitAttestRevoke
  AttestRevoked(
    Int32,
    @app.ProjectId,
    Result[@app.WireAttestRecordReply, String],
  )
  RefreshFlags
  FlagsLoaded(Int32, @app.ProjectId, Result[@app.WireFlagListReply, String])
  ReleaseStatusLoaded(
    Int32,
    @app.ProjectId,
    Result[@app.WireReleaseStatusReply, String],
  )
  SelectFlag(String)
  EvaluateFlag(String, @app.WireTargetPlatform)
  FlagEvaluated(
    Int32,
    @app.ProjectId,
    Result[@app.WireFlagEvaluateReply, String],
  )
  UpdateFlagDraft(FlagDraftField, String)
  ToggleFlagRequireVerified
  SubmitFlagEnable
  SubmitFlagDisable(String)
  FlagMutated(Int32, @app.ProjectId, Result[@app.WireFlagShowReply, String])
}

///|
pub extend GovernanceMsg with Eq::{equal, not_equal}

///|
pub extend GovernanceMsg with @debug.Debug::{to_repr}

///|
/// Public read-only accessor for governance state.
pub fn Model::governance(self : Model) -> GovernanceState {
  self.governance
}

///|
fn parse_gov_channel(raw : String) -> Result[@contracts.Channel, String] {
  match raw.trim().to_lower() {
    "dev" => Ok(Dev)
    "nightly" => Ok(Nightly)
    "insiders" => Ok(Insiders)
    "preview" => Ok(Preview)
    "stable" => Ok(Stable)
    _ => Err("Channel must be dev, nightly, insiders, preview, or stable.")
  }
}

///|
fn parse_gov_platform(raw : String) -> Result[@app.WireTargetPlatform?, String] {
  let trimmed = raw.trim().to_lower()
  if trimmed.is_empty() {
    return Ok(None)
  }
  match trimmed {
    "linux-x64" => Ok(Some(LinuxX64))
    "linux-arm64" => Ok(Some(LinuxArm64))
    "darwin-arm64" => Ok(Some(DarwinArm64))
    "darwin-x64" => Ok(Some(DarwinX64))
    "windows-x64" => Ok(Some(WindowsX64))
    "windows-arm64" => Ok(Some(WindowsArm64))
    _ =>
      Err(
        "Platform must be linux-x64, linux-arm64, darwin-arm64, darwin-x64, windows-x64, or windows-arm64.",
      )
  }
}

///|
fn parse_gov_scope(raw : String) -> Result[@app.WireAttestationScope, String] {
  let s = raw.trim().to_owned()
  if s.has_prefix("smoke:") {
    match s[6:].to_lower() {
      "macos" => Ok(SmokePlatform(platform=Macos))
      "windows" => Ok(SmokePlatform(platform=Windows))
      "linux" | "linux-x64" => Ok(SmokePlatform(platform=Linux))
      "linux-arm64" => Ok(SmokePlatform(platform=LinuxArm64))
      "darwin-x64" => Ok(SmokePlatform(platform=DarwinX64))
      "windows-arm64" => Ok(SmokePlatform(platform=WindowsArm64))
      _ =>
        Err(
          "Smoke platform must be macos, windows, linux, linux-arm64, darwin-x64, or windows-arm64.",
        )
    }
  } else if s.has_prefix("gate:") {
    match s[5:].to_lower() {
      "browser" => Ok(Gate(gate=Browser))
      "release" => Ok(Gate(gate=Release))
      "mooncakes-publish" => Ok(Gate(gate=MooncakesPublish))
      _ => Err("Gate must be browser, release, or mooncakes-publish.")
    }
  } else if s.has_prefix("publish:") {
    match parse_gov_channel(s[8:].to_owned()) {
      Ok(channel) => Ok(ChannelPublish(channel~))
      Err(e) => Err(e)
    }
  } else if s.has_prefix("channel:") {
    let rest = s[8:].to_owned()
    let parts = rest.split(":").map(p => p.to_owned()).collect()
    if parts.length() == 1 {
      match parse_gov_channel(parts[0]) {
        Ok(to) => Ok(ChannelPromotion(from=Preview, to~))
        Err(e) => Err(e)
      }
    } else if parts.length() == 2 {
      match (parse_gov_channel(parts[0]), parse_gov_channel(parts[1])) {
        (Ok(from), Ok(to)) => Ok(ChannelPromotion(from~, to~))
        (Err(e), _) | (_, Err(e)) => Err(e)
      }
    } else {
      Err("Channel scope must be channel:<to> or channel:<from>:<to>.")
    }
  } else if s.has_prefix("flag:") {
    let rest = s[5:].to_owned()
    match rest.find(":") {
      Some(idx) => {
        let key = @app.WireFlagKey(rest[:idx].to_owned()) catch {
          err => return Err(err.message())
        }
        let digest = @app.WireSha256Digest(rest[idx + 1:].to_owned()) catch {
          err => return Err(err.message())
        }
        Ok(FeatureFlag(flag_key=key, rule_digest=Some(digest)))
      }
      None => {
        let key = @app.WireFlagKey(rest) catch {
          err => return Err(err.message())
        }
        Ok(FeatureFlag(flag_key=key, rule_digest=None))
      }
    }
  } else {
    Err(
      "Scope must start with smoke:, gate:, publish:, channel:, or flag: (for example smoke:macos, publish:preview, or channel:preview:stable).",
    )
  }
}

///|
/// Pure deterministic preview text shown next to the host-side signing confirmation checkbox.
pub fn attestation_confirmation_summary(
  draft : AttestationAuthorDraft,
) -> String {
  let target_text = if draft.target_kind == "release" {
    "Release(version=\{draft.version.trim()}, commit=\{draft.commit_sha.trim()}, digest=\{draft.artifact_digest.trim()})"
  } else {
    "Commit(commit=\{draft.commit_sha.trim()}, version=\{draft.version.trim()})"
  }
  let signer_text = if draft.sign_key_path.trim().is_empty() {
    "unsigned local draft (no host key path)"
  } else {
    "host-side SSH sign using \{draft.sign_key_path.trim()}"
  }
  "id=\{draft.id.trim()} · actor=\{draft.actor.trim().to_lower()} · scope=\{draft.scope.trim()} · target=\{target_text} · \{signer_text}"
}

///|
/// Pure validation & builder for `attest_record` RPC.
/// Refuses submission until `draft.digest_confirmed` is explicitly true.
pub fn build_attest_record_request(
  project : @app.ProjectId,
  draft : AttestationAuthorDraft,
) -> Result[@app.WireAttestRecordRequest, String] {
  if !draft.digest_confirmed {
    return Err(
      "Confirm the payload and target binding before requesting host-side signing.",
    )
  }
  let id = @app.WireAttestationId(draft.id.trim().to_owned()) catch {
    err => return Err("Attestation ID: \{err.message()}")
  }
  let actor = @app.WireActorIdentity(draft.actor.trim().to_owned()) catch {
    err => return Err("Actor identity: \{err.message()}")
  }
  let authority_role : @app.WireAuthorityRole = match
    draft.authority_role.trim().to_lower() {
    "repo-admin" => RepoAdmin
    "release-manager" => ReleaseManager
    "ci-verifier" => CiVerifier
    "security-officer" => SecurityOfficer
    _ => return Err("Authority role is invalid.")
  }
  let scope = match parse_gov_scope(draft.scope) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let disposition : @app.WireAttestationDisposition = match
    draft.disposition.trim().to_lower() {
    "verified" => Verified
    "waived" => Waived
    "approved" => Approved
    _ => return Err("Disposition must be verified, waived, or approved.")
  }
  let policy_context : @app.WirePolicyContext = match
    draft.policy_context.trim().to_lower() {
    "pre-1.0" => Pre1_0
    "production" => Production
    _ => return Err("Policy context must be pre-1.0 or production.")
  }
  let rationale = @app.WireAttestationRationale(
    draft.rationale.trim().to_owned(),
  ) catch {
    err => return Err("Rationale: \{err.message()}")
  }
  let commit_sha = @app.WireGitCommitId(draft.commit_sha.trim().to_owned()) catch {
    err => return Err("Commit SHA: \{err.message()}")
  }
  let target : @app.WireAttestationTarget = if draft.target_kind
    .trim()
    .to_lower() ==
    "release" {
    let ver = @contracts.Version::Version(draft.version.trim().to_owned()) catch {
      err => return Err("Version: \{@debug.to_string(err)}")
    }
    let dig = @app.WireSha256Digest(draft.artifact_digest.trim().to_owned()) catch {
      err => return Err("Artifact digest: \{err.message()}")
    }
    Release(version=ver, commit_sha~, artifact_digest=dig)
  } else {
    let ver : @contracts.Version? = if draft.version.trim().is_empty() {
      None
    } else {
      let v = @contracts.Version::Version(draft.version.trim().to_owned()) catch {
        err => return Err("Version: \{@debug.to_string(err)}")
      }
      Some(v)
    }
    Commit(commit_sha~, version=ver)
  }
  let sign_key_path : String? = if draft.sign_key_path.trim().is_empty() {
    None
  } else {
    Some(draft.sign_key_path.trim().to_owned())
  }
  Ok({
    project,
    id,
    actor,
    authority_role,
    target,
    scope,
    disposition,
    policy_context,
    rationale,
    evidence_refs: [],
    expires_at_ms: None,
    sign_key_path,
  })
}

///|
/// Pure validation & builder for `attest_revoke` RPC.
pub fn build_attest_revoke_request(
  project : @app.ProjectId,
  draft : AttestationRevokeDraft,
) -> Result[@app.WireAttestRevokeRequest, String] {
  let id = @app.WireAttestationId(draft.id.trim().to_owned()) catch {
    err => return Err("Revocation ID: \{err.message()}")
  }
  let replaces = @app.WireAttestationId(draft.replaces.trim().to_owned()) catch {
    err => return Err("Target attestation ID: \{err.message()}")
  }
  let actor = @app.WireActorIdentity(draft.actor.trim().to_owned()) catch {
    err => return Err("Actor identity: \{err.message()}")
  }
  let rationale = @app.WireAttestationRationale(
    draft.rationale.trim().to_owned(),
  ) catch {
    err => return Err("Rationale: \{err.message()}")
  }
  let sign_key_path : String? = if draft.sign_key_path.trim().is_empty() {
    None
  } else {
    Some(draft.sign_key_path.trim().to_owned())
  }
  Ok({
    project,
    id,
    replaces,
    actor,
    authority_role: RepoAdmin,
    rationale,
    sign_key_path,
  })
}

///|
/// Pure validation & builder for `flag_enable` RPC.
pub fn build_flag_enable_request(
  project : @app.ProjectId,
  draft : FlagEditDraft,
) -> Result[@app.WireFlagEnableRequest, String] {
  let key = @app.WireFlagKey(draft.key.trim().to_owned()) catch {
    err => return Err("Flag key: \{err.message()}")
  }
  let channel = match parse_gov_channel(draft.channel) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let platforms : ReadOnlyArray[@app.WireTargetPlatform]? = match
    parse_gov_platform(draft.platform) {
    Ok(None) => None
    Ok(Some(p)) => Some([p])
    Err(e) => return Err(e)
  }
  let min_version : @contracts.Version? = if draft.min_version.trim().is_empty() {
    None
  } else {
    let v = @contracts.Version::Version(draft.min_version.trim().to_owned()) catch {
      err => return Err("Min version: \{@debug.to_string(err)}")
    }
    Some(v)
  }
  let attestation_id : @app.WireAttestationId? = if draft.attestation_id
    .trim()
    .is_empty() {
    None
  } else {
    let a = @app.WireAttestationId(draft.attestation_id.trim().to_owned()) catch {
      err => return Err("Attestation ID: \{err.message()}")
    }
    Some(a)
  }
  Ok({
    project,
    key,
    channels: [channel],
    platforms,
    min_version,
    require_verified_release: draft.require_verified_release,
    attestation_id,
  })
}

///|
/// Pure validation & builder for `flag_disable` immediate kill-switch RPC.
pub fn build_flag_disable_request(
  project : @app.ProjectId,
  key_raw : String,
  draft : FlagEditDraft,
) -> Result[@app.WireFlagDisableRequest, String] {
  let key = @app.WireFlagKey(key_raw.trim().to_owned()) catch {
    err => return Err("Flag key: \{err.message()}")
  }
  let reason_text = if draft.kill_reason.trim().is_empty() {
    "Disabled via Mission Control Web UI kill switch"
  } else {
    draft.kill_reason.trim().to_owned()
  }
  let reason = @app.WireAttestationText(reason_text, field="reason") catch {
    err => return Err("Kill-switch reason: \{err.message()}")
  }
  let attestation_id : @app.WireAttestationId? = if draft.attestation_id
    .trim()
    .is_empty() {
    None
  } else {
    let a = @app.WireAttestationId(draft.attestation_id.trim().to_owned()) catch {
      err => return Err("Attestation ID: \{err.message()}")
    }
    Some(a)
  }
  Ok({ project, key, reason, attestation_id, })
}

///|
fn Model::accepts_governance_reply(
  self : Model,
  epoch : Int32,
  project : @app.ProjectId,
) -> Bool {
  self.governance.epoch == epoch && self.open_id() == Some(project)
}

///|
fn wire_flag_evaluation_key(eval : @app.WireFlagEvaluation) -> String {
  match eval {
    Enabled(key~, ..) => key.to_string()
    Disabled(key~, ..) => key.to_string()
  }
}

///|
fn Model::ensure_governance_attestations(
  self : Model,
) -> (Model, Array[Effect]) {
  match self.open_id() {
    None => (self, [])
    Some(project) => {
      let epoch = self.governance.epoch
      (
        {
          ..self,
          governance: { ..self.governance, attestations: GovLoading, },
        },
        [
          Call(
            GovernanceCall(
              epoch,
              ListAttestations({ project, include_published: Some(true), }),
            ),
          ),
        ],
      )
    }
  }
}

///|
fn Model::ensure_governance_flags(self : Model) -> (Model, Array[Effect]) {
  match self.open_id() {
    None => (self, [])
    Some(project) => {
      let epoch = self.governance.epoch
      (
        {
          ..self,
          governance: {
            ..self.governance,
            flags: GovLoading,
            release_status: GovLoading,
          },
        },
        [
          Call(GovernanceCall(epoch, ListFlags({ project, }))),
          Call(
            GovernanceCall(
              epoch,
              ReadReleaseStatus({ project, version: None, }),
            ),
          ),
        ],
      )
    }
  }
}

///|
fn step_governance(
  model : Model,
  msg : GovernanceMsg,
) -> (Model, Array[Effect]) {
  let g = model.governance
  match msg {
    RefreshAttestations => model.ensure_governance_attestations()
    AttestationsLoaded(epoch, project, Ok(reply)) => {
      guard model.accepts_governance_reply(epoch, project) &&
        reply.project == project else {
        return (model, [])
      }
      (
        {
          ..model,
          governance: {
            ..g,
            attestations: GovReady(reply),
            attest_busy: false,
          },
        },
        [],
      )
    }
    AttestationsLoaded(epoch, project, Err(err)) => {
      guard model.accepts_governance_reply(epoch, project) else {
        return (model, [])
      }
      (
        {
          ..model,
          governance: { ..g, attestations: GovFailed(err), attest_busy: false, },
        },
        [],
      )
    }
    SelectAttestation(id) =>
      (
        {
          ..model,
          governance: {
            ..g,
            selected_attestation_id: Some(id),
            verification: GovIdle,
          },
        },
        [],
      )
    VerifyAttestation(raw_id) =>
      match model.open_id() {
        None => (model, [])
        Some(project) => {
          let id = @app.WireAttestationId(raw_id) catch {
            err =>
              return (
                {
                  ..model,
                  governance: { ..g, verification: GovFailed(err.message()), },
                },
                [],
              )
          }
          (
            {
              ..model,
              governance: {
                ..g,
                selected_attestation_id: Some(raw_id),
                verification: GovLoading,
              },
            },
            [
              Call(
                GovernanceCall(
                  g.epoch,
                  VerifyAttestation({ project, id, now_ms: None, }),
                ),
              ),
            ],
          )
        }
      }
    AttestationVerified(epoch, project, Ok(reply)) => {
      guard model.accepts_governance_reply(epoch, project) &&
        reply.project == project &&
        g.selected_attestation_id == Some(reply.id.to_string()) else {
        return (model, [])
      }
      ({ ..model, governance: { ..g, verification: GovReady(reply), }, }, [])
    }
    AttestationVerified(epoch, project, Err(err)) => {
      guard model.accepts_governance_reply(epoch, project) else {
        return (model, [])
      }
      ({ ..model, governance: { ..g, verification: GovFailed(err), }, }, [])
    }
    UpdateAttestDraft(field, value) => {
      let d = g.attest_draft
      // Any field edit resets explicit confirmation so the user must re-confirm the exact payload.
      let updated : AttestationAuthorDraft = match field {
        AttestId => { ..d, id: value, digest_confirmed: false, error: None, }
        AttestActor =>
          { ..d, actor: value, digest_confirmed: false, error: None, }
        AttestRole =>
          { ..d, authority_role: value, digest_confirmed: false, error: None, }
        AttestTargetKind =>
          { ..d, target_kind: value, digest_confirmed: false, error: None, }
        AttestCommitSha =>
          { ..d, commit_sha: value, digest_confirmed: false, error: None, }
        AttestVersion =>
          { ..d, version: value, digest_confirmed: false, error: None, }
        AttestArtifactDigest =>
          { ..d, artifact_digest: value, digest_confirmed: false, error: None, }
        AttestScope =>
          { ..d, scope: value, digest_confirmed: false, error: None, }
        AttestDisposition =>
          { ..d, disposition: value, digest_confirmed: false, error: None, }
        AttestPolicy =>
          { ..d, policy_context: value, digest_confirmed: false, error: None, }
        AttestRationale =>
          { ..d, rationale: value, digest_confirmed: false, error: None, }
        AttestSignKeyPath =>
          { ..d, sign_key_path: value, digest_confirmed: false, error: None, }
      }
      ({ ..model, governance: { ..g, attest_draft: updated, }, }, [])
    }
    ToggleAttestDigestConfirmed => {
      let d = g.attest_draft
      (
        {
          ..model,
          governance: {
            ..g,
            attest_draft: {
              ..d,
              digest_confirmed: !d.digest_confirmed,
              error: None,
            },
          },
        },
        [],
      )
    }
    SubmitAttestRecord =>
      match model.open_id() {
        None =>
          (
            {
              ..model,
              governance: {
                ..g,
                attest_draft: {
                  ..g.attest_draft,
                  error: Some("Open a project before recording an attestation."),
                },
              },
            },
            [],
          )
        Some(project) =>
          match build_attest_record_request(project, g.attest_draft) {
            Err(err) =>
              (
                {
                  ..model,
                  governance: {
                    ..g,
                    attest_draft: { ..g.attest_draft, error: Some(err), },
                  },
                },
                [],
              )
            Ok(req) =>
              (
                {
                  ..model,
                  governance: {
                    ..g,
                    attest_busy: true,
                    attest_status: None,
                    attest_draft: { ..g.attest_draft, error: None, },
                  },
                },
                [Call(GovernanceCall(g.epoch, RecordAttestation(req)))],
              )
          }
      }
    AttestRecorded(epoch, project, Ok(reply)) => {
      guard model.accepts_governance_reply(epoch, project) &&
        reply.project == project else {
        return (model, [])
      }
      let next_model = {
        ..model,
        governance: {
          ..g,
          attest_busy: false,
          attest_status: Some(
            "Recorded attestation `\{reply.attestation.id.to_string()}` (\{reply.attestation.canonical_digest.to_string()}).",
          ),
          attest_draft: AttestationAuthorDraft::initial(),
        },
      }
      next_model.ensure_governance_attestations()
    }
    AttestRecorded(epoch, project, Err(err)) => {
      guard model.accepts_governance_reply(epoch, project) else {
        return (model, [])
      }
      (
        {
          ..model,
          governance: {
            ..g,
            attest_busy: false,
            attest_draft: { ..g.attest_draft, error: Some(err), },
          },
        },
        [],
      )
    }
    OpenRevokeDraft(replaces) =>
      (
        {
          ..model,
          governance: {
            ..g,
            revoke_draft: Some({
              replaces,
              id: "rev-\{replaces}",
              actor: g.attest_draft.actor,
              rationale: "",
              sign_key_path: g.attest_draft.sign_key_path,
              error: None,
            }),
          },
        },
        [],
      )
    CancelRevokeDraft =>
      ({ ..model, governance: { ..g, revoke_draft: None, }, }, [])
    UpdateRevokeDraft(field, value) =>
      match g.revoke_draft {
        None => (model, [])
        Some(d) => {
          let updated : AttestationRevokeDraft = match field {
            RevokeId => { ..d, id: value, error: None, }
            RevokeActor => { ..d, actor: value, error: None, }
            RevokeRationale => { ..d, rationale: value, error: None, }
            RevokeSignKeyPath => { ..d, sign_key_path: value, error: None, }
          }
          ({ ..model, governance: { ..g, revoke_draft: Some(updated), }, }, [])
        }
      }
    SubmitAttestRevoke =>
      match (model.open_id(), g.revoke_draft) {
        (Some(project), Some(draft)) =>
          match build_attest_revoke_request(project, draft) {
            Err(err) =>
              (
                {
                  ..model,
                  governance: {
                    ..g,
                    revoke_draft: Some({ ..draft, error: Some(err), }),
                  },
                },
                [],
              )
            Ok(req) =>
              (
                { ..model, governance: { ..g, attest_busy: true, }, },
                [Call(GovernanceCall(g.epoch, RevokeAttestation(req)))],
              )
          }
        _ => (model, [])
      }
    AttestRevoked(epoch, project, Ok(reply)) => {
      guard model.accepts_governance_reply(epoch, project) &&
        reply.project == project else {
        return (model, [])
      }
      let next_model = {
        ..model,
        governance: {
          ..g,
          attest_busy: false,
          revoke_draft: None,
          attest_status: Some(
            "Appended revocation `\{reply.attestation.id.to_string()}`.",
          ),
        },
      }
      next_model.ensure_governance_attestations()
    }
    AttestRevoked(epoch, project, Err(err)) => {
      guard model.accepts_governance_reply(epoch, project) else {
        return (model, [])
      }
      let next_draft = g.revoke_draft.map(d => { ..d, error: Some(err), })
      (
        {
          ..model,
          governance: { ..g, attest_busy: false, revoke_draft: next_draft, },
        },
        [],
      )
    }
    RefreshFlags => model.ensure_governance_flags()
    FlagsLoaded(epoch, project, Ok(reply)) => {
      guard model.accepts_governance_reply(epoch, project) &&
        reply.project == project else {
        return (model, [])
      }
      (
        {
          ..model,
          governance: { ..g, flags: GovReady(reply), flag_busy: false, },
        },
        [],
      )
    }
    FlagsLoaded(epoch, project, Err(err)) => {
      guard model.accepts_governance_reply(epoch, project) else {
        return (model, [])
      }
      (
        {
          ..model,
          governance: { ..g, flags: GovFailed(err), flag_busy: false, },
        },
        [],
      )
    }
    ReleaseStatusLoaded(epoch, project, Ok(reply)) => {
      guard model.accepts_governance_reply(epoch, project) &&
        reply.project == project else {
        return (model, [])
      }
      ({ ..model, governance: { ..g, release_status: GovReady(reply), }, }, [])
    }
    ReleaseStatusLoaded(epoch, project, Err(err)) => {
      guard model.accepts_governance_reply(epoch, project) else {
        return (model, [])
      }
      ({ ..model, governance: { ..g, release_status: GovFailed(err), }, }, [])
    }
    SelectFlag(key) =>
      (
        {
          ..model,
          governance: {
            ..g,
            selected_flag_key: Some(key),
            flag_evaluation: GovIdle,
          },
        },
        [],
      )
    EvaluateFlag(raw_key, platform) =>
      match model.open_id() {
        None => (model, [])
        Some(project) => {
          let key = @app.WireFlagKey(raw_key) catch {
            err =>
              return (
                {
                  ..model,
                  governance: {
                    ..g,
                    flag_evaluation: GovFailed(err.message()),
                  },
                },
                [],
              )
          }
          (
            {
              ..model,
              governance: {
                ..g,
                selected_flag_key: Some(raw_key),
                flag_evaluation: GovLoading,
              },
            },
            [
              Call(
                GovernanceCall(
                  g.epoch,
                  EvaluateFlag({
                    project,
                    key,
                    platform,
                    version: None,
                    allow_local_overrides: None,
                  }),
                ),
              ),
            ],
          )
        }
      }
    FlagEvaluated(epoch, project, Ok(reply)) => {
      guard model.accepts_governance_reply(epoch, project) &&
        reply.project == project &&
        g.selected_flag_key == Some(wire_flag_evaluation_key(reply.evaluation)) else {
        return (model, [])
      }
      ({ ..model, governance: { ..g, flag_evaluation: GovReady(reply), }, }, [])
    }
    FlagEvaluated(epoch, project, Err(err)) => {
      guard model.accepts_governance_reply(epoch, project) else {
        return (model, [])
      }
      ({ ..model, governance: { ..g, flag_evaluation: GovFailed(err), }, }, [])
    }
    UpdateFlagDraft(field, value) => {
      let d = g.flag_draft
      let updated : FlagEditDraft = match field {
        FlagKeyField => { ..d, key: value, error: None, }
        FlagChannelField => { ..d, channel: value, error: None, }
        FlagPlatformField => { ..d, platform: value, error: None, }
        FlagMinVersionField => { ..d, min_version: value, error: None, }
        FlagAttestationField => { ..d, attestation_id: value, error: None, }
        FlagKillReasonField => { ..d, kill_reason: value, error: None, }
      }
      ({ ..model, governance: { ..g, flag_draft: updated, }, }, [])
    }
    ToggleFlagRequireVerified => {
      let d = g.flag_draft
      (
        {
          ..model,
          governance: {
            ..g,
            flag_draft: {
              ..d,
              require_verified_release: !d.require_verified_release,
              error: None,
            },
          },
        },
        [],
      )
    }
    SubmitFlagEnable =>
      match model.open_id() {
        None =>
          (
            {
              ..model,
              governance: {
                ..g,
                flag_draft: {
                  ..g.flag_draft,
                  error: Some("Open a project before updating a feature flag."),
                },
              },
            },
            [],
          )
        Some(project) =>
          match build_flag_enable_request(project, g.flag_draft) {
            Err(err) =>
              (
                {
                  ..model,
                  governance: {
                    ..g,
                    flag_draft: { ..g.flag_draft, error: Some(err), },
                  },
                },
                [],
              )
            Ok(req) =>
              (
                {
                  ..model,
                  governance: {
                    ..g,
                    flag_busy: true,
                    flag_status: None,
                    flag_draft: { ..g.flag_draft, error: None, },
                  },
                },
                [Call(GovernanceCall(g.epoch, EnableFlag(req)))],
              )
          }
      }
    SubmitFlagDisable(key_raw) =>
      match model.open_id() {
        None => (model, [])
        Some(project) =>
          match build_flag_disable_request(project, key_raw, g.flag_draft) {
            Err(err) =>
              (
                {
                  ..model,
                  governance: {
                    ..g,
                    flag_draft: { ..g.flag_draft, error: Some(err), },
                  },
                },
                [],
              )
            Ok(req) =>
              (
                {
                  ..model,
                  governance: {
                    ..g,
                    flag_busy: true,
                    flag_status: None,
                    flag_draft: { ..g.flag_draft, error: None, },
                  },
                },
                [Call(GovernanceCall(g.epoch, DisableFlag(req)))],
              )
          }
      }
    FlagMutated(epoch, project, Ok(reply)) => {
      guard model.accepts_governance_reply(epoch, project) &&
        reply.project == project else {
        return (model, [])
      }
      let next_model = {
        ..model,
        governance: {
          ..g,
          flag_busy: false,
          flag_status: Some(
            "Updated feature flag `\{reply.entry.key.to_string()}`.",
          ),
        },
      }
      next_model.ensure_governance_flags()
    }
    FlagMutated(epoch, project, Err(err)) => {
      guard model.accepts_governance_reply(epoch, project) else {
        return (model, [])
      }
      (
        {
          ..model,
          governance: {
            ..g,
            flag_busy: false,
            flag_draft: { ..g.flag_draft, error: Some(err), },
          },
        },
        [],
      )
    }
  }
}
