// Wire DTOs and RPC commands for Channel Grades, `release/ledger` events,
// dynamic effective runtime channel resolution, and no-rebuild Production
// promotion (Wave 3, `CHAN-1`, `CHAN-2`, `CHAN-3`, `SEC-1`).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` / `"ConstructorName"`, with no `"kind"` or
// `"type"` discriminator field.

///|
/// Outcome recorded for asynchronous post-release verification on a platform.
#derive(Eq, Debug)
pub(all) enum WireVerificationOutcome {
  Pending
  Passed
  Failed(detail~ : String)
}

///|
pub fn WireVerificationOutcome::label(self : WireVerificationOutcome) -> String {
  match self {
    Pending => "Pending"
    Passed => "Passed"
    Failed(..) => "Failed"
  }
}

///|
pub impl ToJson for WireVerificationOutcome with fn to_json(self) {
  match self {
    Pending => Json::string("Pending")
    Passed => Json::string("Passed")
    Failed(detail~) =>
      Json::object({
        "Failed": Json::object({ "detail": Json::string(detail) }),
      })
  }
}

///|
pub impl @json.FromJson for WireVerificationOutcome with fn from_json(
  json,
  path,
) {
  match json {
    String("Pending") => Pending
    String("Passed") => Passed
    String(other) =>
      raise path.error("unknown WireVerificationOutcome '\{other}'")
    Object(obj) => {
      if obj.length() != 1 {
        raise path.error(
          "WireVerificationOutcome must be a single-key constructor wrapper object",
        )
      }
      for k, v in obj {
        let sub = path.add_key(k)
        return match k {
          "Failed" => Failed(detail=required_field(v, sub, "detail"))
          _ =>
            raise path.error("unknown WireVerificationOutcome variant '\{k}'")
        }
      }
      raise path.error("empty WireVerificationOutcome")
    }
    _ =>
      raise path.error("expected string or object for WireVerificationOutcome")
  }
}

///|
/// Append-only event stored in `release/ledger` on `__mission-control__`.
#derive(Eq, Debug)
pub(all) enum WireReleaseLedgerEvent {
  ChannelReleasePublished(
    version~ : @contracts.Version,
    channel~ : @contracts.Channel,
    commit_sha~ : WireGitCommitId,
    artifact_digest~ : WireSha256Digest,
    attestation_id~ : WireAttestationId,
    mooncakes_published~ : Bool,
    published_at_ms~ : UnixMillis,
  )
  PostReleaseVerificationRecorded(
    version~ : @contracts.Version,
    platform~ : WireSmokePlatform,
    outcome~ : WireVerificationOutcome,
    attestation_id~ : WireAttestationId,
    recorded_at_ms~ : UnixMillis,
  )
  ReleasePromoted(
    version~ : @contracts.Version,
    from~ : @contracts.Channel,
    to~ : @contracts.Channel,
    attestation_id~ : WireAttestationId,
    mooncakes_published~ : Bool,
    promoted_at_ms~ : UnixMillis,
  )
}

///|
pub impl ToJson for WireReleaseLedgerEvent with fn to_json(self) {
  match self {
    ChannelReleasePublished(
      version~,
      channel~,
      commit_sha~,
      artifact_digest~,
      attestation_id~,
      mooncakes_published~,
      published_at_ms~,
    ) =>
      Json::object({
        "ChannelReleasePublished": Json::object({
          "artifact_digest": artifact_digest.to_json(),
          "attestation_id": attestation_id.to_json(),
          "channel": channel.to_json(),
          "commit_sha": commit_sha.to_json(),
          "mooncakes_published": Json::boolean(mooncakes_published),
          "published_at_ms": published_at_ms.to_json(),
          "version": version.to_json(),
        }),
      })
    PostReleaseVerificationRecorded(
      version~,
      platform~,
      outcome~,
      attestation_id~,
      recorded_at_ms~,
    ) =>
      Json::object({
        "PostReleaseVerificationRecorded": Json::object({
          "attestation_id": attestation_id.to_json(),
          "outcome": outcome.to_json(),
          "platform": platform.to_json(),
          "recorded_at_ms": recorded_at_ms.to_json(),
          "version": version.to_json(),
        }),
      })
    ReleasePromoted(
      version~,
      from~,
      to~,
      attestation_id~,
      mooncakes_published~,
      promoted_at_ms~,
    ) =>
      Json::object({
        "ReleasePromoted": Json::object({
          "attestation_id": attestation_id.to_json(),
          "from": from.to_json(),
          "mooncakes_published": Json::boolean(mooncakes_published),
          "promoted_at_ms": promoted_at_ms.to_json(),
          "to": to.to_json(),
          "version": version.to_json(),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireReleaseLedgerEvent with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for WireReleaseLedgerEvent")
  }
  if obj.length() != 1 {
    raise path.error(
      "WireReleaseLedgerEvent must be a single-key constructor wrapper object",
    )
  }
  for k, v in obj {
    let sub = path.add_key(k)
    return match k {
      "ChannelReleasePublished" =>
        ChannelReleasePublished(
          version=required_field(v, sub, "version"),
          channel=required_field(v, sub, "channel"),
          commit_sha=required_field(v, sub, "commit_sha"),
          artifact_digest=required_field(v, sub, "artifact_digest"),
          attestation_id=required_field(v, sub, "attestation_id"),
          mooncakes_published=required_field(v, sub, "mooncakes_published"),
          published_at_ms=required_field(v, sub, "published_at_ms"),
        )
      "PostReleaseVerificationRecorded" =>
        PostReleaseVerificationRecorded(
          version=required_field(v, sub, "version"),
          platform=required_field(v, sub, "platform"),
          outcome=required_field(v, sub, "outcome"),
          attestation_id=required_field(v, sub, "attestation_id"),
          recorded_at_ms=required_field(v, sub, "recorded_at_ms"),
        )
      "ReleasePromoted" =>
        ReleasePromoted(
          version=required_field(v, sub, "version"),
          from=required_field(v, sub, "from"),
          to=required_field(v, sub, "to"),
          attestation_id=required_field(v, sub, "attestation_id"),
          mooncakes_published=required_field(v, sub, "mooncakes_published"),
          promoted_at_ms=required_field(v, sub, "promoted_at_ms"),
        )
      _ => raise path.error("unknown WireReleaseLedgerEvent variant '\{k}'")
    }
  }
  raise path.error("empty WireReleaseLedgerEvent")
}

///|
/// One verified platform smoke verification entry for a release.
#derive(Eq, Debug)
pub(all) struct WirePlatformVerification {
  platform : WireSmokePlatform
  outcome : WireVerificationOutcome
  attestation_id : WireAttestationId
  recorded_at_ms : UnixMillis
}

///|
pub impl ToJson for WirePlatformVerification with fn to_json(self) {
  Json::object({
    "attestation_id": self.attestation_id.to_json(),
    "outcome": self.outcome.to_json(),
    "platform": self.platform.to_json(),
    "recorded_at_ms": self.recorded_at_ms.to_json(),
  })
}

///|
pub impl @json.FromJson for WirePlatformVerification with fn from_json(
  json,
  path,
) {
  {
    platform: required_field(json, path, "platform"),
    outcome: required_field(json, path, "outcome"),
    attestation_id: required_field(json, path, "attestation_id"),
    recorded_at_ms: required_field(json, path, "recorded_at_ms"),
  }
}

///|
/// Projected read-verified status for one released version.
#derive(Eq, Debug)
pub(all) struct WireReleaseVersionStatus {
  version : @contracts.Version
  initial_channel : @contracts.Channel
  effective_channel : @contracts.Channel
  effective_grade : @contracts.ChannelGrade
  commit_sha : WireGitCommitId
  artifact_digest : WireSha256Digest
  mooncakes_published : Bool
  verifications : ReadOnlyArray[WirePlatformVerification]
  promotion_attestation_ids : ReadOnlyArray[WireAttestationId]
}

///|
pub impl ToJson for WireReleaseVersionStatus with fn to_json(self) {
  Json::object({
    "artifact_digest": self.artifact_digest.to_json(),
    "commit_sha": self.commit_sha.to_json(),
    "effective_channel": self.effective_channel.to_json(),
    "effective_grade": self.effective_grade.to_json(),
    "initial_channel": self.initial_channel.to_json(),
    "mooncakes_published": Json::boolean(self.mooncakes_published),
    "promotion_attestation_ids": Json::array(
      self.promotion_attestation_ids.iter().map(i => i.to_json()).collect(),
    ),
    "verifications": Json::array(
      self.verifications.iter().map(v => v.to_json()).collect(),
    ),
    "version": self.version.to_json(),
  })
}

///|
pub impl @json.FromJson for WireReleaseVersionStatus with fn from_json(
  json,
  path,
) {
  let verifs : Array[WirePlatformVerification] = required_field(
    json, path, "verifications",
  )
  let promos : Array[WireAttestationId] = required_field(
    json, path, "promotion_attestation_ids",
  )
  {
    version: required_field(json, path, "version"),
    initial_channel: required_field(json, path, "initial_channel"),
    effective_channel: required_field(json, path, "effective_channel"),
    effective_grade: required_field(json, path, "effective_grade"),
    commit_sha: required_field(json, path, "commit_sha"),
    artifact_digest: required_field(json, path, "artifact_digest"),
    mooncakes_published: required_field(json, path, "mooncakes_published"),
    verifications: ReadOnlyArray::from_array(verifs),
    promotion_attestation_ids: ReadOnlyArray::from_array(promos),
  }
}

///|
/// Request for `release_status` (`ReadOnly` / `ExternalOnly`).
#derive(Eq, Debug)
pub(all) struct WireReleaseStatusRequest {
  project : ProjectId
  version : @contracts.Version?
}

///|
pub impl ToJson for WireReleaseStatusRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([("project", self.project.to_json())])
  if self.version is Some(v) {
    obj["version"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireReleaseStatusRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    version: optional_field(json, path, "version"),
  }
}

///|
/// Reply for `release_status`.
#derive(Eq, Debug)
pub(all) struct WireReleaseStatusReply {
  project : ProjectId
  queried_version : @contracts.Version
  effective_channel : @contracts.Channel
  effective_grade : @contracts.ChannelGrade
  releases : ReadOnlyArray[WireReleaseVersionStatus]
  warnings : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireReleaseStatusReply with fn to_json(self) {
  Json::object({
    "effective_channel": self.effective_channel.to_json(),
    "effective_grade": self.effective_grade.to_json(),
    "project": self.project.to_json(),
    "queried_version": self.queried_version.to_json(),
    "releases": Json::array(
      self.releases.iter().map(r => r.to_json()).collect(),
    ),
    "warnings": Json::array(self.warnings.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for WireReleaseStatusReply with fn from_json(json, path) {
  let rels : Array[WireReleaseVersionStatus] = required_field(
    json, path, "releases",
  )
  let warns : Array[String] = required_field(json, path, "warnings")
  {
    project: required_field(json, path, "project"),
    queried_version: required_field(json, path, "queried_version"),
    effective_channel: required_field(json, path, "effective_channel"),
    effective_grade: required_field(json, path, "effective_grade"),
    releases: ReadOnlyArray::from_array(rels),
    warnings: ReadOnlyArray::from_array(warns),
  }
}

///|
/// One release channel grade descriptor returned by `release_channels`.
#derive(Eq, Debug)
pub(all) struct WireChannelInfo {
  channel : @contracts.Channel
  name : String
  grade : @contracts.ChannelGrade
  defers_mooncakes_by_default : Bool
}

///|
pub impl ToJson for WireChannelInfo with fn to_json(self) {
  Json::object({
    "channel": self.channel.to_json(),
    "defers_mooncakes_by_default": Json::boolean(
      self.defers_mooncakes_by_default,
    ),
    "grade": self.grade.to_json(),
    "name": Json::string(self.name),
  })
}

///|
pub impl @json.FromJson for WireChannelInfo with fn from_json(json, path) {
  {
    channel: required_field(json, path, "channel"),
    name: required_field(json, path, "name"),
    grade: required_field(json, path, "grade"),
    defers_mooncakes_by_default: required_field(
      json, path, "defers_mooncakes_by_default",
    ),
  }
}

///|
/// Request for `release_channels` (`ReadOnly` / `ExternalOnly`).
#derive(Eq, Debug)
pub(all) struct WireReleaseChannelsRequest {
  project : ProjectId
}

///|
pub impl ToJson for WireReleaseChannelsRequest with fn to_json(self) {
  Json::object({ "project": self.project.to_json() })
}

///|
pub impl @json.FromJson for WireReleaseChannelsRequest with fn from_json(
  json,
  path,
) {
  { project: required_field(json, path, "project"), }
}

///|
/// Reply for `release_channels`.
#derive(Eq, Debug)
pub(all) struct WireReleaseChannelsReply {
  project : ProjectId
  channels : ReadOnlyArray[WireChannelInfo]
}

///|
pub impl ToJson for WireReleaseChannelsReply with fn to_json(self) {
  Json::object({
    "channels": Json::array(
      self.channels.iter().map(c => c.to_json()).collect(),
    ),
    "project": self.project.to_json(),
  })
}

///|
pub impl @json.FromJson for WireReleaseChannelsReply with fn from_json(
  json,
  path,
) {
  let chans : Array[WireChannelInfo] = required_field(json, path, "channels")
  {
    project: required_field(json, path, "project"),
    channels: ReadOnlyArray::from_array(chans),
  }
}

///|
/// Request for `release_promote` (`AdminOrControl` / `InternalRpcOnly`).
#derive(Eq, Debug)
pub(all) struct WireReleasePromoteRequest {
  project : ProjectId
  version : @contracts.Version
  to_channel : @contracts.Channel
  attestation_id : WireAttestationId
  mooncakes_published : Bool
}

///|
pub impl ToJson for WireReleasePromoteRequest with fn to_json(self) {
  Json::object({
    "attestation_id": self.attestation_id.to_json(),
    "mooncakes_published": Json::boolean(self.mooncakes_published),
    "project": self.project.to_json(),
    "to_channel": self.to_channel.to_json(),
    "version": self.version.to_json(),
  })
}

///|
pub impl @json.FromJson for WireReleasePromoteRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    version: required_field(json, path, "version"),
    to_channel: required_field(json, path, "to_channel"),
    attestation_id: required_field(json, path, "attestation_id"),
    mooncakes_published: optional_field(json, path, "mooncakes_published").unwrap_or(
      false,
    ),
  }
}

///|
/// Request for `release_verify_post_release` (`AdminOrControl` / `InternalRpcOnly`):
/// either record a `ChannelReleasePublished` entry or record a verified
/// `PostReleaseVerificationRecorded` entry locally.
#derive(Eq, Debug)
pub(all) struct WireReleaseRecordEventRequest {
  project : ProjectId
  event : WireReleaseLedgerEvent
}

///|
pub impl ToJson for WireReleaseRecordEventRequest with fn to_json(self) {
  Json::object({
    "event": self.event.to_json(),
    "project": self.project.to_json(),
  })
}

///|
pub impl @json.FromJson for WireReleaseRecordEventRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    event: required_field(json, path, "event"),
  }
}

///|
/// Read-only inspection of release channel, verification, and dynamic runtime
/// effective channel status (`ReadOnly` / `ExternalOnly`).
pub let release_status : @proton_contract.Command[
  WireReleaseStatusRequest,
  WireReleaseStatusReply,
] = @proton_contract.command("release_status")

///|
/// List release channels and their Non-Production or Production grades (`ReadOnly` / `ExternalOnly`).
pub let release_channels : @proton_contract.Command[
  WireReleaseChannelsRequest,
  WireReleaseChannelsReply,
] = @proton_contract.command("release_channels")

///|
/// Promote a verified Non-Production release to Production (`Stable`) without
/// rebuilding (`AdminOrControl` / `InternalRpcOnly`).
pub let release_promote : @proton_contract.Command[
  WireReleasePromoteRequest,
  WireReleaseVersionStatus,
] = @proton_contract.command("release_promote")

///|
/// Record a `ChannelReleasePublished` or `PostReleaseVerificationRecorded`
/// event in the release ledger (`AdminOrControl` / `InternalRpcOnly`).
pub let release_verify_post_release : @proton_contract.Command[
  WireReleaseRecordEventRequest,
  WireReleaseVersionStatus,
] = @proton_contract.command("release_verify_post_release")

///|
pub extend WireVerificationOutcome with Eq::{equal, not_equal}

///|
pub extend WireVerificationOutcome with @debug.Debug::{to_repr}

///|
pub extend WireVerificationOutcome with ToJson::{to_json}

///|
pub extend WireVerificationOutcome with @json.FromJson::{from_json}

///|
pub extend WireReleaseLedgerEvent with Eq::{equal, not_equal}

///|
pub extend WireReleaseLedgerEvent with @debug.Debug::{to_repr}

///|
pub extend WireReleaseLedgerEvent with ToJson::{to_json}

///|
pub extend WireReleaseLedgerEvent with @json.FromJson::{from_json}

///|
pub extend WirePlatformVerification with Eq::{equal, not_equal}

///|
pub extend WirePlatformVerification with @debug.Debug::{to_repr}

///|
pub extend WirePlatformVerification with ToJson::{to_json}

///|
pub extend WirePlatformVerification with @json.FromJson::{from_json}

///|
pub extend WireReleaseVersionStatus with Eq::{equal, not_equal}

///|
pub extend WireReleaseVersionStatus with @debug.Debug::{to_repr}

///|
pub extend WireReleaseVersionStatus with ToJson::{to_json}

///|
pub extend WireReleaseVersionStatus with @json.FromJson::{from_json}

///|
pub extend WireReleaseStatusRequest with Eq::{equal, not_equal}

///|
pub extend WireReleaseStatusRequest with @debug.Debug::{to_repr}

///|
pub extend WireReleaseStatusRequest with ToJson::{to_json}

///|
pub extend WireReleaseStatusRequest with @json.FromJson::{from_json}

///|
pub extend WireReleaseStatusReply with Eq::{equal, not_equal}

///|
pub extend WireReleaseStatusReply with @debug.Debug::{to_repr}

///|
pub extend WireReleaseStatusReply with ToJson::{to_json}

///|
pub extend WireReleaseStatusReply with @json.FromJson::{from_json}

///|
pub extend WireChannelInfo with Eq::{equal, not_equal}

///|
pub extend WireChannelInfo with @debug.Debug::{to_repr}

///|
pub extend WireChannelInfo with ToJson::{to_json}

///|
pub extend WireChannelInfo with @json.FromJson::{from_json}

///|
pub extend WireReleaseChannelsRequest with Eq::{equal, not_equal}

///|
pub extend WireReleaseChannelsRequest with @debug.Debug::{to_repr}

///|
pub extend WireReleaseChannelsRequest with ToJson::{to_json}

///|
pub extend WireReleaseChannelsRequest with @json.FromJson::{from_json}

///|
pub extend WireReleaseChannelsReply with Eq::{equal, not_equal}

///|
pub extend WireReleaseChannelsReply with @debug.Debug::{to_repr}

///|
pub extend WireReleaseChannelsReply with ToJson::{to_json}

///|
pub extend WireReleaseChannelsReply with @json.FromJson::{from_json}

///|
pub extend WireReleasePromoteRequest with Eq::{equal, not_equal}

///|
pub extend WireReleasePromoteRequest with @debug.Debug::{to_repr}

///|
pub extend WireReleasePromoteRequest with ToJson::{to_json}

///|
pub extend WireReleasePromoteRequest with @json.FromJson::{from_json}

///|
pub extend WireReleaseRecordEventRequest with Eq::{equal, not_equal}

///|
pub extend WireReleaseRecordEventRequest with @debug.Debug::{to_repr}

///|
pub extend WireReleaseRecordEventRequest with ToJson::{to_json}

///|
pub extend WireReleaseRecordEventRequest with @json.FromJson::{from_json}
