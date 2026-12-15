// Pure state tests for Attestations and Feature Flags governance UI flows
// (Tasks 3.5 & 5.3).

///|
test "attestations tab fetches list and refuses record before explicit digest confirmation" {
  let project = @app.ProjectId("urn:mc:proj:govtest")
  let mut model = Model(
    surface=Browser,
    instance=@app.InstanceName::dev(),
    primary_sidebar=Shown,
    window=Wide,
  )
  model = step(model, ConnectionChanged(Connected)).0
  model = step(model, HashChanged(ProjectRoute(project))).0

  // Opening Attestations tab emits ListAttestations RPC.
  let (m1, fx1) = step(model, OpenSettingsTab(Attestations))
  @expect.expect(
    fx1.iter().any(e => e is Call(GovernanceCall(ListAttestations(_)))),
  ).to_equal(true)

  // Fill out valid draft fields EXCEPT digest_confirmed stays false.
  let mut m = m1
  let sha = "a".repeat(40)
  for
    pair in [
      (AttestDraftField::AttestId, "att-ui-1"),
      (AttestActor, "github:damian"),
      (AttestCommitSha, sha),
      (AttestVersion, "0.19.0"),
      (AttestScope, "smoke:macos"),
      (AttestRationale, "Verified macOS archive locally"),
      (AttestSignKeyPath, "/Users/damian/.ssh/id_ed25519"),
    ] {
    m = step(m, Governance(UpdateAttestDraft(pair.0, pair.1))).0
  }

  // Submitting before confirmation fails closed and emits ZERO RPCs!
  let (m_unconfirmed, fx_unconfirmed) = step(m, Governance(SubmitAttestRecord))
  @expect.expect(fx_unconfirmed.is_empty()).to_equal(true)
  @expect.expect(m_unconfirmed.governance().attest_draft.error is Some(_)).to_equal(
    true,
  )

  // Confirming payload allows host-side signing RPC (forwarding only sign_key_path).
  let (m_conf, _) = step(m_unconfirmed, Governance(ToggleAttestDigestConfirmed))
  let (m_sent, fx_sent) = step(m_conf, Governance(SubmitAttestRecord))
  @expect.expect(m_sent.governance().attest_busy).to_equal(true)
  let mut saw_record = false
  for ef in fx_sent {
    if ef is Call(GovernanceCall(RecordAttestation(req))) {
      saw_record = true
      @expect.expect(req.sign_key_path).to_equal(
        Some("/Users/damian/.ssh/id_ed25519"),
      )
      @expect.expect(req.id.to_string()).to_equal("att-ui-1")
    }
  }
  @expect.expect(saw_record).to_equal(true)

  // Editing any field after confirmation automatically clears digest_confirmed!
  let (m_edited, _) = step(
    m_conf,
    Governance(UpdateAttestDraft(AttestRationale, "Changed rationale")),
  )
  @expect.expect(m_edited.governance().attest_draft.digest_confirmed).to_equal(
    false,
  )
}

///|
test "feature flags tab loads flags + release status, enables scoped flag, and triggers kill switch" {
  let project = @app.ProjectId("urn:mc:proj:govflags")
  let mut model = Model(
    surface=Browser,
    instance=@app.InstanceName::dev(),
    primary_sidebar=Shown,
    window=Wide,
  )
  model = step(model, ConnectionChanged(Connected)).0
  model = step(model, HashChanged(ProjectRoute(project))).0

  let (m1, fx1) = step(model, OpenSettingsTab(FeatureFlags))
  @expect.expect(fx1.iter().any(e => e is Call(GovernanceCall(ListFlags(_))))).to_equal(
    true,
  )
  @expect.expect(
    fx1.iter().any(e => e is Call(GovernanceCall(ReadReleaseStatus(_)))),
  ).to_equal(true)

  let mut m = m1
  for
    pair in [
      (FlagDraftField::FlagKeyField, "desktop.auto-update"),
      (FlagChannelField, "stable"),
      (FlagPlatformField, "darwin-arm64"),
      (FlagAttestationField, "att-flag-1"),
      (FlagKillReasonField, "MSI regression"),
    ] {
    m = step(m, Governance(UpdateFlagDraft(pair.0, pair.1))).0
  }

  let (_, fx_en) = step(m, Governance(SubmitFlagEnable))
  @expect.expect(
    fx_en.iter().any(e => e is Call(GovernanceCall(EnableFlag(_)))),
  ).to_equal(true)

  let (_, fx_kill) = step(
    m,
    Governance(SubmitFlagDisable("desktop.auto-update")),
  )
  let mut saw_kill = false
  for ef in fx_kill {
    if ef is Call(GovernanceCall(DisableFlag(req))) {
      saw_kill = true
      @expect.expect(req.key.to_string()).to_equal("desktop.auto-update")
      @expect.expect(req.reason.to_string()).to_equal("MSI regression")
    }
  }
  @expect.expect(saw_kill).to_equal(true)
}
