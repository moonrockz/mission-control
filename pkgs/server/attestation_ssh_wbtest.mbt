// Native cross-platform SSH signing and verification tests (Task 3.3, `ATT-1`,
// `SEC-1`, `P3-3`).
//
// Exercises real `ssh-keygen -Y sign` and `ssh-keygen -Y verify`, lowercase
// principal matching against `origin/main:.config/mission-control-signers`,
// working-tree tamper resistance, OpenSSH < 8.2 rejection, and key-path escape
// rejection.

///|
test "parse_openssh_version and check_openssh_version_output enforce OpenSSH >= 8.2" {
  assert_eq(
    parse_openssh_version("OpenSSH_9.9p2, LibreSSL 3.3.6"),
    Some((9, 9)),
  )
  assert_eq(
    parse_openssh_version("OpenSSH_for_Windows_8.1p1, LibreSSL 3.0.2"),
    Some((8, 1)),
  )
  assert_eq(
    parse_openssh_version("OpenSSH_for_Windows_9.5p1, LibreSSL 3.8.2"),
    Some((9, 5)),
  )
  let ok = check_openssh_version_output("OpenSSH_8.2p1, OpenSSL 1.1.1")
  assert_eq(ok, (8, 2))
  let too_old : Result[(Int32, Int32), SshAttestationError] = Ok(
    check_openssh_version_output("OpenSSH_for_Windows_8.1p1, LibreSSL 3.0.2"),
  ) catch {
    e => Err(e)
  }
  assert_true(too_old is Err(OpenSshTooOld(found="8.1", required="8.2")))
  let bad_path : Result[Unit, SshAttestationError] = Ok(
    validate_ssh_key_path("/tmp/keys/../../etc/passwd"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_path is Err(InvalidKeyPath(..)))
}

///|
async test "native ssh-keygen -Y signs and verifies against origin/main signers with lowercase principal normalization" {
  with_limited_folder("mc-ssh-attest-", async fn(tmp) {
    let platform = test_platform()
    let signer = NativeSshAttestationSigner()
    let (major, minor) = signer.check_openssh()
    assert_true(major > 8 || (major == 8 && minor >= 2))

    // Generate two real temporary Ed25519 keypairs (trusted + untrusted).
    let trusted_key = below(tmp, "trusted_ed25519")
    let untrusted_key = below(tmp, "untrusted_ed25519")
    let (k1, _, ke1) = @process.collect_output("ssh-keygen", [
      "-t", "ed25519", "-N", "", "-C", "trusted@test", "-f", trusted_key,
    ])
    assert_eq(k1, 0, msg=ke1.text())
    let (k2, _, ke2) = @process.collect_output("ssh-keygen", [
      "-t", "ed25519", "-N", "", "-C", "untrusted@test", "-f", untrusted_key,
    ])
    assert_eq(k2, 0, msg=ke2.text())
    let trusted_pub = @fs.read_file(trusted_key + ".pub")
      .text()
      .trim()
      .to_owned()
    let untrusted_pub = @fs.read_file(untrusted_key + ".pub")
      .text()
      .trim()
      .to_owned()

    // Create bare origin + clone with `.config/mission-control-signers` on `origin/main`.
    let (clone_a, _) = init_bare_and_two_clones(tmp)
    let cfg_dir = below(clone_a.to_string(), ".config")
    @fs.mkdir(cfg_dir)
    // Intentionally write mixed-case principal in signers file and mixed-case
    // actor on attestation to verify lowercase normalization (P3-3).
    @fs.write_file(
      below(cfg_dir, "mission-control-signers"),
      "github:Damian namespaces=\"mission-control-attestation\" \{trusted_pub}\n",
    )
    run_git(clone_a.to_string(), ["add", ".config/mission-control-signers"])
    run_git(clone_a.to_string(), ["commit", "-m", "add trusted signers"])
    run_git(clone_a.to_string(), ["push", "origin", "main"])

    // Tamper working-tree signers file by adding untrusted_pub (must be ignored
    // because verifier reads strictly from `origin/main`!).
    @fs.write_file(
      below(cfg_dir, "mission-control-signers"),
      "github:damian namespaces=\"mission-control-attestation\" \{trusted_pub}\ngithub:damian namespaces=\"mission-control-attestation\" \{untrusted_pub}\n",
    )
    let origin_signers = signer.read_origin_main_signers(repo_dir=clone_a)
    assert_false(origin_signers.contains(untrusted_pub))

    // Construct an attestation with mixed-case actor `github:DAMIAN`.
    let body = @state_store.AttestationBody(
      id=@state_store.AttestationId("att-ssh-real-1"),
      actor=@state_store.ActorIdentity("github:DAMIAN"),
      authority_role=RepoAdmin,
      target=Release(
        version=@contracts.Version::Version("0.19.0"),
        commit_sha=@state_store.GitCommitId("f".repeat(40)),
        artifact_digest=@state_store.Sha256Digest("sha256:" + "e".repeat(64)),
      ),
      scope=ChannelPromotion(from=Preview, to=Stable),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale(
        "Promote v0.19.0 after passing cross-OS smoke",
      ),
      evidence_refs=[],
      issued_at_ms=1780272000000L,
      expires_at_ms=Some(1780358400000L),
    )
    let unsigned = @state_store.Attestation::create_unsigned(body)

    // Unsigned attestation is refused fail-closed.
    assert_eq(
      signer.verify(att=unsigned, signers_content=origin_signers),
      Some(@state_store.AttestationRejectionReason::UnsignedAttestationRefused),
    )

    // Real detached SSH signing with trusted key succeeds verification.
    let signed = signer.sign(att=unsigned, key_path=trusted_key)
    assert_eq(signer.verify(att=signed, signers_content=origin_signers), None)

    // Signing with untrusted key (even though added to working tree!) fails closed.
    let rogue_signed = signer.sign(att=unsigned, key_path=untrusted_key)
    let rogue_verdict = signer.verify(
      att=rogue_signed,
      signers_content=origin_signers,
    )
    assert_true(rogue_verdict is Some(UntrustedSigner(..)))

    // Attaching valid signature from body1 onto a modified body2 fails closed.
    let tampered_body = @state_store.AttestationBody(
      id=@state_store.AttestationId("att-ssh-real-1"),
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=body.target(),
      scope=body.scope(),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("tampered rationale"),
      evidence_refs=[],
      issued_at_ms=1780272000000L,
      expires_at_ms=Some(1780358400000L),
    )
    let tampered_att = @state_store.Attestation::with_signature(
      tampered_body,
      signed.signature(),
    )
    let tampered_verdict = signer.verify(
      att=tampered_att,
      signers_content=origin_signers,
    )
    assert_true(tampered_verdict is Some(_))

    // Tab-separated allowed_signers lines also parse and verify cleanly (P2-5).
    let tab_signers = "github:Damian\tnamespaces=\"mission-control-attestation\"\t\{trusted_pub}\n"
    assert_eq(signer.verify(att=signed, signers_content=tab_signers), None)
    ignore(platform)
  })
}
