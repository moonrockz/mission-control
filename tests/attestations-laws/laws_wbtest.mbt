// Property-based laws and cross-target golden canonical digest vectors for
// first-class Mission Control Attestations (`ATT-1`, `P2-3`, `P3-1`).
//
// Runs identically across `wasm`, `wasm-gc`, `js`, and `native`.

///|
#derive(Debug)
priv struct CanonicalOrderCase {
  a : Int32
  b : Int32
}

///|
impl @quickcheck.Arbitrary for CanonicalOrderCase with fn arbitrary(_size, rs) {
  {
    a: rs.split().next_positive_int() % 10000,
    b: rs.split().next_positive_int() % 10000,
  }
}

///|
impl @shrink.Shrink for CanonicalOrderCase with fn shrink(self) {
  let out : Array[CanonicalOrderCase] = []
  if self.a > 0 {
    out.push({ ..self, a: self.a / 2, })
  }
  if self.b > 0 {
    out.push({ ..self, b: self.b / 2, })
  }
  out.iter()
}

///|
#derive(Debug)
priv struct FutureTagCase {
  n : Int32
}

///|
impl @quickcheck.Arbitrary for FutureTagCase with fn arbitrary(_size, rs) {
  { n: 1 + rs.split().next_positive_int() % 200, }
}

///|
impl @shrink.Shrink for FutureTagCase with fn shrink(self) {
  if self.n > 1 {
    [{ n: self.n - 1, }].iter()
  } else {
    [].iter()
  }
}

///|
#derive(Debug)
priv struct ExpiryDeltaCase {
  delta : Int32
}

///|
impl @quickcheck.Arbitrary for ExpiryDeltaCase with fn arbitrary(_size, rs) {
  { delta: rs.split().next_positive_int() % 100000, }
}

///|
impl @shrink.Shrink for ExpiryDeltaCase with fn shrink(self) {
  if self.delta > 0 {
    [{ delta: self.delta / 2, }].iter()
  } else {
    [].iter()
  }
}

///|
fn build_golden_body() -> @state_store.AttestationBody raise {
  @state_store.AttestationBody(
    id=@state_store.AttestationId("att-golden-2026-001"),
    actor=@state_store.ActorIdentity("github:Damian"),
    authority_role=RepoAdmin,
    target=Release(
      version=@contracts.Version("0.19.0"),
      commit_sha=@state_store.GitCommitId(
        "0123456789abcdef0123456789abcdef01234567",
      ),
      artifact_digest=@state_store.Sha256Digest(
        "sha256:fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210",
      ),
    ),
    scope=ChannelPromotion(from=Preview, to=Stable),
    disposition=Approved,
    policy_context=Pre1_0,
    rationale=@state_store.AttestationRationale(
      "Promote v0.19.0 after async macOS and Windows smoke passed",
    ),
    evidence_refs=[
      @state_store.EvidenceRef(
        "https://github.com/moonrockz/mission-control/actions/runs/42001",
      ),
    ],
    issued_at_ms=1764720000000L,
    expires_at_ms=Some(1764806400000L),
  )
}

///|
test "golden canonical JSON and mc-attest-v1 SHA-256 digest agree across all four targets" {
  let body = build_golden_body()
  let expected_json = "{\"actor\":\"github:damian\",\"authority_role\":\"RepoAdmin\",\"disposition\":\"Approved\",\"evidence_refs\":[\"https://github.com/moonrockz/mission-control/actions/runs/42001\"],\"expires_at_ms\":\"1764806400000\",\"id\":\"att-golden-2026-001\",\"issued_at_ms\":\"1764720000000\",\"policy_context\":\"Pre1_0\",\"rationale\":\"Promote v0.19.0 after async macOS and Windows smoke passed\",\"schema_version\":1,\"scope\":{\"ChannelPromotion\":{\"from\":\"Preview\",\"to\":\"Stable\"}},\"target\":{\"Release\":{\"artifact_digest\":\"sha256:fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210\",\"commit_sha\":\"0123456789abcdef0123456789abcdef01234567\",\"version\":\"0.19.0\"}}}"
  @expect.expect(body.canonical_json()).to_equal(expected_json)
  // Independent SHA-256 of UTF-8("mc-attest-v1\n" + expected_json), verified
  // externally via Python hashlib.sha256.
  let expected_digest = "sha256:8a1eb7435e448d9d409973026e93971d3d2915f5808dfc2381cc6a3ab292bfcb"
  let actual = body.canonical_digest().as_str()
  @expect.expect(actual).to_equal(expected_digest)
  let att = @state_store.Attestation::create_unsigned(body)
  @expect.expect(att.signing_payload()).to_equal("mc-attest-v1:" + actual)
  // Round-trip through WireAttestation JSON preserves canonical digest exactly.
  let wire_json = att.to_wire().to_json()
  let decoded_wire : @app.WireAttestation = @json.from_json(wire_json)
  let decoded = @state_store.Attestation::from_wire(decoded_wire)
  @expect.expect(decoded).to_equal(att)
}

///|
test "law: canonical_json_stringify is invariant under object key insertion order" {
  @expect.for_all(
    (c : CanonicalOrderCase) => {
      let j1 = Json::object({
        "zeta": Json::string("v\{c.a}"),
        "alpha": Json::string("v\{c.b}"),
        "middle": Json::object({
          "y": @json.to_json(c.a),
          "x": @json.to_json(c.b),
        }),
      })
      let j2 = Json::object({
        "middle": Json::object({
          "x": @json.to_json(c.b),
          "y": @json.to_json(c.a),
        }),
        "alpha": Json::string("v\{c.b}"),
        "zeta": Json::string("v\{c.a}"),
      })
      let c1 = @state_store.canonical_json_stringify(j1)
      let c2 = @state_store.canonical_json_stringify(j2)
      @expect.expect(c1).to_equal(c2)
    },
    seed=20260301UL,
  )
}

///|
test "law: unknown future signature and scope variants decode cleanly and always fail closed" {
  let body = build_golden_body()
  let key_fp = @state_store.Sha256Digest("sha256:" + "a".repeat(64))
  let valid_att = @state_store.Attestation::with_signature(
    body,
    SshSig(
      key_fingerprint=key_fp,
      principal=@state_store.NonEmptyText("github:damian"),
      namespace_name=@state_store.NonEmptyText(@app.attestation_ssh_namespace),
      armored_sig=@state_store.NonEmptyText(
        "-----BEGIN SSH SIGNATURE-----\nOK\n-----END SSH SIGNATURE-----",
      ),
    ),
  )
  @expect.for_all(
    (c : FutureTagCase) => {
      let future_sig_tag = "SigstoreV\{c.n}"
      let future_scope_tag = "FutureGateV\{c.n}"
      let future_sig_wire : @app.WireAttestationSignature = @json.from_json(
        @json.parse("{\"\{future_sig_tag}\":{\"v\":\{c.n}}}"),
      )
      let future_scope_wire : @app.WireAttestationScope = @json.from_json(
        @json.parse("{\"\{future_scope_tag}\":{\"v\":\{c.n}}}"),
      )
      @expect.expect(future_sig_wire).to_equal(
        @app.WireAttestationSignature::UnrecognizedSignature(
          raw_tag=future_sig_tag,
        ),
      )
      @expect.expect(future_scope_wire).to_equal(
        @app.WireAttestationScope::UnrecognizedScope(raw_tag=future_scope_tag),
      )
      // A stream containing both a valid SshSig record and a future record
      // decodes cleanly; the valid record stays Active while the future record
      // fails closed even under an always-accepting verifier.
      let future_body = @state_store.AttestationBody(
        id=@state_store.AttestationId("att-future-\{c.n}"),
        actor=@state_store.ActorIdentity("github:damian"),
        authority_role=RepoAdmin,
        target=body.target(),
        scope=UnrecognizedScope(raw_tag=future_scope_tag),
        disposition=Approved,
        policy_context=Pre1_0,
        rationale=@state_store.AttestationRationale("future scope record"),
        evidence_refs=[],
        issued_at_ms=1764720000000L,
        expires_at_ms=None,
      )
      let future_att = @state_store.Attestation::with_signature(
        future_body,
        UnrecognizedSignature(raw_tag=future_sig_tag),
      )
      let statuses = @state_store.evaluate_attestation_log(
        [valid_att, future_att],
        now_ms=1764720000500L,
        verify_proof=_ => None,
      )
      @expect.expect(statuses.get(valid_att.id())).to_equal(Some(Active))
      let f_status = statuses.get(future_att.id())
      @expect.expect(f_status is Some(Rejected(..))).to_equal(true)
    },
    count=30U,
    seed=20260302UL,
  )
}

///|
test "law: expired attestations never evaluate as Active at or after expires_at_ms" {
  let body = build_golden_body()
  let key_fp = @state_store.Sha256Digest("sha256:" + "d".repeat(64))
  let sig : @state_store.AttestationSignature = SshSig(
    key_fingerprint=key_fp,
    principal=@state_store.NonEmptyText("github:damian"),
    namespace_name=@state_store.NonEmptyText(@app.attestation_ssh_namespace),
    armored_sig=@state_store.NonEmptyText(
      "-----BEGIN SSH SIGNATURE-----\nOK\n-----END SSH SIGNATURE-----",
    ),
  )
  let att = @state_store.Attestation::with_signature(body, sig)
  @expect.for_all(
    (c : ExpiryDeltaCase) => {
      let now_after = 1764806400000L + c.delta.to_int64()
      let statuses = @state_store.evaluate_attestation_log(
        [att],
        now_ms=now_after,
        verify_proof=_ => None,
      )
      @expect.expect(statuses.get(att.id())).to_equal(
        Some(Expired(expired_at_ms=1764806400000L)),
      )
    },
    seed=20260303UL,
  )
}

///|
test "law: duplicate AttestationId records before or after a signed record enforce first-seen immutability (P1-2)" {
  let valid_body = build_golden_body()
  let forged_body = @state_store.AttestationBody(
    id=valid_body.id(),
    actor=valid_body.actor(),
    authority_role=RepoAdmin,
    target=valid_body.target(),
    scope=Gate(gate=Release),
    disposition=Approved,
    policy_context=Pre1_0,
    rationale=@state_store.AttestationRationale("Forged body reusing ID"),
    evidence_refs=[],
    issued_at_ms=1764720000000L,
    expires_at_ms=Some(1764806400000L),
  )
  let key_fp = @state_store.Sha256Digest("sha256:" + "d".repeat(64))
  let sig : @state_store.AttestationSignature = SshSig(
    key_fingerprint=key_fp,
    principal=@state_store.NonEmptyText("github:damian"),
    namespace_name=@state_store.NonEmptyText(@app.attestation_ssh_namespace),
    armored_sig=@state_store.NonEmptyText(
      "-----BEGIN SSH SIGNATURE-----\nOK\n-----END SSH SIGNATURE-----",
    ),
  )
  let valid_att = @state_store.Attestation::with_signature(valid_body, sig)
  let unsigned_dup = @state_store.Attestation::create_unsigned(forged_body)

  // Case 1: Unsigned duplicate appended AFTER valid signed record cannot DoS it.
  let after_statuses = @state_store.evaluate_attestation_log(
    [valid_att, unsigned_dup],
    now_ms=1764720000500L,
    verify_proof=_ => None,
  )
  @expect.expect(after_statuses.get(valid_att.id())).to_equal(Some(Active))

  // Case 2: Unsigned forged record BEFORE valid signed record cannot borrow the
  // later signature or elevate forged body to Active!
  let before_statuses = @state_store.evaluate_attestation_log(
    [unsigned_dup, valid_att],
    now_ms=1764720000500L,
    verify_proof=_ => None,
  )
  let before_st = before_statuses.get(valid_att.id())
  @expect.expect(before_st is Some(Rejected(reason=UnsignedAttestationRefused))).to_equal(
    true,
  )
}
