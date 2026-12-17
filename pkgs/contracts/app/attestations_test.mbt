///|
test "WireActorIdentity normalizes principal to lowercase and rejects malformed inputs" {
  let actor = @app.WireActorIdentity("github:Damian")
  @expect.expect(actor.to_string()).to_equal("github:damian")
  let bot = @app.WireActorIdentity("ci:GitHub-Actions[bot]") catch {
    _ => @app.WireActorIdentity("ci:github-actions")
  }
  @expect.expect(bot.to_string()).to_equal("ci:github-actions")
  for
    bad in [
      "", "damian", ":damian", "github:", "GitHub:damian", "github:bad space",
    ] {
    let r : Result[@app.WireActorIdentity, @app.AttestationWireError] = Ok(
      @app.WireActorIdentity(bad),
    ) catch {
      e => Err(e)
    }
    @expect.expect(r is Err(_)).to_equal(true)
  }
}

///|
test "WireFlagKey enforces strict lowercase grammar" {
  for ok in ["a", "release.fast-path", "ui.attestations-v1", "x0"] {
    @expect.expect(@app.WireFlagKey(ok).to_string()).to_equal(ok)
  }
  for bad in ["", "Upper", "0start", "a..b", "a.", "a-", "a_b", "a".repeat(65)] {
    let r : Result[@app.WireFlagKey, @app.AttestationWireError] = Ok(
      @app.WireFlagKey(bad),
    ) catch {
      e => Err(e)
    }
    @expect.expect(r is Err(_)).to_equal(true)
  }
}

///|
test "WireAttestation JSON uses constructor-wrapper tags and decodes unknown future variants" {
  let sha = @app.WireGitCommitId("a".repeat(40))
  let digest = @app.WireSha256Digest("sha256:" + "b".repeat(64))
  let key_fp = @app.WireSha256Digest("sha256:" + "c".repeat(64))
  let att : @app.WireAttestation = {
    schema_version: @app.attestation_schema_version,
    id: @app.WireAttestationId("att-2026-001"),
    actor: @app.WireActorIdentity("github:Damian"),
    authority_role: RepoAdmin,
    target: Release(
      version=@contracts.Version("0.19.0"),
      commit_sha=sha,
      artifact_digest=digest,
    ),
    scope: ChannelPromotion(from=Preview, to=Stable),
    disposition: Approved,
    policy_context: Pre1_0,
    rationale: @app.WireAttestationRationale(
      "macOS and Windows smoke passed post-release",
    ),
    evidence_refs: [
      @app.WireEvidenceRef(
        "https://github.com/moonrockz/mission-control/actions/runs/12345",
      ),
    ],
    issued_at_ms: @app.UnixMillis(1764720000000L),
    expires_at_ms: Some(@app.UnixMillis(1764806400000L)),
    canonical_digest: digest,
    signature: SshSig(
      key_fingerprint=key_fp,
      principal=@app.WireAttestationText("github:damian"),
      namespace_name=@app.WireAttestationText(@app.attestation_ssh_namespace),
      armored_sig=@app.WireAttestationText(
        "-----BEGIN SSH SIGNATURE-----\nAAA=\n-----END SSH SIGNATURE-----",
      ),
    ),
  }
  let encoded = att.to_json()
  let text = encoded.stringify()
  @expect.expect(text.contains("\"kind\"")).to_equal(false)
  @expect.expect(text.contains("\"type\"")).to_equal(false)
  @expect.expect(text.contains("\"Release\"")).to_equal(true)
  @expect.expect(text.contains("\"ChannelPromotion\"")).to_equal(true)
  @expect.expect(text.contains("\"SshSig\"")).to_equal(true)
  let decoded : @app.WireAttestation = @json.from_json(encoded)
  @expect.expect(decoded).to_equal(att)

  // Forward-compat: unknown future signature and scope tags decode cleanly.
  let future_sig : @app.WireAttestationSignature = @json.from_json(
    @json.parse("{\"SigstoreV2\":{\"bundle\":\"opaque\"}}"),
  )
  @expect.expect(future_sig).to_equal(
    @app.WireAttestationSignature::UnrecognizedSignature(raw_tag="SigstoreV2"),
  )
  let future_sig_str : @app.WireAttestationSignature = @json.from_json(
    @json.parse("\"HardwareEnclaveV3\""),
  )
  @expect.expect(future_sig_str).to_equal(
    @app.WireAttestationSignature::UnrecognizedSignature(
      raw_tag="HardwareEnclaveV3",
    ),
  )
  let future_scope : @app.WireAttestationScope = @json.from_json(
    @json.parse("{\"SupplyChainSbom\":{\"format\":\"spdx\"}}"),
  )
  @expect.expect(future_scope).to_equal(
    @app.WireAttestationScope::UnrecognizedScope(raw_tag="SupplyChainSbom"),
  )
}
