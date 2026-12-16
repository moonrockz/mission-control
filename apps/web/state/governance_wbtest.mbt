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
    fx1.iter().any(e => e is Call(GovernanceCall(_, ListAttestations(_)))),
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
    if ef is Call(GovernanceCall(_, RecordAttestation(req))) {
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
  @expect.expect(
    fx1.iter().any(e => e is Call(GovernanceCall(_, ListFlags(_)))),
  ).to_equal(true)
  @expect.expect(
    fx1.iter().any(e => e is Call(GovernanceCall(_, ReadReleaseStatus(_)))),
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
    fx_en.iter().any(e => e is Call(GovernanceCall(_, EnableFlag(_)))),
  ).to_equal(true)

  let (_, fx_kill) = step(
    m,
    Governance(SubmitFlagDisable("desktop.auto-update")),
  )
  let mut saw_kill = false
  for ef in fx_kill {
    if ef is Call(GovernanceCall(_, DisableFlag(req))) {
      saw_kill = true
      @expect.expect(req.key.to_string()).to_equal("desktop.auto-update")
      @expect.expect(req.reason.to_string()).to_equal("MSI regression")
    }
  }
  @expect.expect(saw_kill).to_equal(true)
}

///|
test "switching projects resets governance state and rejects out-of-order replies from prior project or epoch" {
  let proj_a = @app.ProjectId("urn:mc:proj:alpha")
  let proj_b = @app.ProjectId("urn:mc:proj:beta")
  let key_a = @app.WireFlagKey("alpha.flag")
  let key_b = @app.WireFlagKey("beta.flag")
  let mut model = Model(
    surface=Browser,
    instance=@app.InstanceName::dev(),
    primary_sidebar=Shown,
    window=Wide,
  )
  model = step(model, ConnectionChanged(Connected)).0
  model = step(model, HashChanged(ProjectRoute(proj_a))).0

  // 1) Open Feature Flags on project A, capture epoch_a, and install an evaluation on A.
  let (m_a_open, fx_a) = step(model, OpenSettingsTab(FeatureFlags))
  let mut epoch_a : Int32? = None
  for ef in fx_a {
    if ef is Call(GovernanceCall(ep, ListFlags(req))) && req.project == proj_a {
      epoch_a = Some(ep)
    }
  }
  @expect.expect(epoch_a is Some(_)).to_equal(true)
  let ep_a = epoch_a.unwrap()

  let (m_a_eval_req, _) = step(
    m_a_open,
    Governance(EvaluateFlag("alpha.flag", DarwinArm64)),
  )
  let eval_a_reply : @app.WireFlagEvaluateReply = {
    project: proj_a,
    evaluation: Enabled(
      key=key_a,
      effective_channel=Preview,
      effective_grade=NonProduction,
      source="flags-ledger",
    ),
    warnings: [],
  }
  let (m_a_eval_done, _) = step(
    m_a_eval_req,
    Governance(FlagEvaluated(ep_a, proj_a, Ok(eval_a_reply))),
  )
  @expect.expect(m_a_eval_done.governance().flag_evaluation is GovReady(_)).to_equal(
    true,
  )

  // 2) Switch to project B:
  //    - A's flags and flag_evaluation MUST be cleared immediately (GovIdle)
  //    - Governance epoch MUST advance
  let (m_b_switched, _) = step(m_a_eval_done, HashChanged(ProjectRoute(proj_b)))
  @expect.expect(m_b_switched.open_id()).to_equal(Some(proj_b))
  @expect.expect(m_b_switched.governance().flags).to_equal(GovIdle)
  @expect.expect(m_b_switched.governance().flag_evaluation).to_equal(GovIdle)
  @expect.expect(m_b_switched.governance().selected_flag_key).to_equal(None)
  @expect.expect(m_b_switched.governance().epoch > ep_a).to_equal(true)

  // Open Feature Flags on project B -> emits ListFlags / ReadReleaseStatus for B under new epoch.
  let (m_b, fx_b) = step(m_b_switched, OpenSettingsTab(FeatureFlags))
  let mut epoch_b : Int32? = None
  for ef in fx_b {
    if ef is Call(GovernanceCall(ep, ListFlags(req))) && req.project == proj_b {
      epoch_b = Some(ep)
    }
  }
  @expect.expect(epoch_b).to_equal(Some(m_b.governance().epoch))
  let ep_b = epoch_b.unwrap()

  // 3) Out-of-order delayed replies from project A MUST be ignored on project B!
  let flags_a_reply : @app.WireFlagListReply = {
    project: proj_a,
    flags: [
      {
        key: key_a,
        rule: Disabled(reason=@app.WireAttestationText("old", field="reason")),
        attestation_id: None,
        updated_at_ms: @app.UnixMillis::zero(),
      },
    ],
    warnings: [],
  }
  let (m_b_after_stale_flags, _) = step(
    m_b,
    Governance(FlagsLoaded(ep_a, proj_a, Ok(flags_a_reply))),
  )
  @expect.expect(m_b_after_stale_flags.governance().flags).to_equal(GovLoading)
  let (m_b_after_stale_eval, _) = step(
    m_b_after_stale_flags,
    Governance(FlagEvaluated(ep_a, proj_a, Ok(eval_a_reply))),
  )
  @expect.expect(m_b_after_stale_eval.governance().flag_evaluation).to_equal(
    GovIdle,
  )

  // 4) Project B's own FlagsLoaded reply installs cleanly while flag_evaluation stays GovIdle!
  let flags_b_reply : @app.WireFlagListReply = {
    project: proj_b,
    flags: [
      {
        key: key_b,
        rule: Disabled(reason=@app.WireAttestationText("beta", field="reason")),
        attestation_id: None,
        updated_at_ms: @app.UnixMillis::zero(),
      },
    ],
    warnings: [],
  }
  let (m_b_ready, _) = step(
    m_b_after_stale_eval,
    Governance(FlagsLoaded(ep_b, proj_b, Ok(flags_b_reply))),
  )
  @expect.expect(m_b_ready.governance().flags).to_equal(GovReady(flags_b_reply))
  @expect.expect(m_b_ready.governance().flag_evaluation).to_equal(GovIdle)

  // 5) Switching back to project A (A -> B -> A) and reopening Feature Flags
  //    advances epoch again so an in-flight reply from A's first visit (`ep_a`) is STILL rejected!
  let (m_a_switched, _) = step(m_b_ready, HashChanged(ProjectRoute(proj_a)))
  let (m_a_again, _) = step(m_a_switched, OpenSettingsTab(FeatureFlags))
  @expect.expect(m_a_again.governance().epoch > ep_b).to_equal(true)
  let (m_a_after_old_ep, _) = step(
    m_a_again,
    Governance(FlagsLoaded(ep_a, proj_a, Ok(flags_a_reply))),
  )
  @expect.expect(m_a_after_old_ep.governance().flags).to_equal(GovLoading)
}
