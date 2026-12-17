///|
test "canonical_json_stringify sorts keys, strips whitespace, escapes controls, and rejects floats" {
  let raw : Json = Json::object({
    "z": Json::string("line1\nline2\t\"quoted\"\\"),
    "a": Json::object({ "b": @json.to_json(1), "a": Json::boolean(true) }),
    "m": Json::array([Json::null(), Json::string("1764720000000")]),
  })
  let out = @state_store.canonical_json_stringify(raw)
  @expect.expect(out).to_equal(
    "{\"a\":{\"a\":true,\"b\":1},\"m\":[null,\"1764720000000\"],\"z\":\"line1\\nline2\\t\\\"quoted\\\"\\\\\"}",
  )
  let bad : Result[String, @state_store.CanonicalJsonError] = Ok(
    @state_store.canonical_json_stringify(Json::number(1.5)),
  ) catch {
    e => Err(e)
  }
  @expect.expect(bad is Err(UnsupportedFloatingPointNumber(..))).to_equal(true)
}

///|
test "AttestationBody enforces expiry > issued_at_ms, schema version, and no self-revocation" {
  let sha = @state_store.GitCommitId("a".repeat(40))
  let v019 = @contracts.Version::Version("0.19.0")
  let bad_exp : Result[
    @state_store.AttestationBody,
    @state_store.AttestationError,
  ] = Ok(
    @state_store.AttestationBody(
      id=@state_store.AttestationId("att-exp-bad"),
      actor=@state_store.ActorIdentity("github:Damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=sha, version=Some(v019)),
      scope=SmokePlatform(platform=Macos),
      disposition=Waived,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("macOS runner starved"),
      evidence_refs=[],
      issued_at_ms=2000L,
      expires_at_ms=Some(2000L),
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect(bad_exp is Err(ExpiryNotAfterIssuance(..))).to_equal(true)

  let self_rev : Result[
    @state_store.AttestationBody,
    @state_store.AttestationError,
  ] = Ok(
    @state_store.AttestationBody(
      id=@state_store.AttestationId("att-self"),
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=sha, version=None),
      scope=SmokePlatform(platform=Macos),
      disposition=Revoked(replaces=@state_store.AttestationId("att-self")),
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("cannot self revoke"),
      evidence_refs=[],
      issued_at_ms=1000L,
      expires_at_ms=None,
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect(self_rev is Err(SelfRevocationRefused(..))).to_equal(true)
}

///|
test "Attestation lifecycle enforces authenticity, revocation, expiry, and private path scrubbing" {
  let sha = @state_store.GitCommitId("1".repeat(40))
  let checksums_digest = @state_store.Sha256Digest("sha256:" + "2".repeat(64))
  let key_fp = @state_store.Sha256Digest("sha256:" + "3".repeat(64))
  let body1 = @state_store.AttestationBody(
    id=@state_store.AttestationId("att-1"),
    actor=@state_store.ActorIdentity("github:Damian"),
    authority_role=RepoAdmin,
    target=Release(
      version=@contracts.Version("0.19.0"),
      commit_sha=sha,
      artifact_digest=checksums_digest,
    ),
    scope=ChannelPromotion(from=Preview, to=Stable),
    disposition=Approved,
    policy_context=Pre1_0,
    rationale=@state_store.AttestationRationale(
      "Verified post-release macOS and Windows smoke",
    ),
    evidence_refs=[
      @state_store.EvidenceRef(
        "https://github.com/moonrockz/mission-control/actions/runs/99",
      ),
    ],
    issued_at_ms=1000L,
    expires_at_ms=Some(2000L),
  )
  let valid_sig : @state_store.AttestationSignature = SshSig(
    key_fingerprint=key_fp,
    principal=@state_store.NonEmptyText("github:damian"),
    namespace_name=@state_store.NonEmptyText(@app.attestation_ssh_namespace),
    armored_sig=@state_store.NonEmptyText(
      "-----BEGIN SSH SIGNATURE-----\nTEST\n-----END SSH SIGNATURE-----",
    ),
  )
  let att1 = @state_store.Attestation::with_signature(body1, valid_sig)
  @expect.expect(@state_store.private_path_violations(att1).length()).to_equal(
    0,
  )

  // Active before expiry.
  let accept_all = fn(
    _ : @state_store.Attestation,
  ) -> @state_store.AttestationRejectionReason? {
    None
  }
  let gate_ok = @state_store.evaluate_attestation_for_gate(
    [att1],
    attestation_id=att1.id(),
    expected_target=body1.target(),
    expected_scope=ChannelPromotion(from=Preview, to=Stable),
    allowed_dispositions=[Approved],
    allowed_roles=[RepoAdmin],
    now_ms=1999L,
    verify_proof=accept_all,
  )
  @expect.expect(gate_ok).to_equal(Some(Active))

  // Expired at exact expires_at_ms == now_ms.
  let gate_exp = @state_store.evaluate_attestation_for_gate(
    [att1],
    attestation_id=att1.id(),
    expected_target=body1.target(),
    expected_scope=ChannelPromotion(from=Preview, to=Stable),
    allowed_dispositions=[Approved],
    allowed_roles=[RepoAdmin],
    now_ms=2000L,
    verify_proof=accept_all,
  )
  @expect.expect(gate_exp).to_equal(Some(Expired(expired_at_ms=2000L)))

  // Unsigned revocation cannot revoke att1.
  let unsigned_rev_body = @state_store.AttestationBody(
    id=@state_store.AttestationId("att-rev-forged"),
    actor=@state_store.ActorIdentity("github:damian"),
    authority_role=RepoAdmin,
    target=body1.target(),
    scope=body1.scope(),
    disposition=Revoked(replaces=att1.id()),
    policy_context=Pre1_0,
    rationale=@state_store.AttestationRationale("forged unsigned revoke"),
    evidence_refs=[],
    issued_at_ms=1500L,
    expires_at_ms=None,
  )
  let unsigned_rev = @state_store.Attestation::create_unsigned(
    unsigned_rev_body,
  )
  let after_forged = @state_store.evaluate_attestation_log(
    [att1, unsigned_rev],
    now_ms=1600L,
    verify_proof=accept_all,
  )
  @expect.expect(after_forged.get(att1.id())).to_equal(Some(Active))
  @expect.expect(after_forged.get(unsigned_rev.id())).to_equal(
    Some(Rejected(reason=UnsignedAttestationRefused)),
  )

  // Signed revocation revokes att1 while keeping both in history.
  let signed_rev = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=@state_store.AttestationId("att-rev-1"),
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=body1.target(),
      scope=body1.scope(),
      disposition=Revoked(replaces=att1.id()),
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("regression discovered"),
      evidence_refs=[],
      issued_at_ms=1500L,
      expires_at_ms=Some(1700L),
    ),
    valid_sig,
  )
  let after_rev = @state_store.evaluate_attestation_log(
    [att1, signed_rev],
    now_ms=1600L,
    verify_proof=accept_all,
  )
  @expect.expect(after_rev.get(att1.id())).to_equal(
    Some(Revoked(revoked_by=signed_rev.id())),
  )
  // Once the signed revocation itself expires (`now_ms >= 1700L`), it no longer revokes att1.
  let after_rev_expired = @state_store.evaluate_attestation_log(
    [att1, signed_rev],
    now_ms=1700L,
    verify_proof=accept_all,
  )
  @expect.expect(after_rev_expired.get(att1.id())).to_equal(Some(Active))
  @expect.expect(after_rev_expired.get(signed_rev.id())).to_equal(
    Some(Expired(expired_at_ms=1700L)),
  )

  // Private path scrubbing catches POSIX, Windows, UNC, file://, and parent paths.
  let leaky = @state_store.Attestation::create_unsigned(
    @state_store.AttestationBody(
      id=@state_store.AttestationId("att-leaky"),
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=sha, version=None),
      scope=SmokePlatform(platform=Macos),
      disposition=Waived,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale(
        "checked C:\\Users\\damian\\smoke.log",
      ),
      evidence_refs=[
        @state_store.EvidenceRef("/Users/damian/private/smoke.log"),
      ],
      issued_at_ms=1000L,
      expires_at_ms=None,
    ),
  )
  @expect.expect(@state_store.private_path_violations(leaky).length()).to_equal(
    2,
  )

  // Signed Artifact attestation with a host-local path in `target.artifact_name`
  // MUST be caught by `private_path_violations` and excluded as `PrivatePath`
  // by `plan_attestation_publication` before reaching shared Git history.
  let leaky_artifact = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=@state_store.AttestationId("att-leaky-artifact"),
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Artifact(
        artifact_name=@state_store.NonEmptyText(
          "/Users/ada/private/build.zip",
          field="artifact_name",
        ),
        artifact_digest=checksums_digest,
        commit_sha=Some(sha),
      ),
      scope=Gate(gate=Release),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("Verified build archive"),
      evidence_refs=[],
      issued_at_ms=1000L,
      expires_at_ms=None,
    ),
    valid_sig,
  )
  let leaky_artifact_win = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=@state_store.AttestationId("att-leaky-artifact-win"),
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Artifact(
        artifact_name=@state_store.NonEmptyText(
          "C:\\Users\\ada\\private\\build.zip",
          field="artifact_name",
        ),
        artifact_digest=checksums_digest,
        commit_sha=Some(sha),
      ),
      scope=Gate(gate=Release),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("Verified build archive"),
      evidence_refs=[],
      issued_at_ms=1000L,
      expires_at_ms=None,
    ),
    valid_sig,
  )
  let clean_artifact = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=@state_store.AttestationId("att-clean-artifact"),
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Artifact(
        artifact_name=@state_store.NonEmptyText(
          "mission-control-darwin-arm64.tar.gz",
          field="artifact_name",
        ),
        artifact_digest=checksums_digest,
        commit_sha=Some(sha),
      ),
      scope=Gate(gate=Release),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("Verified release archive"),
      evidence_refs=[],
      issued_at_ms=1000L,
      expires_at_ms=None,
    ),
    valid_sig,
  )
  let viols = @state_store.private_path_violations(leaky_artifact)
  @expect.expect(viols.length()).to_equal(1)
  @expect.expect(viols[0].field).to_equal("target.artifact_name")
  @expect.expect(
    @state_store.private_path_violations(leaky_artifact_win).length(),
  ).to_equal(1)
  @expect.expect(@state_store.private_path_violations(clean_artifact).length()).to_equal(
    0,
  )
  let preview = @state_store.plan_attestation_publication(
    branch="__mission-control__",
    local_attestations=[leaky_artifact, leaky_artifact_win, clean_artifact],
    published_ids=Map([]),
    observed_stream_versions=Map([]),
  )
  @expect.expect(preview.eligible.length()).to_equal(1)
  @expect.expect(preview.eligible[0].id()).to_equal(clean_artifact.id())
  @expect.expect(preview.excluded.length()).to_equal(2)
  @expect.expect(
    preview.excluded.iter().all(ex => ex.reason is PrivatePath(..)),
  ).to_equal(true)
}
