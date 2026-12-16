// CLI request structures and parsers for `mission-control attest` subcommands
// (`record`, `list`, `show`, `verify`, `revoke`, `publish preview|confirm|sync|status`).

///|
#derive(Eq, Debug)
pub(all) struct AttestRecordCliRequest {
  instance : InstanceRequest
  project : String?
  id : @app.WireAttestationId
  actor : @app.WireActorIdentity
  authority_role : @app.WireAuthorityRole
  target : @app.WireAttestationTarget
  scope : @app.WireAttestationScope
  disposition : @app.WireAttestationDisposition
  policy_context : @app.WirePolicyContext
  rationale : @app.WireAttestationRationale
  evidence_refs : ReadOnlyArray[@app.WireEvidenceRef]
  expires_at_ms : @app.UnixMillis?
  sign_key_path : String?
}

///|
#derive(Eq, Debug)
pub(all) struct AttestListCliRequest {
  instance : InstanceRequest
  project : String?
  include_published : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AttestShowCliRequest {
  instance : InstanceRequest
  project : String?
  id : @app.WireAttestationId
}

///|
#derive(Eq, Debug)
pub(all) struct AttestVerifyCliRequest {
  instance : InstanceRequest
  project : String?
  id : @app.WireAttestationId
  now_ms : @app.UnixMillis?
}

///|
#derive(Eq, Debug)
pub(all) struct AttestRevokeCliRequest {
  instance : InstanceRequest
  project : String?
  id : @app.WireAttestationId
  replaces : @app.WireAttestationId
  actor : @app.WireActorIdentity
  authority_role : @app.WireAuthorityRole
  rationale : @app.WireAttestationRationale
  sign_key_path : String?
}

///|
#derive(Eq, Debug)
pub(all) struct AttestPublishCliRequest {
  instance : InstanceRequest
  project : String?
  action : @app.WireAttestPublishAction
}

///|
fn parse_authority_role_opt(
  flag : String,
  raw : String,
) -> @app.WireAuthorityRole raise UsageError {
  match raw.to_lower() {
    "repo-admin" | "repoadmin" | "admin" => RepoAdmin
    "release-manager" | "releasemanager" => ReleaseManager
    "ci-verifier" | "civerifier" | "ci" => CiVerifier
    "security-officer" | "securityofficer" => SecurityOfficer
    _ =>
      raise InvalidValue(
        flag, raw, "expected repo-admin, release-manager, ci-verifier, or security-officer",
      )
  }
}

///|
fn parse_smoke_platform_token(
  flag : String,
  raw : String,
) -> @app.WireSmokePlatform raise UsageError {
  match raw.to_lower() {
    "macos" => Macos
    "windows" => Windows
    "linux" | "linux-x64" | "linuxx64" => Linux
    "linux-arm64" | "linuxarm64" => LinuxArm64
    "darwin-x64" | "darwinx64" => DarwinX64
    "windows-arm64" | "windowsarm64" => WindowsArm64
    _ =>
      raise InvalidValue(
        flag, raw, "expected macos, windows, linux, linux-arm64, darwin-x64, or windows-arm64",
      )
  }
}

///|
fn parse_channel_token(
  flag : String,
  raw : String,
) -> @contracts.Channel raise UsageError {
  match raw.to_lower() {
    "dev" => Dev
    "nightly" => Nightly
    "insiders" => Insiders
    "preview" => Preview
    "stable" => Stable
    _ =>
      raise InvalidValue(
        flag, raw, "expected dev, nightly, insiders, preview, or stable",
      )
  }
}

///|
fn parse_scope_opt(
  flag : String,
  raw : String,
) -> @app.WireAttestationScope raise UsageError {
  if raw.has_prefix("smoke:") {
    let p = parse_smoke_platform_token(flag, raw[6:].to_owned())
    return SmokePlatform(platform=p)
  }
  if raw.has_prefix("gate:") {
    let g : @app.WireGateKind = match raw[5:].to_owned().to_lower() {
      "browser" => Browser
      "release" => Release
      "mooncakes-publish" | "mooncakespublish" => MooncakesPublish
      _ =>
        raise InvalidValue(
          flag, raw, "expected gate:browser, gate:release, or gate:mooncakes-publish",
        )
    }
    return Gate(gate=g)
  }
  if raw.has_prefix("publish:") {
    let ch = parse_channel_token(flag, raw[8:].to_owned())
    return ChannelPublish(channel=ch)
  }
  if raw.has_prefix("channel:") {
    let rest = raw[8:].to_owned()
    let parts : Array[String] = rest.split(":").map(s => s.to_owned()).collect()
    if parts.length() == 1 {
      let to = parse_channel_token(flag, parts[0])
      return ChannelPromotion(from=Preview, to~)
    } else if parts.length() == 2 {
      let from = parse_channel_token(flag, parts[0])
      let to = parse_channel_token(flag, parts[1])
      return ChannelPromotion(from~, to~)
    }
    raise InvalidValue(
      flag, raw, "expected channel:<to> or channel:<from>:<to>",
    )
  }
  if raw.has_prefix("flag:") {
    let rest = raw[5:].to_owned()
    match rest.find(":") {
      Some(idx) => {
        let key = @app.WireFlagKey(rest[:idx].to_owned()) catch {
          err => raise InvalidValue(flag, raw, err.message())
        }
        let digest = @app.WireSha256Digest(rest[idx + 1:].to_owned()) catch {
          err => raise InvalidValue(flag, raw, err.message())
        }
        return FeatureFlag(flag_key=key, rule_digest=Some(digest))
      }
      None => {
        let key = @app.WireFlagKey(rest) catch {
          err => raise InvalidValue(flag, raw, err.message())
        }
        return FeatureFlag(flag_key=key, rule_digest=None)
      }
    }
  }
  if raw.has_prefix("custom:") {
    let rest = raw[7:].to_owned()
    let parts : Array[String] = rest.split(":").map(s => s.to_owned()).collect()
    if parts.length() != 2 {
      raise InvalidValue(flag, raw, "expected custom:<namespace>:<name>")
    }
    let ns = @app.WireScopeNamespace(parts[0]) catch {
      err => raise InvalidValue(flag, raw, err.message())
    }
    let nm = @app.WireScopeName(parts[1]) catch {
      err => raise InvalidValue(flag, raw, err.message())
    }
    return Custom(namespace_name=ns, name=nm)
  }
  raise InvalidValue(
    flag, raw, "expected smoke:<platform>, gate:<gate>, channel:<from>:<to>, flag:<key>, or custom:<ns>:<name>",
  )
}

///|
fn parse_disposition_opt(
  flag : String,
  raw : String,
) -> @app.WireAttestationDisposition raise UsageError {
  match raw.to_lower() {
    "verified" => Verified
    "waived" => Waived
    "approved" => Approved
    _ => raise InvalidValue(flag, raw, "expected verified, waived, or approved")
  }
}

///|
fn parse_policy_context_opt(
  flag : String,
  raw : String,
) -> @app.WirePolicyContext raise UsageError {
  match raw.to_lower() {
    "pre-1.0" | "pre1_0" | "pre1.0" => Pre1_0
    "production" | "prod" => Production
    _ => raise InvalidValue(flag, raw, "expected pre-1.0 or production")
  }
}

///|
fn parse_unix_millis_opt(
  flag : String,
  raw : String,
) -> @app.UnixMillis raise UsageError {
  let n = @string.parse_int64(raw) catch {
    _ =>
      raise InvalidValue(flag, raw, "expected non-negative Unix milliseconds")
  }
  @app.UnixMillis(n) catch {
    _ =>
      raise InvalidValue(flag, raw, "expected non-negative Unix milliseconds")
  }
}

///|
fn parse_attest_record(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut id_raw : String? = None
  let mut actor_raw : String? = None
  let mut role_raw = "repo-admin"
  let mut target_kind = "commit"
  let mut commit_raw : String? = None
  let mut version_raw : String? = None
  let mut artifact_digest_raw : String? = None
  let mut artifact_name_raw : String? = None
  let mut scope_raw : String? = None
  let mut disposition_raw = "verified"
  let mut policy_raw = "pre-1.0"
  let mut rationale_raw : String? = None
  let evidence : Array[@app.WireEvidenceRef] = []
  let mut expires_raw : String? = None
  let mut sign_key_path : String? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--id" => id_raw = Some(r.value(arg, inline))
      "--actor" => actor_raw = Some(r.value(arg, inline))
      "--role" => role_raw = r.value(arg, inline)
      "--target" => target_kind = r.value(arg, inline)
      "--commit" => commit_raw = Some(r.value(arg, inline))
      "--version" => version_raw = Some(r.value(arg, inline))
      "--artifact-digest" => artifact_digest_raw = Some(r.value(arg, inline))
      "--artifact-name" => artifact_name_raw = Some(r.value(arg, inline))
      "--scope" => scope_raw = Some(r.value(arg, inline))
      "--disposition" => disposition_raw = r.value(arg, inline)
      "--policy" => policy_raw = r.value(arg, inline)
      "--rationale" => rationale_raw = Some(r.value(arg, inline))
      "--evidence" => {
        let v = r.value(arg, inline)
        let ev = @app.WireEvidenceRef(v) catch {
          err => raise InvalidValue(arg, v, err.message())
        }
        evidence.push(ev)
      }
      "--expires-at" => expires_raw = Some(r.value(arg, inline))
      "--sign-key" => sign_key_path = Some(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard id_raw is Some(id_s) else { raise MissingArgument("--id") }
  guard actor_raw is Some(actor_s) else { raise MissingArgument("--actor") }
  guard scope_raw is Some(scope_s) else { raise MissingArgument("--scope") }
  guard rationale_raw is Some(rat_s) else {
    raise MissingArgument("--rationale")
  }
  let id = @app.WireAttestationId(id_s) catch {
    err => raise InvalidValue("--id", id_s, err.message())
  }
  let actor = @app.WireActorIdentity(actor_s) catch {
    err => raise InvalidValue("--actor", actor_s, err.message())
  }
  let authority_role = parse_authority_role_opt("--role", role_raw)
  let scope = parse_scope_opt("--scope", scope_s)
  let disposition = parse_disposition_opt("--disposition", disposition_raw)
  let policy_context = parse_policy_context_opt("--policy", policy_raw)
  let rationale = @app.WireAttestationRationale(rat_s) catch {
    err => raise InvalidValue("--rationale", rat_s, err.message())
  }
  let target : @app.WireAttestationTarget = match target_kind.to_lower() {
    "commit" => {
      guard commit_raw is Some(c_s) else { raise MissingArgument("--commit") }
      let commit_sha = @app.WireGitCommitId(c_s) catch {
        err => raise InvalidValue("--commit", c_s, err.message())
      }
      let version = match version_raw {
        None => None
        Some(v_s) =>
          Some(
            @contracts.Version::Version(v_s) catch {
              err => raise InvalidValue("--version", v_s, @debug.to_string(err))
            },
          )
      }
      Commit(commit_sha~, version~)
    }
    "release" => {
      guard version_raw is Some(v_s) else { raise MissingArgument("--version") }
      guard commit_raw is Some(c_s) else { raise MissingArgument("--commit") }
      guard artifact_digest_raw is Some(d_s) else {
        raise MissingArgument("--artifact-digest")
      }
      let version = @contracts.Version::Version(v_s) catch {
        err => raise InvalidValue("--version", v_s, @debug.to_string(err))
      }
      let commit_sha = @app.WireGitCommitId(c_s) catch {
        err => raise InvalidValue("--commit", c_s, err.message())
      }
      let artifact_digest = @app.WireSha256Digest(d_s) catch {
        err => raise InvalidValue("--artifact-digest", d_s, err.message())
      }
      Release(version~, commit_sha~, artifact_digest~)
    }
    "artifact" => {
      guard artifact_name_raw is Some(n_s) else {
        raise MissingArgument("--artifact-name")
      }
      guard artifact_digest_raw is Some(d_s) else {
        raise MissingArgument("--artifact-digest")
      }
      let artifact_name = @app.WireAttestationText(n_s, field="artifact_name") catch {
        err => raise InvalidValue("--artifact-name", n_s, err.message())
      }
      let artifact_digest = @app.WireSha256Digest(d_s) catch {
        err => raise InvalidValue("--artifact-digest", d_s, err.message())
      }
      let commit_sha = match commit_raw {
        None => None
        Some(c_s) =>
          Some(
            @app.WireGitCommitId(c_s) catch {
              err => raise InvalidValue("--commit", c_s, err.message())
            },
          )
      }
      Artifact(artifact_name~, artifact_digest~, commit_sha~)
    }
    _ =>
      raise InvalidValue(
        "--target", target_kind, "expected commit, release, or artifact",
      )
  }
  let expires_at_ms = match expires_raw {
    None => None
    Some(e_s) => Some(parse_unix_millis_opt("--expires-at", e_s))
  }
  AttestRecord({
    instance: { instance, format, },
    project,
    id,
    actor,
    authority_role,
    target,
    scope,
    disposition,
    policy_context,
    rationale,
    evidence_refs: ReadOnlyArray::from_array(evidence),
    expires_at_ms,
    sign_key_path,
  })
}

///|
fn parse_attest_list(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut include_published = true
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--local-only" => {
        if inline is Some(_) {
          raise UnknownOption(arg)
        }
        include_published = false
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  AttestList({ instance: { instance, format, }, project, include_published, })
}

///|
fn parse_attest_show(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut id_raw : String? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--id" => id_raw = Some(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if id_raw is None => id_raw = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard id_raw is Some(id_s) else { raise MissingArgument("--id") }
  let id = @app.WireAttestationId(id_s) catch {
    err => raise InvalidValue("--id", id_s, err.message())
  }
  AttestShow({ instance: { instance, format, }, project, id, })
}

///|
fn parse_attest_verify(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut id_raw : String? = None
  let mut now_raw : String? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--id" => id_raw = Some(r.value(arg, inline))
      "--now" => now_raw = Some(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if id_raw is None => id_raw = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard id_raw is Some(id_s) else { raise MissingArgument("--id") }
  let id = @app.WireAttestationId(id_s) catch {
    err => raise InvalidValue("--id", id_s, err.message())
  }
  let now_ms = match now_raw {
    None => None
    Some(n_s) => Some(parse_unix_millis_opt("--now", n_s))
  }
  AttestVerify({ instance: { instance, format, }, project, id, now_ms, })
}

///|
fn parse_attest_revoke(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut id_raw : String? = None
  let mut replaces_raw : String? = None
  let mut actor_raw : String? = None
  let mut role_raw = "repo-admin"
  let mut rationale_raw : String? = None
  let mut sign_key_path : String? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--id" => id_raw = Some(r.value(arg, inline))
      "--replaces" => replaces_raw = Some(r.value(arg, inline))
      "--actor" => actor_raw = Some(r.value(arg, inline))
      "--role" => role_raw = r.value(arg, inline)
      "--rationale" => rationale_raw = Some(r.value(arg, inline))
      "--sign-key" => sign_key_path = Some(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard id_raw is Some(id_s) else { raise MissingArgument("--id") }
  guard replaces_raw is Some(rep_s) else { raise MissingArgument("--replaces") }
  guard actor_raw is Some(actor_s) else { raise MissingArgument("--actor") }
  guard rationale_raw is Some(rat_s) else {
    raise MissingArgument("--rationale")
  }
  let id = @app.WireAttestationId(id_s) catch {
    err => raise InvalidValue("--id", id_s, err.message())
  }
  let replaces = @app.WireAttestationId(rep_s) catch {
    err => raise InvalidValue("--replaces", rep_s, err.message())
  }
  let actor = @app.WireActorIdentity(actor_s) catch {
    err => raise InvalidValue("--actor", actor_s, err.message())
  }
  let authority_role = parse_authority_role_opt("--role", role_raw)
  let rationale = @app.WireAttestationRationale(rat_s) catch {
    err => raise InvalidValue("--rationale", rat_s, err.message())
  }
  AttestRevoke({
    instance: { instance, format, },
    project,
    id,
    replaces,
    actor,
    authority_role,
    rationale,
    sign_key_path,
  })
}

///|
fn parse_attest_publish(
  sub : @contracts.StatePublishCommand,
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let selected : Array[@app.WireAttestationId] = []
  let mut allow_unsigned = false
  let mut digest_raw : String? = None
  let mut attempts : Int32? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--id" => {
        let v = r.value(arg, inline)
        let id = @app.WireAttestationId(v) catch {
          err => raise InvalidValue(arg, v, err.message())
        }
        selected.push(id)
      }
      "--allow-unsigned" => {
        if inline is Some(_) {
          raise UnknownOption(arg)
        }
        allow_unsigned = true
      }
      "--digest" => digest_raw = Some(r.value(arg, inline))
      "--attempts" => {
        let v = r.value(arg, inline)
        let n = @string.parse_int(v) catch {
          _ => raise InvalidValue(arg, v, "expected integer between 1 and 16")
        }
        guard n >= 1 && n <= 16 else {
          raise InvalidValue(arg, v, "expected integer between 1 and 16")
        }
        attempts = Some(n)
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let selected_ids : ReadOnlyArray[@app.WireAttestationId]? = if selected.is_empty() {
    None
  } else {
    Some(ReadOnlyArray::from_array(selected))
  }
  let action : @app.WireAttestPublishAction = match sub {
    Preview => Preview(selected_ids~, allow_unsigned~)
    Confirm => {
      guard digest_raw is Some(d_s) else { raise MissingArgument("--digest") }
      let selection_digest = @app.WireSha256Digest(d_s) catch {
        err => raise InvalidValue("--digest", d_s, err.message())
      }
      Confirm(selection_digest~, selected_ids~, allow_unsigned~)
    }
    Sync => Sync(attempts~)
    Status => Status
  }
  AttestPublish({ instance: { instance, format, }, project, action, })
}

///|
pub extend AttestRecordCliRequest with Eq::{not_equal, equal}

///|
pub extend AttestRecordCliRequest with @debug.Debug::{to_repr}

///|
pub extend AttestListCliRequest with Eq::{not_equal, equal}

///|
pub extend AttestListCliRequest with @debug.Debug::{to_repr}

///|
pub extend AttestShowCliRequest with Eq::{not_equal, equal}

///|
pub extend AttestShowCliRequest with @debug.Debug::{to_repr}

///|
pub extend AttestVerifyCliRequest with Eq::{not_equal, equal}

///|
pub extend AttestVerifyCliRequest with @debug.Debug::{to_repr}

///|
pub extend AttestRevokeCliRequest with Eq::{not_equal, equal}

///|
pub extend AttestRevokeCliRequest with @debug.Debug::{to_repr}

///|
pub extend AttestPublishCliRequest with Eq::{not_equal, equal}

///|
pub extend AttestPublishCliRequest with @debug.Debug::{to_repr}
