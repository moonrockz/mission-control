// Pure four-target domain model, RFC 8785 JCS canonical hashing (`mc-attest-v1`),
// append-only revocation, expiry enforcement, private-path scrubbing, and gate
// evaluation for first-class Mission Control Attestations (`ATT-1`, `SEC-1`).
//
// Zero I/O, zero ambient clocks; runs identically on `wasm`, `wasm-gc`, `js`,
// and `native`.

///|
/// Raised when constructing or validating an Attestation domain value fails.
#derive(Eq, Debug)
pub(all) suberror AttestationError {
  InvalidAttestationId(input~ : String, rule~ : String)
  InvalidActorIdentity(input~ : String, rule~ : String)
  InvalidFlagKey(input~ : String, rule~ : String)
  InvalidScopeToken(field~ : String, input~ : String, rule~ : String)
  InvalidSha256Digest(input~ : String, rule~ : String)
  InvalidGitCommitId(input~ : String, rule~ : String)
  InvalidNonEmptyText(field~ : String, input~ : String, rule~ : String)
  InvalidRationale(input~ : String, rule~ : String)
  InvalidEvidenceRef(input~ : String, rule~ : String)
  UnsupportedSchemaVersion(actual~ : Int32, expected~ : Int32)
  NegativeTimestamp(field~ : String, value~ : Int64)
  ExpiryNotAfterIssuance(issued_at_ms~ : Int64, expires_at_ms~ : Int64)
  SelfRevocationRefused(id~ : String)
  CanonicalDigestMismatch(expected~ : String, actual~ : String)
  CanonicalSerializationFailed(detail~ : String)
}

///|
/// Human-readable description of an `AttestationError`.
pub fn AttestationError::message(self : AttestationError) -> String {
  match self {
    InvalidAttestationId(input~, rule~) =>
      "invalid attestation id '\{input}': \{rule}"
    InvalidActorIdentity(input~, rule~) =>
      "invalid actor identity '\{input}': \{rule}"
    InvalidFlagKey(input~, rule~) => "invalid flag key '\{input}': \{rule}"
    InvalidScopeToken(field~, input~, rule~) =>
      "invalid scope \{field} '\{input}': \{rule}"
    InvalidSha256Digest(input~, rule~) =>
      "invalid sha256 digest '\{input}': \{rule}"
    InvalidGitCommitId(input~, rule~) =>
      "invalid git commit id '\{input}': \{rule}"
    InvalidNonEmptyText(field~, input~, rule~) =>
      "invalid \{field} '\{input}': \{rule}"
    InvalidRationale(input~, rule~) => "invalid rationale '\{input}': \{rule}"
    InvalidEvidenceRef(input~, rule~) =>
      "invalid evidence ref '\{input}': \{rule}"
    UnsupportedSchemaVersion(actual~, expected~) =>
      "unsupported attestation schema_version \{actual}; expected \{expected}"
    NegativeTimestamp(field~, value~) =>
      "timestamp '\{field}' (\{value}) must not be negative"
    ExpiryNotAfterIssuance(issued_at_ms~, expires_at_ms~) =>
      "expires_at_ms (\{expires_at_ms}) must be strictly greater than issued_at_ms (\{issued_at_ms})"
    SelfRevocationRefused(id~) => "attestation '\{id}' cannot revoke itself"
    CanonicalDigestMismatch(expected~, actual~) =>
      "canonical_digest mismatch: expected '\{expected}', got '\{actual}'"
    CanonicalSerializationFailed(detail~) =>
      "failed to canonicalize attestation body: \{detail}"
  }
}

///|
/// Stable identifier of one immutable attestation record.
#derive(Eq, Compare, Hash, Debug)
pub struct AttestationId {
  priv text : String
}

///|
pub fn AttestationId::AttestationId(
  text : String,
) -> AttestationId raise AttestationError {
  let wire = @app.WireAttestationId(text) catch {
    err => raise InvalidAttestationId(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn AttestationId::as_str(self : AttestationId) -> String {
  self.text
}

///|
pub impl Show for AttestationId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Lowercase-normalized actor principal (`<provider>:<lowercase-principal>`).
#derive(Eq, Compare, Hash, Debug)
pub struct ActorIdentity {
  priv text : String
}

///|
pub fn ActorIdentity::ActorIdentity(
  text : String,
) -> ActorIdentity raise AttestationError {
  let wire = @app.WireActorIdentity(text) catch {
    err => raise InvalidActorIdentity(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn ActorIdentity::as_str(self : ActorIdentity) -> String {
  self.text
}

///|
pub impl Show for ActorIdentity with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Strict lowercase feature flag key (`[a-z][a-z0-9.-]*`, `1..64` chars).
#derive(Eq, Compare, Hash, Debug)
pub struct FlagKey {
  priv text : String
}

///|
pub fn FlagKey::FlagKey(text : String) -> FlagKey raise AttestationError {
  let wire = @app.WireFlagKey(text) catch {
    err => raise InvalidFlagKey(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn FlagKey::as_str(self : FlagKey) -> String {
  self.text
}

///|
pub impl Show for FlagKey with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Custom scope namespace (`[a-z][a-z0-9_-]*`, `1..64` chars).
#derive(Eq, Compare, Hash, Debug)
pub struct ScopeNamespace {
  priv text : String
}

///|
pub fn ScopeNamespace::ScopeNamespace(
  text : String,
) -> ScopeNamespace raise AttestationError {
  let wire = @app.WireScopeNamespace(text) catch {
    err =>
      raise InvalidScopeToken(field="namespace", input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn ScopeNamespace::as_str(self : ScopeNamespace) -> String {
  self.text
}

///|
pub impl Show for ScopeNamespace with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Custom scope name (`[a-z][a-z0-9_-]*`, `1..64` chars).
#derive(Eq, Compare, Hash, Debug)
pub struct ScopeName {
  priv text : String
}

///|
pub fn ScopeName::ScopeName(text : String) -> ScopeName raise AttestationError {
  let wire = @app.WireScopeName(text) catch {
    err => raise InvalidScopeToken(field="name", input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn ScopeName::as_str(self : ScopeName) -> String {
  self.text
}

///|
pub impl Show for ScopeName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Prefixed SHA-256 digest (`sha256:<64 lowercase hex>`).
#derive(Eq, Compare, Hash, Debug)
pub struct Sha256Digest {
  priv text : String
}

///|
pub fn Sha256Digest::Sha256Digest(
  text : String,
) -> Sha256Digest raise AttestationError {
  let wire = @app.WireSha256Digest(text) catch {
    err => raise InvalidSha256Digest(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
/// Computes a prefixed SHA-256 digest directly from UTF-8 bytes.
pub fn Sha256Digest::of_bytes(data : Bytes) -> Sha256Digest {
  { text: "sha256:" + @digest.sha256_hex(data), }
}

///|
pub fn Sha256Digest::as_str(self : Sha256Digest) -> String {
  self.text
}

///|
pub impl Show for Sha256Digest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// 40- or 64-character lowercase hexadecimal Git commit object ID.
#derive(Eq, Compare, Hash, Debug)
pub struct GitCommitId {
  priv text : String
}

///|
pub fn GitCommitId::GitCommitId(
  text : String,
) -> GitCommitId raise AttestationError {
  let wire = @app.WireGitCommitId(text) catch {
    err => raise InvalidGitCommitId(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn GitCommitId::as_str(self : GitCommitId) -> String {
  self.text
}

///|
pub impl Show for GitCommitId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Non-empty bounded UTF-8 text.
#derive(Eq, Compare, Hash, Debug)
pub struct NonEmptyText {
  priv text : String
}

///|
pub fn NonEmptyText::NonEmptyText(
  text : String,
  field~ : String = "text",
  max_utf8_bytes~ : Int32 = 16384,
) -> NonEmptyText raise AttestationError {
  let wire = @app.WireAttestationText(text, field~, max_utf8_bytes~) catch {
    err => raise InvalidNonEmptyText(field~, input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn NonEmptyText::as_str(self : NonEmptyText) -> String {
  self.text
}

///|
pub impl Show for NonEmptyText with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Non-empty bounded rationale (`1..2048` UTF-8 bytes).
#derive(Eq, Compare, Hash, Debug)
pub struct AttestationRationale {
  priv text : String
}

///|
pub fn AttestationRationale::AttestationRationale(
  text : String,
) -> AttestationRationale raise AttestationError {
  let wire = @app.WireAttestationRationale(text) catch {
    err => raise InvalidRationale(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn AttestationRationale::as_str(self : AttestationRationale) -> String {
  self.text
}

///|
pub impl Show for AttestationRationale with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Reference to supporting evidence attached to an attestation.
#derive(Eq, Compare, Hash, Debug)
pub struct EvidenceRef {
  priv text : String
}

///|
pub fn EvidenceRef::EvidenceRef(
  text : String,
) -> EvidenceRef raise AttestationError {
  let wire = @app.WireEvidenceRef(text) catch {
    err => raise InvalidEvidenceRef(input=text, rule=err.message())
  }
  { text: wire.to_string(), }
}

///|
pub fn EvidenceRef::as_str(self : EvidenceRef) -> String {
  self.text
}

///|
pub impl Show for EvidenceRef with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Authority role held by the attesting actor.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum AuthorityRole {
  RepoAdmin
  ReleaseManager
  CiVerifier
  SecurityOfficer
}

///|
/// Target smoke-verification platform.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum SmokePlatform {
  Macos
  Windows
  Linux
  LinuxArm64
  DarwinX64
  WindowsArm64
}

///|
/// Built-in gate kind referenced by an attestation.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum GateKind {
  Browser
  Release
  MooncakesPublish
}

///|
/// Policy context under which an attestation was issued.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum PolicyContext {
  Pre1_0
  Production
}

///|
/// Commit-, release-, or artifact-bound target of an attestation (`ATT-1`, `SEC-2`).
#derive(Eq, Debug)
pub(all) enum AttestationTarget {
  Commit(commit_sha~ : GitCommitId, version~ : @contracts.Version?)
  Release(
    version~ : @contracts.Version,
    commit_sha~ : GitCommitId,
    artifact_digest~ : Sha256Digest,
  )
  Artifact(
    artifact_name~ : NonEmptyText,
    artifact_digest~ : Sha256Digest,
    commit_sha~ : GitCommitId?,
  )
}

///|
/// Scope governed by an attestation (`ATT-1`).
#derive(Eq, Debug)
pub(all) enum AttestationScope {
  SmokePlatform(platform~ : SmokePlatform)
  Gate(gate~ : GateKind)
  ChannelPublish(channel~ : @contracts.Channel)
  ChannelPromotion(from~ : @contracts.Channel, to~ : @contracts.Channel)
  FeatureFlag(flag_key~ : FlagKey, rule_digest~ : Sha256Digest?)
  Custom(namespace_name~ : ScopeNamespace, name~ : ScopeName)
  UnrecognizedScope(raw_tag~ : String)
}

///|
/// Disposition asserted by an attestation (`ATT-1`).
#derive(Eq, Debug)
pub(all) enum AttestationDisposition {
  Verified
  Waived
  Approved
  Failed
  Revoked(replaces~ : AttestationId)
}

///|
/// Cryptographic or CI job proof attached to an attestation (`ATT-1`, `SEC-1`).
#derive(Eq, Debug)
pub(all) enum AttestationSignature {
  Unsigned
  SshSig(
    key_fingerprint~ : Sha256Digest,
    principal~ : NonEmptyText,
    namespace_name~ : NonEmptyText,
    armored_sig~ : NonEmptyText,
  )
  CiRunJobRef(
    workflow_run_id~ : NonEmptyText,
    job_id~ : NonEmptyText,
    job_name~ : NonEmptyText,
    workflow_ref~ : NonEmptyText,
    expected_platform~ : SmokePlatform,
  )
  UnrecognizedSignature(raw_tag~ : String)
}

///|
/// Validated unsigned body of an Attestation. Its canonical JSON determines
/// `canonical_digest`.
#derive(Eq, Debug)
pub struct AttestationBody {
  priv schema_version : Int32
  priv id : AttestationId
  priv actor : ActorIdentity
  priv authority_role : AuthorityRole
  priv target : AttestationTarget
  priv scope : AttestationScope
  priv disposition : AttestationDisposition
  priv policy_context : PolicyContext
  priv rationale : AttestationRationale
  priv evidence_refs : ReadOnlyArray[EvidenceRef]
  priv issued_at_ms : Int64
  priv expires_at_ms : Int64?
}

///|
/// Smart constructor enforcing schema version, non-negative timestamps,
/// `expires_at_ms > issued_at_ms`, and no self-revocation.
pub fn AttestationBody::AttestationBody(
  schema_version~ : Int32 = @app.attestation_schema_version,
  id~ : AttestationId,
  actor~ : ActorIdentity,
  authority_role~ : AuthorityRole,
  target~ : AttestationTarget,
  scope~ : AttestationScope,
  disposition~ : AttestationDisposition,
  policy_context~ : PolicyContext,
  rationale~ : AttestationRationale,
  evidence_refs~ : ReadOnlyArray[EvidenceRef],
  issued_at_ms~ : Int64,
  expires_at_ms~ : Int64?,
) -> AttestationBody raise AttestationError {
  if schema_version != @app.attestation_schema_version {
    raise UnsupportedSchemaVersion(
      actual=schema_version,
      expected=@app.attestation_schema_version,
    )
  }
  if issued_at_ms < 0L {
    raise NegativeTimestamp(field="issued_at_ms", value=issued_at_ms)
  }
  if expires_at_ms is Some(exp) {
    if exp < 0L {
      raise NegativeTimestamp(field="expires_at_ms", value=exp)
    }
    if exp <= issued_at_ms {
      raise ExpiryNotAfterIssuance(issued_at_ms~, expires_at_ms=exp)
    }
  }
  if disposition is Revoked(replaces~) && replaces == id {
    raise SelfRevocationRefused(id=id.as_str())
  }
  {
    schema_version,
    id,
    actor,
    authority_role,
    target,
    scope,
    disposition,
    policy_context,
    rationale,
    evidence_refs,
    issued_at_ms,
    expires_at_ms,
  }
}

///|
pub fn AttestationBody::schema_version(self : AttestationBody) -> Int32 {
  self.schema_version
}

///|
pub fn AttestationBody::id(self : AttestationBody) -> AttestationId {
  self.id
}

///|
pub fn AttestationBody::actor(self : AttestationBody) -> ActorIdentity {
  self.actor
}

///|
pub fn AttestationBody::authority_role(self : AttestationBody) -> AuthorityRole {
  self.authority_role
}

///|
pub fn AttestationBody::target(self : AttestationBody) -> AttestationTarget {
  self.target
}

///|
pub fn AttestationBody::scope(self : AttestationBody) -> AttestationScope {
  self.scope
}

///|
pub fn AttestationBody::disposition(
  self : AttestationBody,
) -> AttestationDisposition {
  self.disposition
}

///|
pub fn AttestationBody::policy_context(self : AttestationBody) -> PolicyContext {
  self.policy_context
}

///|
pub fn AttestationBody::rationale(
  self : AttestationBody,
) -> AttestationRationale {
  self.rationale
}

///|
pub fn AttestationBody::evidence_refs(
  self : AttestationBody,
) -> ReadOnlyArray[EvidenceRef] {
  self.evidence_refs
}

///|
pub fn AttestationBody::issued_at_ms(self : AttestationBody) -> Int64 {
  self.issued_at_ms
}

///|
pub fn AttestationBody::expires_at_ms(self : AttestationBody) -> Int64? {
  self.expires_at_ms
}

///|
fn wire_authority_role(r : AuthorityRole) -> @app.WireAuthorityRole {
  match r {
    RepoAdmin => RepoAdmin
    ReleaseManager => ReleaseManager
    CiVerifier => CiVerifier
    SecurityOfficer => SecurityOfficer
  }
}

///|
fn domain_authority_role(r : @app.WireAuthorityRole) -> AuthorityRole {
  match r {
    RepoAdmin => RepoAdmin
    ReleaseManager => ReleaseManager
    CiVerifier => CiVerifier
    SecurityOfficer => SecurityOfficer
  }
}

///|
fn wire_smoke_platform(p : SmokePlatform) -> @app.WireSmokePlatform {
  match p {
    Macos => Macos
    Windows => Windows
    Linux => Linux
    LinuxArm64 => LinuxArm64
    DarwinX64 => DarwinX64
    WindowsArm64 => WindowsArm64
  }
}

///|
fn domain_smoke_platform(p : @app.WireSmokePlatform) -> SmokePlatform {
  match p {
    Macos => Macos
    Windows => Windows
    Linux => Linux
    LinuxArm64 => LinuxArm64
    DarwinX64 => DarwinX64
    WindowsArm64 => WindowsArm64
  }
}

///|
fn wire_gate_kind(g : GateKind) -> @app.WireGateKind {
  match g {
    Browser => Browser
    Release => Release
    MooncakesPublish => MooncakesPublish
  }
}

///|
fn domain_gate_kind(g : @app.WireGateKind) -> GateKind {
  match g {
    Browser => Browser
    Release => Release
    MooncakesPublish => MooncakesPublish
  }
}

///|
fn wire_policy_context(p : PolicyContext) -> @app.WirePolicyContext {
  match p {
    Pre1_0 => Pre1_0
    Production => Production
  }
}

///|
fn domain_policy_context(p : @app.WirePolicyContext) -> PolicyContext {
  match p {
    Pre1_0 => Pre1_0
    Production => Production
  }
}

///|
fn wire_target(t : AttestationTarget) -> @app.WireAttestationTarget {
  match t {
    Commit(commit_sha~, version~) =>
      Commit(
        commit_sha=@app.WireGitCommitId(commit_sha.as_str()) catch {
          _ => abort("validated GitCommitId")
        },
        version~,
      )
    Release(version~, commit_sha~, artifact_digest~) =>
      Release(
        version~,
        commit_sha=@app.WireGitCommitId(commit_sha.as_str()) catch {
          _ => abort("validated GitCommitId")
        },
        artifact_digest=@app.WireSha256Digest(artifact_digest.as_str()) catch {
          _ => abort("validated Sha256Digest")
        },
      )
    Artifact(artifact_name~, artifact_digest~, commit_sha~) =>
      Artifact(
        artifact_name=@app.WireAttestationText(artifact_name.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
        artifact_digest=@app.WireSha256Digest(artifact_digest.as_str()) catch {
          _ => abort("validated Sha256Digest")
        },
        commit_sha=commit_sha.map(sha => {
          @app.WireGitCommitId(sha.as_str()) catch {
            _ => abort("validated GitCommitId")
          }
        }),
      )
  }
}

///|
fn domain_target(
  t : @app.WireAttestationTarget,
) -> AttestationTarget raise AttestationError {
  match t {
    Commit(commit_sha~, version~) =>
      Commit(commit_sha=GitCommitId(commit_sha.to_string()), version~)
    Release(version~, commit_sha~, artifact_digest~) =>
      Release(
        version~,
        commit_sha=GitCommitId(commit_sha.to_string()),
        artifact_digest=Sha256Digest(artifact_digest.to_string()),
      )
    Artifact(artifact_name~, artifact_digest~, commit_sha~) => {
      let sha = match commit_sha {
        Some(s) => Some(GitCommitId(s.to_string()))
        None => None
      }
      Artifact(
        artifact_name=NonEmptyText(
          artifact_name.to_string(),
          field="artifact_name",
        ),
        artifact_digest=Sha256Digest(artifact_digest.to_string()),
        commit_sha=sha,
      )
    }
  }
}

///|
fn wire_scope(s : AttestationScope) -> @app.WireAttestationScope {
  match s {
    SmokePlatform(platform~) =>
      SmokePlatform(platform=wire_smoke_platform(platform))
    Gate(gate~) => Gate(gate=wire_gate_kind(gate))
    ChannelPublish(channel~) => ChannelPublish(channel~)
    ChannelPromotion(from~, to~) => ChannelPromotion(from~, to~)
    FeatureFlag(flag_key~, rule_digest~) =>
      FeatureFlag(
        flag_key=@app.WireFlagKey(flag_key.as_str()) catch {
          _ => abort("validated FlagKey")
        },
        rule_digest=rule_digest.map(d => {
          @app.WireSha256Digest(d.as_str()) catch {
            _ => abort("validated Sha256Digest")
          }
        }),
      )
    Custom(namespace_name~, name~) =>
      Custom(
        namespace_name=@app.WireScopeNamespace(namespace_name.as_str()) catch {
          _ => abort("validated ScopeNamespace")
        },
        name=@app.WireScopeName(name.as_str()) catch {
          _ => abort("validated ScopeName")
        },
      )
    UnrecognizedScope(raw_tag~) => UnrecognizedScope(raw_tag~)
  }
}

///|
fn domain_scope(
  s : @app.WireAttestationScope,
) -> AttestationScope raise AttestationError {
  match s {
    SmokePlatform(platform~) =>
      SmokePlatform(platform=domain_smoke_platform(platform))
    Gate(gate~) => Gate(gate=domain_gate_kind(gate))
    ChannelPublish(channel~) => ChannelPublish(channel~)
    ChannelPromotion(from~, to~) => ChannelPromotion(from~, to~)
    FeatureFlag(flag_key~, rule_digest~) =>
      FeatureFlag(
        flag_key=FlagKey(flag_key.to_string()),
        rule_digest=match rule_digest {
          Some(d) => Some(Sha256Digest(d.to_string()))
          None => None
        },
      )
    Custom(namespace_name~, name~) =>
      Custom(
        namespace_name=ScopeNamespace(namespace_name.to_string()),
        name=ScopeName(name.to_string()),
      )
    UnrecognizedScope(raw_tag~) => UnrecognizedScope(raw_tag~)
  }
}

///|
fn wire_disposition(
  d : AttestationDisposition,
) -> @app.WireAttestationDisposition {
  match d {
    Verified => Verified
    Waived => Waived
    Approved => Approved
    Failed => Failed
    Revoked(replaces~) =>
      Revoked(
        replaces=@app.WireAttestationId(replaces.as_str()) catch {
          _ => abort("validated AttestationId")
        },
      )
  }
}

///|
fn domain_disposition(
  d : @app.WireAttestationDisposition,
) -> AttestationDisposition raise AttestationError {
  match d {
    Verified => Verified
    Waived => Waived
    Approved => Approved
    Failed => Failed
    Revoked(replaces~) => Revoked(replaces=AttestationId(replaces.to_string()))
  }
}

///|
fn wire_signature(s : AttestationSignature) -> @app.WireAttestationSignature {
  match s {
    Unsigned => Unsigned
    SshSig(key_fingerprint~, principal~, namespace_name~, armored_sig~) =>
      SshSig(
        key_fingerprint=@app.WireSha256Digest(key_fingerprint.as_str()) catch {
          _ => abort("validated Sha256Digest")
        },
        principal=@app.WireAttestationText(principal.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
        namespace_name=@app.WireAttestationText(namespace_name.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
        armored_sig=@app.WireAttestationText(armored_sig.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
      )
    CiRunJobRef(
      workflow_run_id~,
      job_id~,
      job_name~,
      workflow_ref~,
      expected_platform~,
    ) =>
      CiRunJobRef(
        workflow_run_id=@app.WireAttestationText(workflow_run_id.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
        job_id=@app.WireAttestationText(job_id.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
        job_name=@app.WireAttestationText(job_name.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
        workflow_ref=@app.WireAttestationText(workflow_ref.as_str()) catch {
          _ => abort("validated NonEmptyText")
        },
        expected_platform=wire_smoke_platform(expected_platform),
      )
    UnrecognizedSignature(raw_tag~) => UnrecognizedSignature(raw_tag~)
  }
}

///|
fn domain_signature(
  s : @app.WireAttestationSignature,
) -> AttestationSignature raise AttestationError {
  match s {
    Unsigned => Unsigned
    SshSig(key_fingerprint~, principal~, namespace_name~, armored_sig~) =>
      SshSig(
        key_fingerprint=Sha256Digest(key_fingerprint.to_string()),
        principal=NonEmptyText(principal.to_string(), field="principal"),
        namespace_name=NonEmptyText(
          namespace_name.to_string(),
          field="namespace",
        ),
        armored_sig=NonEmptyText(armored_sig.to_string(), field="armored_sig"),
      )
    CiRunJobRef(
      workflow_run_id~,
      job_id~,
      job_name~,
      workflow_ref~,
      expected_platform~,
    ) =>
      CiRunJobRef(
        workflow_run_id=NonEmptyText(
          workflow_run_id.to_string(),
          field="workflow_run_id",
        ),
        job_id=NonEmptyText(job_id.to_string(), field="job_id"),
        job_name=NonEmptyText(job_name.to_string(), field="job_name"),
        workflow_ref=NonEmptyText(
          workflow_ref.to_string(),
          field="workflow_ref",
        ),
        expected_platform=domain_smoke_platform(expected_platform),
      )
    UnrecognizedSignature(raw_tag~) => UnrecognizedSignature(raw_tag~)
  }
}

///|
/// Builds the unsigned canonical JSON value for `AttestationBody` (all fields
/// except `canonical_digest` and `signature`, omitting `None` optionals,
/// encoding `Int64` timestamps as base-10 strings).
pub fn AttestationBody::to_canonical_json_value(self : AttestationBody) -> Json {
  let obj : Map[String, Json] = Map([
    ("actor", Json::string(self.actor.as_str())),
    ("authority_role", wire_authority_role(self.authority_role).to_json()),
    ("disposition", wire_disposition(self.disposition).to_json()),
    (
      "evidence_refs",
      Json::array(
        self.evidence_refs.iter().map(r => Json::string(r.as_str())).collect(),
      ),
    ),
    ("id", Json::string(self.id.as_str())),
    ("issued_at_ms", Json::string(self.issued_at_ms.to_string())),
    ("policy_context", wire_policy_context(self.policy_context).to_json()),
    ("rationale", Json::string(self.rationale.as_str())),
    ("schema_version", @json.to_json(self.schema_version)),
    ("scope", wire_scope(self.scope).to_json()),
    ("target", wire_target(self.target).to_json()),
  ])
  if self.expires_at_ms is Some(exp) {
    obj["expires_at_ms"] = Json::string(exp.to_string())
  }
  Json::object(obj)
}

///|
/// Serializes the unsigned attestation body with the RFC 8785 JCS subset.
pub fn AttestationBody::canonical_json(
  self : AttestationBody,
) -> String raise AttestationError {
  canonical_json_stringify(self.to_canonical_json_value()) catch {
    err => raise CanonicalSerializationFailed(detail=err.message())
  }
}

///|
/// Computes the domain-separated SHA-256 `canonical_digest` (`mc-attest-v1`):
/// `"sha256:" + sha256_hex(utf8("mc-attest-v1\n" + canonical_body_json))`.
pub fn AttestationBody::canonical_digest(
  self : AttestationBody,
) -> Sha256Digest raise AttestationError {
  let body_json = self.canonical_json()
  let preimage = "\{@app.attestation_canonical_domain}\n\{body_json}"
  Sha256Digest::of_bytes(@utf8.encode(preimage))
}

///|
/// Immutable Attestation combining a validated `AttestationBody`, its verified
/// `canonical_digest`, and its `AttestationSignature`.
#derive(Eq, Debug)
pub struct Attestation {
  priv body : AttestationBody
  priv canonical_digest : Sha256Digest
  priv signature : AttestationSignature
}

///|
/// Creates an unsigned local draft attestation with computed `canonical_digest`.
pub fn Attestation::create_unsigned(
  body : AttestationBody,
) -> Attestation raise AttestationError {
  let digest = body.canonical_digest()
  { body, canonical_digest: digest, signature: Unsigned, }
}

///|
/// Creates an attestation with computed `canonical_digest` and an explicit
/// `AttestationSignature`.
pub fn Attestation::with_signature(
  body : AttestationBody,
  signature : AttestationSignature,
) -> Attestation raise AttestationError {
  let digest = body.canonical_digest()
  { body, canonical_digest: digest, signature, }
}

///|
/// Constructs an attestation while verifying that `canonical_digest` matches
/// the freshly computed `body.canonical_digest()`.
pub fn Attestation::verify_and_wrap(
  body : AttestationBody,
  canonical_digest : Sha256Digest,
  signature : AttestationSignature,
) -> Attestation raise AttestationError {
  let expected = body.canonical_digest()
  if canonical_digest != expected {
    raise CanonicalDigestMismatch(
      expected=expected.as_str(),
      actual=canonical_digest.as_str(),
    )
  }
  { body, canonical_digest, signature, }
}

///|
pub fn Attestation::body(self : Attestation) -> AttestationBody {
  self.body
}

///|
pub fn Attestation::id(self : Attestation) -> AttestationId {
  self.body.id
}

///|
pub fn Attestation::canonical_digest(self : Attestation) -> Sha256Digest {
  self.canonical_digest
}

///|
pub fn Attestation::signature(self : Attestation) -> AttestationSignature {
  self.signature
}

///|
/// Exact UTF-8 signing payload covered by detached SSH signatures (`ATT-1`):
/// `"mc-attest-v1:" + canonical_digest`.
pub fn Attestation::signing_payload(self : Attestation) -> String {
  "\{@app.attestation_canonical_domain}:\{self.canonical_digest.as_str()}"
}

///|
/// Converts a domain `Attestation` to its serializable `WireAttestation` DTO.
pub fn Attestation::to_wire(self : Attestation) -> @app.WireAttestation {
  let evidence_wire : Array[@app.WireEvidenceRef] = []
  for r in self.body.evidence_refs {
    let w = @app.WireEvidenceRef(r.as_str()) catch {
      _ => abort("validated EvidenceRef")
    }
    evidence_wire.push(w)
  }
  let issued = @app.UnixMillis(self.body.issued_at_ms) catch {
    _ => abort("validated issued_at_ms")
  }
  let expires = self.body.expires_at_ms.map(exp => {
    @app.UnixMillis(exp) catch {
      _ => abort("validated expires_at_ms")
    }
  })
  {
    schema_version: self.body.schema_version,
    id: @app.WireAttestationId(self.body.id.as_str()) catch {
      _ => abort("validated AttestationId")
    },
    actor: @app.WireActorIdentity(self.body.actor.as_str()) catch {
      _ => abort("validated ActorIdentity")
    },
    authority_role: wire_authority_role(self.body.authority_role),
    target: wire_target(self.body.target),
    scope: wire_scope(self.body.scope),
    disposition: wire_disposition(self.body.disposition),
    policy_context: wire_policy_context(self.body.policy_context),
    rationale: @app.WireAttestationRationale(self.body.rationale.as_str()) catch {
      _ => abort("validated AttestationRationale")
    },
    evidence_refs: ReadOnlyArray::from_array(evidence_wire),
    issued_at_ms: issued,
    expires_at_ms: expires,
    canonical_digest: @app.WireSha256Digest(self.canonical_digest.as_str()) catch {
      _ => abort("validated Sha256Digest")
    },
    signature: wire_signature(self.signature),
  }
}

///|
/// Parses a `WireAttestation` into a verified domain `Attestation` (checking
/// body invariants and `canonical_digest`).
pub fn Attestation::from_wire(
  wire : @app.WireAttestation,
) -> Attestation raise AttestationError {
  let evidence : Array[EvidenceRef] = []
  for r in wire.evidence_refs {
    evidence.push(EvidenceRef(r.to_string()))
  }
  let body = AttestationBody(
    schema_version=wire.schema_version,
    id=AttestationId(wire.id.to_string()),
    actor=ActorIdentity(wire.actor.to_string()),
    authority_role=domain_authority_role(wire.authority_role),
    target=domain_target(wire.target),
    scope=domain_scope(wire.scope),
    disposition=domain_disposition(wire.disposition),
    policy_context=domain_policy_context(wire.policy_context),
    rationale=AttestationRationale(wire.rationale.to_string()),
    evidence_refs=ReadOnlyArray::from_array(evidence),
    issued_at_ms=wire.issued_at_ms.to_int64(),
    expires_at_ms=wire.expires_at_ms.map(e => e.to_int64()),
  )
  let digest = Sha256Digest(wire.canonical_digest.to_string())
  let sig = domain_signature(wire.signature)
  Attestation::verify_and_wrap(body, digest, sig)
}

///|
/// Private path violation detected while preparing an attestation for
/// publication to `attest/<YYYY>` (`specs/app/attestations/spec.md`).
#derive(Eq, Debug)
pub(all) struct PrivatePathViolation {
  field : String
  value : String
  reason : String
}

///|
fn has_windows_drive_path(text : String) -> Bool {
  let len = text.length()
  if len < 3 {
    return false
  }
  for i in 0..<(len - 2) {
    let c0 = text.code_unit_at(i)
    let c1 = text.code_unit_at(i + 1)
    let c2 = text.code_unit_at(i + 2)
    let is_alpha = (c0 >= 65 && c0 <= 90) || (c0 >= 97 && c0 <= 122)
    let is_sep = c2 == 92 || c2 == 47
    let boundary_ok = if i == 0 {
      true
    } else {
      let prev = text.code_unit_at(i - 1)
      prev == 32 ||
      prev == 9 ||
      prev == 10 ||
      prev == 13 ||
      prev == 34 ||
      prev == 39 ||
      prev == 40 ||
      prev == 61
    }
    if is_alpha && c1 == 58 && is_sep && boundary_ok {
      return true
    }
  }
  false
}

///|
/// Detects whether `text` contains a host-local private filesystem path that
/// must never enter shared Git history on `__mission-control__`.
pub fn detect_private_path(text : String) -> String? {
  let lower = text.to_lower()
  if lower.contains("file://") {
    return Some("contains 'file://' local filesystem URI")
  }
  if text.contains("\\\\") {
    return Some("contains UNC network/local path")
  }
  if has_windows_drive_path(text) {
    return Some("contains Windows drive-letter local path")
  }
  let posix_prefixes : ReadOnlyArray[String] = [
    "/users/", "/home/", "/tmp/", "/var/", "/private/", "/etc/", "/opt/", "/root/",
    "/volumes/",
  ]
  for prefix in posix_prefixes {
    if lower.has_prefix(prefix) ||
      lower.contains(" " + prefix) ||
      lower.contains("\n" + prefix) ||
      lower.contains("\t" + prefix) ||
      lower.contains("\"" + prefix) ||
      lower.contains("'" + prefix) ||
      lower.contains("(" + prefix) ||
      lower.contains("=" + prefix) {
      return Some("contains host POSIX filesystem path ('\{prefix}')")
    }
  }
  if text.has_prefix("~/") ||
    text.contains(" ~/") ||
    text.has_prefix("../") ||
    text.contains(" ../") ||
    text.contains("/../") {
    return Some("contains home-relative or parent-traversal local path")
  }
  None
}

///|
/// Checks an attestation for host-local private filesystem paths across every
/// unconstrained textual field (`rationale`, `evidence_refs`, `actor`,
/// `target.artifact_name`, `scope.raw_tag`, and `signature` fields) before
/// publication to `attest/<YYYY>`.
pub fn private_path_violations(
  att : Attestation,
) -> ReadOnlyArray[PrivatePathViolation] {
  let out : Array[PrivatePathViolation] = []
  let check_field = (field : String, value : String) => {
    if detect_private_path(value) is Some(reason) {
      out.push({ field, value, reason, })
    }
  }
  check_field("actor", att.body.actor.as_str())
  match att.body.target {
    Artifact(artifact_name~, ..) =>
      check_field("target.artifact_name", artifact_name.as_str())
    Commit(..) | Release(..) => ()
  }
  match att.body.scope {
    UnrecognizedScope(raw_tag~) => check_field("scope.raw_tag", raw_tag)
    SmokePlatform(..)
    | Gate(..)
    | ChannelPublish(..)
    | ChannelPromotion(..)
    | FeatureFlag(..)
    | Custom(..) => ()
  }
  check_field("rationale", att.body.rationale.as_str())
  for idx, r in att.body.evidence_refs {
    check_field("evidence_refs[\{idx}]", r.as_str())
  }
  match att.signature {
    Unsigned => ()
    SshSig(principal~, namespace_name~, armored_sig~, ..) => {
      check_field("signature.principal", principal.as_str())
      check_field("signature.namespace", namespace_name.as_str())
      check_field("signature.armored_sig", armored_sig.as_str())
    }
    CiRunJobRef(workflow_run_id~, job_id~, job_name~, workflow_ref~, ..) => {
      check_field("signature.workflow_run_id", workflow_run_id.as_str())
      check_field("signature.job_id", job_id.as_str())
      check_field("signature.job_name", job_name.as_str())
      check_field("signature.workflow_ref", workflow_ref.as_str())
    }
    UnrecognizedSignature(raw_tag~) => check_field("signature.raw_tag", raw_tag)
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Reason why an attestation failed cryptographic, structural, or gate
/// verification (always fails closed).
#derive(Eq, Debug)
pub(all) enum AttestationRejectionReason {
  CanonicalDigestTampered
  UnsignedAttestationRefused
  UnrecognizedSignatureRefused(raw_tag~ : String)
  UnrecognizedScopeRefused(raw_tag~ : String)
  NamespaceMismatch(expected~ : String, actual~ : String)
  PrincipalMismatch(actor~ : String, principal~ : String)
  UntrustedSigner(principal~ : String)
  SignatureVerificationFailed(detail~ : String)
  CiJobNotSucceeded(job_name~ : String, detail~ : String)
  AuthorityInsufficient(required~ : AuthorityRole, actual~ : AuthorityRole)
  TargetMismatch
  ScopeMismatch
  DispositionMismatch
}

///|
/// Lifecycle verification status of one attestation at an explicit `now_ms`.
#derive(Eq, Debug)
pub(all) enum AttestationStatus {
  Active
  Expired(expired_at_ms~ : Int64)
  Revoked(revoked_by~ : AttestationId)
  Rejected(reason~ : AttestationRejectionReason)
}

///|
/// Performs structural, digest, unknown-variant, namespace, principal, and
/// caller-supplied cryptographic/CI proof verification on a single attestation.
pub fn verify_attestation_authenticity(
  att : Attestation,
  verify_proof : (Attestation) -> AttestationRejectionReason?,
) -> AttestationRejectionReason? {
  let recomputed = att.body.canonical_digest() catch {
    _ => return Some(CanonicalDigestTampered)
  }
  if recomputed != att.canonical_digest {
    return Some(CanonicalDigestTampered)
  }
  if att.body.scope is UnrecognizedScope(raw_tag~) {
    return Some(UnrecognizedScopeRefused(raw_tag~))
  }
  match att.signature {
    Unsigned => Some(UnsignedAttestationRefused)
    UnrecognizedSignature(raw_tag~) =>
      Some(UnrecognizedSignatureRefused(raw_tag~))
    SshSig(principal~, namespace_name~, ..) => {
      if namespace_name.as_str() != @app.attestation_ssh_namespace {
        return Some(
          NamespaceMismatch(
            expected=@app.attestation_ssh_namespace,
            actual=namespace_name.as_str(),
          ),
        )
      }
      if principal.as_str().to_lower() != att.body.actor.as_str() {
        return Some(
          PrincipalMismatch(
            actor=att.body.actor.as_str(),
            principal=principal.as_str(),
          ),
        )
      }
      verify_proof(att)
    }
    CiRunJobRef(..) => {
      if att.body.authority_role != CiVerifier {
        return Some(
          AuthorityInsufficient(
            required=CiVerifier,
            actual=att.body.authority_role,
          ),
        )
      }
      match att.body.scope {
        SmokePlatform(..) =>
          match att.body.disposition {
            Verified | Failed => verify_proof(att)
            Waived | Approved | Revoked(..) => Some(DispositionMismatch)
          }
        ChannelPublish(..) =>
          match att.body.disposition {
            Verified => verify_proof(att)
            Failed | Waived | Approved | Revoked(..) =>
              Some(DispositionMismatch)
          }
        _ => Some(ScopeMismatch)
      }
    }
  }
}

///|
/// Evaluates every attestation in an append-only log at `now_ms`.
///
/// Enforces first-seen immutability per `AttestationId`: subsequent records
/// reusing an already-seen ID are ignored so a forged or unsigned duplicate
/// appended later can never overwrite an `Active` record, and an unsigned
/// record prepended before a signed record can never borrow the later record's
/// signature (closes P1-2). Only authentically verified `Revoked(replaces~)`
/// records can revoke another attestation (preventing unsigned revocation DoS).
/// Expiry is enforced strictly (`now_ms >= expires_at_ms` -> `Expired`).
pub fn evaluate_attestation_log(
  log : ReadOnlyArray[Attestation],
  now_ms~ : Int64,
  verify_proof~ : (Attestation) -> AttestationRejectionReason?,
) -> Map[AttestationId, AttestationStatus] {
  let revocations : Map[AttestationId, AttestationId] = Map([])
  let auth_results : Map[AttestationId, AttestationRejectionReason?] = Map([])
  let first_records : Array[Attestation] = []
  for att in log {
    if auth_results.contains(att.id()) {
      continue
    }
    let rejection = verify_attestation_authenticity(att, verify_proof)
    auth_results[att.id()] = rejection
    first_records.push(att)
    if rejection is None && att.body.disposition is Revoked(replaces~) {
      let revocation_authorized = att.signature is SshSig(..) &&
        att.body.authority_role
        is (RepoAdmin | ReleaseManager | SecurityOfficer)
      let expired = match att.body.expires_at_ms {
        Some(exp) => now_ms >= exp
        None => false
      }
      if revocation_authorized && !expired && !revocations.contains(replaces) {
        revocations[replaces] = att.id()
      }
    }
  }
  let out : Map[AttestationId, AttestationStatus] = Map([])
  for att in first_records {
    let status : AttestationStatus = match auth_results.get(att.id()) {
      Some(Some(reason)) => Rejected(reason~)
      _ =>
        match revocations.get(att.id()) {
          Some(revoked_by) => Revoked(revoked_by~)
          None =>
            match att.body.expires_at_ms {
              Some(exp) if now_ms >= exp => Expired(expired_at_ms=exp)
              _ => Active
            }
        }
    }
    out[att.id()] = status
  }
  out
}

///|
/// Evaluates whether a specific attestation in `log` satisfies a gate requiring
/// exact target, scope, disposition allowlist, and authority role allowlist.
pub fn evaluate_attestation_for_gate(
  log : ReadOnlyArray[Attestation],
  attestation_id~ : AttestationId,
  expected_target~ : AttestationTarget,
  expected_scope~ : AttestationScope,
  allowed_dispositions~ : ReadOnlyArray[AttestationDisposition],
  allowed_roles~ : ReadOnlyArray[AuthorityRole],
  now_ms~ : Int64,
  verify_proof~ : (Attestation) -> AttestationRejectionReason?,
) -> AttestationStatus? {
  let statuses = evaluate_attestation_log(log, now_ms~, verify_proof~)
  let mut found : Attestation? = None
  for att in log {
    if att.id() == attestation_id {
      found = Some(att)
      break
    }
  }
  match found {
    None => None
    Some(att) => {
      let base_status = statuses
        .get(attestation_id)
        .unwrap_or(Rejected(reason=CanonicalDigestTampered))
      if base_status != Active {
        return Some(base_status)
      }
      if att.body.target != expected_target {
        return Some(Rejected(reason=TargetMismatch))
      }
      if att.body.scope != expected_scope {
        return Some(Rejected(reason=ScopeMismatch))
      }
      if !allowed_dispositions.iter().any(d => d == att.body.disposition) {
        return Some(Rejected(reason=DispositionMismatch))
      }
      if !allowed_roles.iter().any(r => r == att.body.authority_role) {
        let required = if allowed_roles.length() > 0 {
          allowed_roles[0]
        } else {
          RepoAdmin
        }
        return Some(
          Rejected(
            reason=AuthorityInsufficient(
              required~,
              actual=att.body.authority_role,
            ),
          ),
        )
      }
      Some(Active)
    }
  }
}

///|
pub extend AttestationError with Eq::{equal, not_equal}

///|
pub extend AttestationError with @debug.Debug::{to_repr}

///|
pub extend AttestationId with Eq::{equal, not_equal}

///|
pub extend AttestationId with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend AttestationId with Hash::{hash, hash_combine}

///|
pub extend AttestationId with Show::{output}

///|
pub extend AttestationId with @debug.Debug::{to_repr}

///|
pub extend ActorIdentity with Eq::{equal, not_equal}

///|
pub extend ActorIdentity with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend ActorIdentity with Hash::{hash, hash_combine}

///|
pub extend ActorIdentity with Show::{output}

///|
pub extend ActorIdentity with @debug.Debug::{to_repr}

///|
pub extend FlagKey with Eq::{equal, not_equal}

///|
pub extend FlagKey with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend FlagKey with Hash::{hash, hash_combine}

///|
pub extend FlagKey with Show::{output}

///|
pub extend FlagKey with @debug.Debug::{to_repr}

///|
pub extend ScopeNamespace with Eq::{equal, not_equal}

///|
pub extend ScopeNamespace with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend ScopeNamespace with Hash::{hash, hash_combine}

///|
pub extend ScopeNamespace with Show::{output}

///|
pub extend ScopeNamespace with @debug.Debug::{to_repr}

///|
pub extend ScopeName with Eq::{equal, not_equal}

///|
pub extend ScopeName with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend ScopeName with Hash::{hash, hash_combine}

///|
pub extend ScopeName with Show::{output}

///|
pub extend ScopeName with @debug.Debug::{to_repr}

///|
pub extend Sha256Digest with Eq::{equal, not_equal}

///|
pub extend Sha256Digest with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend Sha256Digest with Hash::{hash, hash_combine}

///|
pub extend Sha256Digest with Show::{output}

///|
pub extend Sha256Digest with @debug.Debug::{to_repr}

///|
pub extend GitCommitId with Eq::{equal, not_equal}

///|
pub extend GitCommitId with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend GitCommitId with Hash::{hash, hash_combine}

///|
pub extend GitCommitId with Show::{output}

///|
pub extend GitCommitId with @debug.Debug::{to_repr}

///|
pub extend NonEmptyText with Eq::{equal, not_equal}

///|
pub extend NonEmptyText with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend NonEmptyText with Hash::{hash, hash_combine}

///|
pub extend NonEmptyText with Show::{output}

///|
pub extend NonEmptyText with @debug.Debug::{to_repr}

///|
pub extend AttestationRationale with Eq::{equal, not_equal}

///|
pub extend AttestationRationale with Compare::{
  compare,
  op_lt,
  op_le,
  op_gt,
  op_ge,
}

///|
pub extend AttestationRationale with Hash::{hash, hash_combine}

///|
pub extend AttestationRationale with Show::{output}

///|
pub extend AttestationRationale with @debug.Debug::{to_repr}

///|
pub extend EvidenceRef with Eq::{equal, not_equal}

///|
pub extend EvidenceRef with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend EvidenceRef with Hash::{hash, hash_combine}

///|
pub extend EvidenceRef with Show::{output}

///|
pub extend EvidenceRef with @debug.Debug::{to_repr}

///|
pub extend AuthorityRole with Eq::{equal, not_equal}

///|
pub extend AuthorityRole with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend AuthorityRole with Hash::{hash, hash_combine}

///|
pub extend AuthorityRole with @debug.Debug::{to_repr}

///|
pub extend SmokePlatform with Eq::{equal, not_equal}

///|
pub extend SmokePlatform with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend SmokePlatform with Hash::{hash, hash_combine}

///|
pub extend SmokePlatform with @debug.Debug::{to_repr}

///|
pub extend GateKind with Eq::{equal, not_equal}

///|
pub extend GateKind with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend GateKind with Hash::{hash, hash_combine}

///|
pub extend GateKind with @debug.Debug::{to_repr}

///|
pub extend PolicyContext with Eq::{equal, not_equal}

///|
pub extend PolicyContext with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
pub extend PolicyContext with Hash::{hash, hash_combine}

///|
pub extend PolicyContext with @debug.Debug::{to_repr}

///|
pub extend AttestationTarget with Eq::{equal, not_equal}

///|
pub extend AttestationTarget with @debug.Debug::{to_repr}

///|
pub extend AttestationScope with Eq::{equal, not_equal}

///|
pub extend AttestationScope with @debug.Debug::{to_repr}

///|
pub extend AttestationDisposition with Eq::{equal, not_equal}

///|
pub extend AttestationDisposition with @debug.Debug::{to_repr}

///|
pub extend AttestationSignature with Eq::{equal, not_equal}

///|
pub extend AttestationSignature with @debug.Debug::{to_repr}

///|
pub extend AttestationBody with Eq::{equal, not_equal}

///|
pub extend AttestationBody with @debug.Debug::{to_repr}

///|
pub extend Attestation with Eq::{equal, not_equal}

///|
pub extend Attestation with @debug.Debug::{to_repr}

///|
pub extend PrivatePathViolation with Eq::{equal, not_equal}

///|
pub extend PrivatePathViolation with @debug.Debug::{to_repr}

///|
pub extend AttestationRejectionReason with Eq::{equal, not_equal}

///|
pub extend AttestationRejectionReason with @debug.Debug::{to_repr}

///|
pub extend AttestationStatus with Eq::{equal, not_equal}

///|
pub extend AttestationStatus with @debug.Debug::{to_repr}
