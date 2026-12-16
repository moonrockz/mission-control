// Wire DTOs and RPC commands for out-of-band Feature Flags and progressive
// enablement (`flags/ledger`, Wave 4, `FLAG-1`, `FLAG-2`, `SEC-1`).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` / `"ConstructorName"`, with no `"kind"` or
// `"type"` discriminator field.

///|
/// Target build/runtime platform for scoped feature flag rules (`FLAG-1`).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireTargetPlatform {
  LinuxX64
  LinuxArm64
  DarwinArm64
  DarwinX64
  WindowsX64
  WindowsArm64
}

///|
pub fn WireTargetPlatform::label(self : WireTargetPlatform) -> String {
  match self {
    LinuxX64 => "LinuxX64"
    LinuxArm64 => "LinuxArm64"
    DarwinArm64 => "DarwinArm64"
    DarwinX64 => "DarwinX64"
    WindowsX64 => "WindowsX64"
    WindowsArm64 => "WindowsArm64"
  }
}

///|
pub impl ToJson for WireTargetPlatform with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireTargetPlatform with fn from_json(json, path) {
  let tag : String = @json.from_json(json, path~)
  match tag {
    "LinuxX64" | "linux-x64" => LinuxX64
    "LinuxArm64" | "linux-arm64" => LinuxArm64
    "DarwinArm64" | "darwin-arm64" => DarwinArm64
    "DarwinX64" | "darwin-x64" => DarwinX64
    "WindowsX64" | "windows-x64" => WindowsX64
    "WindowsArm64" | "windows-arm64" => WindowsArm64
    _ => raise path.error("unknown WireTargetPlatform '\{tag}'")
  }
}

///|
/// Feature flag evaluation rule stored in `flags/ledger` (`FLAG-1`).
#derive(Eq, Debug)
pub(all) enum WireFlagRule {
  Disabled(reason~ : WireAttestationText)
  EnabledForAll
  Scoped(
    channels~ : ReadOnlyArray[@contracts.Channel],
    platforms~ : ReadOnlyArray[WireTargetPlatform]?,
    min_version~ : @contracts.Version?,
    require_verified_release~ : Bool,
  )
}

///|
pub impl ToJson for WireFlagRule with fn to_json(self) {
  match self {
    Disabled(reason~) =>
      Json::object({ "Disabled": Json::object({ "reason": reason.to_json() }) })
    EnabledForAll => Json::string("EnabledForAll")
    Scoped(channels~, platforms~, min_version~, require_verified_release~) => {
      let inner : Map[String, Json] = Map([
        (
          "channels",
          Json::array(channels.iter().map(c => c.to_json()).collect()),
        ),
        ("require_verified_release", Json::boolean(require_verified_release)),
      ])
      if platforms is Some(ps) {
        inner["platforms"] = Json::array(
          ps.iter().map(p => p.to_json()).collect(),
        )
      }
      if min_version is Some(v) {
        inner["min_version"] = v.to_json()
      }
      Json::object({ "Scoped": Json::object(inner) })
    }
  }
}

///|
pub impl @json.FromJson for WireFlagRule with fn from_json(json, path) {
  match json {
    String("EnabledForAll") => EnabledForAll
    String(other) => raise path.error("unknown WireFlagRule '\{other}'")
    Object(obj) => {
      if obj.length() != 1 {
        raise path.error(
          "WireFlagRule must be a single-key constructor wrapper object",
        )
      }
      for k, v in obj {
        let sub = path.add_key(k)
        return match k {
          "Disabled" => Disabled(reason=required_field(v, sub, "reason"))
          "Scoped" => {
            let channels : Array[@contracts.Channel] = required_field(
              v, sub, "channels",
            )
            let platforms : Array[WireTargetPlatform]? = optional_field(
              v, sub, "platforms",
            )
            Scoped(
              channels=ReadOnlyArray::from_array(channels),
              platforms=platforms.map(a => ReadOnlyArray::from_array(a)),
              min_version=optional_field(v, sub, "min_version"),
              require_verified_release=required_field(
                v, sub, "require_verified_release",
              ),
            )
          }
          _ => raise path.error("unknown WireFlagRule variant '\{k}'")
        }
      }
      raise path.error("empty WireFlagRule")
    }
    _ => raise path.error("expected string or object for WireFlagRule")
  }
}

///|
fn write_canonical_flag_json(buf : StringBuilder, value : Json) -> Unit {
  match value {
    Null => buf.write_string("null")
    True => buf.write_string("true")
    False => buf.write_string("false")
    Number(_) | String(_) => buf.write_string(value.stringify())
    Array(items) => {
      buf.write_char('[')
      for i, item in items {
        if i > 0 {
          buf.write_char(',')
        }
        write_canonical_flag_json(buf, item)
      }
      buf.write_char(']')
    }
    Object(map) => {
      let keys = map.keys().collect()
      keys.sort()
      buf.write_char('{')
      for i, k in keys {
        if i > 0 {
          buf.write_char(',')
        }
        buf.write_string(Json::string(k).stringify())
        buf.write_char(':')
        match map.get(k) {
          Some(v) => write_canonical_flag_json(buf, v)
          None => buf.write_string("null")
        }
      }
      buf.write_char('}')
    }
  }
}

///|
/// Computes the deterministic SHA-256 commitment binding a `FeatureFlag`
/// attestation to the exact `(key, rule)` payload (`mc-flag-rule-v1`).
pub fn wire_flag_rule_digest(
  key : WireFlagKey,
  rule : WireFlagRule,
) -> WireSha256Digest {
  let payload = Json::object({ "key": key.to_json(), "rule": rule.to_json() })
  let buf = StringBuilder()
  buf.write_string("mc-flag-rule-v1\n")
  write_canonical_flag_json(buf, payload)
  let hex = @crypto.bytes_to_hex_string(
    @crypto.sha256(@utf8.encode(buf.to_string())),
  )
  WireSha256Digest("sha256:" + hex) catch {
    _ => abort("sha256 hex digest is always valid")
  }
}

///|
/// Append-only event stored in `flags/ledger` on `__mission-control__`.
#derive(Eq, Debug)
pub(all) enum WireFlagLedgerEvent {
  FlagRuleUpdated(
    key~ : WireFlagKey,
    rule~ : WireFlagRule,
    attestation_id~ : WireAttestationId?,
    updated_at_ms~ : UnixMillis,
  )
}

///|
pub impl ToJson for WireFlagLedgerEvent with fn to_json(self) {
  match self {
    FlagRuleUpdated(key~, rule~, attestation_id~, updated_at_ms~) => {
      let inner : Map[String, Json] = Map([
        ("key", key.to_json()),
        ("rule", rule.to_json()),
        ("updated_at_ms", updated_at_ms.to_json()),
      ])
      if attestation_id is Some(att) {
        inner["attestation_id"] = att.to_json()
      }
      Json::object({ "FlagRuleUpdated": Json::object(inner) })
    }
  }
}

///|
pub impl @json.FromJson for WireFlagLedgerEvent with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for WireFlagLedgerEvent")
  }
  if obj.length() != 1 {
    raise path.error(
      "WireFlagLedgerEvent must be a single-key constructor wrapper object",
    )
  }
  for k, v in obj {
    let sub = path.add_key(k)
    return match k {
      "FlagRuleUpdated" =>
        FlagRuleUpdated(
          key=required_field(v, sub, "key"),
          rule=required_field(v, sub, "rule"),
          attestation_id=optional_field(v, sub, "attestation_id"),
          updated_at_ms=required_field(v, sub, "updated_at_ms"),
        )
      _ => raise path.error("unknown WireFlagLedgerEvent variant '\{k}'")
    }
  }
  raise path.error("empty WireFlagLedgerEvent")
}

///|
/// One verified feature flag entry.
#derive(Eq, Debug)
pub(all) struct WireFeatureFlagEntry {
  key : WireFlagKey
  rule : WireFlagRule
  attestation_id : WireAttestationId?
  updated_at_ms : UnixMillis
}

///|
pub impl ToJson for WireFeatureFlagEntry with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("key", self.key.to_json()),
    ("rule", self.rule.to_json()),
    ("updated_at_ms", self.updated_at_ms.to_json()),
  ])
  if self.attestation_id is Some(att) {
    obj["attestation_id"] = att.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireFeatureFlagEntry with fn from_json(json, path) {
  {
    key: required_field(json, path, "key"),
    rule: required_field(json, path, "rule"),
    attestation_id: optional_field(json, path, "attestation_id"),
    updated_at_ms: required_field(json, path, "updated_at_ms"),
  }
}

///|
/// Evaluation outcome of a feature flag for a concrete runtime context.
#derive(Eq, Debug)
pub(all) enum WireFlagEvaluation {
  Enabled(
    key~ : WireFlagKey,
    effective_channel~ : @contracts.Channel,
    effective_grade~ : @contracts.ChannelGrade,
    source~ : String,
  )
  Disabled(
    key~ : WireFlagKey,
    effective_channel~ : @contracts.Channel,
    effective_grade~ : @contracts.ChannelGrade,
    reason~ : String,
    source~ : String,
  )
}

///|
pub impl ToJson for WireFlagEvaluation with fn to_json(self) {
  match self {
    Enabled(key~, effective_channel~, effective_grade~, source~) =>
      Json::object({
        "Enabled": Json::object({
          "effective_channel": effective_channel.to_json(),
          "effective_grade": effective_grade.to_json(),
          "key": key.to_json(),
          "source": Json::string(source),
        }),
      })
    Disabled(key~, effective_channel~, effective_grade~, reason~, source~) =>
      Json::object({
        "Disabled": Json::object({
          "effective_channel": effective_channel.to_json(),
          "effective_grade": effective_grade.to_json(),
          "key": key.to_json(),
          "reason": Json::string(reason),
          "source": Json::string(source),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireFlagEvaluation with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for WireFlagEvaluation")
  }
  if obj.length() != 1 {
    raise path.error(
      "WireFlagEvaluation must be a single-key constructor wrapper object",
    )
  }
  for k, v in obj {
    let sub = path.add_key(k)
    return match k {
      "Enabled" =>
        Enabled(
          key=required_field(v, sub, "key"),
          effective_channel=required_field(v, sub, "effective_channel"),
          effective_grade=required_field(v, sub, "effective_grade"),
          source=required_field(v, sub, "source"),
        )
      "Disabled" =>
        Disabled(
          key=required_field(v, sub, "key"),
          effective_channel=required_field(v, sub, "effective_channel"),
          effective_grade=required_field(v, sub, "effective_grade"),
          reason=required_field(v, sub, "reason"),
          source=required_field(v, sub, "source"),
        )
      _ => raise path.error("unknown WireFlagEvaluation variant '\{k}'")
    }
  }
  raise path.error("empty WireFlagEvaluation")
}

///|
/// Request for `flag_list` (`ReadOnly` / `ExternalOnly`).
#derive(Eq, Debug)
pub(all) struct WireFlagListRequest {
  project : ProjectId
}

///|
pub impl ToJson for WireFlagListRequest with fn to_json(self) {
  Json::object({ "project": self.project.to_json() })
}

///|
pub impl @json.FromJson for WireFlagListRequest with fn from_json(json, path) {
  { project: required_field(json, path, "project"), }
}

///|
/// Reply for `flag_list`.
#derive(Eq, Debug)
pub(all) struct WireFlagListReply {
  project : ProjectId
  flags : ReadOnlyArray[WireFeatureFlagEntry]
  warnings : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireFlagListReply with fn to_json(self) {
  Json::object({
    "flags": Json::array(self.flags.iter().map(f => f.to_json()).collect()),
    "project": self.project.to_json(),
    "warnings": Json::array(self.warnings.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for WireFlagListReply with fn from_json(json, path) {
  let flags : Array[WireFeatureFlagEntry] = required_field(json, path, "flags")
  let warnings : Array[String] = required_field(json, path, "warnings")
  {
    project: required_field(json, path, "project"),
    flags: ReadOnlyArray::from_array(flags),
    warnings: ReadOnlyArray::from_array(warnings),
  }
}

///|
/// Request for `flag_show` (`ReadOnly` / `ExternalOnly`).
#derive(Eq, Debug)
pub(all) struct WireFlagShowRequest {
  project : ProjectId
  key : WireFlagKey
}

///|
pub impl ToJson for WireFlagShowRequest with fn to_json(self) {
  Json::object({ "key": self.key.to_json(), "project": self.project.to_json() })
}

///|
pub impl @json.FromJson for WireFlagShowRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    key: required_field(json, path, "key"),
  }
}

///|
/// Reply for `flag_show`, `flag_set`, `flag_enable`, and `flag_disable`.
#derive(Eq, Debug)
pub(all) struct WireFlagShowReply {
  project : ProjectId
  entry : WireFeatureFlagEntry
}

///|
pub impl ToJson for WireFlagShowReply with fn to_json(self) {
  Json::object({
    "entry": self.entry.to_json(),
    "project": self.project.to_json(),
  })
}

///|
pub impl @json.FromJson for WireFlagShowReply with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    entry: required_field(json, path, "entry"),
  }
}

///|
/// Request for `flag_evaluate` (`ReadOnly` / `ExternalOnly`).
#derive(Eq, Debug)
pub(all) struct WireFlagEvaluateRequest {
  project : ProjectId
  key : WireFlagKey
  platform : WireTargetPlatform
  version : @contracts.Version?
  allow_local_overrides : Bool?
}

///|
pub impl ToJson for WireFlagEvaluateRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("key", self.key.to_json()),
    ("platform", self.platform.to_json()),
    ("project", self.project.to_json()),
  ])
  if self.version is Some(v) {
    obj["version"] = v.to_json()
  }
  if self.allow_local_overrides is Some(a) {
    obj["allow_local_overrides"] = Json::boolean(a)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireFlagEvaluateRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    key: required_field(json, path, "key"),
    platform: required_field(json, path, "platform"),
    version: optional_field(json, path, "version"),
    allow_local_overrides: optional_field(json, path, "allow_local_overrides"),
  }
}

///|
/// Reply for `flag_evaluate`.
#derive(Eq, Debug)
pub(all) struct WireFlagEvaluateReply {
  project : ProjectId
  evaluation : WireFlagEvaluation
  warnings : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireFlagEvaluateReply with fn to_json(self) {
  Json::object({
    "evaluation": self.evaluation.to_json(),
    "project": self.project.to_json(),
    "warnings": Json::array(self.warnings.iter().map(Json::string).collect()),
  })
}

///|
pub impl @json.FromJson for WireFlagEvaluateReply with fn from_json(json, path) {
  let warnings : Array[String] = required_field(json, path, "warnings")
  {
    project: required_field(json, path, "project"),
    evaluation: required_field(json, path, "evaluation"),
    warnings: ReadOnlyArray::from_array(warnings),
  }
}

///|
/// Request for `flag_set` (`AdminOrControl` / `InternalRpcOnly`).
#derive(Eq, Debug)
pub(all) struct WireFlagSetRequest {
  project : ProjectId
  key : WireFlagKey
  rule : WireFlagRule
  attestation_id : WireAttestationId?
}

///|
pub impl ToJson for WireFlagSetRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("key", self.key.to_json()),
    ("project", self.project.to_json()),
    ("rule", self.rule.to_json()),
  ])
  if self.attestation_id is Some(att) {
    obj["attestation_id"] = att.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireFlagSetRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    key: required_field(json, path, "key"),
    rule: required_field(json, path, "rule"),
    attestation_id: optional_field(json, path, "attestation_id"),
  }
}

///|
/// Request for `flag_enable` (`AdminOrControl` / `InternalRpcOnly`).
#derive(Eq, Debug)
pub(all) struct WireFlagEnableRequest {
  project : ProjectId
  key : WireFlagKey
  channels : ReadOnlyArray[@contracts.Channel]
  platforms : ReadOnlyArray[WireTargetPlatform]?
  min_version : @contracts.Version?
  require_verified_release : Bool
  attestation_id : WireAttestationId?
}

///|
pub impl ToJson for WireFlagEnableRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    (
      "channels",
      Json::array(self.channels.iter().map(c => c.to_json()).collect()),
    ),
    ("key", self.key.to_json()),
    ("project", self.project.to_json()),
    ("require_verified_release", Json::boolean(self.require_verified_release)),
  ])
  if self.platforms is Some(ps) {
    obj["platforms"] = Json::array(ps.iter().map(p => p.to_json()).collect())
  }
  if self.min_version is Some(v) {
    obj["min_version"] = v.to_json()
  }
  if self.attestation_id is Some(att) {
    obj["attestation_id"] = att.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireFlagEnableRequest with fn from_json(json, path) {
  let channels : Array[@contracts.Channel] = required_field(
    json, path, "channels",
  )
  let platforms : Array[WireTargetPlatform]? = optional_field(
    json, path, "platforms",
  )
  {
    project: required_field(json, path, "project"),
    key: required_field(json, path, "key"),
    channels: ReadOnlyArray::from_array(channels),
    platforms: platforms.map(a => ReadOnlyArray::from_array(a)),
    min_version: optional_field(json, path, "min_version"),
    require_verified_release: optional_field(
      json, path, "require_verified_release",
    ).unwrap_or(true),
    attestation_id: optional_field(json, path, "attestation_id"),
  }
}

///|
/// Request for `flag_disable` kill switch (`AdminOrControl` / `InternalRpcOnly`).
#derive(Eq, Debug)
pub(all) struct WireFlagDisableRequest {
  project : ProjectId
  key : WireFlagKey
  reason : WireAttestationText
  attestation_id : WireAttestationId?
}

///|
pub impl ToJson for WireFlagDisableRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("key", self.key.to_json()),
    ("project", self.project.to_json()),
    ("reason", self.reason.to_json()),
  ])
  if self.attestation_id is Some(att) {
    obj["attestation_id"] = att.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireFlagDisableRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    key: required_field(json, path, "key"),
    reason: required_field(json, path, "reason"),
    attestation_id: optional_field(json, path, "attestation_id"),
  }
}

///|
/// Publication sub-action for `flag_publish` (`AdminOrControl` / `InternalRpcOnly`).
#derive(Eq, Debug)
pub(all) enum WireFlagPublishAction {
  Preview
  Confirm(selection_digest~ : WireSha256Digest)
  Sync(attempts~ : Int32?)
  Status
}

///|
pub impl ToJson for WireFlagPublishAction with fn to_json(self) {
  match self {
    Preview => Json::string("Preview")
    Confirm(selection_digest~) =>
      Json::object({
        "Confirm": Json::object({
          "selection_digest": selection_digest.to_json(),
        }),
      })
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
pub impl @json.FromJson for WireFlagPublishAction with fn from_json(json, path) {
  match json {
    String("Preview") => Preview
    String("Status") => Status
    String(other) =>
      raise path.error("unknown WireFlagPublishAction '\{other}'")
    Object(obj) => {
      if obj.length() != 1 {
        raise path.error(
          "WireFlagPublishAction must be a single-key constructor wrapper object",
        )
      }
      for k, v in obj {
        let sub = path.add_key(k)
        return match k {
          "Confirm" =>
            Confirm(selection_digest=required_field(v, sub, "selection_digest"))
          "Sync" => Sync(attempts=optional_field(v, sub, "attempts"))
          _ => raise path.error("unknown WireFlagPublishAction variant '\{k}'")
        }
      }
      raise path.error("empty WireFlagPublishAction")
    }
    _ => raise path.error("expected string or object for WireFlagPublishAction")
  }
}

///|
/// Request for `flag_publish` (`AdminOrControl` / `InternalRpcOnly`).
#derive(Eq, Debug)
pub(all) struct WireFlagPublishRequest {
  project : ProjectId
  action : WireFlagPublishAction
}

///|
pub impl ToJson for WireFlagPublishRequest with fn to_json(self) {
  Json::object({
    "action": self.action.to_json(),
    "project": self.project.to_json(),
  })
}

///|
pub impl @json.FromJson for WireFlagPublishRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    action: required_field(json, path, "action"),
  }
}

///|
/// Reply for `flag_publish`.
#derive(Eq, Debug)
pub(all) struct WireFlagPublishReply {
  project : ProjectId
  action : String
  branch : String
  eligible_keys : ReadOnlyArray[WireFlagKey]
  selection_digest : WireSha256Digest?
  published_count : Int32
  pending_batches : Int32
  outcome : String
}

///|
pub impl ToJson for WireFlagPublishReply with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("action", Json::string(self.action)),
    ("branch", Json::string(self.branch)),
    (
      "eligible_keys",
      Json::array(self.eligible_keys.iter().map(k => k.to_json()).collect()),
    ),
    ("outcome", Json::string(self.outcome)),
    ("pending_batches", @json.to_json(self.pending_batches)),
    ("project", self.project.to_json()),
    ("published_count", @json.to_json(self.published_count)),
  ])
  if self.selection_digest is Some(d) {
    obj["selection_digest"] = d.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireFlagPublishReply with fn from_json(json, path) {
  let keys : Array[WireFlagKey] = required_field(json, path, "eligible_keys")
  {
    project: required_field(json, path, "project"),
    action: required_field(json, path, "action"),
    branch: required_field(json, path, "branch"),
    eligible_keys: ReadOnlyArray::from_array(keys),
    selection_digest: optional_field(json, path, "selection_digest"),
    published_count: required_field(json, path, "published_count"),
    pending_batches: required_field(json, path, "pending_batches"),
    outcome: required_field(json, path, "outcome"),
  }
}

///|
/// List out-of-band feature flags (`ReadOnly` / `ExternalOnly`).
pub let flag_list : @proton_contract.Command[
  WireFlagListRequest,
  WireFlagListReply,
] = @proton_contract.command("flag_list")

///|
/// Show one feature flag (`ReadOnly` / `ExternalOnly`).
pub let flag_show : @proton_contract.Command[
  WireFlagShowRequest,
  WireFlagShowReply,
] = @proton_contract.command("flag_show")

///|
/// Evaluate one feature flag for a runtime platform and version (`ReadOnly` / `ExternalOnly`).
pub let flag_evaluate : @proton_contract.Command[
  WireFlagEvaluateRequest,
  WireFlagEvaluateReply,
] = @proton_contract.command("flag_evaluate")

///|
/// Set a scoped feature flag rule (`AdminOrControl` / `InternalRpcOnly`).
pub let flag_set : @proton_contract.Command[
  WireFlagSetRequest,
  WireFlagShowReply,
] = @proton_contract.command("flag_set")

///|
/// Enable a feature flag for specified channels (`AdminOrControl` / `InternalRpcOnly`).
pub let flag_enable : @proton_contract.Command[
  WireFlagEnableRequest,
  WireFlagShowReply,
] = @proton_contract.command("flag_enable")

///|
/// Disable a feature flag immediately via kill switch (`AdminOrControl` / `InternalRpcOnly`).
pub let flag_disable : @proton_contract.Command[
  WireFlagDisableRequest,
  WireFlagShowReply,
] = @proton_contract.command("flag_disable")

///|
/// Preview, confirm, sync, or inspect `flags/ledger` publication (`AdminOrControl` / `InternalRpcOnly`).
pub let flag_publish : @proton_contract.Command[
  WireFlagPublishRequest,
  WireFlagPublishReply,
] = @proton_contract.command("flag_publish")

///|
pub extend WireTargetPlatform with Eq::{equal, not_equal}

///|
pub extend WireTargetPlatform with Compare::{
  compare,
  op_lt,
  op_le,
  op_gt,
  op_ge,
}

///|
pub extend WireTargetPlatform with Hash::{hash, hash_combine}

///|
pub extend WireTargetPlatform with @debug.Debug::{to_repr}

///|
pub extend WireTargetPlatform with ToJson::{to_json}

///|
pub extend WireTargetPlatform with @json.FromJson::{from_json}

///|
pub extend WireFlagRule with Eq::{equal, not_equal}

///|
pub extend WireFlagRule with @debug.Debug::{to_repr}

///|
pub extend WireFlagRule with ToJson::{to_json}

///|
pub extend WireFlagRule with @json.FromJson::{from_json}

///|
pub extend WireFlagLedgerEvent with Eq::{equal, not_equal}

///|
pub extend WireFlagLedgerEvent with @debug.Debug::{to_repr}

///|
pub extend WireFlagLedgerEvent with ToJson::{to_json}

///|
pub extend WireFlagLedgerEvent with @json.FromJson::{from_json}

///|
pub extend WireFeatureFlagEntry with Eq::{equal, not_equal}

///|
pub extend WireFeatureFlagEntry with @debug.Debug::{to_repr}

///|
pub extend WireFeatureFlagEntry with ToJson::{to_json}

///|
pub extend WireFeatureFlagEntry with @json.FromJson::{from_json}

///|
pub extend WireFlagEvaluation with Eq::{equal, not_equal}

///|
pub extend WireFlagEvaluation with @debug.Debug::{to_repr}

///|
pub extend WireFlagEvaluation with ToJson::{to_json}

///|
pub extend WireFlagEvaluation with @json.FromJson::{from_json}

///|
pub extend WireFlagListRequest with Eq::{equal, not_equal}

///|
pub extend WireFlagListRequest with @debug.Debug::{to_repr}

///|
pub extend WireFlagListRequest with ToJson::{to_json}

///|
pub extend WireFlagListRequest with @json.FromJson::{from_json}

///|
pub extend WireFlagListReply with Eq::{equal, not_equal}

///|
pub extend WireFlagListReply with @debug.Debug::{to_repr}

///|
pub extend WireFlagListReply with ToJson::{to_json}

///|
pub extend WireFlagListReply with @json.FromJson::{from_json}

///|
pub extend WireFlagShowRequest with Eq::{equal, not_equal}

///|
pub extend WireFlagShowRequest with @debug.Debug::{to_repr}

///|
pub extend WireFlagShowRequest with ToJson::{to_json}

///|
pub extend WireFlagShowRequest with @json.FromJson::{from_json}

///|
pub extend WireFlagShowReply with Eq::{equal, not_equal}

///|
pub extend WireFlagShowReply with @debug.Debug::{to_repr}

///|
pub extend WireFlagShowReply with ToJson::{to_json}

///|
pub extend WireFlagShowReply with @json.FromJson::{from_json}

///|
pub extend WireFlagEvaluateRequest with Eq::{equal, not_equal}

///|
pub extend WireFlagEvaluateRequest with @debug.Debug::{to_repr}

///|
pub extend WireFlagEvaluateRequest with ToJson::{to_json}

///|
pub extend WireFlagEvaluateRequest with @json.FromJson::{from_json}

///|
pub extend WireFlagEvaluateReply with Eq::{equal, not_equal}

///|
pub extend WireFlagEvaluateReply with @debug.Debug::{to_repr}

///|
pub extend WireFlagEvaluateReply with ToJson::{to_json}

///|
pub extend WireFlagEvaluateReply with @json.FromJson::{from_json}

///|
pub extend WireFlagSetRequest with Eq::{equal, not_equal}

///|
pub extend WireFlagSetRequest with @debug.Debug::{to_repr}

///|
pub extend WireFlagSetRequest with ToJson::{to_json}

///|
pub extend WireFlagSetRequest with @json.FromJson::{from_json}

///|
pub extend WireFlagEnableRequest with Eq::{equal, not_equal}

///|
pub extend WireFlagEnableRequest with @debug.Debug::{to_repr}

///|
pub extend WireFlagEnableRequest with ToJson::{to_json}

///|
pub extend WireFlagEnableRequest with @json.FromJson::{from_json}

///|
pub extend WireFlagDisableRequest with Eq::{equal, not_equal}

///|
pub extend WireFlagDisableRequest with @debug.Debug::{to_repr}

///|
pub extend WireFlagDisableRequest with ToJson::{to_json}

///|
pub extend WireFlagDisableRequest with @json.FromJson::{from_json}

///|
pub extend WireFlagPublishAction with Eq::{equal, not_equal}

///|
pub extend WireFlagPublishAction with @debug.Debug::{to_repr}

///|
pub extend WireFlagPublishAction with ToJson::{to_json}

///|
pub extend WireFlagPublishAction with @json.FromJson::{from_json}

///|
pub extend WireFlagPublishRequest with Eq::{equal, not_equal}

///|
pub extend WireFlagPublishRequest with @debug.Debug::{to_repr}

///|
pub extend WireFlagPublishRequest with ToJson::{to_json}

///|
pub extend WireFlagPublishRequest with @json.FromJson::{from_json}

///|
pub extend WireFlagPublishReply with Eq::{equal, not_equal}

///|
pub extend WireFlagPublishReply with @debug.Debug::{to_repr}

///|
pub extend WireFlagPublishReply with ToJson::{to_json}

///|
pub extend WireFlagPublishReply with @json.FromJson::{from_json}
