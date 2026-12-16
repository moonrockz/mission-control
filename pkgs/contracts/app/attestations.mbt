// Wire DTOs, smart-constructed identifiers, and externally tagged JSON codecs
// for first-class Mission Control Attestations (`ATT-1`, `SEC-1`).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.
//
// Forward compatibility (`P2-3`): unknown `WireAttestationSignature` and
// `WireAttestationScope` variants decode cleanly as `UnrecognizedSignature` and
// `UnrecognizedScope` so older readers never fail an entire `attest/<YYYY>`
// stream while always failing closed on every gate.

///|
/// Current schema version for attestation records (`ATT-1`).
pub let attestation_schema_version : Int32 = 1

///|
/// Domain separation prefix for canonical attestation SHA-256 hashing and SSH
/// signing payloads (`ATT-1`).
pub let attestation_canonical_domain : String = "mc-attest-v1"

///|
/// Fixed OpenSSH `ssh-keygen -Y` namespace for Mission Control attestations.
pub let attestation_ssh_namespace : String = "mission-control-attestation"

///|
/// Raised when constructing an attestation wire identifier or bounded value
/// breaks its domain rules.
#derive(Eq, Debug)
pub(all) suberror AttestationWireError {
  InvalidAttestationId(text~ : String, reason~ : String)
  InvalidActorIdentity(text~ : String, reason~ : String)
  InvalidFlagKey(text~ : String, reason~ : String)
  InvalidScopeToken(field~ : String, text~ : String, reason~ : String)
  InvalidSha256Digest(text~ : String, reason~ : String)
  InvalidAttestationText(field~ : String, text~ : String, reason~ : String)
  InvalidAttestationRationale(text~ : String, reason~ : String)
}

///|
/// Human-readable description of an `AttestationWireError`.
pub fn AttestationWireError::message(self : AttestationWireError) -> String {
  match self {
    InvalidAttestationId(text~, reason~) =>
      "the attestation id \"\{text}\" is invalid: \{reason}"
    InvalidActorIdentity(text~, reason~) =>
      "the actor identity \"\{text}\" is invalid: \{reason}"
    InvalidFlagKey(text~, reason~) =>
      "the feature flag key \"\{text}\" is invalid: \{reason}"
    InvalidScopeToken(field~, text~, reason~) =>
      "the scope \{field} \"\{text}\" is invalid: \{reason}"
    InvalidSha256Digest(text~, reason~) =>
      "the sha256 digest \"\{text}\" is invalid: \{reason}"
    InvalidAttestationText(field~, text~, reason~) =>
      "the \{field} \"\{text}\" is invalid: \{reason}"
    InvalidAttestationRationale(text~, reason~) =>
      "the attestation rationale \"\{text}\" is invalid: \{reason}"
  }
}

///|
fn validate_actor_identity(text : String) -> Result[String, String] {
  let trimmed = text.trim().to_owned()
  if trimmed.length() == 0 {
    return Err("must not be empty")
  }
  if trimmed.length() > 128 {
    return Err("must have at most 128 characters")
  }
  let mut colon_idx : Int32 = -1
  let mut idx : Int32 = 0
  for c in trimmed {
    if c == ':' {
      colon_idx = idx
      break
    }
    idx += 1
  }
  if colon_idx <= 0 {
    return Err("must have format '<provider>:<principal>'")
  }
  let provider = trimmed[:colon_idx].to_owned()
  let principal_raw = trimmed[colon_idx + 1:].to_owned()
  if principal_raw.length() == 0 {
    return Err("principal after ':' must not be empty")
  }
  let mut p_idx = 0
  for c in provider {
    let lower = c >= 'a' && c <= 'z'
    let digit = c >= '0' && c <= '9'
    if p_idx == 0 {
      if !lower {
        return Err("provider must start with a lowercase ASCII letter")
      }
    } else if !(lower || digit || c == '-' || c == '_') {
      return Err(
        "provider may contain only lowercase ASCII letters, digits, '-' and '_'",
      )
    }
    p_idx += 1
  }
  let normalized_principal = principal_raw.to_lower()
  for c in normalized_principal {
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' ||
      c == '.' ||
      c == '@' ||
      c == '/' ||
      c == '+'
    if !ok {
      return Err(
        "principal may contain only ASCII letters, digits, '-', '_', '.', '@', '/', and '+'",
      )
    }
  }
  Ok("\{provider}:\{normalized_principal}")
}

///|
fn validate_flag_key(text : String) -> String? {
  let mut count = 0
  let mut prev : Char = '\u{00}'
  for c in text {
    let lower = c >= 'a' && c <= 'z'
    let digit = c >= '0' && c <= '9'
    if count == 0 {
      if !lower {
        return Some("must start with a lowercase ASCII letter")
      }
    } else if !(lower || digit || c == '.' || c == '-') {
      return Some(
        "may contain only lowercase ASCII letters, digits, '.' and '-'",
      )
    } else if c == '.' && prev == '.' {
      return Some("must not contain consecutive '.' characters")
    }
    prev = c
    count += 1
  }
  if count == 0 {
    return Some("must not be empty")
  }
  if count > 64 {
    return Some("must have at most 64 characters")
  }
  if prev == '.' || prev == '-' {
    return Some("must not end with '.' or '-'")
  }
  None
}

///|
fn validate_scope_token(text : String) -> String? {
  let mut count = 0
  for c in text {
    let lower = c >= 'a' && c <= 'z'
    let digit = c >= '0' && c <= '9'
    if count == 0 {
      if !lower {
        return Some("must start with a lowercase ASCII letter")
      }
    } else if !(lower || digit || c == '-' || c == '_') {
      return Some(
        "may contain only lowercase ASCII letters, digits, '-' and '_'",
      )
    }
    count += 1
  }
  if count == 0 {
    return Some("must not be empty")
  }
  if count > 64 {
    return Some("must have at most 64 characters")
  }
  None
}

///|
fn validate_non_empty_text(text : String, max_utf8_bytes : Int32) -> String? {
  if text.trim().length() == 0 {
    return Some("must not be empty or whitespace")
  }
  let utf8_len = @utf8.encode(text).length()
  if utf8_len > max_utf8_bytes {
    return Some("must be at most \{max_utf8_bytes} UTF-8 bytes")
  }
  None
}

///|
/// Stable identifier of one attestation record (`1..96` ASCII `[A-Za-z0-9_.:-]`,
/// starting with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct WireAttestationId {
  text : String
}

///|
/// Parses a `WireAttestationId`.
pub fn WireAttestationId::WireAttestationId(
  text : String,
) -> WireAttestationId raise AttestationWireError {
  if validate_ledger_fact_id(text, 96) is Some(reason) {
    raise InvalidAttestationId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireAttestationId::to_string(self : WireAttestationId) -> String {
  self.text
}

///|
pub impl Show for WireAttestationId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireAttestationId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireAttestationId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireAttestationId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireAttestationId::WireAttestationId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Lowercase-normalized actor identity (`<provider>:<lowercase-principal>`, e.g.
/// `github:damian`) ensuring deterministic SSH principal matching (`P3-3`).
#derive(Eq, Hash, Debug)
struct WireActorIdentity {
  text : String
}

///|
/// Parses and normalizes a `WireActorIdentity`.
pub fn WireActorIdentity::WireActorIdentity(
  text : String,
) -> WireActorIdentity raise AttestationWireError {
  match validate_actor_identity(text) {
    Ok(normalized) => { text: normalized, }
    Err(reason) => raise InvalidActorIdentity(text~, reason~)
  }
}

///|
pub fn WireActorIdentity::to_string(self : WireActorIdentity) -> String {
  self.text
}

///|
pub impl Show for WireActorIdentity with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireActorIdentity with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireActorIdentity with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireActorIdentity with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireActorIdentity::WireActorIdentity(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Strict lowercase feature flag key (`[a-z][a-z0-9.-]*`, `1..64` chars, no
/// consecutive dots, no trailing `.` or `-`).
#derive(Eq, Hash, Debug)
struct WireFlagKey {
  text : String
}

///|
/// Parses a `WireFlagKey`.
pub fn WireFlagKey::WireFlagKey(
  text : String,
) -> WireFlagKey raise AttestationWireError {
  if validate_flag_key(text) is Some(reason) {
    raise InvalidFlagKey(text~, reason~)
  }
  { text, }
}

///|
pub fn WireFlagKey::to_string(self : WireFlagKey) -> String {
  self.text
}

///|
pub impl Show for WireFlagKey with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireFlagKey with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireFlagKey with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireFlagKey with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireFlagKey::WireFlagKey(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Lowercase custom scope namespace (`[a-z][a-z0-9_-]*`, `1..64` chars).
#derive(Eq, Hash, Debug)
struct WireScopeNamespace {
  text : String
}

///|
pub fn WireScopeNamespace::WireScopeNamespace(
  text : String,
) -> WireScopeNamespace raise AttestationWireError {
  if validate_scope_token(text) is Some(reason) {
    raise InvalidScopeToken(field="namespace", text~, reason~)
  }
  { text, }
}

///|
pub fn WireScopeNamespace::to_string(self : WireScopeNamespace) -> String {
  self.text
}

///|
pub impl Show for WireScopeNamespace with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireScopeNamespace with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireScopeNamespace with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireScopeNamespace with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireScopeNamespace::WireScopeNamespace(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Lowercase custom scope name (`[a-z][a-z0-9_-]*`, `1..64` chars).
#derive(Eq, Hash, Debug)
struct WireScopeName {
  text : String
}

///|
pub fn WireScopeName::WireScopeName(
  text : String,
) -> WireScopeName raise AttestationWireError {
  if validate_scope_token(text) is Some(reason) {
    raise InvalidScopeToken(field="name", text~, reason~)
  }
  { text, }
}

///|
pub fn WireScopeName::to_string(self : WireScopeName) -> String {
  self.text
}

///|
pub impl Show for WireScopeName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireScopeName with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireScopeName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireScopeName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireScopeName::WireScopeName(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Prefixed SHA-256 digest (`sha256:<64 lowercase hex>`).
#derive(Eq, Hash, Debug)
struct WireSha256Digest {
  text : String
}

///|
pub fn WireSha256Digest::WireSha256Digest(
  text : String,
) -> WireSha256Digest raise AttestationWireError {
  if validate_sha256_prefixed_digest(text) is Some(reason) {
    raise InvalidSha256Digest(text~, reason~)
  }
  { text, }
}

///|
pub fn WireSha256Digest::to_string(self : WireSha256Digest) -> String {
  self.text
}

///|
pub impl Show for WireSha256Digest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireSha256Digest with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireSha256Digest with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireSha256Digest with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireSha256Digest::WireSha256Digest(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Non-empty bounded UTF-8 text used in attestation metadata and signatures.
#derive(Eq, Hash, Debug)
struct WireAttestationText {
  text : String
}

///|
pub fn WireAttestationText::WireAttestationText(
  text : String,
  field~ : String = "text",
  max_utf8_bytes~ : Int32 = 16384,
) -> WireAttestationText raise AttestationWireError {
  if validate_non_empty_text(text, max_utf8_bytes) is Some(reason) {
    raise InvalidAttestationText(field~, text~, reason~)
  }
  { text, }
}

///|
pub fn WireAttestationText::to_string(self : WireAttestationText) -> String {
  self.text
}

///|
pub impl Show for WireAttestationText with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireAttestationText with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireAttestationText with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireAttestationText with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireAttestationText::WireAttestationText(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Non-empty bounded attestation rationale (`1..2048` UTF-8 bytes, `ATT-1`).
#derive(Eq, Hash, Debug)
struct WireAttestationRationale {
  text : String
}

///|
pub fn WireAttestationRationale::WireAttestationRationale(
  text : String,
) -> WireAttestationRationale raise AttestationWireError {
  if validate_non_empty_text(text, 2048) is Some(reason) {
    raise InvalidAttestationRationale(text~, reason~)
  }
  { text, }
}

///|
pub fn WireAttestationRationale::to_string(
  self : WireAttestationRationale,
) -> String {
  self.text
}

///|
pub impl Show for WireAttestationRationale with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireAttestationRationale with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireAttestationRationale with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireAttestationRationale with fn from_json(
  json,
  path,
) {
  let text : String = @json.from_json(json, path~)
  WireAttestationRationale::WireAttestationRationale(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Authority role claimed by the attesting actor (`ATT-1`).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireAuthorityRole {
  RepoAdmin
  ReleaseManager
  CiVerifier
  SecurityOfficer
}

///|
pub impl ToJson for WireAuthorityRole with fn to_json(self) {
  match self {
    RepoAdmin => Json::string("RepoAdmin")
    ReleaseManager => Json::string("ReleaseManager")
    CiVerifier => Json::string("CiVerifier")
    SecurityOfficer => Json::string("SecurityOfficer")
  }
}

///|
pub impl @json.FromJson for WireAuthorityRole with fn from_json(json, path) {
  let tag : String = @json.from_json(json, path~)
  match tag {
    "RepoAdmin" => RepoAdmin
    "ReleaseManager" => ReleaseManager
    "CiVerifier" => CiVerifier
    "SecurityOfficer" => SecurityOfficer
    _ => raise path.error("unknown WireAuthorityRole '\{tag}'")
  }
}

///|
/// Target smoke-verification platform (`ATT-1`).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireSmokePlatform {
  Macos
  Windows
  Linux
  LinuxArm64
  DarwinX64
  WindowsArm64
}

///|
pub impl ToJson for WireSmokePlatform with fn to_json(self) {
  match self {
    Macos => Json::string("Macos")
    Windows => Json::string("Windows")
    Linux => Json::string("Linux")
    LinuxArm64 => Json::string("LinuxArm64")
    DarwinX64 => Json::string("DarwinX64")
    WindowsArm64 => Json::string("WindowsArm64")
  }
}

///|
pub impl @json.FromJson for WireSmokePlatform with fn from_json(json, path) {
  let tag : String = @json.from_json(json, path~)
  match tag {
    "Macos" => Macos
    "Windows" => Windows
    "Linux" => Linux
    "LinuxArm64" => LinuxArm64
    "DarwinX64" => DarwinX64
    "WindowsArm64" => WindowsArm64
    _ => raise path.error("unknown WireSmokePlatform '\{tag}'")
  }
}

///|
/// Built-in gate kind referenced by an attestation (`ATT-1`).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WireGateKind {
  Browser
  Release
  MooncakesPublish
}

///|
pub impl ToJson for WireGateKind with fn to_json(self) {
  match self {
    Browser => Json::string("Browser")
    Release => Json::string("Release")
    MooncakesPublish => Json::string("MooncakesPublish")
  }
}

///|
pub impl @json.FromJson for WireGateKind with fn from_json(json, path) {
  let tag : String = @json.from_json(json, path~)
  match tag {
    "Browser" => Browser
    "Release" => Release
    "MooncakesPublish" => MooncakesPublish
    _ => raise path.error("unknown WireGateKind '\{tag}'")
  }
}

///|
/// Policy era under which the attestation was issued (`ATT-1`).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum WirePolicyContext {
  Pre1_0
  Production
}

///|
pub impl ToJson for WirePolicyContext with fn to_json(self) {
  match self {
    Pre1_0 => Json::string("Pre1_0")
    Production => Json::string("Production")
  }
}

///|
pub impl @json.FromJson for WirePolicyContext with fn from_json(json, path) {
  let tag : String = @json.from_json(json, path~)
  match tag {
    "Pre1_0" => Pre1_0
    "Production" => Production
    _ => raise path.error("unknown WirePolicyContext '\{tag}'")
  }
}

///|
/// Commit-, release-, or artifact-bound target of an attestation (`ATT-1`, `SEC-2`).
#derive(Eq, Debug)
pub(all) enum WireAttestationTarget {
  Commit(commit_sha~ : WireGitCommitId, version~ : @contracts.Version?)
  Release(
    version~ : @contracts.Version,
    commit_sha~ : WireGitCommitId,
    artifact_digest~ : WireSha256Digest,
  )
  Artifact(
    artifact_name~ : WireAttestationText,
    artifact_digest~ : WireSha256Digest,
    commit_sha~ : WireGitCommitId?,
  )
}

///|
pub impl ToJson for WireAttestationTarget with fn to_json(self) {
  match self {
    Commit(commit_sha~, version~) => {
      let inner : Map[String, Json] = Map([("commit_sha", commit_sha.to_json())])
      if version is Some(v) {
        inner["version"] = v.to_json()
      }
      Json::object({ "Commit": Json::object(inner) })
    }
    Release(version~, commit_sha~, artifact_digest~) =>
      Json::object({
        "Release": Json::object({
          "artifact_digest": artifact_digest.to_json(),
          "commit_sha": commit_sha.to_json(),
          "version": version.to_json(),
        }),
      })
    Artifact(artifact_name~, artifact_digest~, commit_sha~) => {
      let inner : Map[String, Json] = Map([
        ("artifact_digest", artifact_digest.to_json()),
        ("artifact_name", artifact_name.to_json()),
      ])
      if commit_sha is Some(sha) {
        inner["commit_sha"] = sha.to_json()
      }
      Json::object({ "Artifact": Json::object(inner) })
    }
  }
}

///|
pub impl @json.FromJson for WireAttestationTarget with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected object for WireAttestationTarget")
  }
  if obj.length() != 1 {
    raise path.error(
      "WireAttestationTarget must be a single-key constructor wrapper object",
    )
  }
  for k, v in obj {
    let sub = path.add_key(k)
    return match k {
      "Commit" =>
        Commit(
          commit_sha=required_field(v, sub, "commit_sha"),
          version=optional_field(v, sub, "version"),
        )
      "Release" =>
        Release(
          version=required_field(v, sub, "version"),
          commit_sha=required_field(v, sub, "commit_sha"),
          artifact_digest=required_field(v, sub, "artifact_digest"),
        )
      "Artifact" =>
        Artifact(
          artifact_name=required_field(v, sub, "artifact_name"),
          artifact_digest=required_field(v, sub, "artifact_digest"),
          commit_sha=optional_field(v, sub, "commit_sha"),
        )
      _ => raise path.error("unknown WireAttestationTarget variant '\{k}'")
    }
  }
  raise path.error("empty WireAttestationTarget")
}

///|
/// Scope governed by an attestation (`ATT-1`). Unknown wire tags decode cleanly
/// as `UnrecognizedScope` so older readers never fail an `attest/<YYYY>` stream
/// while always failing closed on every gate (`P2-3`).
#derive(Eq, Debug)
pub(all) enum WireAttestationScope {
  SmokePlatform(platform~ : WireSmokePlatform)
  Gate(gate~ : WireGateKind)
  ChannelPublish(channel~ : @contracts.Channel)
  ChannelPromotion(from~ : @contracts.Channel, to~ : @contracts.Channel)
  FeatureFlag(flag_key~ : WireFlagKey, rule_digest~ : WireSha256Digest?)
  Custom(namespace_name~ : WireScopeNamespace, name~ : WireScopeName)
  UnrecognizedScope(raw_tag~ : String)
}

///|
pub impl ToJson for WireAttestationScope with fn to_json(self) {
  match self {
    SmokePlatform(platform~) =>
      Json::object({
        "SmokePlatform": Json::object({ "platform": platform.to_json() }),
      })
    Gate(gate~) =>
      Json::object({ "Gate": Json::object({ "gate": gate.to_json() }) })
    ChannelPublish(channel~) =>
      Json::object({
        "ChannelPublish": Json::object({ "channel": channel.to_json() }),
      })
    ChannelPromotion(from~, to~) =>
      Json::object({
        "ChannelPromotion": Json::object({
          "from": from.to_json(),
          "to": to.to_json(),
        }),
      })
    FeatureFlag(flag_key~, rule_digest~) => {
      let inner : Map[String, Json] = Map([("flag_key", flag_key.to_json())])
      if rule_digest is Some(d) {
        inner["rule_digest"] = d.to_json()
      }
      Json::object({ "FeatureFlag": Json::object(inner) })
    }
    Custom(namespace_name~, name~) =>
      Json::object({
        "Custom": Json::object({
          "name": name.to_json(),
          "namespace": namespace_name.to_json(),
        }),
      })
    UnrecognizedScope(raw_tag~) =>
      Json::object({
        "UnrecognizedScope": Json::object({ "raw_tag": Json::string(raw_tag) }),
      })
  }
}

///|
pub impl @json.FromJson for WireAttestationScope with fn from_json(json, path) {
  match json {
    String(tag) => UnrecognizedScope(raw_tag=tag)
    Object(obj) => {
      if obj.length() != 1 {
        raise path.error(
          "WireAttestationScope must be a single-key constructor wrapper object",
        )
      }
      for k, v in obj {
        let sub = path.add_key(k)
        return match k {
          "SmokePlatform" =>
            SmokePlatform(platform=required_field(v, sub, "platform"))
          "Gate" => Gate(gate=required_field(v, sub, "gate"))
          "ChannelPublish" =>
            ChannelPublish(channel=required_field(v, sub, "channel"))
          "ChannelPromotion" =>
            ChannelPromotion(
              from=required_field(v, sub, "from"),
              to=required_field(v, sub, "to"),
            )
          "FeatureFlag" =>
            FeatureFlag(
              flag_key=required_field(v, sub, "flag_key"),
              rule_digest=optional_field(v, sub, "rule_digest"),
            )
          "Custom" =>
            Custom(
              namespace_name=required_field(v, sub, "namespace"),
              name=required_field(v, sub, "name"),
            )
          "UnrecognizedScope" =>
            UnrecognizedScope(raw_tag=required_field(v, sub, "raw_tag"))
          _ => UnrecognizedScope(raw_tag=k)
        }
      }
      raise path.error("empty WireAttestationScope")
    }
    _ => raise path.error("expected string or object for WireAttestationScope")
  }
}

///|
/// Disposition asserted by an attestation (`ATT-1`).
#derive(Eq, Debug)
pub(all) enum WireAttestationDisposition {
  Verified
  Waived
  Approved
  Failed
  Revoked(replaces~ : WireAttestationId)
}

///|
pub impl ToJson for WireAttestationDisposition with fn to_json(self) {
  match self {
    Verified => Json::string("Verified")
    Waived => Json::string("Waived")
    Approved => Json::string("Approved")
    Failed => Json::string("Failed")
    Revoked(replaces~) =>
      Json::object({
        "Revoked": Json::object({ "replaces": replaces.to_json() }),
      })
  }
}

///|
pub impl @json.FromJson for WireAttestationDisposition with fn from_json(
  json,
  path,
) {
  match json {
    String("Verified") => Verified
    String("Waived") => Waived
    String("Approved") => Approved
    String("Failed") => Failed
    String(other) =>
      raise path.error("unknown WireAttestationDisposition '\{other}'")
    Object(obj) => {
      if obj.length() != 1 {
        raise path.error(
          "WireAttestationDisposition must be a single-key constructor wrapper object",
        )
      }
      for k, v in obj {
        let sub = path.add_key(k)
        return match k {
          "Revoked" => Revoked(replaces=required_field(v, sub, "replaces"))
          _ =>
            raise path.error(
              "unknown WireAttestationDisposition variant '\{k}'",
            )
        }
      }
      raise path.error("empty WireAttestationDisposition")
    }
    _ =>
      raise path.error(
        "expected string or object for WireAttestationDisposition",
      )
  }
}

///|
/// Cryptographic or CI job proof attached to an attestation (`ATT-1`, `SEC-1`).
/// Unknown wire tags decode cleanly as `UnrecognizedSignature` (`P2-3`).
#derive(Eq, Debug)
pub(all) enum WireAttestationSignature {
  Unsigned
  SshSig(
    key_fingerprint~ : WireSha256Digest,
    principal~ : WireAttestationText,
    namespace_name~ : WireAttestationText,
    armored_sig~ : WireAttestationText,
  )
  CiRunJobRef(
    workflow_run_id~ : WireAttestationText,
    job_id~ : WireAttestationText,
    job_name~ : WireAttestationText,
    workflow_ref~ : WireAttestationText,
    expected_platform~ : WireSmokePlatform,
  )
  UnrecognizedSignature(raw_tag~ : String)
}

///|
pub impl ToJson for WireAttestationSignature with fn to_json(self) {
  match self {
    Unsigned => Json::string("Unsigned")
    SshSig(key_fingerprint~, principal~, namespace_name~, armored_sig~) =>
      Json::object({
        "SshSig": Json::object({
          "armored_sig": armored_sig.to_json(),
          "key_fingerprint": key_fingerprint.to_json(),
          "namespace": namespace_name.to_json(),
          "principal": principal.to_json(),
        }),
      })
    CiRunJobRef(
      workflow_run_id~,
      job_id~,
      job_name~,
      workflow_ref~,
      expected_platform~,
    ) =>
      Json::object({
        "CiRunJobRef": Json::object({
          "expected_platform": expected_platform.to_json(),
          "job_id": job_id.to_json(),
          "job_name": job_name.to_json(),
          "workflow_ref": workflow_ref.to_json(),
          "workflow_run_id": workflow_run_id.to_json(),
        }),
      })
    UnrecognizedSignature(raw_tag~) =>
      Json::object({
        "UnrecognizedSignature": Json::object({
          "raw_tag": Json::string(raw_tag),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireAttestationSignature with fn from_json(
  json,
  path,
) {
  match json {
    String("Unsigned") => Unsigned
    String(tag) => UnrecognizedSignature(raw_tag=tag)
    Object(obj) => {
      if obj.length() != 1 {
        raise path.error(
          "WireAttestationSignature must be a single-key constructor wrapper object",
        )
      }
      for k, v in obj {
        let sub = path.add_key(k)
        return match k {
          "SshSig" =>
            SshSig(
              key_fingerprint=required_field(v, sub, "key_fingerprint"),
              principal=required_field(v, sub, "principal"),
              namespace_name=required_field(v, sub, "namespace"),
              armored_sig=required_field(v, sub, "armored_sig"),
            )
          "CiRunJobRef" =>
            CiRunJobRef(
              workflow_run_id=required_field(v, sub, "workflow_run_id"),
              job_id=required_field(v, sub, "job_id"),
              job_name=required_field(v, sub, "job_name"),
              workflow_ref=required_field(v, sub, "workflow_ref"),
              expected_platform=required_field(v, sub, "expected_platform"),
            )
          "UnrecognizedSignature" =>
            UnrecognizedSignature(raw_tag=required_field(v, sub, "raw_tag"))
          _ => UnrecognizedSignature(raw_tag=k)
        }
      }
      raise path.error("empty WireAttestationSignature")
    }
    _ =>
      raise path.error("expected string or object for WireAttestationSignature")
  }
}

///|
/// Serializable wire DTO for one immutable Attestation record (`ATT-1`).
#derive(Eq, Debug)
pub(all) struct WireAttestation {
  schema_version : Int32
  id : WireAttestationId
  actor : WireActorIdentity
  authority_role : WireAuthorityRole
  target : WireAttestationTarget
  scope : WireAttestationScope
  disposition : WireAttestationDisposition
  policy_context : WirePolicyContext
  rationale : WireAttestationRationale
  evidence_refs : ReadOnlyArray[WireEvidenceRef]
  issued_at_ms : UnixMillis
  expires_at_ms : UnixMillis?
  canonical_digest : WireSha256Digest
  signature : WireAttestationSignature
}

///|
pub impl ToJson for WireAttestation with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("actor", self.actor.to_json()),
    ("authority_role", self.authority_role.to_json()),
    ("canonical_digest", self.canonical_digest.to_json()),
    ("disposition", self.disposition.to_json()),
    (
      "evidence_refs",
      Json::array(self.evidence_refs.iter().map(r => r.to_json()).collect()),
    ),
    ("id", self.id.to_json()),
    ("issued_at_ms", self.issued_at_ms.to_json()),
    ("policy_context", self.policy_context.to_json()),
    ("rationale", self.rationale.to_json()),
    ("schema_version", @json.to_json(self.schema_version)),
    ("scope", self.scope.to_json()),
    ("signature", self.signature.to_json()),
    ("target", self.target.to_json()),
  ])
  if self.expires_at_ms is Some(exp) {
    obj["expires_at_ms"] = exp.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireAttestation with fn from_json(json, path) {
  let evidence_refs : Array[WireEvidenceRef] = required_field(
    json, path, "evidence_refs",
  )
  {
    schema_version: required_field(json, path, "schema_version"),
    id: required_field(json, path, "id"),
    actor: required_field(json, path, "actor"),
    authority_role: required_field(json, path, "authority_role"),
    target: required_field(json, path, "target"),
    scope: required_field(json, path, "scope"),
    disposition: required_field(json, path, "disposition"),
    policy_context: required_field(json, path, "policy_context"),
    rationale: required_field(json, path, "rationale"),
    evidence_refs: ReadOnlyArray::from_array(evidence_refs),
    issued_at_ms: required_field(json, path, "issued_at_ms"),
    expires_at_ms: optional_field(json, path, "expires_at_ms"),
    canonical_digest: required_field(json, path, "canonical_digest"),
    signature: required_field(json, path, "signature"),
  }
}

///|
pub extend AttestationWireError with Eq::{equal, not_equal}

///|
pub extend AttestationWireError with @debug.Debug::{to_repr}

///|
pub extend WireAttestationId with Eq::{equal, not_equal}

///|
pub extend WireAttestationId with Hash::{hash, hash_combine}

///|
pub extend WireAttestationId with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireAttestationId with Show::{output}

///|
pub extend WireAttestationId with @debug.Debug::{to_repr}

///|
pub extend WireAttestationId with ToJson::{to_json}

///|
pub extend WireAttestationId with @json.FromJson::{from_json}

///|
pub extend WireActorIdentity with Eq::{equal, not_equal}

///|
pub extend WireActorIdentity with Hash::{hash, hash_combine}

///|
pub extend WireActorIdentity with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireActorIdentity with Show::{output}

///|
pub extend WireActorIdentity with @debug.Debug::{to_repr}

///|
pub extend WireActorIdentity with ToJson::{to_json}

///|
pub extend WireActorIdentity with @json.FromJson::{from_json}

///|
pub extend WireFlagKey with Eq::{equal, not_equal}

///|
pub extend WireFlagKey with Hash::{hash, hash_combine}

///|
pub extend WireFlagKey with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireFlagKey with Show::{output}

///|
pub extend WireFlagKey with @debug.Debug::{to_repr}

///|
pub extend WireFlagKey with ToJson::{to_json}

///|
pub extend WireFlagKey with @json.FromJson::{from_json}

///|
pub extend WireScopeNamespace with Eq::{equal, not_equal}

///|
pub extend WireScopeNamespace with Hash::{hash, hash_combine}

///|
pub extend WireScopeNamespace with Compare::{
  compare,
  op_lt,
  op_le,
  op_gt,
  op_ge,
}

///|
pub extend WireScopeNamespace with Show::{output}

///|
pub extend WireScopeNamespace with @debug.Debug::{to_repr}

///|
pub extend WireScopeNamespace with ToJson::{to_json}

///|
pub extend WireScopeNamespace with @json.FromJson::{from_json}

///|
pub extend WireScopeName with Eq::{equal, not_equal}

///|
pub extend WireScopeName with Hash::{hash, hash_combine}

///|
pub extend WireScopeName with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireScopeName with Show::{output}

///|
pub extend WireScopeName with @debug.Debug::{to_repr}

///|
pub extend WireScopeName with ToJson::{to_json}

///|
pub extend WireScopeName with @json.FromJson::{from_json}

///|
pub extend WireSha256Digest with Eq::{equal, not_equal}

///|
pub extend WireSha256Digest with Hash::{hash, hash_combine}

///|
pub extend WireSha256Digest with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireSha256Digest with Show::{output}

///|
pub extend WireSha256Digest with @debug.Debug::{to_repr}

///|
pub extend WireSha256Digest with ToJson::{to_json}

///|
pub extend WireSha256Digest with @json.FromJson::{from_json}

///|
pub extend WireAttestationText with Eq::{equal, not_equal}

///|
pub extend WireAttestationText with Hash::{hash, hash_combine}

///|
pub extend WireAttestationText with Compare::{
  compare,
  op_lt,
  op_le,
  op_gt,
  op_ge,
}

///|
pub extend WireAttestationText with Show::{output}

///|
pub extend WireAttestationText with @debug.Debug::{to_repr}

///|
pub extend WireAttestationText with ToJson::{to_json}

///|
pub extend WireAttestationText with @json.FromJson::{from_json}

///|
pub extend WireAttestationRationale with Eq::{equal, not_equal}

///|
pub extend WireAttestationRationale with Hash::{hash, hash_combine}

///|
pub extend WireAttestationRationale with Compare::{
  compare,
  op_lt,
  op_le,
  op_gt,
  op_ge,
}

///|
pub extend WireAttestationRationale with Show::{output}

///|
pub extend WireAttestationRationale with @debug.Debug::{to_repr}

///|
pub extend WireAttestationRationale with ToJson::{to_json}

///|
pub extend WireAttestationRationale with @json.FromJson::{from_json}

///|
pub extend WireAuthorityRole with Eq::{equal, not_equal}

///|
pub extend WireAuthorityRole with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireAuthorityRole with Hash::{hash, hash_combine}

///|
pub extend WireAuthorityRole with @debug.Debug::{to_repr}

///|
pub extend WireAuthorityRole with ToJson::{to_json}

///|
pub extend WireAuthorityRole with @json.FromJson::{from_json}

///|
pub extend WireSmokePlatform with Eq::{equal, not_equal}

///|
pub extend WireSmokePlatform with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireSmokePlatform with Hash::{hash, hash_combine}

///|
pub extend WireSmokePlatform with @debug.Debug::{to_repr}

///|
pub extend WireSmokePlatform with ToJson::{to_json}

///|
pub extend WireSmokePlatform with @json.FromJson::{from_json}

///|
pub extend WireGateKind with Eq::{equal, not_equal}

///|
pub extend WireGateKind with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WireGateKind with Hash::{hash, hash_combine}

///|
pub extend WireGateKind with @debug.Debug::{to_repr}

///|
pub extend WireGateKind with ToJson::{to_json}

///|
pub extend WireGateKind with @json.FromJson::{from_json}

///|
pub extend WirePolicyContext with Eq::{equal, not_equal}

///|
pub extend WirePolicyContext with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend WirePolicyContext with Hash::{hash, hash_combine}

///|
pub extend WirePolicyContext with @debug.Debug::{to_repr}

///|
pub extend WirePolicyContext with ToJson::{to_json}

///|
pub extend WirePolicyContext with @json.FromJson::{from_json}

///|
pub extend WireAttestationTarget with Eq::{equal, not_equal}

///|
pub extend WireAttestationTarget with @debug.Debug::{to_repr}

///|
pub extend WireAttestationTarget with ToJson::{to_json}

///|
pub extend WireAttestationTarget with @json.FromJson::{from_json}

///|
pub extend WireAttestationScope with Eq::{equal, not_equal}

///|
pub extend WireAttestationScope with @debug.Debug::{to_repr}

///|
pub extend WireAttestationScope with ToJson::{to_json}

///|
pub extend WireAttestationScope with @json.FromJson::{from_json}

///|
pub extend WireAttestationDisposition with Eq::{equal, not_equal}

///|
pub extend WireAttestationDisposition with @debug.Debug::{to_repr}

///|
pub extend WireAttestationDisposition with ToJson::{to_json}

///|
pub extend WireAttestationDisposition with @json.FromJson::{from_json}

///|
pub extend WireAttestationSignature with Eq::{equal, not_equal}

///|
pub extend WireAttestationSignature with @debug.Debug::{to_repr}

///|
pub extend WireAttestationSignature with ToJson::{to_json}

///|
pub extend WireAttestationSignature with @json.FromJson::{from_json}

///|
pub extend WireAttestation with Eq::{equal, not_equal}

///|
pub extend WireAttestation with @debug.Debug::{to_repr}

///|
pub extend WireAttestation with ToJson::{to_json}

///|
pub extend WireAttestation with @json.FromJson::{from_json}
