// Four-target (`wasm`, `wasm-gc`, `js`, `native`) property-based laws for
// out-of-band Feature Flags (`flags/ledger`, Wave 4 Task 5.1, P1-1, P1-4).

///|
#derive(Debug)
priv struct ForgedFlagCase {
  idx : Int32
  include_unsigned_att : Bool
  forged_passed_release : Bool
}

///|
impl @quickcheck.Arbitrary for ForgedFlagCase with fn arbitrary(_size, rs) {
  {
    idx: rs.split().next_positive_int() % 100,
    include_unsigned_att: rs.split().next_positive_int() % 2 == 0,
    forged_passed_release: rs.split().next_positive_int() % 2 == 0,
  }
}

///|
impl @shrink.Shrink for ForgedFlagCase with fn shrink(self) {
  if self.idx > 0 {
    [{ ..self, idx: self.idx / 2, }].iter()
  } else {
    [].iter()
  }
}

///|
fn valid_flag_sig() -> @state_store.AttestationSignature raise {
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
test "law (P1-1): forged unsigned EnabledForAll or forged Passed release NEVER yields Enabled" {
  let v = @contracts.Version::Version("0.19.0")
  let sha = @state_store.GitCommitId("1".repeat(40))
  let digest = @state_store.Sha256Digest("sha256:" + "2".repeat(64))
  @expect.for_all(
    (c : ForgedFlagCase) => {
      let key = @state_store.FlagKey("desktop.auto-update-\{c.idx}")
      let forged_flag_att_id = @state_store.AttestationId(
        "att-forged-flag-\{c.idx}",
      )
      let forged_verif_att_id = @state_store.AttestationId(
        "att-forged-verif-\{c.idx}",
      )
      let atts : Array[@state_store.Attestation] = []
      if c.include_unsigned_att {
        atts.push(
          @state_store.Attestation::create_unsigned(
            @state_store.AttestationBody(
              id=forged_flag_att_id,
              actor=@state_store.ActorIdentity("github:damian"),
              authority_role=RepoAdmin,
              target=Commit(commit_sha=sha, version=Some(v)),
              scope=FeatureFlag(
                flag_key=key,
                rule_digest=Some(
                  @state_store.flag_rule_digest(key, EnabledForAll),
                ),
              ),
              disposition=Approved,
              policy_context=Pre1_0,
              rationale=@state_store.AttestationRationale("unsigned forged"),
              evidence_refs=[],
              issued_at_ms=1000L,
              expires_at_ms=None,
            ),
          ),
        )
      }
      let pub_att_id = @state_store.AttestationId("att-pub-stable-\{c.idx}")
      let att_pub = @state_store.Attestation::with_signature(
        @state_store.AttestationBody(
          id=pub_att_id,
          actor=@state_store.ActorIdentity("github:damian"),
          authority_role=RepoAdmin,
          target=Release(version=v, commit_sha=sha, artifact_digest=digest),
          scope=ChannelPublish(channel=Stable),
          disposition=Approved,
          policy_context=Pre1_0,
          rationale=@state_store.AttestationRationale("signed stable publish"),
          evidence_refs=[],
          issued_at_ms=990L,
          expires_at_ms=None,
        ),
        valid_flag_sig(),
      )
      atts.push(att_pub)
      let att_ro = ReadOnlyArray::from_array(atts)
      let rel_events : Array[@state_store.ReleaseLedgerEvent] = [
        ChannelReleasePublished(
          version=v,
          channel=Stable,
          commit_sha=sha,
          artifact_digest=digest,
          attestation_id=pub_att_id,
          mooncakes_published=true,
          published_at_ms=1000L,
        ),
      ]
      if c.forged_passed_release {
        rel_events.push(
          PostReleaseVerificationRecorded(
            version=v,
            platform=Macos,
            outcome=Passed,
            attestation_id=forged_verif_att_id,
            recorded_at_ms=1100L,
          ),
        )
      }
      let rel_proj = @state_store.fold_release_ledger(
        ReadOnlyArray::from_array(rel_events),
        att_ro,
        now_ms=1200L,
        verify_proof=_ => None,
      )
      let flag_events : ReadOnlyArray[@state_store.FlagLedgerEvent] = [
        FlagRuleUpdated(
          key~,
          rule=EnabledForAll,
          attestation_id=if c.include_unsigned_att {
            Some(forged_flag_att_id)
          } else {
            None
          },
          updated_at_ms=1100L,
        ),
      ]
      let flag_proj = @state_store.fold_flag_ledger(
        flag_events,
        att_ro,
        now_ms=1200L,
        verify_proof=_ => None,
      )
      let eval = @state_store.evaluate_feature_flag(
        key~,
        version=v,
        platform=DarwinArm64,
        release_projection=rel_proj,
        flag_projection=flag_proj,
        attestations=att_ro,
        now_ms=1200L,
        verify_proof=_ => None,
      )
      @expect.expect(eval is Disabled(..)).to_equal(true)
      @expect.expect(flag_proj.ignored_warnings.length()).to_equal(1)
    },
    count=30U,
    seed=20260501UL,
  )
}

///|
test "verified post-release smoke enables scoped flag, kill-switch disables it, local override respects effective grade, and offline/HistoryReplaced fails closed" {
  let v = @contracts.Version::Version("0.19.0")
  let sha = @state_store.GitCommitId("a".repeat(40))
  let digest = @state_store.Sha256Digest("sha256:" + "b".repeat(64))
  let key = @state_store.FlagKey("desktop.auto-update")
  let flag_att_id = @state_store.AttestationId("att-flag-1")
  let kill_att_id = @state_store.AttestationId("att-flag-kill-1")
  let pub_att_id = @state_store.AttestationId("att-pub-preview-1")
  let mac_att_id = @state_store.AttestationId("att-ci-mac-1")
  let win_att_id = @state_store.AttestationId("att-ci-win-1")
  let promo_att_id = @state_store.AttestationId("att-promo-1")

  let scoped_rule : @state_store.FlagRule = Scoped(
    channels=[Stable],
    platforms=Some([DarwinArm64]),
    min_version=Some(v),
    require_verified_release=true,
  )
  let kill_rule : @state_store.FlagRule = Disabled(
    reason=@state_store.NonEmptyText("MSI path regression"),
  )
  let att_flag = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=flag_att_id,
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=sha, version=None),
      scope=FeatureFlag(
        flag_key=key,
        rule_digest=Some(@state_store.flag_rule_digest(key, scoped_rule)),
      ),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale(
        "Scope desktop.auto-update to verified Stable releases",
      ),
      evidence_refs=[],
      issued_at_ms=1000L,
      expires_at_ms=None,
    ),
    valid_flag_sig(),
  )
  let att_kill = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=kill_att_id,
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=sha, version=None),
      scope=FeatureFlag(
        flag_key=key,
        rule_digest=Some(@state_store.flag_rule_digest(key, kill_rule)),
      ),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("MSI path regression"),
      evidence_refs=[],
      issued_at_ms=1500L,
      expires_at_ms=None,
    ),
    valid_flag_sig(),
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
      rationale=@state_store.AttestationRationale("darwin-arm64 smoke passed"),
      evidence_refs=[],
      issued_at_ms=1100L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=@state_store.NonEmptyText("101"),
      job_id=@state_store.NonEmptyText("201"),
      job_name=@state_store.NonEmptyText("verify-macos"),
      workflow_ref=@state_store.NonEmptyText("v0.19.0"),
      expected_platform=Macos,
    ),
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
      issued_at_ms=1200L,
      expires_at_ms=None,
    ),
    valid_flag_sig(),
  )
  let att_win = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=win_att_id,
      actor=@state_store.ActorIdentity("github-actions:mission-control"),
      authority_role=CiVerifier,
      target=Release(version=v, commit_sha=sha, artifact_digest=digest),
      scope=SmokePlatform(platform=Windows),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("windows-x64 smoke passed"),
      evidence_refs=[],
      issued_at_ms=1110L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=@state_store.NonEmptyText("101", field="workflow_run_id"),
      job_id=@state_store.NonEmptyText("202", field="job_id"),
      job_name=@state_store.NonEmptyText(
        "Verify Windows (windows-x64)",
        field="job_name",
      ),
      workflow_ref=@state_store.NonEmptyText(
        ".github/workflows/post-release-verify.yml",
        field="workflow_ref",
      ),
      expected_platform=Windows,
    ),
  )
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
      issued_at_ms=990L,
      expires_at_ms=None,
    ),
    valid_flag_sig(),
  )
  let atts : ReadOnlyArray[@state_store.Attestation] = [
    att_flag, att_kill, att_pub, att_mac, att_win, att_promo,
  ]

  // 1. Before promotion (Preview -> NonProduction): local override IS honored!
  let preview_rel = @state_store.fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=sha,
        artifact_digest=digest,
        attestation_id=pub_att_id,
        mooncakes_published=false,
        published_at_ms=1000L,
      ),
    ],
    atts,
    now_ms=1300L,
    verify_proof=_ => None,
  )
  // Round-trip WireFlagRule constructor-wrapper JSON cleanly.
  let wire_rule = @state_store.wire_flag_rule(scoped_rule)
  let rule_json = wire_rule.to_json()
  let rule_text = rule_json.stringify()
  @expect.expect(rule_text.contains("\"Scoped\"")).to_equal(true)
  @expect.expect(rule_text.contains("\"kind\"")).to_equal(false)
  let decoded_rule : @app.WireFlagRule = @json.from_json(rule_json)
  @expect.expect(decoded_rule).to_equal(wire_rule)

  let flag_proj = @state_store.fold_flag_ledger(
    [
      FlagRuleUpdated(
        key~,
        rule=scoped_rule,
        attestation_id=Some(flag_att_id),
        updated_at_ms=1050L,
      ),
    ],
    atts,
    now_ms=1300L,
    verify_proof=_ => None,
  )
  let local_on : Map[@state_store.FlagKey, Bool] = Map([(key, true)])
  let on_preview = @state_store.evaluate_feature_flag(
    key~,
    version=v,
    platform=DarwinArm64,
    release_projection=preview_rel,
    flag_projection=flag_proj,
    attestations=atts,
    local_overrides=local_on,
    now_ms=1300L,
    verify_proof=_ => None,
  )
  @expect.expect(on_preview is Enabled(source="local-override", ..)).to_equal(
    true,
  )

  // 2. After promotion (Stable -> Production) + verified darwin-arm64 smoke:
  //    local override is IGNORED (source is flags-ledger, not local-override),
  //    and darwin-arm64 evaluates Enabled while windows-x64 stays Disabled!
  let stable_rel = @state_store.fold_release_ledger(
    [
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
        recorded_at_ms=1100L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Windows,
        outcome=Passed,
        attestation_id=win_att_id,
        recorded_at_ms=1110L,
      ),
      ReleasePromoted(
        version=v,
        from=Preview,
        to=Stable,
        attestation_id=promo_att_id,
        mooncakes_published=true,
        promoted_at_ms=1200L,
      ),
    ],
    atts,
    now_ms=1300L,
    verify_proof=_ => None,
    evidence_timestamp_ms=att => Some(att.body().issued_at_ms()),
  )
  let mac_eval = @state_store.evaluate_feature_flag(
    key~,
    version=v,
    platform=DarwinArm64,
    release_projection=stable_rel,
    flag_projection=flag_proj,
    attestations=atts,
    local_overrides=local_on,
    now_ms=1300L,
    verify_proof=_ => None,
  )
  @expect.expect(
    mac_eval is Enabled(effective_channel=Stable, source="flags-ledger", ..),
  ).to_equal(true)
  // Local override ignored on Production when flag is Disabled for WindowsX64.
  let win_eval = @state_store.evaluate_feature_flag(
    key~,
    version=v,
    platform=WindowsX64,
    release_projection=stable_rel,
    flag_projection=flag_proj,
    attestations=atts,
    local_overrides=local_on,
    now_ms=1300L,
    verify_proof=_ => None,
  )
  @expect.expect(win_eval is Disabled(effective_channel=Stable, ..)).to_equal(
    true,
  )

  // 3. HistoryReplaced / Unavailable fails closed even when rule is Enabled!
  let hr_eval = @state_store.evaluate_feature_flag(
    key~,
    version=v,
    platform=DarwinArm64,
    release_projection=stable_rel,
    flag_projection=flag_proj,
    attestations=atts,
    store_health=HistoryReplaced,
    now_ms=1300L,
    verify_proof=_ => None,
  )
  @expect.expect(hr_eval is Disabled(source="compiled-default", ..)).to_equal(
    true,
  )

  // 4. Signed kill switch disables immediately on next read!
  let killed_proj = @state_store.fold_flag_ledger(
    [
      FlagRuleUpdated(
        key~,
        rule=scoped_rule,
        attestation_id=Some(flag_att_id),
        updated_at_ms=1050L,
      ),
      FlagRuleUpdated(
        key~,
        rule=Disabled(reason=@state_store.NonEmptyText("MSI path regression")),
        attestation_id=Some(kill_att_id),
        updated_at_ms=1500L,
      ),
    ],
    atts,
    now_ms=1600L,
    verify_proof=_ => None,
  )
  let killed_eval = @state_store.evaluate_feature_flag(
    key~,
    version=v,
    platform=DarwinArm64,
    release_projection=stable_rel,
    flag_projection=killed_proj,
    attestations=atts,
    now_ms=1600L,
    verify_proof=_ => None,
  )
  @expect.expect(killed_eval is Disabled(source="flags-ledger-kill-switch", ..)).to_equal(
    true,
  )

  // 5. Reusing a legitimate Scoped attestation for a DIFFERENT rule (EnabledForAll)
  //    or replaying it AFTER a newer kill switch MUST be rejected on read!
  let reused_for_other_rule = @state_store.fold_flag_ledger(
    [
      FlagRuleUpdated(
        key~,
        rule=scoped_rule,
        attestation_id=Some(flag_att_id),
        updated_at_ms=1050L,
      ),
      FlagRuleUpdated(
        key~,
        rule=kill_rule,
        attestation_id=Some(kill_att_id),
        updated_at_ms=1500L,
      ),
      // Forged escalation reusing att_flag for EnabledForAll:
      FlagRuleUpdated(
        key~,
        rule=EnabledForAll,
        attestation_id=Some(flag_att_id),
        updated_at_ms=1600L,
      ),
      // Forged replay of att_flag with original scoped_rule after kill switch:
      FlagRuleUpdated(
        key~,
        rule=scoped_rule,
        attestation_id=Some(flag_att_id),
        updated_at_ms=1700L,
      ),
    ],
    atts,
    now_ms=1800L,
    verify_proof=_ => None,
  )
  @expect.expect(reused_for_other_rule.ignored_warnings.length()).to_equal(2)
  let after_forgery_eval = @state_store.evaluate_feature_flag(
    key~,
    version=v,
    platform=DarwinArm64,
    release_projection=stable_rel,
    flag_projection=reused_for_other_rule,
    attestations=atts,
    now_ms=1800L,
    verify_proof=_ => None,
  )
  @expect.expect(
    after_forgery_eval is Disabled(source="flags-ledger-kill-switch", ..),
  ).to_equal(true)

  // 6. Unbound FeatureFlag attestation (`rule_digest=None`) MUST fail closed!
  let unbound_att = @state_store.Attestation::with_signature(
    @state_store.AttestationBody(
      id=@state_store.AttestationId("att-flag-unbound"),
      actor=@state_store.ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=sha, version=None),
      scope=FeatureFlag(flag_key=key, rule_digest=None),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=@state_store.AttestationRationale("unbound flag attestation"),
      evidence_refs=[],
      issued_at_ms=1000L,
      expires_at_ms=None,
    ),
    valid_flag_sig(),
  )
  let unbound_proj = @state_store.fold_flag_ledger(
    [
      FlagRuleUpdated(
        key~,
        rule=EnabledForAll,
        attestation_id=Some(unbound_att.id()),
        updated_at_ms=1100L,
      ),
    ],
    [unbound_att],
    now_ms=1200L,
    verify_proof=_ => None,
  )
  @expect.expect(unbound_proj.flags.get(key)).to_equal(None)
  @expect.expect(unbound_proj.ignored_warnings.length()).to_equal(1)
}
