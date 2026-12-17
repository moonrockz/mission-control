// CLI request structures and parsers for `mission-control release`
// (`status`, `channels`, `promote`, `verify-post-release`) and
// `mission-control flag` (`list`, `show`, `set`, `enable`, `disable`,
// `evaluate`, `publish preview|confirm|sync|status`).

///|
#derive(Eq, Debug)
pub(all) struct ReleaseStatusCliRequest {
  instance : InstanceRequest
  project : String?
  version : @contracts.Version?
}

///|
#derive(Eq, Debug)
pub(all) struct ReleaseChannelsCliRequest {
  instance : InstanceRequest
  project : String?
}

///|
#derive(Eq, Debug)
pub(all) struct ReleasePromoteCliRequest {
  instance : InstanceRequest
  project : String?
  version : @contracts.Version
  to_channel : @contracts.Channel
  attestation_id : @app.WireAttestationId
  mooncakes_published : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ReleaseVerifyPostReleaseCliRequest {
  instance : InstanceRequest
  project : String?
  event : @app.WireReleaseLedgerEvent
}

///|
#derive(Eq, Debug)
pub(all) struct FlagListCliRequest {
  instance : InstanceRequest
  project : String?
}

///|
#derive(Eq, Debug)
pub(all) struct FlagShowCliRequest {
  instance : InstanceRequest
  project : String?
  key : @app.WireFlagKey
}

///|
#derive(Eq, Debug)
pub(all) struct FlagSetCliRequest {
  instance : InstanceRequest
  project : String?
  key : @app.WireFlagKey
  rule : @app.WireFlagRule
  attestation_id : @app.WireAttestationId?
}

///|
#derive(Eq, Debug)
pub(all) struct FlagEnableCliRequest {
  instance : InstanceRequest
  project : String?
  key : @app.WireFlagKey
  channels : ReadOnlyArray[@contracts.Channel]
  platforms : ReadOnlyArray[@app.WireTargetPlatform]?
  min_version : @contracts.Version?
  require_verified_release : Bool
  attestation_id : @app.WireAttestationId?
}

///|
#derive(Eq, Debug)
pub(all) struct FlagDisableCliRequest {
  instance : InstanceRequest
  project : String?
  key : @app.WireFlagKey
  reason : @app.WireAttestationText
  attestation_id : @app.WireAttestationId?
}

///|
#derive(Eq, Debug)
pub(all) struct FlagEvaluateCliRequest {
  instance : InstanceRequest
  project : String?
  key : @app.WireFlagKey
  platform : @app.WireTargetPlatform
  version : @contracts.Version?
  allow_local_overrides : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct FlagPublishCliRequest {
  instance : InstanceRequest
  project : String?
  action : @app.WireFlagPublishAction
}

///|
fn parse_target_platform_token(
  flag : String,
  raw : String,
) -> @app.WireTargetPlatform raise UsageError {
  match raw.to_lower() {
    "linux-x64" | "linuxx64" => LinuxX64
    "linux-arm64" | "linuxarm64" => LinuxArm64
    "darwin-arm64" | "darwinarm64" => DarwinArm64
    "darwin-x64" | "darwinx64" => DarwinX64
    "windows-x64" | "windowsx64" => WindowsX64
    "windows-arm64" | "windowsarm64" => WindowsArm64
    _ =>
      raise InvalidValue(
        flag, raw, "expected linux-x64, linux-arm64, darwin-arm64, darwin-x64, windows-x64, or windows-arm64",
      )
  }
}

///|
fn parse_release_status(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut version : @contracts.Version? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--version" => {
        let v_s = r.value(arg, inline)
        version = Some(
          @contracts.Version::Version(v_s) catch {
            err => raise InvalidValue("--version", v_s, @debug.to_string(err))
          },
        )
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  ReleaseStatus({ instance: { instance, format, }, project, version, })
}

///|
fn parse_release_channels(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  ReleaseChannels({ instance: { instance, format, }, project, })
}

///|
fn parse_release_promote(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut version_raw : String? = None
  let mut to_raw = "stable"
  let mut att_raw : String? = None
  let mut mooncakes_published = false
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--version" => version_raw = Some(r.value(arg, inline))
      "--to" => to_raw = r.value(arg, inline)
      "--attestation" => att_raw = Some(r.value(arg, inline))
      "--mooncakes-published" => {
        if inline is Some(_) {
          raise UnknownOption(arg)
        }
        mooncakes_published = true
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard version_raw is Some(v_s) else { raise MissingArgument("--version") }
  guard att_raw is Some(a_s) else { raise MissingArgument("--attestation") }
  let version = @contracts.Version::Version(v_s) catch {
    err => raise InvalidValue("--version", v_s, @debug.to_string(err))
  }
  let to_channel = parse_channel_token("--to", to_raw)
  let attestation_id = @app.WireAttestationId(a_s) catch {
    err => raise InvalidValue("--attestation", a_s, err.message())
  }
  ReleasePromote({
    instance: { instance, format, },
    project,
    version,
    to_channel,
    attestation_id,
    mooncakes_published,
  })
}

///|
fn parse_release_verify_post_release(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut mode = "verify"
  let mut version_raw : String? = None
  let mut channel_raw = "preview"
  let mut commit_raw : String? = None
  let mut digest_raw : String? = None
  let mut mooncakes_published = false
  let mut platform_raw : String? = None
  let mut outcome_raw = "passed"
  let mut fail_detail = "smoke verification failed"
  let mut att_raw : String? = None
  let mut at_raw = "1780272000000"
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--publish-channel-release" => {
        if inline is Some(_) {
          raise UnknownOption(arg)
        }
        mode = "publish"
      }
      "--version" => version_raw = Some(r.value(arg, inline))
      "--channel" => channel_raw = r.value(arg, inline)
      "--commit" => commit_raw = Some(r.value(arg, inline))
      "--artifact-digest" => digest_raw = Some(r.value(arg, inline))
      "--mooncakes-published" => {
        if inline is Some(_) {
          raise UnknownOption(arg)
        }
        mooncakes_published = true
      }
      "--platform" => platform_raw = Some(r.value(arg, inline))
      "--outcome" => outcome_raw = r.value(arg, inline)
      "--detail" => fail_detail = r.value(arg, inline)
      "--attestation" => att_raw = Some(r.value(arg, inline))
      "--at" => at_raw = r.value(arg, inline)
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard version_raw is Some(v_s) else { raise MissingArgument("--version") }
  let version = @contracts.Version::Version(v_s) catch {
    err => raise InvalidValue("--version", v_s, @debug.to_string(err))
  }
  let ts = parse_unix_millis_opt("--at", at_raw)
  let event : @app.WireReleaseLedgerEvent = if mode == "publish" {
    guard commit_raw is Some(c_s) else { raise MissingArgument("--commit") }
    guard digest_raw is Some(d_s) else {
      raise MissingArgument("--artifact-digest")
    }
    guard att_raw is Some(a_s) else { raise MissingArgument("--attestation") }
    let commit_sha = @app.WireGitCommitId(c_s) catch {
      err => raise InvalidValue("--commit", c_s, err.message())
    }
    let artifact_digest = @app.WireSha256Digest(d_s) catch {
      err => raise InvalidValue("--artifact-digest", d_s, err.message())
    }
    let attestation_id = @app.WireAttestationId(a_s) catch {
      err => raise InvalidValue("--attestation", a_s, err.message())
    }
    ChannelReleasePublished(
      version~,
      channel=parse_channel_token("--channel", channel_raw),
      commit_sha~,
      artifact_digest~,
      attestation_id~,
      mooncakes_published~,
      published_at_ms=ts,
    )
  } else {
    guard platform_raw is Some(p_s) else { raise MissingArgument("--platform") }
    guard att_raw is Some(a_s) else { raise MissingArgument("--attestation") }
    let platform = parse_smoke_platform_token("--platform", p_s)
    let attestation_id = @app.WireAttestationId(a_s) catch {
      err => raise InvalidValue("--attestation", a_s, err.message())
    }
    let outcome : @app.WireVerificationOutcome = match outcome_raw.to_lower() {
      "pending" => Pending
      "passed" => Passed
      "failed" => Failed(detail=fail_detail)
      _ =>
        raise InvalidValue(
          "--outcome", outcome_raw, "expected pending, passed, or failed",
        )
    }
    PostReleaseVerificationRecorded(
      version~,
      platform~,
      outcome~,
      attestation_id~,
      recorded_at_ms=ts,
    )
  }
  ReleaseVerifyPostRelease({ instance: { instance, format, }, project, event, })
}

///|
fn parse_flag_list(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  FlagList({ instance: { instance, format, }, project, })
}

///|
fn parse_flag_show(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut key_raw : String? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--key" => key_raw = Some(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if key_raw is None => key_raw = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard key_raw is Some(k_s) else { raise MissingArgument("--key") }
  let key = @app.WireFlagKey(k_s) catch {
    err => raise InvalidValue("--key", k_s, err.message())
  }
  FlagShow({ instance: { instance, format, }, project, key, })
}

///|
fn parse_flag_set_or_enable(
  is_enable : Bool,
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut key_raw : String? = None
  let channels : Array[@contracts.Channel] = []
  let platforms : Array[@app.WireTargetPlatform] = []
  let mut min_version : @contracts.Version? = None
  let mut require_verified_release = true
  let mut all_channels = false
  let mut att_id : @app.WireAttestationId? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--key" => key_raw = Some(r.value(arg, inline))
      "--channel" => {
        let v = r.value(arg, inline)
        channels.push(parse_channel_token(arg, v))
      }
      "--platform" => {
        let v = r.value(arg, inline)
        platforms.push(parse_target_platform_token(arg, v))
      }
      "--min-version" => {
        let v_s = r.value(arg, inline)
        min_version = Some(
          @contracts.Version::Version(v_s) catch {
            err =>
              raise InvalidValue("--min-version", v_s, @debug.to_string(err))
          },
        )
      }
      "--no-require-verified" => {
        if inline is Some(_) {
          raise UnknownOption(arg)
        }
        require_verified_release = false
      }
      "--all" => {
        if inline is Some(_) {
          raise UnknownOption(arg)
        }
        all_channels = true
      }
      "--attestation" => {
        let v = r.value(arg, inline)
        att_id = Some(
          @app.WireAttestationId(v) catch {
            err => raise InvalidValue(arg, v, err.message())
          },
        )
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if key_raw is None => key_raw = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard key_raw is Some(k_s) else { raise MissingArgument("--key") }
  let key = @app.WireFlagKey(k_s) catch {
    err => raise InvalidValue("--key", k_s, err.message())
  }
  let chans = if channels.is_empty() {
    [@contracts.Channel::Preview]
  } else {
    channels
  }
  let plats : ReadOnlyArray[@app.WireTargetPlatform]? = if platforms.is_empty() {
    None
  } else {
    Some(ReadOnlyArray::from_array(platforms))
  }
  if is_enable && !all_channels {
    FlagEnable({
      instance: { instance, format, },
      project,
      key,
      channels: ReadOnlyArray::from_array(chans),
      platforms: plats,
      min_version,
      require_verified_release,
      attestation_id: att_id,
    })
  } else {
    let rule : @app.WireFlagRule = if all_channels {
      EnabledForAll
    } else {
      Scoped(
        channels=ReadOnlyArray::from_array(chans),
        platforms=plats,
        min_version~,
        require_verified_release~,
      )
    }
    FlagSet({
      instance: { instance, format, },
      project,
      key,
      rule,
      attestation_id: att_id,
    })
  }
}

///|
fn parse_flag_disable(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut key_raw : String? = None
  let mut reason_raw : String? = None
  let mut att_id : @app.WireAttestationId? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--key" => key_raw = Some(r.value(arg, inline))
      "--reason" => reason_raw = Some(r.value(arg, inline))
      "--attestation" => {
        let v = r.value(arg, inline)
        att_id = Some(
          @app.WireAttestationId(v) catch {
            err => raise InvalidValue(arg, v, err.message())
          },
        )
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if key_raw is None => key_raw = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard key_raw is Some(k_s) else { raise MissingArgument("--key") }
  guard reason_raw is Some(r_s) else { raise MissingArgument("--reason") }
  let key = @app.WireFlagKey(k_s) catch {
    err => raise InvalidValue("--key", k_s, err.message())
  }
  let reason = @app.WireAttestationText(r_s, field="reason") catch {
    err => raise InvalidValue("--reason", r_s, err.message())
  }
  FlagDisable({
    instance: { instance, format, },
    project,
    key,
    reason,
    attestation_id: att_id,
  })
}

///|
fn parse_flag_evaluate(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut key_raw : String? = None
  let mut platform_raw = "linux-x64"
  let mut version : @contracts.Version? = None
  let mut allow_local_overrides = false
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--key" => key_raw = Some(r.value(arg, inline))
      "--platform" => platform_raw = r.value(arg, inline)
      "--version" => {
        let v_s = r.value(arg, inline)
        version = Some(
          @contracts.Version::Version(v_s) catch {
            err => raise InvalidValue("--version", v_s, @debug.to_string(err))
          },
        )
      }
      "--allow-local-flag-overrides" => {
        if inline is Some(_) {
          raise UnknownOption(arg)
        }
        allow_local_overrides = true
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if key_raw is None => key_raw = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard key_raw is Some(k_s) else { raise MissingArgument("--key") }
  let key = @app.WireFlagKey(k_s) catch {
    err => raise InvalidValue("--key", k_s, err.message())
  }
  let platform = parse_target_platform_token("--platform", platform_raw)
  FlagEvaluate({
    instance: { instance, format, },
    project,
    key,
    platform,
    version,
    allow_local_overrides,
  })
}

///|
fn parse_flag_publish(
  sub : @contracts.StatePublishCommand,
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let mut project : String? = None
  let mut digest_raw : String? = None
  let mut attempts : Int32? = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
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
  let action : @app.WireFlagPublishAction = match sub {
    Preview => Preview
    Confirm => {
      guard digest_raw is Some(d_s) else { raise MissingArgument("--digest") }
      let selection_digest = @app.WireSha256Digest(d_s) catch {
        err => raise InvalidValue("--digest", d_s, err.message())
      }
      Confirm(selection_digest~)
    }
    Sync => Sync(attempts~)
    Status => Status
  }
  FlagPublish({ instance: { instance, format, }, project, action, })
}

///|
pub extend ReleaseStatusCliRequest with Eq::{not_equal, equal}

///|
pub extend ReleaseStatusCliRequest with @debug.Debug::{to_repr}

///|
pub extend ReleaseChannelsCliRequest with Eq::{not_equal, equal}

///|
pub extend ReleaseChannelsCliRequest with @debug.Debug::{to_repr}

///|
pub extend ReleasePromoteCliRequest with Eq::{not_equal, equal}

///|
pub extend ReleasePromoteCliRequest with @debug.Debug::{to_repr}

///|
pub extend ReleaseVerifyPostReleaseCliRequest with Eq::{not_equal, equal}

///|
pub extend ReleaseVerifyPostReleaseCliRequest with @debug.Debug::{to_repr}

///|
pub extend FlagListCliRequest with Eq::{not_equal, equal}

///|
pub extend FlagListCliRequest with @debug.Debug::{to_repr}

///|
pub extend FlagShowCliRequest with Eq::{not_equal, equal}

///|
pub extend FlagShowCliRequest with @debug.Debug::{to_repr}

///|
pub extend FlagSetCliRequest with Eq::{not_equal, equal}

///|
pub extend FlagSetCliRequest with @debug.Debug::{to_repr}

///|
pub extend FlagEnableCliRequest with Eq::{not_equal, equal}

///|
pub extend FlagEnableCliRequest with @debug.Debug::{to_repr}

///|
pub extend FlagDisableCliRequest with Eq::{not_equal, equal}

///|
pub extend FlagDisableCliRequest with @debug.Debug::{to_repr}

///|
pub extend FlagEvaluateCliRequest with Eq::{not_equal, equal}

///|
pub extend FlagEvaluateCliRequest with @debug.Debug::{to_repr}

///|
pub extend FlagPublishCliRequest with Eq::{not_equal, equal}

///|
pub extend FlagPublishCliRequest with @debug.Debug::{to_repr}
