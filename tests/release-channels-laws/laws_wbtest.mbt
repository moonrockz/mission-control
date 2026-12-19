// Four-target (`wasm`, `wasm-gc`, `js`, `native`) property-based laws for
// `release/ledger` read-path attestation verification and dynamic runtime
// effective channel resolution (Wave 3 Task 4.1, P1-1, P1-4).

///|
#derive(Debug)
priv struct ForgedEventCase {
  patch : Int32
  use_macos : Bool
  include_unsigned_attestation : Bool
}

///|
impl @quickcheck.Arbitrary for ForgedEventCase with fn arbitrary(_size, rs) {
  {
    patch: rs.split().next_positive_int() % 100,
    use_macos: rs.split().next_positive_int() % 2 == 0,
    include_unsigned_attestation: rs.split().next_positive_int() % 2 == 0,
  }
}

///|
impl @shrink.Shrink for ForgedEventCase with fn shrink(self) {
  if self.patch > 0 {
    [{ ..self, patch: self.patch / 2, }].iter()
  } else {
    [].iter()
  }
}

///|
fn valid_ssh_sig() -> @state_store.AttestationSignature raise {
  SshSig(
    key_fingerprint=@state_store.Sha256Digest("sha256:" + "a".repeat(64)),
    principal=@state_store.NonEmptyText("github:damian"),
    namespace_name=@state_store.NonEmptyText(@app.attestation_ssh_namespace),
    armored_sig=@state_store.NonEmptyText(
      "-----BEGIN SSH SIGNATURE-----\nVALID\n-----END SSH SIGNATURE-----",
    ),
  )
}

///|
test "law (P1-1): forged unsigned Passed or ReleasePromoted events NEVER unlock promotion or elevate channel" {
  let sha = @state_store.GitCommitId("1".repeat(40))
  let digest = @state_store.Sha256Digest("sha256:" + "2".repeat(64))
  @expect.for_all(
    (c : ForgedEventCase) => {
      let v = @contracts.Version::Version("0.19.\{c.patch}")
      let pub_att_id = @state_store.AttestationId("att-pub-preview-\{c.patch}")
      let forged_pub_stable_id = @state_store.AttestationId(
        "att-forged-pub-stable-\{c.patch}",
      )
      let forged_verif_att_id = @state_store.AttestationId(
        "att-forged-verif-\{c.patch}",
      )
      let forged_promo_att_id = @state_store.AttestationId(
        "att-forged-promo-\{c.patch}",
      )
      let platform : @state_store.SmokePlatform = if c.use_macos {
        Macos
      } else {
        Windows
      }
      let attestations : Array[@state_store.Attestation] = [
        @state_store.Attestation::with_signature(
          @state_store.AttestationBody(
            id=pub_att_id,
            actor=@state_store.ActorIdentity("github:damian"),
            authority_role=RepoAdmin,
            target=Release(version=v, commit_sha=sha, artifact_digest=digest),
            scope=ChannelPublish(channel=Preview),
            disposition=Approved,
            policy_context=Pre1_0,
            rationale=@state_store.AttestationRationale(
              "initial preview publish",
            ),
            evidence_refs=[],
            issued_at_ms=990L,
            expires_at_ms=None,
          ),
          valid_ssh_sig(),
        ),
      ]
      if c.include_unsigned_attestation {
        let u0 = @state_store.Attestation::create_unsigned(
          @state_store.AttestationBody(
            id=forged_pub_stable_id,
            actor=@state_store.ActorIdentity("github:damian"),
            authority_role=RepoAdmin,
            target=Release(version=v, commit_sha=sha, artifact_digest=digest),
            scope=ChannelPublish(channel=Stable),
            disposition=Approved,
            policy_context=Pre1_0,
            rationale=@state_store.AttestationRationale(
              "forged unsigned stable publish",
            ),
            evidence_refs=[],
            issued_at_ms=950L,
            expires_at_ms=None,
          ),
        )
        let u1 = @state_store.Attestation::create_unsigned(
          @state_store.AttestationBody(
            id=forged_verif_att_id,
            actor=@state_store.ActorIdentity("github:damian"),
            authority_role=CiVerifier,
            target=Release(version=v, commit_sha=sha, artifact_digest=digest),
            scope=SmokePlatform(platform~),
            disposition=Verified,
            policy_context=Pre1_0,
            rationale=@state_store.AttestationRationale("forged unsigned pass"),
            evidence_refs=[],
            issued_at_ms=1000L,
            expires_at_ms=None,
          ),
        )
        let u2 = @state_store.Attestation::create_unsigned(
          @state_store.AttestationBody(
            id=forged_promo_att_id,
            actor=@state_store.ActorIdentity("github:damian"),
            authority_role=RepoAdmin,
            target=Release(version=v, commit_sha=sha, artifact_digest=digest),
            scope=ChannelPromotion(from=Preview, to=Stable),
            disposition=Approved,
            policy_context=Pre1_0,
            rationale=@state_store.AttestationRationale("forged unsigned promo"),
            evidence_refs=[],
            issued_at_ms=1100L,
            expires_at_ms=None,
          ),
        )
        attestations.push(u0)
        attestations.push(u1)
        attestations.push(u2)
      }
      // Also attach a genuine signed promotion attestation to prove forged
      // unsigned platform Passed events STILL block promotion!
      let real_promo_id = @state_store.AttestationId(
        "att-real-promo-\{c.patch}",
      )
      let real_promo = @state_store.Attestation::with_signature(
        @state_store.AttestationBody(
          id=real_promo_id,
          actor=@state_store.ActorIdentity("github:damian"),
          authority_role=RepoAdmin,
          target=Release(version=v, commit_sha=sha, artifact_digest=digest),
          scope=ChannelPromotion(from=Preview, to=Stable),
          disposition=Approved,
          policy_context=Pre1_0,
          rationale=@state_store.AttestationRationale("owner promotion"),
          evidence_refs=[],
          issued_at_ms=1200L,
          expires_at_ms=None,
        ),
        valid_ssh_sig(),
      )
      attestations.push(real_promo)

      let events : ReadOnlyArray[@state_store.ReleaseLedgerEvent] = [
        // Preemption attempt: forged unsigned Stable publication BEFORE legitimate Preview!
        ChannelReleasePublished(
          version=v,
          channel=Stable,
          commit_sha=sha,
          artifact_digest=digest,
          attestation_id=forged_pub_stable_id,
          mooncakes_published=true,
          published_at_ms=950L,
        ),
        ChannelReleasePublished(
          version=v,
          channel=Preview,
          commit_sha=sha,
          artifact_digest=digest,
          attestation_id=pub_att_id,
          mooncakes_published=false,
          published_at_ms=1000L,
        ),
        PostReleaseVerificationRecorded(
          version=v,
          platform~,
          outcome=Passed,
          attestation_id=forged_verif_att_id,
          recorded_at_ms=1100L,
        ),
        ReleasePromoted(
          version=v,
          from=Preview,
          to=Stable,
          attestation_id=forged_promo_att_id,
          mooncakes_published=true,
          promoted_at_ms=1200L,
        ),
      ]
      let att_ro = ReadOnlyArray::from_array(attestations)
      let proj = @state_store.fold_release_ledger(
        events,
        att_ro,
        now_ms=1500L,
        verify_proof=_ => None,
      )
      // Effective channel MUST remain Preview (NonProduction) — forged promotion ignored!
      let (eff_chan, eff_grade) = @state_store.resolve_effective_channel(
        proj,
        version=v,
      )
      @expect.expect(eff_chan).to_equal(@contracts.Channel::Preview)
      @expect.expect(eff_grade).to_equal(@contracts.ChannelGrade::NonProduction)
      @expect.expect(proj.ignored_warnings.length()).to_equal(3)

      // Even with a real signed promotion attestation, missing verified
      // platform checks MUST block promotion!
      let elig = @state_store.evaluate_promotion_eligibility(
        proj,
        att_ro,
        version=v,
        to_channel=Stable,
        attestation_id=real_promo_id,
        now_ms=1500L,
        verify_proof=_ => None,
      )
      @expect.expect(elig is Err(MissingPlatformVerification(..))).to_equal(
        true,
      )
    },
    count=30U,
    seed=20260401UL,
  )
}

///|
test "law (P1-4): one version transitions Preview -> Stable dynamically without rebuild when verified" {
  let v = @contracts.Version::Version("0.19.0")
  let sha = @state_store.GitCommitId("a".repeat(40))
  let digest = @state_store.Sha256Digest("sha256:" + "b".repeat(64))
  let pub_att_id = @state_store.AttestationId("att-pub-preview-019")
  let mac_att_id = @state_store.AttestationId("att-ci-mac-019")
  let win_att_id = @state_store.AttestationId("att-ci-win-019")
  let promo_att_id = @state_store.AttestationId("att-promo-019")
  let att_pub = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=pub_att_id,
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Release(version=v, commit_sha=sha, artifact_digest=digest),
      scope=ChannelPublish(channel=Preview),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("Publish v0.19.0 Preview"),
      evidence_refs=[],
      issued_at_ms=1000L,
      expires_at_ms=None,
    ),
    valid_ssh_sig(),
  )
  let ci_mac_sig : @state_store.AttestationSignature = CiRunJobRef(
    workflow_run_id=@state_store.NonEmptyText("1001"),
    job_id=@state_store.NonEmptyText("2001"),
    job_name=@state_store.NonEmptyText("verify-macos"),
    workflow_ref=@state_store.NonEmptyText("v0.19.0"),
    expected_platform=Macos,
  )
  let ci_win_sig : @state_store.AttestationSignature = CiRunJobRef(
    workflow_run_id=@state_store.NonEmptyText("1001"),
    job_id=@state_store.NonEmptyText("2002"),
    job_name=@state_store.NonEmptyText("verify-windows"),
    workflow_ref=@state_store.NonEmptyText("v0.19.0"),
    expected_platform=Windows,
  )
  let att_mac = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=mac_att_id,
      actor=@state_store.ActorIdentity("ci:github-actions"),
      authority_role=CiVerifier,
      target=Release(version=v, commit_sha=sha, artifact_digest=digest),
      scope=SmokePlatform(platform=Macos),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("verify-macos passed"),
      evidence_refs=[],
      issued_at_ms=1050L,
      expires_at_ms=None,
    ),
    ci_mac_sig,
  )
  let att_win = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=win_att_id,
      actor=@state_store.ActorIdentity("ci:github-actions"),
      authority_role=CiVerifier,
      target=Release(version=v, commit_sha=sha, artifact_digest=digest),
      scope=SmokePlatform(platform=Windows),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("verify-windows passed"),
      evidence_refs=[],
      issued_at_ms=1060L,
      expires_at_ms=None,
    ),
    ci_win_sig,
  )
  let att_promo = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=promo_att_id,
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Release(version=v, commit_sha=sha, artifact_digest=digest),
      scope=ChannelPromotion(from=Preview, to=Stable),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("Promote v0.19.0 to Stable"),
      evidence_refs=[],
      issued_at_ms=1100L,
      expires_at_ms=None,
    ),
    valid_ssh_sig(),
  )
  let atts : ReadOnlyArray[@state_store.Attestation] = [
    att_pub, att_mac, att_win, att_promo,
  ]

  // Before promotion: resolves Preview (NonProduction).
  let before_events : ReadOnlyArray[@state_store.ReleaseLedgerEvent] = [
    ChannelReleasePublished(
      version=v,
      channel=Preview,
      commit_sha=sha,
      artifact_digest=digest,
      attestation_id=pub_att_id,
      mooncakes_published=false,
      published_at_ms=1000L,
    ),
    PostReleaseVerificationRecorded(
      version=v,
      platform=Macos,
      outcome=Passed,
      attestation_id=mac_att_id,
      recorded_at_ms=1050L,
    ),
    PostReleaseVerificationRecorded(
      version=v,
      platform=Windows,
      outcome=Passed,
      attestation_id=win_att_id,
      recorded_at_ms=1060L,
    ),
  ]
  let before_proj = @state_store.fold_release_ledger(
    before_events,
    atts,
    now_ms=1200L,
    verify_proof=_ => None,
    evidence_timestamp_ms=att => Some(att.body().issued_at_ms()),
  )
  @expect.expect(@state_store.resolve_effective_channel(before_proj, version=v)).to_equal(
    (@contracts.Channel::Preview, @contracts.ChannelGrade::NonProduction),
  )
  let elig = @state_store.evaluate_promotion_eligibility(
    before_proj,
    atts,
    version=v,
    to_channel=Stable,
    attestation_id=promo_att_id,
    now_ms=1200L,
    verify_proof=_ => None,
  )
  @expect.expect(elig is Ok(_)).to_equal(true)

  // After ReleasePromoted is appended: same version resolves Stable (Production)!
  let after_events = before_events.iter().collect()
  after_events.push(
    ReleasePromoted(
      version=v,
      from=Preview,
      to=Stable,
      attestation_id=promo_att_id,
      mooncakes_published=true,
      promoted_at_ms=1200L,
    ),
  )
  let after_proj = @state_store.fold_release_ledger(
    ReadOnlyArray::from_array(after_events),
    atts,
    now_ms=1300L,
    verify_proof=_ => None,
    evidence_timestamp_ms=att => Some(att.body().issued_at_ms()),
  )
  @expect.expect(@state_store.resolve_effective_channel(after_proj, version=v)).to_equal(
    (@contracts.Channel::Stable, @contracts.ChannelGrade::Production),
  )
  @expect.expect(after_proj.ignored_warnings.length()).to_equal(0)
}

///|
test "fast-track channels (Insiders and Dev) are never eligible for promotion to Stable" {
  let v = @contracts.Version::Version("0.19.0")
  let sha = @state_store.GitCommitId("a".repeat(40))
  let digest = @state_store.Sha256Digest("sha256:" + "b".repeat(64))
  let pub_att_id = @state_store.AttestationId("att-fast-pub")
  let promo_att_id = @state_store.AttestationId("att-fast-promo")
  for
    fast_ch in (
      [@contracts.Channel::Insiders, @contracts.Channel::Dev] :
      Array[@contracts.Channel]) {
    let pub_att = @state_store.Attestation::with_signature(
      @state_store.AttestationBody(
        id=pub_att_id,
        actor=@state_store.ActorIdentity("github:damian"),
        authority_role=RepoAdmin,
        target=Release(version=v, commit_sha=sha, artifact_digest=digest),
        scope=ChannelPublish(channel=fast_ch),
        disposition=Approved,
        policy_context=Pre1_0,
        rationale=@state_store.AttestationRationale("Publish fast-track"),
        evidence_refs=[],
        issued_at_ms=1000L,
        expires_at_ms=None,
      ),
      valid_ssh_sig(),
    )
    let promo_att = @state_store.Attestation::with_signature(
      @state_store.AttestationBody(
        id=promo_att_id,
        actor=@state_store.ActorIdentity("github:damian"),
        authority_role=RepoAdmin,
        target=Release(version=v, commit_sha=sha, artifact_digest=digest),
        scope=ChannelPromotion(from=fast_ch, to=@contracts.Channel::Stable),
        disposition=Approved,
        policy_context=Pre1_0,
        rationale=@state_store.AttestationRationale("Attempt promotion"),
        evidence_refs=[],
        issued_at_ms=1100L,
        expires_at_ms=None,
      ),
      valid_ssh_sig(),
    )
    let events : ReadOnlyArray[@state_store.ReleaseLedgerEvent] = [
      ChannelReleasePublished(
        version=v,
        channel=fast_ch,
        commit_sha=sha,
        artifact_digest=digest,
        attestation_id=pub_att_id,
        mooncakes_published=false,
        published_at_ms=1000L,
      ),
    ]
    let proj = @state_store.fold_release_ledger(
      events,
      [pub_att, promo_att],
      now_ms=1200L,
      verify_proof=_ => None,
      evidence_timestamp_ms=att => Some(att.body().issued_at_ms()),
    )
    let elig = @state_store.evaluate_promotion_eligibility(
      proj,
      [pub_att, promo_att],
      version=v,
      to_channel=Stable,
      attestation_id=promo_att_id,
      now_ms=1200L,
      verify_proof=_ => None,
    )
    @expect.expect(elig).to_equal(
      Err(InvalidPromotionTarget(from=fast_ch, to=Stable)),
    )
  }
}
