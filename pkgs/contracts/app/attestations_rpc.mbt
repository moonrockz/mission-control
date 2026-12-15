// Wire RPC requests, replies, and `@proton_contract.Command` descriptors for
// first-class Mission Control Attestations (Task 3.4, `ATT-1`, `UI-1`).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` / `"ConstructorName"`, with no `"kind"` or
// `"type"` discriminator field.

///|
/// Where an attestation record was loaded from.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireAttestationSource {
  LocalOnly
  Published
  LocalAndPublished
}

///|
pub fn WireAttestationSource::label(self : WireAttestationSource) -> String {
  match self {
    LocalOnly => "LocalOnly"
    Published => "Published"
    LocalAndPublished => "LocalAndPublished"
  }
}

///|
pub impl ToJson for WireAttestationSource with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireAttestationSource with fn from_json(json, path) {
  let tag : String = @json.from_json(json, path~)
  match tag {
    "LocalOnly" => LocalOnly
    "Published" => Published
    "LocalAndPublished" => LocalAndPublished
    _ => raise path.error("unknown WireAttestationSource '\{tag}'")
  }
}

///|
/// Wire summary of an attestation verification status.
#derive(Eq, Debug)
pub(all) enum WireAttestationStatus {
  Active
  Expired(expired_at_ms~ : UnixMillis)
  Revoked(revoked_by~ : WireAttestationId)
  Rejected(code~ : String, detail~ : String)
}

///|
pub fn WireAttestationStatus::label(self : WireAttestationStatus) -> String {
  match self {
    Active => "Active"
    Expired(..) => "Expired"
    Revoked(..) => "Revoked"
    Rejected(..) => "Rejected"
  }
}

///|
pub impl ToJson for WireAttestationStatus with fn to_json(self) {
  match self {
    Active => Json::string("Active")
    Expired(expired_at_ms~) =>
      Json::object({
        "Expired": Json::object({ "expired_at_ms": expired_at_ms.to_json() }),
      })
    Revoked(revoked_by~) =>
      Json::object({
        "Revoked": Json::object({ "revoked_by": revoked_by.to_json() }),
      })
    Rejected(code~, detail~) =>
      Json::object({
        "Rejected": Json::object({
          "code": Json::string(code),
          "detail": Json::string(detail),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireAttestationStatus with fn from_json(json, path) {
  match json {
    String("Active") => Active
    String(other) =>
      raise path.error("unknown WireAttestationStatus '\{other}'")
    Object(obj) => {
      if obj.length() != 1 {
        raise path.error(
          "WireAttestationStatus must be a single-key constructor wrapper object",
        )
      }
      for k, v in obj {
        let sub = path.add_key(k)
        return match k {
          "Expired" =>
            Expired(expired_at_ms=required_field(v, sub, "expired_at_ms"))
          "Revoked" => Revoked(revoked_by=required_field(v, sub, "revoked_by"))
          "Rejected" =>
            Rejected(
              code=required_field(v, sub, "code"),
              detail=required_field(v, sub, "detail"),
            )
          _ => raise path.error("unknown WireAttestationStatus variant '\{k}'")
        }
      }
      raise path.error("empty WireAttestationStatus")
    }
    _ => raise path.error("expected string or object for WireAttestationStatus")
  }
}

///|
/// Request to list local and optionally published attestations for a project.
#derive(Eq, Debug)
pub(all) struct WireAttestListRequest {
  project : ProjectId
  include_published : Bool?
}

///|
pub impl ToJson for WireAttestListRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([("project", self.project.to_json())])
  if self.include_published is Some(inc) {
    obj["include_published"] = Json::boolean(inc)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireAttestListRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    include_published: optional_field(json, path, "include_published"),
  }
}

///|
/// One item in an `attest_list` reply.
#derive(Eq, Debug)
pub(all) struct WireAttestationListItem {
  attestation : WireAttestation
  source : WireAttestationSource
  status : WireAttestationStatus
}

///|
pub impl ToJson for WireAttestationListItem with fn to_json(self) {
  Json::object({
    "attestation": self.attestation.to_json(),
    "source": self.source.to_json(),
    "status": self.status.to_json(),
  })
}

///|
pub impl @json.FromJson for WireAttestationListItem with fn from_json(
  json,
  path,
) {
  {
    attestation: required_field(json, path, "attestation"),
    source: required_field(json, path, "source"),
    status: required_field(json, path, "status"),
  }
}

///|
/// Reply from `attest_list`.
#derive(Eq, Debug)
pub(all) struct WireAttestListReply {
  project : ProjectId
  items : ReadOnlyArray[WireAttestationListItem]
  warnings : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireAttestListReply with fn to_json(self) {
  Json::object({
    "items": Json::array(self.items.iter().map(i => i.to_json()).collect()),
    "project": self.project.to_json(),
    "warnings": Json::array(self.warnings.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for WireAttestListReply with fn from_json(json, path) {
  let items : Array[WireAttestationListItem] = required_field(
    json, path, "items",
  )
  let warnings : Array[String] = required_field(json, path, "warnings")
  {
    project: required_field(json, path, "project"),
    items: ReadOnlyArray::from_array(items),
    warnings: ReadOnlyArray::from_array(warnings),
  }
}

///|
/// Request to show one attestation by ID.
#derive(Eq, Debug)
pub(all) struct WireAttestShowRequest {
  project : ProjectId
  id : WireAttestationId
}

///|
pub impl ToJson for WireAttestShowRequest with fn to_json(self) {
  Json::object({ "id": self.id.to_json(), "project": self.project.to_json() })
}

///|
pub impl @json.FromJson for WireAttestShowRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    id: required_field(json, path, "id"),
  }
}

///|
/// Reply from `attest_show`.
#derive(Eq, Debug)
pub(all) struct WireAttestShowReply {
  project : ProjectId
  attestation : WireAttestation
  source : WireAttestationSource
  status : WireAttestationStatus
  signing_payload : String
}

///|
pub impl ToJson for WireAttestShowReply with fn to_json(self) {
  Json::object({
    "attestation": self.attestation.to_json(),
    "project": self.project.to_json(),
    "signing_payload": Json::string(self.signing_payload),
    "source": self.source.to_json(),
    "status": self.status.to_json(),
  })
}

///|
pub impl @json.FromJson for WireAttestShowReply with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    attestation: required_field(json, path, "attestation"),
    source: required_field(json, path, "source"),
    status: required_field(json, path, "status"),
    signing_payload: required_field(json, path, "signing_payload"),
  }
}

///|
/// Request to verify one attestation's canonical digest, signature/signers,
/// expiry, and revocation status.
#derive(Eq, Debug)
pub(all) struct WireAttestVerifyRequest {
  project : ProjectId
  id : WireAttestationId
  now_ms : UnixMillis?
}

///|
pub impl ToJson for WireAttestVerifyRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("id", self.id.to_json()),
    ("project", self.project.to_json()),
  ])
  if self.now_ms is Some(n) {
    obj["now_ms"] = n.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireAttestVerifyRequest with fn from_json(
  json,
  path,
) {
  let raw_now : Json? = optional_field(json, path, "now_ms")
  let now_ms : UnixMillis? = match raw_now {
    None | Some(Null) => None
    Some(Number(n, ..)) => {
      if n.is_nan() || n.is_inf() || n.floor() != n || n < 0.0 {
        raise path
          .add_key("now_ms")
          .error("now_ms must be a non-negative integer")
      }
      let um = UnixMillis(n.to_int64()) catch {
        BelowZero(v) =>
          raise path.add_key("now_ms").error("the time \{v} is less than 0")
      }
      Some(um)
    }
    Some(other) => Some(@json.from_json(other, path=path.add_key("now_ms")))
  }
  {
    project: required_field(json, path, "project"),
    id: required_field(json, path, "id"),
    now_ms,
  }
}

///|
/// Reply from `attest_verify`.
#derive(Eq, Debug)
pub(all) struct WireAttestVerifyReply {
  project : ProjectId
  id : WireAttestationId
  canonical_digest : WireSha256Digest
  status : WireAttestationStatus
  verified_at_ms : UnixMillis
}

///|
pub impl ToJson for WireAttestVerifyReply with fn to_json(self) {
  Json::object({
    "canonical_digest": self.canonical_digest.to_json(),
    "id": self.id.to_json(),
    "project": self.project.to_json(),
    "status": self.status.to_json(),
    "verified_at_ms": self.verified_at_ms.to_json(),
  })
}

///|
pub impl @json.FromJson for WireAttestVerifyReply with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    id: required_field(json, path, "id"),
    canonical_digest: required_field(json, path, "canonical_digest"),
    status: required_field(json, path, "status"),
    verified_at_ms: required_field(json, path, "verified_at_ms"),
  }
}

///|
/// Request to record a new immutable attestation locally (with optional
/// host-side SSH signing via `sign_key_path`).
#derive(Eq, Debug)
pub(all) struct WireAttestRecordRequest {
  project : ProjectId
  id : WireAttestationId
  actor : WireActorIdentity
  authority_role : WireAuthorityRole
  target : WireAttestationTarget
  scope : WireAttestationScope
  disposition : WireAttestationDisposition
  policy_context : WirePolicyContext
  rationale : WireAttestationRationale
  evidence_refs : ReadOnlyArray[WireEvidenceRef]
  expires_at_ms : UnixMillis?
  sign_key_path : String?
}

///|
pub impl ToJson for WireAttestRecordRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("actor", self.actor.to_json()),
    ("authority_role", self.authority_role.to_json()),
    ("disposition", self.disposition.to_json()),
    (
      "evidence_refs",
      Json::array(self.evidence_refs.iter().map(r => r.to_json()).collect()),
    ),
    ("id", self.id.to_json()),
    ("policy_context", self.policy_context.to_json()),
    ("project", self.project.to_json()),
    ("rationale", self.rationale.to_json()),
    ("scope", self.scope.to_json()),
    ("target", self.target.to_json()),
  ])
  if self.expires_at_ms is Some(exp) {
    obj["expires_at_ms"] = exp.to_json()
  }
  if self.sign_key_path is Some(kp) {
    obj["sign_key_path"] = Json::string(kp)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireAttestRecordRequest with fn from_json(
  json,
  path,
) {
  let evs : Array[WireEvidenceRef] = required_field(json, path, "evidence_refs")
  {
    project: required_field(json, path, "project"),
    id: required_field(json, path, "id"),
    actor: required_field(json, path, "actor"),
    authority_role: required_field(json, path, "authority_role"),
    target: required_field(json, path, "target"),
    scope: required_field(json, path, "scope"),
    disposition: required_field(json, path, "disposition"),
    policy_context: required_field(json, path, "policy_context"),
    rationale: required_field(json, path, "rationale"),
    evidence_refs: ReadOnlyArray::from_array(evs),
    expires_at_ms: optional_field(json, path, "expires_at_ms"),
    sign_key_path: optional_field(json, path, "sign_key_path"),
  }
}

///|
/// Reply from `attest_record` and `attest_revoke`.
#derive(Eq, Debug)
pub(all) struct WireAttestRecordReply {
  project : ProjectId
  attestation : WireAttestation
  signing_payload : String
}

///|
pub impl ToJson for WireAttestRecordReply with fn to_json(self) {
  Json::object({
    "attestation": self.attestation.to_json(),
    "project": self.project.to_json(),
    "signing_payload": Json::string(self.signing_payload),
  })
}

///|
pub impl @json.FromJson for WireAttestRecordReply with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    attestation: required_field(json, path, "attestation"),
    signing_payload: required_field(json, path, "signing_payload"),
  }
}

///|
/// Request to append an immutable `Revoked(replaces=...)` attestation.
#derive(Eq, Debug)
pub(all) struct WireAttestRevokeRequest {
  project : ProjectId
  id : WireAttestationId
  replaces : WireAttestationId
  actor : WireActorIdentity
  authority_role : WireAuthorityRole
  rationale : WireAttestationRationale
  sign_key_path : String?
}

///|
pub impl ToJson for WireAttestRevokeRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("actor", self.actor.to_json()),
    ("authority_role", self.authority_role.to_json()),
    ("id", self.id.to_json()),
    ("project", self.project.to_json()),
    ("rationale", self.rationale.to_json()),
    ("replaces", self.replaces.to_json()),
  ])
  if self.sign_key_path is Some(kp) {
    obj["sign_key_path"] = Json::string(kp)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireAttestRevokeRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    id: required_field(json, path, "id"),
    replaces: required_field(json, path, "replaces"),
    actor: required_field(json, path, "actor"),
    authority_role: required_field(json, path, "authority_role"),
    rationale: required_field(json, path, "rationale"),
    sign_key_path: optional_field(json, path, "sign_key_path"),
  }
}

///|
/// Explicit publication sub-action for `attest_publish`.
#derive(Eq, Debug)
pub(all) enum WireAttestPublishAction {
  Preview(
    selected_ids~ : ReadOnlyArray[WireAttestationId]?,
    allow_unsigned~ : Bool,
  )
  Confirm(
    selection_digest~ : WireSha256Digest,
    selected_ids~ : ReadOnlyArray[WireAttestationId]?,
    allow_unsigned~ : Bool,
  )
  Sync(attempts~ : Int32?)
  Status
}

///|
pub impl ToJson for WireAttestPublishAction with fn to_json(self) {
  match self {
    Preview(selected_ids~, allow_unsigned~) => {
      let inner : Map[String, Json] = Map([
        ("allow_unsigned", Json::boolean(allow_unsigned)),
      ])
      if selected_ids is Some(ids) {
        inner["selected_ids"] = Json::array(
          ids.iter().map(i => i.to_json()).collect(),
        )
      }
      Json::object({ "Preview": Json::object(inner) })
    }
    Confirm(selection_digest~, selected_ids~, allow_unsigned~) => {
      let inner : Map[String, Json] = Map([
        ("allow_unsigned", Json::boolean(allow_unsigned)),
        ("selection_digest", selection_digest.to_json()),
      ])
      if selected_ids is Some(ids) {
        inner["selected_ids"] = Json::array(
          ids.iter().map(i => i.to_json()).collect(),
        )
      }
      Json::object({ "Confirm": Json::object(inner) })
    }
    Sync(attempts~) => {
      let inner : Map[String, Json] = Map([])
      if attempts is Some(a) {
        inner["attempts"] = @json.to_json(a)
      }
      Json::object({ "Sync": Json::object(inner) })
    }
    Status => Json::string("Status")
  }
}

///|
pub impl @json.FromJson for WireAttestPublishAction with fn from_json(
  json,
  path,
) {
  match json {
    String("Status") => Status
    String(other) =>
      raise path.error("unknown WireAttestPublishAction '\{other}'")
    Object(obj) => {
      if obj.length() != 1 {
        raise path.error(
          "WireAttestPublishAction must be a single-key constructor wrapper object",
        )
      }
      for k, v in obj {
        let sub = path.add_key(k)
        return match k {
          "Preview" => {
            let ids : Array[WireAttestationId]? = optional_field(
              v, sub, "selected_ids",
            )
            Preview(
              selected_ids=ids.map(a => ReadOnlyArray::from_array(a)),
              allow_unsigned=optional_field(v, sub, "allow_unsigned").unwrap_or(
                false,
              ),
            )
          }
          "Confirm" => {
            let ids : Array[WireAttestationId]? = optional_field(
              v, sub, "selected_ids",
            )
            Confirm(
              selection_digest=required_field(v, sub, "selection_digest"),
              selected_ids=ids.map(a => ReadOnlyArray::from_array(a)),
              allow_unsigned=optional_field(v, sub, "allow_unsigned").unwrap_or(
                false,
              ),
            )
          }
          "Sync" => Sync(attempts=optional_field(v, sub, "attempts"))
          _ =>
            raise path.error("unknown WireAttestPublishAction variant '\{k}'")
        }
      }
      raise path.error("empty WireAttestPublishAction")
    }
    _ =>
      raise path.error("expected string or object for WireAttestPublishAction")
  }
}

///|
/// Request for `attest_publish` (`preview`, `confirm`, `sync`, `status`).
#derive(Eq, Debug)
pub(all) struct WireAttestPublishRequest {
  project : ProjectId
  action : WireAttestPublishAction
}

///|
pub impl ToJson for WireAttestPublishRequest with fn to_json(self) {
  Json::object({
    "action": self.action.to_json(),
    "project": self.project.to_json(),
  })
}

///|
pub impl @json.FromJson for WireAttestPublishRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    action: required_field(json, path, "action"),
  }
}

///|
/// One attestation excluded during `attest publish preview`.
#derive(Eq, Debug)
pub(all) struct WireAttestPublishExclusion {
  id : WireAttestationId
  code : String
  detail : String
}

///|
pub impl ToJson for WireAttestPublishExclusion with fn to_json(self) {
  Json::object({
    "code": Json::string(self.code),
    "detail": Json::string(self.detail),
    "id": self.id.to_json(),
  })
}

///|
pub impl @json.FromJson for WireAttestPublishExclusion with fn from_json(
  json,
  path,
) {
  {
    id: required_field(json, path, "id"),
    code: required_field(json, path, "code"),
    detail: required_field(json, path, "detail"),
  }
}

///|
/// Reply from `attest_publish`.
#derive(Eq, Debug)
pub(all) struct WireAttestPublishReply {
  project : ProjectId
  action : String
  branch : String
  eligible_ids : ReadOnlyArray[WireAttestationId]
  excluded : ReadOnlyArray[WireAttestPublishExclusion]
  target_streams : ReadOnlyArray[String]
  selection_digest : WireSha256Digest?
  published_count : Int32
  pending_batches : Int32
  outcome : String
}

///|
pub impl ToJson for WireAttestPublishReply with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("action", Json::string(self.action)),
    ("branch", Json::string(self.branch)),
    (
      "eligible_ids",
      Json::array(self.eligible_ids.iter().map(i => i.to_json()).collect()),
    ),
    (
      "excluded",
      Json::array(self.excluded.iter().map(e => e.to_json()).collect()),
    ),
    ("outcome", Json::string(self.outcome)),
    ("pending_batches", @json.to_json(self.pending_batches)),
    ("project", self.project.to_json()),
    ("published_count", @json.to_json(self.published_count)),
    (
      "target_streams",
      Json::array(self.target_streams.iter().map(Json::string).collect()),
    ),
  ])
  if self.selection_digest is Some(d) {
    obj["selection_digest"] = d.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireAttestPublishReply with fn from_json(json, path) {
  let eligible_ids : Array[WireAttestationId] = required_field(
    json, path, "eligible_ids",
  )
  let excluded : Array[WireAttestPublishExclusion] = required_field(
    json, path, "excluded",
  )
  let target_streams : Array[String] = required_field(
    json, path, "target_streams",
  )
  {
    project: required_field(json, path, "project"),
    action: required_field(json, path, "action"),
    branch: required_field(json, path, "branch"),
    eligible_ids: ReadOnlyArray::from_array(eligible_ids),
    excluded: ReadOnlyArray::from_array(excluded),
    target_streams: ReadOnlyArray::from_array(target_streams),
    selection_digest: optional_field(json, path, "selection_digest"),
    published_count: required_field(json, path, "published_count"),
    pending_batches: required_field(json, path, "pending_batches"),
    outcome: required_field(json, path, "outcome"),
  }
}

///|
/// List local and published attestations for a project (`ReadOnly` / `ExternalOnly`).
pub let attest_list : @proton_contract.Command[
  WireAttestListRequest,
  WireAttestListReply,
] = @proton_contract.command("attest_list")

///|
/// Show one attestation with its digest and verification status (`ReadOnly` / `ExternalOnly`).
pub let attest_show : @proton_contract.Command[
  WireAttestShowRequest,
  WireAttestShowReply,
] = @proton_contract.command("attest_show")

///|
/// Verify one attestation's canonical digest, signature, expiry, and revocation (`ReadOnly` / `ExternalOnly`).
pub let attest_verify : @proton_contract.Command[
  WireAttestVerifyRequest,
  WireAttestVerifyReply,
] = @proton_contract.command("attest_verify")

///|
/// Record a new immutable attestation locally with optional host-side SSH signing (`AdminOrControl` / `InternalRpcOnly`).
pub let attest_record : @proton_contract.Command[
  WireAttestRecordRequest,
  WireAttestRecordReply,
] = @proton_contract.command("attest_record")

///|
/// Append an immutable `Revoked` attestation (`AdminOrControl` / `InternalRpcOnly`).
pub let attest_revoke : @proton_contract.Command[
  WireAttestRevokeRequest,
  WireAttestRecordReply,
] = @proton_contract.command("attest_revoke")

///|
/// Preview, confirm, sync, or inspect publication of attestations to `attest/<YYYY>` (`AdminOrControl` / `InternalRpcOnly`).
pub let attest_publish : @proton_contract.Command[
  WireAttestPublishRequest,
  WireAttestPublishReply,
] = @proton_contract.command("attest_publish")

///|
pub extend WireAttestationSource with Eq::{equal, not_equal}

///|
pub extend WireAttestationSource with Compare::{
  compare,
  op_lt,
  op_le,
  op_gt,
  op_ge,
}

///|
pub extend WireAttestationSource with Hash::{hash, hash_combine}

///|
pub extend WireAttestationSource with @debug.Debug::{to_repr}

///|
pub extend WireAttestationSource with ToJson::{to_json}

///|
pub extend WireAttestationSource with @json.FromJson::{from_json}

///|
pub extend WireAttestationStatus with Eq::{equal, not_equal}

///|
pub extend WireAttestationStatus with @debug.Debug::{to_repr}

///|
pub extend WireAttestationStatus with ToJson::{to_json}

///|
pub extend WireAttestationStatus with @json.FromJson::{from_json}

///|
pub extend WireAttestListRequest with Eq::{equal, not_equal}

///|
pub extend WireAttestListRequest with @debug.Debug::{to_repr}

///|
pub extend WireAttestListRequest with ToJson::{to_json}

///|
pub extend WireAttestListRequest with @json.FromJson::{from_json}

///|
pub extend WireAttestationListItem with Eq::{equal, not_equal}

///|
pub extend WireAttestationListItem with @debug.Debug::{to_repr}

///|
pub extend WireAttestationListItem with ToJson::{to_json}

///|
pub extend WireAttestationListItem with @json.FromJson::{from_json}

///|
pub extend WireAttestListReply with Eq::{equal, not_equal}

///|
pub extend WireAttestListReply with @debug.Debug::{to_repr}

///|
pub extend WireAttestListReply with ToJson::{to_json}

///|
pub extend WireAttestListReply with @json.FromJson::{from_json}

///|
pub extend WireAttestShowRequest with Eq::{equal, not_equal}

///|
pub extend WireAttestShowRequest with @debug.Debug::{to_repr}

///|
pub extend WireAttestShowRequest with ToJson::{to_json}

///|
pub extend WireAttestShowRequest with @json.FromJson::{from_json}

///|
pub extend WireAttestShowReply with Eq::{equal, not_equal}

///|
pub extend WireAttestShowReply with @debug.Debug::{to_repr}

///|
pub extend WireAttestShowReply with ToJson::{to_json}

///|
pub extend WireAttestShowReply with @json.FromJson::{from_json}

///|
pub extend WireAttestVerifyRequest with Eq::{equal, not_equal}

///|
pub extend WireAttestVerifyRequest with @debug.Debug::{to_repr}

///|
pub extend WireAttestVerifyRequest with ToJson::{to_json}

///|
pub extend WireAttestVerifyRequest with @json.FromJson::{from_json}

///|
pub extend WireAttestVerifyReply with Eq::{equal, not_equal}

///|
pub extend WireAttestVerifyReply with @debug.Debug::{to_repr}

///|
pub extend WireAttestVerifyReply with ToJson::{to_json}

///|
pub extend WireAttestVerifyReply with @json.FromJson::{from_json}

///|
pub extend WireAttestRecordRequest with Eq::{equal, not_equal}

///|
pub extend WireAttestRecordRequest with @debug.Debug::{to_repr}

///|
pub extend WireAttestRecordRequest with ToJson::{to_json}

///|
pub extend WireAttestRecordRequest with @json.FromJson::{from_json}

///|
pub extend WireAttestRecordReply with Eq::{equal, not_equal}

///|
pub extend WireAttestRecordReply with @debug.Debug::{to_repr}

///|
pub extend WireAttestRecordReply with ToJson::{to_json}

///|
pub extend WireAttestRecordReply with @json.FromJson::{from_json}

///|
pub extend WireAttestRevokeRequest with Eq::{equal, not_equal}

///|
pub extend WireAttestRevokeRequest with @debug.Debug::{to_repr}

///|
pub extend WireAttestRevokeRequest with ToJson::{to_json}

///|
pub extend WireAttestRevokeRequest with @json.FromJson::{from_json}

///|
pub extend WireAttestPublishAction with Eq::{equal, not_equal}

///|
pub extend WireAttestPublishAction with @debug.Debug::{to_repr}

///|
pub extend WireAttestPublishAction with ToJson::{to_json}

///|
pub extend WireAttestPublishAction with @json.FromJson::{from_json}

///|
pub extend WireAttestPublishRequest with Eq::{equal, not_equal}

///|
pub extend WireAttestPublishRequest with @debug.Debug::{to_repr}

///|
pub extend WireAttestPublishRequest with ToJson::{to_json}

///|
pub extend WireAttestPublishRequest with @json.FromJson::{from_json}

///|
pub extend WireAttestPublishExclusion with Eq::{equal, not_equal}

///|
pub extend WireAttestPublishExclusion with @debug.Debug::{to_repr}

///|
pub extend WireAttestPublishExclusion with ToJson::{to_json}

///|
pub extend WireAttestPublishExclusion with @json.FromJson::{from_json}

///|
pub extend WireAttestPublishReply with Eq::{equal, not_equal}

///|
pub extend WireAttestPublishReply with @debug.Debug::{to_repr}

///|
pub extend WireAttestPublishReply with ToJson::{to_json}

///|
pub extend WireAttestPublishReply with @json.FromJson::{from_json}
