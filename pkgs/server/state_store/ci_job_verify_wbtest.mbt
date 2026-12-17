// Pure unit tests for `parse_github_repo_slug_from_remote_url` and
// `verify_ci_run_job_response` (all 4 targets).

///|
fn make_test_publish_attestation(
  id~ : String = "att-pub-preview",
  version~ : @contracts.Version,
  channel~ : @contracts.Channel = Preview,
  commit_sha~ : String,
  artifact_digest~ : String,
) -> Attestation raise {
  let body = AttestationBody(
    id=AttestationId(id),
    actor=ActorIdentity("github:damian"),
    authority_role=RepoAdmin,
    target=Release(
      version~,
      commit_sha=GitCommitId(commit_sha),
      artifact_digest=Sha256Digest(artifact_digest),
    ),
    scope=ChannelPublish(channel~),
    disposition=Approved,
    policy_context=if version.major() == 0 { Pre1_0 } else { Production },
    rationale=AttestationRationale(
      "published v\{version.to_string()} on \{channel.name()}",
    ),
    evidence_refs=[],
    issued_at_ms=1_780_271_900_000L,
    expires_at_ms=None,
  )
  Attestation::with_signature(
    body,
    SshSig(
      key_fingerprint=Sha256Digest("sha256:" + "e".repeat(64)),
      principal=NonEmptyText("github:damian", field="principal"),
      namespace_name=NonEmptyText(
        @app.attestation_ssh_namespace,
        field="namespace_name",
      ),
      armored_sig=NonEmptyText("SIG", field="armored_sig"),
    ),
  )
}

///|
fn make_test_ci_attestation(
  commit_sha~ : String,
  platform~ : SmokePlatform,
  workflow_run_id~ : String,
  job_id~ : String,
  job_name~ : String,
  workflow_ref~ : String = ".github/workflows/post-release-verify.yml",
) -> Attestation raise {
  let body = AttestationBody(
    id=AttestationId("att-ci-1"),
    actor=ActorIdentity("github-actions:moonrockz/mission-control"),
    authority_role=CiVerifier,
    target=Commit(
      commit_sha=GitCommitId(commit_sha),
      version=Some(@contracts.Version::Version("0.19.0")),
    ),
    scope=SmokePlatform(platform~),
    disposition=Verified,
    policy_context=Pre1_0,
    rationale=AttestationRationale("post-release smoke verified"),
    evidence_refs=[],
    issued_at_ms=1_780_272_000_000L,
    expires_at_ms=None,
  )
  Attestation::with_signature(
    body,
    CiRunJobRef(
      workflow_run_id=NonEmptyText(workflow_run_id, field="workflow_run_id"),
      job_id=NonEmptyText(job_id, field="job_id"),
      job_name=NonEmptyText(job_name, field="job_name"),
      workflow_ref=NonEmptyText(workflow_ref, field="workflow_ref"),
      expected_platform=platform,
    ),
  )
}

///|
test "parse_github_repo_slug_from_remote_url parses https, ssh, and rejects non-github URLs" {
  assert_eq(
    parse_github_repo_slug_from_remote_url(
      "https://github.com/moonrockz/mission-control.git",
    ),
    Some("moonrockz/mission-control"),
  )
  assert_eq(
    parse_github_repo_slug_from_remote_url(
      "git@github.com:moonrockz/mission-control.git",
    ),
    Some("moonrockz/mission-control"),
  )
  assert_eq(
    parse_github_repo_slug_from_remote_url(
      "ssh://git@github.com/moonrockz/mission-control",
    ),
    Some("moonrockz/mission-control"),
  )
  assert_eq(parse_github_repo_slug_from_remote_url("/tmp/local-bare.git"), None)
}

///|
test "verify_ci_run_job_response accepts matching workflow-produced job and fails closed on mismatches" {
  let sha = "a".repeat(40)
  let other_sha = "b".repeat(40)
  let att = make_test_ci_attestation(
    commit_sha=sha,
    platform=Macos,
    workflow_run_id="5555",
    job_id="101",
    job_name="Verify macOS (darwin-arm64)",
  )
  let run_ok =
    #|{"id":5555,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/post-release-verify.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let jobs_ok =
    #|{"jobs":[{"id":101,"run_id":5555,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"}]}
  let jobs_missing_ts =
    #|{"jobs":[{"id":101,"run_id":5555,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"success"}]}
  let jobs_failed =
    #|{"jobs":[{"id":101,"run_id":5555,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"failure","completed_at":"2026-06-01T00:01:00Z"}]}
  let run_wrong_sha =
    #|{"id":5555,"head_sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","path":".github/workflows/post-release-verify.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let run_fork =
    #|{"id":5555,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/post-release-verify.yml","head_repository":{"full_name":"attacker/mission-control"}}
  let run_untrusted_wf =
    #|{"id":5555,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/ci.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let att_wrong_sha = make_test_ci_attestation(
    commit_sha=other_sha,
    platform=Macos,
    workflow_run_id="5555",
    job_id="101",
    job_name="Verify macOS (darwin-arm64)",
  )
  assert_eq(
    verify_ci_run_job_response_with_timestamp(
      run_ok,
      jobs_ok,
      att~,
      expected_repo=Some("moonrockz/mission-control"),
    ),
    Ok(1_780_272_000_000L),
  )
  assert_true(
    verify_ci_run_job_response_with_timestamp(
      run_ok,
      jobs_missing_ts,
      att~,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Err(CiJobNotSucceeded(..)),
  )
  assert_eq(
    verify_ci_run_job_response(
      run_ok,
      jobs_ok,
      att~,
      expected_repo=Some("moonrockz/mission-control"),
    ),
    None,
  )
  assert_true(
    verify_ci_run_job_response(
      run_ok,
      jobs_failed,
      att~,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Some(CiJobNotSucceeded(..)),
  )
  assert_true(
    verify_ci_run_job_response(
      run_wrong_sha,
      jobs_ok,
      att~,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Some(CiJobNotSucceeded(..)),
  )
  assert_true(
    verify_ci_run_job_response(
      run_ok,
      jobs_ok,
      att=att_wrong_sha,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Some(CiJobNotSucceeded(..)),
  )
  assert_true(
    verify_ci_run_job_response(
      run_fork,
      jobs_ok,
      att~,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Some(CiJobNotSucceeded(..)),
  )
  assert_true(
    verify_ci_run_job_response(
      run_untrusted_wf,
      jobs_ok,
      att~,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Some(CiJobNotSucceeded(..)),
  )
  // Rejects cross-architecture substitution: `Smoke (windows-arm64)` presented as `Windows` (windows-x64)!
  let win_arm64_as_x64 = make_test_ci_attestation(
    commit_sha=sha,
    platform=Windows,
    workflow_run_id="5555",
    job_id="404",
    job_name="Smoke (windows-arm64)",
  )
  let jobs_win_arm64 =
    #|{"jobs":[{"id":404,"run_id":5555,"name":"Smoke (windows-arm64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"}]}
  assert_true(
    verify_ci_run_job_response(
      run_ok,
      jobs_win_arm64,
      att=win_arm64_as_x64,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Some(CiJobNotSucceeded(..)),
  )
  let win_arm64_exact = make_test_ci_attestation(
    commit_sha=sha,
    platform=WindowsArm64,
    workflow_run_id="5555",
    job_id="404",
    job_name="Smoke (windows-arm64)",
  )
  assert_eq(
    verify_ci_run_job_response(
      run_ok,
      jobs_win_arm64,
      att=win_arm64_exact,
      expected_repo=Some("moonrockz/mission-control"),
    ),
    None,
  )
}

///|
test "failed smoke CiRunJobRef verifies against non-success conclusion and demotes prior Passed verification" {
  let sha = "a".repeat(40)
  let dig = "sha256:" + "d".repeat(64)
  let v = @contracts.Version::Version("0.19.0")
  let pass_att = make_test_ci_attestation(
    commit_sha=sha,
    platform=Macos,
    workflow_run_id="5555",
    job_id="101",
    job_name="Verify macOS (darwin-arm64)",
  )
  let fail_body = AttestationBody(
    id=AttestationId("att-ci-fail-2"),
    actor=ActorIdentity("github-actions:moonrockz/mission-control"),
    authority_role=CiVerifier,
    target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
    scope=SmokePlatform(platform=Macos),
    disposition=Failed,
    policy_context=Pre1_0,
    rationale=AttestationRationale("post-release smoke failed"),
    evidence_refs=[],
    issued_at_ms=1_780_272_060_000L,
    expires_at_ms=None,
  )
  let fail_att = Attestation::with_signature(
    fail_body,
    CiRunJobRef(
      workflow_run_id=NonEmptyText("5556", field="workflow_run_id"),
      job_id=NonEmptyText("102", field="job_id"),
      job_name=NonEmptyText("Verify macOS (darwin-arm64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/post-release-verify.yml",
        field="workflow_ref",
      ),
      expected_platform=Macos,
    ),
  )
  let run_pass =
    #|{"id":5555,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/post-release-verify.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let jobs_pass =
    #|{"jobs":[{"id":101,"run_id":5555,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"}]}
  let run_fail =
    #|{"id":5556,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/post-release-verify.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let jobs_fail =
    #|{"jobs":[{"id":102,"run_id":5556,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"failure","completed_at":"2026-06-01T00:01:00Z"}]}
  let jobs_fail_actually_passed =
    #|{"jobs":[{"id":102,"run_id":5556,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:01:00Z"}]}
  // Failed attestation verifies against failure conclusion, refuses success conclusion.
  assert_eq(
    verify_ci_run_job_response(
      run_fail,
      jobs_fail,
      att=fail_att,
      expected_repo=Some("moonrockz/mission-control"),
    ),
    None,
  )
  assert_true(
    verify_ci_run_job_response(
      run_fail,
      jobs_fail_actually_passed,
      att=fail_att,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Some(CiJobNotSucceeded(..)),
  )
  // Fold Passed followed by verified Failed -> final outcome is Failed and disables flag.
  let flag_key = FlagKey("desktop.fast-sync")
  let flag_rule : FlagRule = Scoped(
    channels=[Preview, Stable],
    platforms=Some([DarwinArm64, DarwinX64, WindowsX64, WindowsArm64]),
    min_version=None,
    require_verified_release=true,
  )
  let flag_att_body = AttestationBody(
    id=AttestationId("att-flag-1"),
    actor=ActorIdentity("github:damian"),
    authority_role=RepoAdmin,
    target=Commit(commit_sha=GitCommitId(sha), version=None),
    scope=FeatureFlag(
      flag_key~,
      rule_digest=Some(flag_rule_digest(flag_key, flag_rule)),
    ),
    disposition=Approved,
    policy_context=Pre1_0,
    rationale=AttestationRationale("enable rollout"),
    evidence_refs=[],
    issued_at_ms=1_780_271_900_000L,
    expires_at_ms=None,
  )
  let flag_att = Attestation::with_signature(
    flag_att_body,
    SshSig(
      key_fingerprint=Sha256Digest("sha256:" + "e".repeat(64)),
      principal=NonEmptyText("github:damian", field="principal"),
      namespace_name=NonEmptyText(
        @app.attestation_ssh_namespace,
        field="namespace_name",
      ),
      armored_sig=NonEmptyText("SIG", field="armored_sig"),
    ),
  )
  let pub_att = make_test_publish_attestation(
    version=v,
    commit_sha=sha,
    artifact_digest=dig,
  )
  let atts : ReadOnlyArray[Attestation] = [
    pub_att, pass_att, fail_att, flag_att,
  ]
  let verify_proof = (att : Attestation) => {
    if att.id() == pass_att.id() {
      verify_ci_run_job_response(
        run_pass,
        jobs_pass,
        att~,
        expected_repo=Some("moonrockz/mission-control"),
      )
    } else if att.id() == fail_att.id() {
      verify_ci_run_job_response(
        run_fail,
        jobs_fail,
        att~,
        expected_repo=Some("moonrockz/mission-control"),
      )
    } else {
      None
    }
  }
  let rel_events : ReadOnlyArray[ReleaseLedgerEvent] = [
    ChannelReleasePublished(
      version=v,
      channel=Preview,
      commit_sha=GitCommitId(sha),
      artifact_digest=Sha256Digest(dig),
      attestation_id=pub_att.id(),
      mooncakes_published=false,
      published_at_ms=1_780_271_900_000L,
    ),
    PostReleaseVerificationRecorded(
      version=v,
      platform=Macos,
      outcome=Passed,
      attestation_id=pass_att.id(),
      recorded_at_ms=1_780_272_000_000L,
    ),
    PostReleaseVerificationRecorded(
      version=v,
      platform=Macos,
      outcome=Failed(detail="job Verify macOS concluded with failure"),
      attestation_id=fail_att.id(),
      recorded_at_ms=1_780_272_060_000L,
    ),
  ]
  let rel_proj = fold_release_ledger(
    rel_events,
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof~,
    evidence_timestamp_ms=att => {
      if att.id() == pass_att.id() {
        Some(1_780_272_000_000L)
      } else if att.id() == fail_att.id() {
        Some(1_780_272_060_000L)
      } else {
        None
      }
    },
  )
  assert_eq(rel_proj.ignored_warnings.length(), 0)
  let rel_rec = rel_proj.versions.get(v).unwrap()
  assert_true(rel_rec.verifications.get(Macos).unwrap().outcome is Failed(..))
  let flag_proj = fold_flag_ledger(
    [
      FlagRuleUpdated(
        key=flag_key,
        rule=Scoped(
          channels=[Preview, Stable],
          platforms=Some([DarwinArm64, DarwinX64, WindowsX64, WindowsArm64]),
          min_version=None,
          require_verified_release=true,
        ),
        attestation_id=Some(flag_att.id()),
        updated_at_ms=1_780_271_950_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  let eval_after_fail = evaluate_feature_flag(
    key=flag_key,
    flag_projection=flag_proj,
    release_projection=rel_proj,
    attestations=atts,
    version=v,
    platform=DarwinArm64,
    store_health=Healthy,
    local_overrides=Map([]),
    allow_local_overrides=false,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  assert_true(eval_after_fail is Disabled(..))
}

///|
test "require_verified_release demands exact architecture verification without sibling fallback" {
  let sha = "a".repeat(40)
  let dig = "sha256:" + "d".repeat(64)
  let v = @contracts.Version::Version("0.19.0")
  let macos_att = make_test_ci_attestation(
    commit_sha=sha,
    platform=Macos,
    workflow_run_id="5555",
    job_id="101",
    job_name="Verify macOS (darwin-arm64)",
  )
  let win_att = make_test_ci_attestation(
    commit_sha=sha,
    platform=Windows,
    workflow_run_id="5555",
    job_id="103",
    job_name="Verify Windows (windows-x64)",
  )
  let flag_key = FlagKey("desktop.arch-flag")
  let flag_rule : FlagRule = Scoped(
    channels=[Preview, Stable],
    platforms=Some([DarwinArm64, DarwinX64, WindowsX64, WindowsArm64]),
    min_version=None,
    require_verified_release=true,
  )
  let flag_att_body = AttestationBody(
    id=AttestationId("att-flag-arch"),
    actor=ActorIdentity("github:damian"),
    authority_role=RepoAdmin,
    target=Commit(commit_sha=GitCommitId(sha), version=None),
    scope=FeatureFlag(
      flag_key~,
      rule_digest=Some(flag_rule_digest(flag_key, flag_rule)),
    ),
    disposition=Approved,
    policy_context=Pre1_0,
    rationale=AttestationRationale("enable rollout"),
    evidence_refs=[],
    issued_at_ms=1_780_271_900_000L,
    expires_at_ms=None,
  )
  let flag_att = Attestation::with_signature(
    flag_att_body,
    SshSig(
      key_fingerprint=Sha256Digest("sha256:" + "e".repeat(64)),
      principal=NonEmptyText("github:damian", field="principal"),
      namespace_name=NonEmptyText(
        @app.attestation_ssh_namespace,
        field="namespace_name",
      ),
      armored_sig=NonEmptyText("SIG", field="armored_sig"),
    ),
  )
  let win_att_unique = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-win-1"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=Windows),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("windows-x64 smoke passed"),
      evidence_refs=[],
      issued_at_ms=1_780_272_000_000L,
      expires_at_ms=None,
    ),
    win_att.signature(),
  )
  let pub_att = make_test_publish_attestation(
    version=v,
    commit_sha=sha,
    artifact_digest=dig,
  )
  let atts : ReadOnlyArray[Attestation] = [
    pub_att, macos_att, win_att_unique, flag_att,
  ]
  let verify_proof = (_att : Attestation) => None
  let rel_proj = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_att.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=macos_att.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Windows,
        outcome=Passed,
        attestation_id=win_att_unique.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof~,
    evidence_timestamp_ms=_ => Some(1_780_272_000_000L),
  )
  let flag_proj = fold_flag_ledger(
    [
      FlagRuleUpdated(
        key=flag_key,
        rule=Scoped(
          channels=[Preview, Stable],
          platforms=Some([DarwinArm64, DarwinX64, WindowsX64, WindowsArm64]),
          min_version=None,
          require_verified_release=true,
        ),
        attestation_id=Some(flag_att.id()),
        updated_at_ms=1_780_271_950_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  // Exact verified architectures enable; unverified sibling architectures stay Disabled!
  let darwin_arm64 = evaluate_feature_flag(
    key=flag_key,
    flag_projection=flag_proj,
    release_projection=rel_proj,
    attestations=atts,
    version=v,
    platform=DarwinArm64,
    store_health=Healthy,
    local_overrides=Map([]),
    allow_local_overrides=false,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  let darwin_x64 = evaluate_feature_flag(
    key=flag_key,
    flag_projection=flag_proj,
    release_projection=rel_proj,
    attestations=atts,
    version=v,
    platform=DarwinX64,
    store_health=Healthy,
    local_overrides=Map([]),
    allow_local_overrides=false,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  let windows_x64 = evaluate_feature_flag(
    key=flag_key,
    flag_projection=flag_proj,
    release_projection=rel_proj,
    attestations=atts,
    version=v,
    platform=WindowsX64,
    store_health=Healthy,
    local_overrides=Map([]),
    allow_local_overrides=false,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  let windows_arm64 = evaluate_feature_flag(
    key=flag_key,
    flag_projection=flag_proj,
    release_projection=rel_proj,
    attestations=atts,
    version=v,
    platform=WindowsArm64,
    store_health=Healthy,
    local_overrides=Map([]),
    allow_local_overrides=false,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  assert_true(darwin_arm64 is Enabled(..))
  assert_true(darwin_x64 is Disabled(..))
  assert_true(windows_x64 is Enabled(..))
  assert_true(windows_arm64 is Disabled(..))
}

///|
test "CiRunJobRef cannot prove Revoked/Waived/Approved dispositions or revoke an owner kill-switch attestation" {
  let sha = "a".repeat(40)
  let v = @contracts.Version::Version("0.19.0")
  let flag_key = FlagKey("desktop.kill-protected")
  let kill_rule : FlagRule = Disabled(
    reason=NonEmptyText("incident kill switch"),
  )
  let owner_kill_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-owner-kill-1"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=FeatureFlag(
        flag_key~,
        rule_digest=Some(flag_rule_digest(flag_key, kill_rule)),
      ),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=AttestationRationale("emergency kill switch"),
      evidence_refs=[],
      issued_at_ms=1_780_272_000_000L,
      expires_at_ms=None,
    ),
    SshSig(
      key_fingerprint=Sha256Digest("sha256:" + "e".repeat(64)),
      principal=NonEmptyText("github:damian", field="principal"),
      namespace_name=NonEmptyText(
        @app.attestation_ssh_namespace,
        field="namespace_name",
      ),
      armored_sig=NonEmptyText("SIG", field="armored_sig"),
    ),
  )
  let ci_sig = AttestationSignature::CiRunJobRef(
    workflow_run_id=NonEmptyText("5555", field="workflow_run_id"),
    job_id=NonEmptyText("101", field="job_id"),
    job_name=NonEmptyText("Verify macOS (darwin-arm64)", field="job_name"),
    workflow_ref=NonEmptyText(
      ".github/workflows/post-release-verify.yml",
      field="workflow_ref",
    ),
    expected_platform=Macos,
  )
  // Forged revocation referencing a real passing CI smoke job:
  let forged_ci_revoke = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-forged-ci-revoke"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=Macos),
      disposition=Revoked(replaces=owner_kill_att.id()),
      policy_context=Pre1_0,
      rationale=AttestationRationale("forged revoke via passing smoke job"),
      evidence_refs=[],
      issued_at_ms=1_780_272_050_000L,
      expires_at_ms=None,
    ),
    ci_sig,
  )
  let run_ok =
    #|{"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/post-release-verify.yml","repository":{"full_name":"moonrockz/mission-control"}}
  let jobs_ok =
    #|{"jobs":[{"id":101,"run_id":5555,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"}]}
  // 1. Direct CI job verifier rejects Revoked disposition!
  assert_eq(
    verify_ci_run_job_response(
      run_ok,
      jobs_ok,
      att=forged_ci_revoke,
      expected_repo=Some("moonrockz/mission-control"),
    ),
    Some(DispositionMismatch),
  )
  // 2. evaluate_attestation_log rejects forged_ci_revoke AND keeps owner_kill_att Active!
  let statuses = evaluate_attestation_log(
    [owner_kill_att, forged_ci_revoke],
    now_ms=1_780_272_100_000L,
    verify_proof=_ => None,
  )
  assert_eq(statuses.get(owner_kill_att.id()), Some(Active))
  assert_eq(
    statuses.get(forged_ci_revoke.id()),
    Some(Rejected(reason=DispositionMismatch)),
  )
}

///|
test "fold_release_ledger rejects replayed superseded Passed verification after a newer Failed result" {
  let sha = "a".repeat(40)
  let dig = "sha256:" + "d".repeat(64)
  let v = @contracts.Version::Version("0.19.0")
  let pass_att_1 = make_test_ci_attestation(
    commit_sha=sha,
    platform=Macos,
    workflow_run_id="5555",
    job_id="101",
    job_name="Verify macOS (darwin-arm64)",
  )
  let fail_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-fail-macos-2"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=Macos),
      disposition=Failed,
      policy_context=Pre1_0,
      rationale=AttestationRationale("post-release smoke failed"),
      evidence_refs=[],
      issued_at_ms=1_780_272_060_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("5556", field="workflow_run_id"),
      job_id=NonEmptyText("102", field="job_id"),
      job_name=NonEmptyText("Verify macOS (darwin-arm64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/post-release-verify.yml",
        field="workflow_ref",
      ),
      expected_platform=Macos,
    ),
  )
  let pass_att_2 = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-pass-macos-3"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=Macos),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("post-release smoke rerun passed"),
      evidence_refs=[],
      issued_at_ms=1_780_272_120_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("5557", field="workflow_run_id"),
      job_id=NonEmptyText("103", field="job_id"),
      job_name=NonEmptyText("Verify macOS (darwin-arm64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/post-release-verify.yml",
        field="workflow_ref",
      ),
      expected_platform=Macos,
    ),
  )
  let ci_ts = (att : Attestation) => {
    if att.id() == pass_att_1.id() {
      Some(1_780_272_000_000L)
    } else if att.id() == fail_att.id() {
      Some(1_780_272_060_000L)
    } else if att.id() == pass_att_2.id() {
      Some(1_780_272_120_000L)
    } else {
      None
    }
  }
  let pub_att = make_test_publish_attestation(
    version=v,
    commit_sha=sha,
    artifact_digest=dig,
  )
  let atts : ReadOnlyArray[Attestation] = [
    pub_att, pass_att_1, fail_att, pass_att_2,
  ]
  // Sequence: Passed (old) -> Failed (newer) -> Replayed old Passed -> MUST stay Failed!
  let replayed_proj = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_att.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=pass_att_1.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Failed(detail="job failed"),
        attestation_id=fail_att.id(),
        recorded_at_ms=1_780_272_060_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=pass_att_1.id(),
        recorded_at_ms=1_780_272_200_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_300_000L,
    verify_proof=_ => None,
    evidence_timestamp_ms=ci_ts,
  )
  assert_true(
    replayed_proj.versions.get(v).unwrap().verifications.get(Macos).unwrap().outcome
    is Failed(..),
  )
  assert_eq(replayed_proj.ignored_warnings.length(), 1)

  // Genuinely newer Passed attestation (`pass_att_2`, authenticated completed_at after `fail_att`) succeeds!
  let recovered_proj = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_att.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=pass_att_1.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Failed(detail="job failed"),
        attestation_id=fail_att.id(),
        recorded_at_ms=1_780_272_060_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=pass_att_2.id(),
        recorded_at_ms=1_780_272_120_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_300_000L,
    verify_proof=_ => None,
    evidence_timestamp_ms=ci_ts,
  )
  assert_true(
    recovered_proj.versions.get(v).unwrap().verifications.get(Macos).unwrap().outcome
    is Passed,
  )
  assert_eq(recovered_proj.ignored_warnings.length(), 0)
}

///|
test "fold_release_ledger rejects reissued old CiRunJobRef with new ID and forged future issued_at_ms" {
  let sha = "a".repeat(40)
  let dig = "sha256:" + "d".repeat(64)
  let v = @contracts.Version::Version("0.19.0")
  // Original successful CI run 5555 / job 101 completed at 00:00:00Z.
  let pass_att_orig = make_test_ci_attestation(
    commit_sha=sha,
    platform=Macos,
    workflow_run_id="5555",
    job_id="101",
    job_name="Verify macOS (darwin-arm64)",
  )
  // Later failed CI run 5556 / job 102 completed at 00:01:00Z.
  let fail_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-fail-macos-later"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=Macos),
      disposition=Failed,
      policy_context=Pre1_0,
      rationale=AttestationRationale("post-release smoke failed"),
      evidence_refs=[],
      issued_at_ms=1_780_272_060_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("5556", field="workflow_run_id"),
      job_id=NonEmptyText("102", field="job_id"),
      job_name=NonEmptyText("Verify macOS (darwin-arm64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/post-release-verify.yml",
        field="workflow_ref",
      ),
      expected_platform=Macos,
    ),
  )
  // Attacker clones old successful CiRunJobRef (5555 / 101) with a brand-new ID
  // and forged future issued_at_ms (200 seconds AFTER the failure) + recomputed digest!
  let reissued_old_pass = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-forged-reissue"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=Macos),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("reissued old passing run"),
      evidence_refs=[],
      issued_at_ms=1_780_272_260_000L,
      expires_at_ms=None,
    ),
    pass_att_orig.signature(),
  )
  let run_5555 =
    #|{"id":5555,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/post-release-verify.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let jobs_5555 =
    #|{"jobs":[{"id":101,"run_id":5555,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"}]}
  let run_5556 =
    #|{"id":5556,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/post-release-verify.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let jobs_5556 =
    #|{"jobs":[{"id":102,"run_id":5556,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"failure","completed_at":"2026-06-01T00:01:00Z"}]}
  let pub_att = make_test_publish_attestation(
    version=v,
    commit_sha=sha,
    artifact_digest=dig,
  )
  let atts : ReadOnlyArray[Attestation] = [
    pub_att, pass_att_orig, fail_att, reissued_old_pass,
  ]
  let proofs : Map[AttestationId, AttestationRejectionReason?] = Map([])
  let timestamps : Map[AttestationId, Int64] = Map([])
  for att in atts {
    if att.id() == pub_att.id() {
      proofs[att.id()] = None
      continue
    }
    let (rjson, jjson) = if att.id() == fail_att.id() {
      (run_5556, jobs_5556)
    } else {
      (run_5555, jobs_5555)
    }
    match
      verify_ci_run_job_response_with_timestamp(
        rjson,
        jjson,
        att~,
        expected_repo=Some("moonrockz/mission-control"),
      ) {
      Ok(ts) => {
        proofs[att.id()] = None
        timestamps[att.id()] = ts
      }
      Err(reason) => proofs[att.id()] = Some(reason)
    }
  }
  // 1) Even with a brand-new attestation ID and forged future issued_at_ms,
  //    reissuing old run 5555/101 after failed run 5556/102 MUST stay Failed!
  let proj_after_reissue = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_att.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=pass_att_orig.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Failed(detail="smoke failed"),
        attestation_id=fail_att.id(),
        recorded_at_ms=1_780_272_060_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=reissued_old_pass.id(),
        recorded_at_ms=1_780_272_260_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_300_000L,
    verify_proof=att => proofs.get(att.id()).unwrap_or(None),
    evidence_timestamp_ms=att => timestamps.get(att.id()),
  )
  assert_true(
    proj_after_reissue.versions.get(v).unwrap().verifications
    .get(Macos)
    .unwrap().outcome
    is Failed(..),
  )
  assert_eq(proj_after_reissue.ignored_warnings.length(), 1)

  // 2) Even if run 5555/101 was NEVER recorded before fail_att, introducing it
  //    later with forged issued_at_ms MUST still fail because completed_at (00:00Z) < (00:01Z)!
  let proj_late_old_pass = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_att.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Failed(detail="smoke failed"),
        attestation_id=fail_att.id(),
        recorded_at_ms=1_780_272_060_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=reissued_old_pass.id(),
        recorded_at_ms=1_780_272_260_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_300_000L,
    verify_proof=att => proofs.get(att.id()).unwrap_or(None),
    evidence_timestamp_ms=att => timestamps.get(att.id()),
  )
  assert_true(
    proj_late_old_pass.versions.get(v).unwrap().verifications
    .get(Macos)
    .unwrap().outcome
    is Failed(..),
  )
  assert_eq(proj_late_old_pass.ignored_warnings.length(), 1)

  // 3) Without authenticated CI timestamps, CiRunJobRef fails closed!
  let proj_no_ts = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_att.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=pass_att_orig.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_300_000L,
    verify_proof=_ => None,
  )
  assert_true(
    proj_no_ts.versions.get(v).unwrap().verifications.get(Macos) is None,
  )
  assert_eq(proj_no_ts.ignored_warnings.length(), 1)
}

///|
test "workflow-emitted ChannelReleasePublished and ReleasePromoted JSON payloads decode through WireReleaseLedgerEvent" {
  let pub_json =
    #|{"ChannelReleasePublished":{"artifact_digest":"sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","attestation_id":"att-ci-release-pub-v0.19.0-preview-901","channel":"Preview","commit_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","mooncakes_published":false,"published_at_ms":"1780272000000","version":"0.19.0"}}
  let promo_json =
    #|{"ReleasePromoted":{"attestation_id":"att-promo-1","from":"Preview","mooncakes_published":true,"promoted_at_ms":"1780272500000","to":"Stable","version":"0.19.0"}}
  let pub_wire : @app.WireReleaseLedgerEvent = @json.from_json(
    @json.parse(pub_json),
  )
  let promo_wire : @app.WireReleaseLedgerEvent = @json.from_json(
    @json.parse(promo_json),
  )
  assert_true(pub_wire is ChannelReleasePublished(channel=Preview, ..))
  assert_true(promo_wire is ReleasePromoted(from=Preview, to=Stable, ..))
  let pub_dom = domain_release_ledger_event(pub_wire)
  let promo_dom = domain_release_ledger_event(promo_wire)
  assert_true(
    pub_dom is ChannelReleasePublished(published_at_ms=1_780_272_000_000L, ..),
  )
  assert_true(
    promo_dom is ReleasePromoted(promoted_at_ms=1_780_272_500_000L, ..),
  )
}

///|
test "Linux x64 smoke verification does not satisfy Linux ARM64 flag evaluation or CI verification" {
  let sha = "a".repeat(40)
  let dig = "sha256:" + "d".repeat(64)
  let v = @contracts.Version::Version("0.19.0")
  let run_json =
    #|{"id":8888,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/release.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let jobs_json =
    #|{"jobs":[{"id":201,"run_id":8888,"name":"Smoke (linux-x64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"},{"id":202,"run_id":8888,"name":"Smoke (linux-arm64)","status":"completed","conclusion":"failure","completed_at":"2026-06-01T00:01:00Z"}]}
  let x64_pass_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-linux-x64-pass"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=Linux),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("linux-x64 smoke passed"),
      evidence_refs=[],
      issued_at_ms=1_780_272_000_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("8888", field="workflow_run_id"),
      job_id=NonEmptyText("201", field="job_id"),
      job_name=NonEmptyText("Smoke (linux-x64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/release.yml",
        field="workflow_ref",
      ),
      expected_platform=Linux,
    ),
  )
  // Cross-arch substitution: presenting passing linux-x64 job as LinuxArm64 MUST fail!
  let x64_as_arm64 = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-linux-x64-as-arm64"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=LinuxArm64),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("cross-arch spoof"),
      evidence_refs=[],
      issued_at_ms=1_780_272_000_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("8888", field="workflow_run_id"),
      job_id=NonEmptyText("201", field="job_id"),
      job_name=NonEmptyText("Smoke (linux-x64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/release.yml",
        field="workflow_ref",
      ),
      expected_platform=LinuxArm64,
    ),
  )
  let arm64_fail_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-linux-arm64-fail"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
      scope=SmokePlatform(platform=LinuxArm64),
      disposition=Failed,
      policy_context=Pre1_0,
      rationale=AttestationRationale("linux-arm64 smoke failed"),
      evidence_refs=[],
      issued_at_ms=1_780_272_060_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("8888", field="workflow_run_id"),
      job_id=NonEmptyText("202", field="job_id"),
      job_name=NonEmptyText("Smoke (linux-arm64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/release.yml",
        field="workflow_ref",
      ),
      expected_platform=LinuxArm64,
    ),
  )
  assert_eq(
    verify_ci_run_job_response_with_timestamp(
      run_json,
      jobs_json,
      att=x64_pass_att,
      expected_repo=Some("moonrockz/mission-control"),
    ),
    Ok(1_780_272_000_000L),
  )
  assert_true(
    verify_ci_run_job_response_with_timestamp(
      run_json,
      jobs_json,
      att=x64_as_arm64,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Err(CiJobNotSucceeded(..)),
  )
  assert_eq(
    verify_ci_run_job_response_with_timestamp(
      run_json,
      jobs_json,
      att=arm64_fail_att,
      expected_repo=Some("moonrockz/mission-control"),
    ),
    Ok(1_780_272_060_000L),
  )

  let flag_key = FlagKey("linux.native-accel")
  let flag_rule : FlagRule = Scoped(
    channels=[Preview, Stable],
    platforms=Some([LinuxX64, LinuxArm64]),
    min_version=None,
    require_verified_release=true,
  )
  let flag_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-flag-linux-accel"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=GitCommitId(sha), version=None),
      scope=FeatureFlag(
        flag_key~,
        rule_digest=Some(flag_rule_digest(flag_key, flag_rule)),
      ),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=AttestationRationale("enable verified linux platforms"),
      evidence_refs=[],
      issued_at_ms=1_780_271_900_000L,
      expires_at_ms=None,
    ),
    SshSig(
      key_fingerprint=Sha256Digest("sha256:" + "e".repeat(64)),
      principal=NonEmptyText("github:damian", field="principal"),
      namespace_name=NonEmptyText(
        @app.attestation_ssh_namespace,
        field="namespace_name",
      ),
      armored_sig=NonEmptyText("SIG", field="armored_sig"),
    ),
  )
  let pub_att = make_test_publish_attestation(
    version=v,
    commit_sha=sha,
    artifact_digest=dig,
  )
  let atts : ReadOnlyArray[Attestation] = [
    pub_att, x64_pass_att, arm64_fail_att, flag_att,
  ]
  let rel_proj = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_att.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Linux,
        outcome=Passed,
        attestation_id=x64_pass_att.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=LinuxArm64,
        outcome=Failed(detail="linux-arm64 smoke failed"),
        attestation_id=arm64_fail_att.id(),
        recorded_at_ms=1_780_272_060_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof=_ => None,
    evidence_timestamp_ms=att => {
      if att.id() == x64_pass_att.id() {
        Some(1_780_272_000_000L)
      } else if att.id() == arm64_fail_att.id() {
        Some(1_780_272_060_000L)
      } else {
        None
      }
    },
  )
  let wire_rel = rel_proj.versions.get(v).unwrap().to_wire()
  assert_eq(wire_rel.verifications.length(), 2)
  assert_eq(wire_rel.verifications[0].platform, @app.WireSmokePlatform::Linux)
  assert_eq(
    wire_rel.verifications[0].outcome,
    @app.WireVerificationOutcome::Passed,
  )
  assert_eq(
    wire_rel.verifications[1].platform,
    @app.WireSmokePlatform::LinuxArm64,
  )
  assert_true(wire_rel.verifications[1].outcome is Failed(..))

  let flag_proj = fold_flag_ledger(
    [
      FlagRuleUpdated(
        key=flag_key,
        rule=flag_rule,
        attestation_id=Some(flag_att.id()),
        updated_at_ms=1_780_271_950_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof=_ => None,
  )
  // LinuxX64 has passing Linux smoke -> Enabled!
  let eval_x64 = evaluate_feature_flag(
    key=flag_key,
    version=v,
    platform=LinuxX64,
    release_projection=rel_proj,
    flag_projection=flag_proj,
    attestations=atts,
    local_overrides=Map([]),
    now_ms=1_780_272_100_000L,
    verify_proof=_ => None,
  )
  assert_true(eval_x64 is Enabled(..))
  // LinuxArm64 has failing LinuxArm64 smoke -> MUST stay Disabled!
  let eval_arm64 = evaluate_feature_flag(
    key=flag_key,
    version=v,
    platform=LinuxArm64,
    release_projection=rel_proj,
    flag_projection=flag_proj,
    attestations=atts,
    local_overrides=Map([]),
    now_ms=1_780_272_100_000L,
    verify_proof=_ => None,
  )
  assert_true(eval_arm64 is Disabled(..))
}

///|
test "fold_release_ledger enforces promotion eligibility and restricts smoke waivers to pre-1.0 versions" {
  let sha = "a".repeat(40)
  let dig = "sha256:" + "d".repeat(64)
  let v0 = @contracts.Version::Version("0.19.0")
  let v1 = @contracts.Version::Version("1.0.0")
  let ssh_sig : AttestationSignature = SshSig(
    key_fingerprint=Sha256Digest("sha256:" + "e".repeat(64)),
    principal=NonEmptyText("github:damian", field="principal"),
    namespace_name=NonEmptyText(
      @app.attestation_ssh_namespace,
      field="namespace_name",
    ),
    armored_sig=NonEmptyText("SIG", field="armored_sig"),
  )
  let promo_v0 = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-promo-v0"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Release(
        version=v0,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
      ),
      scope=ChannelPromotion(from=Preview, to=Stable),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=AttestationRationale("promote 0.19.0"),
      evidence_refs=[],
      issued_at_ms=1_780_272_100_000L,
      expires_at_ms=None,
    ),
    ssh_sig,
  )
  let promo_v1 = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-promo-v1"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Release(
        version=v1,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
      ),
      scope=ChannelPromotion(from=Preview, to=Stable),
      disposition=Approved,
      policy_context=Production,
      rationale=AttestationRationale("promote 1.0.0"),
      evidence_refs=[],
      issued_at_ms=1_780_272_100_000L,
      expires_at_ms=None,
    ),
    ssh_sig,
  )
  let mac_pass_v0 = make_test_ci_attestation(
    commit_sha=sha,
    platform=Macos,
    workflow_run_id="9001",
    job_id="101",
    job_name="Verify macOS (darwin-arm64)",
  )
  let win_fail_v0 = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-win-fail-v0"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v0)),
      scope=SmokePlatform(platform=Windows),
      disposition=Failed,
      policy_context=Pre1_0,
      rationale=AttestationRationale("windows smoke failed"),
      evidence_refs=[],
      issued_at_ms=1_780_272_050_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("9001", field="workflow_run_id"),
      job_id=NonEmptyText("102", field="job_id"),
      job_name=NonEmptyText("Verify Windows (windows-x64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/post-release-verify.yml",
        field="workflow_ref",
      ),
      expected_platform=Windows,
    ),
  )
  let mac_pass_v1 = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-mac-pass-v1"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v1)),
      scope=SmokePlatform(platform=Macos),
      disposition=Verified,
      policy_context=Production,
      rationale=AttestationRationale("macos 1.0.0 smoke passed"),
      evidence_refs=[],
      issued_at_ms=1_780_272_000_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("9002", field="workflow_run_id"),
      job_id=NonEmptyText("201", field="job_id"),
      job_name=NonEmptyText("Verify macOS (darwin-arm64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/post-release-verify.yml",
        field="workflow_ref",
      ),
      expected_platform=Macos,
    ),
  )
  let win_waiver_v1 = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-waive-win-v1"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v1)),
      scope=SmokePlatform(platform=Windows),
      disposition=Waived,
      policy_context=Pre1_0,
      rationale=AttestationRationale("attempted pre-1.0 waiver on 1.0.0"),
      evidence_refs=[],
      issued_at_ms=1_780_272_050_000L,
      expires_at_ms=None,
    ),
    ssh_sig,
  )
  let win_waiver_v0 = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-waive-win-v0"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=GitCommitId(sha), version=Some(v0)),
      scope=SmokePlatform(platform=Windows),
      disposition=Waived,
      policy_context=Pre1_0,
      rationale=AttestationRationale("valid pre-1.0 runner outage waiver"),
      evidence_refs=[],
      issued_at_ms=1_780_272_050_000L,
      expires_at_ms=None,
    ),
    ssh_sig,
  )
  let flag_key = FlagKey("stable.only")
  let flag_rule : FlagRule = Scoped(
    channels=[Stable],
    platforms=Some([DarwinArm64, WindowsX64]),
    min_version=None,
    require_verified_release=true,
  )
  let flag_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-flag-stable-only"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=GitCommitId(sha), version=None),
      scope=FeatureFlag(
        flag_key~,
        rule_digest=Some(flag_rule_digest(flag_key, flag_rule)),
      ),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=AttestationRationale("enable on verified stable"),
      evidence_refs=[],
      issued_at_ms=1_780_271_950_000L,
      expires_at_ms=None,
    ),
    ssh_sig,
  )

  let pub_v0 = make_test_publish_attestation(
    id="att-pub-v0",
    version=v0,
    channel=Preview,
    commit_sha=sha,
    artifact_digest=dig,
  )
  let pub_v1 = make_test_publish_attestation(
    id="att-pub-v1",
    version=v1,
    channel=Preview,
    commit_sha=sha,
    artifact_digest=dig,
  )

  // 1) Signed ReleasePromoted BEFORE smoke evidence (missing Windows + macOS) MUST be ignored!
  let atts_missing : ReadOnlyArray[Attestation] = [pub_v0, promo_v0, flag_att]
  let proj_missing = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v0,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_v0.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      ReleasePromoted(
        version=v0,
        from=Preview,
        to=Stable,
        attestation_id=promo_v0.id(),
        mooncakes_published=true,
        promoted_at_ms=1_780_272_100_000L,
      ),
    ],
    atts_missing,
    now_ms=1_780_272_200_000L,
    verify_proof=_ => None,
  )
  assert_eq(
    resolve_effective_channel(proj_missing, version=v0),
    (Preview, NonProduction),
  )
  assert_eq(proj_missing.ignored_warnings.length(), 1)
  let flag_proj = fold_flag_ledger(
    [
      FlagRuleUpdated(
        key=flag_key,
        rule=flag_rule,
        attestation_id=Some(flag_att.id()),
        updated_at_ms=1_780_271_950_000L,
      ),
    ],
    atts_missing,
    now_ms=1_780_272_200_000L,
    verify_proof=_ => None,
  )
  assert_true(
    evaluate_feature_flag(
      key=flag_key,
      version=v0,
      platform=DarwinArm64,
      release_projection=proj_missing,
      flag_projection=flag_proj,
      attestations=atts_missing,
      local_overrides=Map([]),
      now_ms=1_780_272_200_000L,
      verify_proof=_ => None,
    )
    is Disabled(..),
  )

  // 2) Signed ReleasePromoted with macOS Passed + Windows Failed MUST be ignored!
  let atts_failed : ReadOnlyArray[Attestation] = [
    pub_v0, promo_v0, mac_pass_v0, win_fail_v0,
  ]
  let proj_failed = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v0,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_v0.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v0,
        platform=Macos,
        outcome=Passed,
        attestation_id=mac_pass_v0.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v0,
        platform=Windows,
        outcome=Failed(detail="win smoke failed"),
        attestation_id=win_fail_v0.id(),
        recorded_at_ms=1_780_272_050_000L,
      ),
      ReleasePromoted(
        version=v0,
        from=Preview,
        to=Stable,
        attestation_id=promo_v0.id(),
        mooncakes_published=true,
        promoted_at_ms=1_780_272_100_000L,
      ),
    ],
    atts_failed,
    now_ms=1_780_272_200_000L,
    verify_proof=_ => None,
    evidence_timestamp_ms=att => Some(att.body().issued_at_ms()),
  )
  assert_eq(
    resolve_effective_channel(proj_failed, version=v0),
    (Preview, NonProduction),
  )
  assert_eq(proj_failed.ignored_warnings.length(), 1)

  // 3) For 1.0.0, a signed Waived smoke attestation (even labeled Pre1_0) MUST NOT
  //    satisfy PostReleaseVerificationRecorded(Passed), promotion, or verification-gated flags!
  let atts_v1 : ReadOnlyArray[Attestation] = [
    pub_v1, promo_v1, mac_pass_v1, win_waiver_v1, flag_att,
  ]
  let proj_v1 = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v1,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_v1.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v1,
        platform=Macos,
        outcome=Passed,
        attestation_id=mac_pass_v1.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v1,
        platform=Windows,
        outcome=Passed,
        attestation_id=win_waiver_v1.id(),
        recorded_at_ms=1_780_272_050_000L,
      ),
      ReleasePromoted(
        version=v1,
        from=Preview,
        to=Stable,
        attestation_id=promo_v1.id(),
        mooncakes_published=true,
        promoted_at_ms=1_780_272_100_000L,
      ),
    ],
    atts_v1,
    now_ms=1_780_272_200_000L,
    verify_proof=_ => None,
    evidence_timestamp_ms=att => Some(att.body().issued_at_ms()),
  )
  // Both the 1.0.0 Waived verification AND the 1.0.0 ReleasePromoted MUST be ignored!
  assert_true(
    proj_v1.versions.get(v1).unwrap().verifications.get(Windows) is None,
  )
  assert_eq(
    resolve_effective_channel(proj_v1, version=v1),
    (Preview, NonProduction),
  )
  assert_eq(proj_v1.ignored_warnings.length(), 2)
  assert_eq(
    evaluate_promotion_eligibility(
      proj_v1,
      atts_v1,
      version=v1,
      to_channel=Stable,
      attestation_id=promo_v1.id(),
      now_ms=1_780_272_200_000L,
      verify_proof=_ => None,
    ),
    Err(MissingPlatformVerification(platform=Windows)),
  )
  assert_true(
    evaluate_feature_flag(
      key=flag_key,
      version=v1,
      platform=WindowsX64,
      release_projection=proj_v1,
      flag_projection=flag_proj,
      attestations=atts_v1,
      local_overrides=Map([]),
      now_ms=1_780_272_200_000L,
      verify_proof=_ => None,
    )
    is Disabled(..),
  )

  // 4) Pre-1.0 (0.19.0) with signed Pre1_0 Windows waiver + macOS Passed DOES promote cleanly!
  let atts_v0_waived : ReadOnlyArray[Attestation] = [
    pub_v0, promo_v0, mac_pass_v0, win_waiver_v0,
  ]
  let proj_v0_waived = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v0,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=pub_v0.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_900_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v0,
        platform=Macos,
        outcome=Passed,
        attestation_id=mac_pass_v0.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      ReleasePromoted(
        version=v0,
        from=Preview,
        to=Stable,
        attestation_id=promo_v0.id(),
        mooncakes_published=true,
        promoted_at_ms=1_780_272_100_000L,
      ),
    ],
    atts_v0_waived,
    now_ms=1_780_272_200_000L,
    verify_proof=_ => None,
    evidence_timestamp_ms=att => Some(att.body().issued_at_ms()),
  )
  assert_eq(
    resolve_effective_channel(proj_v0_waived, version=v0),
    (Stable, Production),
  )
  assert_eq(proj_v0_waived.ignored_warnings.length(), 0)
}

///|
test "synchronous release.yml smoke evidence unlocks direct Stable and Linux progressive flags" {
  let sha = "a".repeat(40)
  let dig = "sha256:" + "b".repeat(64)
  let v = @contracts.Version::Version("1.0.0")
  let run_json =
    #|{"id":6666,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/release.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let jobs_json =
    #|{"jobs":[{"id":801,"run_id":6666,"name":"Smoke (linux-x64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"},{"id":802,"run_id":6666,"name":"Smoke (linux-arm64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"},{"id":803,"run_id":6666,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"},{"id":805,"run_id":6666,"name":"Verify Windows (windows-x64)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:00:00Z"},{"id":899,"run_id":6666,"name":"GitHub release (v1.0.0, stable, bbbbbbbbbbbbbbbbbbbbbbbb)","status":"completed","conclusion":"success","completed_at":"2026-06-01T00:05:00Z"}]}
  let att_pub_stable = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-release-pub-v1.0.0-stable-899"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Release(
        version=v,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
      ),
      scope=ChannelPublish(channel=Stable),
      disposition=Verified,
      policy_context=Production,
      rationale=AttestationRationale("GitHub release published v1.0.0 stable"),
      evidence_refs=[],
      issued_at_ms=1_780_272_000_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("6666", field="workflow_run_id"),
      job_id=NonEmptyText("899", field="job_id"),
      job_name=NonEmptyText(
        expected_channel_publish_job_name(v, Stable, Sha256Digest(dig)),
        field="job_name",
      ),
      workflow_ref=NonEmptyText(
        ".github/workflows/release.yml",
        field="workflow_ref",
      ),
      expected_platform=Linux,
    ),
  )
  let make_sync_att = (
    id : String,
    platform : SmokePlatform,
    job_id : String,
    job_name : String,
  ) => {
    Attestation::with_signature(
      AttestationBody(
        id=AttestationId(id),
        actor=ActorIdentity("github-actions:moonrockz/mission-control"),
        authority_role=CiVerifier,
        target=Commit(commit_sha=GitCommitId(sha), version=Some(v)),
        scope=SmokePlatform(platform~),
        disposition=Verified,
        policy_context=Production,
        rationale=AttestationRationale("synchronous release.yml smoke"),
        evidence_refs=[],
        issued_at_ms=1_780_272_000_000L,
        expires_at_ms=None,
      ),
      CiRunJobRef(
        workflow_run_id=NonEmptyText("6666", field="workflow_run_id"),
        job_id=NonEmptyText(job_id, field="job_id"),
        job_name=NonEmptyText(job_name, field="job_name"),
        workflow_ref=NonEmptyText(
          ".github/workflows/release.yml",
          field="workflow_ref",
        ),
        expected_platform=platform,
      ),
    )
  }
  let att_linux = make_sync_att(
    "att-ci-release-v1.0.0-linux-801",
    Linux,
    "801",
    "Smoke (linux-x64)",
  )
  let att_linux_arm = make_sync_att(
    "att-ci-release-v1.0.0-linux-arm64-802",
    LinuxArm64,
    "802",
    "Smoke (linux-arm64)",
  )
  let att_mac = make_sync_att(
    "att-ci-release-v1.0.0-macos-803",
    Macos,
    "803",
    "Verify macOS (darwin-arm64)",
  )
  let att_win = make_sync_att(
    "att-ci-release-v1.0.0-windows-805",
    Windows,
    "805",
    "Verify Windows (windows-x64)",
  )
  let flag_key = FlagKey("progressive.sync-release")
  let flag_rule : FlagRule = Scoped(
    channels=[Stable],
    platforms=Some([LinuxX64, LinuxArm64, DarwinArm64, WindowsX64]),
    min_version=None,
    require_verified_release=true,
  )
  let flag_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-flag-sync-stable"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=GitCommitId(sha), version=None),
      scope=FeatureFlag(
        flag_key~,
        rule_digest=Some(flag_rule_digest(flag_key, flag_rule)),
      ),
      disposition=Approved,
      policy_context=Production,
      rationale=AttestationRationale("enable on verified stable"),
      evidence_refs=[],
      issued_at_ms=1_780_272_000_000L,
      expires_at_ms=None,
    ),
    SshSig(
      key_fingerprint=Sha256Digest("sha256:" + "e".repeat(64)),
      principal=NonEmptyText("github:damian", field="principal"),
      namespace_name=NonEmptyText(
        @app.attestation_ssh_namespace,
        field="namespace_name",
      ),
      armored_sig=NonEmptyText("SIG", field="armored_sig"),
    ),
  )
  let atts : ReadOnlyArray[Attestation] = [
    att_pub_stable, att_linux, att_linux_arm, att_mac, att_win, flag_att,
  ]
  let proofs : Map[AttestationId, AttestationRejectionReason?] = Map([])
  let ci_ts : Map[AttestationId, Int64] = Map([])
  for att in atts {
    match att.signature() {
      CiRunJobRef(..) =>
        match
          verify_ci_run_job_response_with_timestamp(
            run_json,
            jobs_json,
            att~,
            expected_repo=Some("moonrockz/mission-control"),
          ) {
          Ok(ts) => {
            proofs[att.id()] = None
            ci_ts[att.id()] = ts
          }
          Err(r) => proofs[att.id()] = Some(r)
        }
      _ => proofs[att.id()] = None
    }
  }
  // Exact ledger emitted by direct Stable release.yml publication (no post-release-verify.yml run):
  let rel_proj = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Stable,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=att_pub_stable.id(),
        mooncakes_published=true,
        published_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Linux,
        outcome=Passed,
        attestation_id=att_linux.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=LinuxArm64,
        outcome=Passed,
        attestation_id=att_linux_arm.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=att_mac.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
      PostReleaseVerificationRecorded(
        version=v,
        platform=Windows,
        outcome=Passed,
        attestation_id=att_win.id(),
        recorded_at_ms=1_780_272_000_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof=att => proofs.get(att.id()).unwrap_or(None),
    evidence_timestamp_ms=att => ci_ts.get(att.id()),
  )
  assert_eq(rel_proj.ignored_warnings.length(), 0)
  assert_eq(
    resolve_effective_channel(rel_proj, version=v),
    (Stable, Production),
  )
  let flag_proj = fold_flag_ledger(
    [
      FlagRuleUpdated(
        key=flag_key,
        rule=flag_rule,
        attestation_id=Some(flag_att.id()),
        updated_at_ms=1_780_272_000_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof=att => proofs.get(att.id()).unwrap_or(None),
  )
  for plat in [TargetPlatform::LinuxX64, LinuxArm64, DarwinArm64, WindowsX64] {
    let ev = evaluate_feature_flag(
      key=flag_key,
      version=v,
      platform=plat,
      release_projection=rel_proj,
      flag_projection=flag_proj,
      attestations=atts,
      local_overrides=Map([]),
      now_ms=1_780_272_100_000L,
      verify_proof=att => proofs.get(att.id()).unwrap_or(None),
    )
    assert_true(ev is Enabled(effective_channel=Stable, ..))
    let insider = evaluate_feature_flag(
      key=flag_key,
      version=v,
      platform=plat,
      release_projection=rel_proj,
      flag_projection=flag_proj,
      attestations=atts,
      fallback_channel=Insiders,
      local_overrides=Map([(flag_key, true)]),
      now_ms=1_780_272_100_000L,
      verify_proof=att => proofs.get(att.id()).unwrap_or(None),
    )
    assert_true(
      insider
      is Enabled(
        effective_channel=Insiders,
        effective_grade=NonProduction,
        source="local-override",
        ..
      ),
    )
  }
}

///|
test "fold_release_ledger authenticates initial ChannelReleasePublished and blocks forged Stable preemption before Preview" {
  let sha = "a".repeat(40)
  let dig = "sha256:" + "b".repeat(64)
  let bad_dig = "sha256:" + "f".repeat(64)
  let v = @contracts.Version::Version("0.19.0")
  let run_release =
    #|{"id":7001,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/release.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let run_post_verify =
    #|{"id":7002,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":".github/workflows/post-release-verify.yml","head_repository":{"full_name":"moonrockz/mission-control"}}
  let preview_job_name = expected_channel_publish_job_name(
    v,
    Preview,
    Sha256Digest(dig),
  )
  let jobs_release = "{\"jobs\":[{\"id\":901,\"run_id\":7001,\"name\":\"" +
    preview_job_name +
    "\",\"status\":\"completed\",\"conclusion\":\"success\",\"completed_at\":\"2026-06-01T00:05:00Z\"},{\"id\":902,\"run_id\":7001,\"name\":\"Smoke (linux-x64)\",\"status\":\"completed\",\"conclusion\":\"success\",\"completed_at\":\"2026-06-01T00:01:00Z\"}]}"

  // 1) Forged unsigned Stable attestation (writer to __mission-control__ with no trusted proof).
  let forged_unsigned_stable = Attestation::create_unsigned(
    AttestationBody(
      id=AttestationId("att-forged-unsigned-stable"),
      actor=ActorIdentity("github:attacker"),
      authority_role=RepoAdmin,
      target=Release(
        version=v,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
      ),
      scope=ChannelPublish(channel=Stable),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=AttestationRationale("preempt preview as stable"),
      evidence_refs=[],
      issued_at_ms=1_780_271_800_000L,
      expires_at_ms=None,
    ),
  )

  // 2) Forged CiRunJobRef claiming Stable while pointing to the real Preview release job!
  let forged_ci_channel_swap = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-forged-ci-stable-swap"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Release(
        version=v,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
      ),
      scope=ChannelPublish(channel=Stable),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("claim preview job is stable"),
      evidence_refs=[],
      issued_at_ms=1_780_271_850_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("7001", field="workflow_run_id"),
      job_id=NonEmptyText("901", field="job_id"),
      job_name=NonEmptyText(preview_job_name, field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/release.yml",
        field="workflow_ref",
      ),
      expected_platform=Linux,
    ),
  )

  // 3) Forged CiRunJobRef claiming Preview with swapped artifact_digest!
  let forged_ci_digest_swap = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-forged-ci-digest-swap"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Release(
        version=v,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(bad_dig),
      ),
      scope=ChannelPublish(channel=Preview),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("swap artifact_digest"),
      evidence_refs=[],
      issued_at_ms=1_780_271_860_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("7001", field="workflow_run_id"),
      job_id=NonEmptyText("901", field="job_id"),
      job_name=NonEmptyText(preview_job_name, field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/release.yml",
        field="workflow_ref",
      ),
      expected_platform=Linux,
    ),
  )

  // 4) Forged CiRunJobRef pointing to Smoke (linux-x64) job instead of GitHub release job!
  let forged_ci_smoke_as_publish = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-forged-ci-smoke-pub"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Release(
        version=v,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
      ),
      scope=ChannelPublish(channel=Stable),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("smoke job reused as stable publish"),
      evidence_refs=[],
      issued_at_ms=1_780_271_870_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("7001", field="workflow_run_id"),
      job_id=NonEmptyText("902", field="job_id"),
      job_name=NonEmptyText("Smoke (linux-x64)", field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/release.yml",
        field="workflow_ref",
      ),
      expected_platform=Linux,
    ),
  )

  // 5) Forged CiRunJobRef pointing to post-release-verify.yml instead of release.yml!
  let forged_ci_wrong_workflow = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-forged-ci-wrong-wf"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Release(
        version=v,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
      ),
      scope=ChannelPublish(channel=Preview),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("wrong workflow for publish"),
      evidence_refs=[],
      issued_at_ms=1_780_271_880_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("7002", field="workflow_run_id"),
      job_id=NonEmptyText("901", field="job_id"),
      job_name=NonEmptyText(preview_job_name, field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/post-release-verify.yml",
        field="workflow_ref",
      ),
      expected_platform=Linux,
    ),
  )

  // 6) Legitimate CiRunJobRef Preview publication attestation backed by release.yml!
  let legit_preview_pub = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-ci-release-pub-v0.19.0-preview-901"),
      actor=ActorIdentity("github-actions:moonrockz/mission-control"),
      authority_role=CiVerifier,
      target=Release(
        version=v,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
      ),
      scope=ChannelPublish(channel=Preview),
      disposition=Verified,
      policy_context=Pre1_0,
      rationale=AttestationRationale("GitHub release published v0.19.0 preview"),
      evidence_refs=[],
      issued_at_ms=1_780_272_000_000L,
      expires_at_ms=None,
    ),
    CiRunJobRef(
      workflow_run_id=NonEmptyText("7001", field="workflow_run_id"),
      job_id=NonEmptyText("901", field="job_id"),
      job_name=NonEmptyText(preview_job_name, field="job_name"),
      workflow_ref=NonEmptyText(
        ".github/workflows/release.yml",
        field="workflow_ref",
      ),
      expected_platform=Linux,
    ),
  )

  // Existing Stable-only feature flag rule (signed by RepoAdmin).
  let flag_key = FlagKey("stable.only.preempt")
  let flag_rule : FlagRule = Scoped(
    channels=[Stable],
    platforms=None,
    min_version=None,
    require_verified_release=false,
  )
  let flag_att = Attestation::with_signature(
    AttestationBody(
      id=AttestationId("att-flag-stable-preempt"),
      actor=ActorIdentity("github:damian"),
      authority_role=RepoAdmin,
      target=Commit(commit_sha=GitCommitId(sha), version=None),
      scope=FeatureFlag(
        flag_key~,
        rule_digest=Some(flag_rule_digest(flag_key, flag_rule)),
      ),
      disposition=Approved,
      policy_context=Pre1_0,
      rationale=AttestationRationale("enable only on Stable"),
      evidence_refs=[],
      issued_at_ms=1_780_271_700_000L,
      expires_at_ms=None,
    ),
    SshSig(
      key_fingerprint=Sha256Digest("sha256:" + "e".repeat(64)),
      principal=NonEmptyText("github:damian", field="principal"),
      namespace_name=NonEmptyText(
        @app.attestation_ssh_namespace,
        field="namespace_name",
      ),
      armored_sig=NonEmptyText("SIG", field="armored_sig"),
    ),
  )

  // Verify every forged CiRunJobRef fails closed and ONLY legit_preview_pub verifies!
  assert_true(
    verify_ci_run_job_response_with_timestamp(
      run_release,
      jobs_release,
      att=forged_ci_channel_swap,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Err(_),
  )
  assert_true(
    verify_ci_run_job_response_with_timestamp(
      run_release,
      jobs_release,
      att=forged_ci_digest_swap,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Err(_),
  )
  assert_true(
    verify_ci_run_job_response_with_timestamp(
      run_release,
      jobs_release,
      att=forged_ci_smoke_as_publish,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Err(_),
  )
  assert_true(
    verify_ci_run_job_response_with_timestamp(
      run_post_verify,
      jobs_release,
      att=forged_ci_wrong_workflow,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Err(_),
  )
  assert_true(
    verify_ci_run_job_response_with_timestamp(
      run_release,
      jobs_release,
      att=legit_preview_pub,
      expected_repo=Some("moonrockz/mission-control"),
    )
    is Ok(_),
  )

  let atts : ReadOnlyArray[Attestation] = [
    forged_unsigned_stable, forged_ci_channel_swap, forged_ci_digest_swap, forged_ci_smoke_as_publish,
    forged_ci_wrong_workflow, legit_preview_pub, flag_att,
  ]
  let verify_proof = (att : Attestation) => {
    match att.signature() {
      Unsigned => Some(UnsignedAttestationRefused)
      CiRunJobRef(workflow_run_id~, ..) => {
        let rjson = if workflow_run_id.as_str() == "7002" {
          run_post_verify
        } else {
          run_release
        }
        verify_ci_run_job_response(
          rjson,
          jobs_release,
          att~,
          expected_repo=Some("moonrockz/mission-control"),
        )
      }
      SshSig(..) => None
      UnrecognizedSignature(raw_tag~) =>
        Some(UnrecognizedSignatureRefused(raw_tag~))
    }
  }
  // Preemption sequence: 5 forged Stable/poisoned publications BEFORE the legitimate Preview publication!
  let rel_proj = fold_release_ledger(
    [
      ChannelReleasePublished(
        version=v,
        channel=Stable,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=forged_unsigned_stable.id(),
        mooncakes_published=true,
        published_at_ms=1_780_271_800_000L,
      ),
      ChannelReleasePublished(
        version=v,
        channel=Stable,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=AttestationId("att-nonexistent"),
        mooncakes_published=true,
        published_at_ms=1_780_271_810_000L,
      ),
      ChannelReleasePublished(
        version=v,
        channel=Stable,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=forged_ci_channel_swap.id(),
        mooncakes_published=true,
        published_at_ms=1_780_271_850_000L,
      ),
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(bad_dig),
        attestation_id=forged_ci_digest_swap.id(),
        mooncakes_published=false,
        published_at_ms=1_780_271_860_000L,
      ),
      ChannelReleasePublished(
        version=v,
        channel=Stable,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=legit_preview_pub.id(),
        mooncakes_published=true,
        published_at_ms=1_780_271_890_000L,
      ),
      // Finally, the legitimate Preview publication backed by release.yml!
      ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=GitCommitId(sha),
        artifact_digest=Sha256Digest(dig),
        attestation_id=legit_preview_pub.id(),
        mooncakes_published=false,
        published_at_ms=1_780_272_000_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  assert_eq(
    resolve_effective_channel(rel_proj, version=v, fallback=Dev),
    (Dev, NonProduction),
  )
  // All 5 forged records MUST be ignored; legitimate Preview MUST win!
  assert_eq(rel_proj.ignored_warnings.length(), 5)
  assert_eq(
    resolve_effective_channel(rel_proj, version=v),
    (Preview, NonProduction),
  )
  assert_eq(
    rel_proj.versions.get(v).unwrap().artifact_digest,
    Sha256Digest(dig),
  )

  // Existing Stable-scoped feature flag MUST stay Disabled for Preview!
  let flag_proj = fold_flag_ledger(
    [
      FlagRuleUpdated(
        key=flag_key,
        rule=flag_rule,
        attestation_id=Some(flag_att.id()),
        updated_at_ms=1_780_271_700_000L,
      ),
    ],
    atts,
    now_ms=1_780_272_100_000L,
    verify_proof~,
  )
  assert_true(
    evaluate_feature_flag(
      key=flag_key,
      version=v,
      platform=DarwinArm64,
      release_projection=rel_proj,
      flag_projection=flag_proj,
      attestations=atts,
      local_overrides=Map([]),
      now_ms=1_780_272_100_000L,
      verify_proof~,
    )
    is Disabled(..),
  )
}

///|
test "verify_github_actor_authority_response enforces live admin permission and fails closed on demotion or bad payloads" {
  let admin_actor = ActorIdentity("github:damian")
  let former_actor = ActorIdentity("github:former-admin")
  let non_gh_actor = ActorIdentity("local:damian")
  assert_eq(github_login_from_actor(admin_actor), Some("damian"))
  assert_eq(github_login_from_actor(former_actor), Some("former-admin"))
  assert_eq(github_login_from_actor(non_gh_actor), None)
  assert_eq(is_valid_github_login("../evil"), false)
  assert_eq(is_valid_github_login("-bad"), false)
  assert_eq(is_valid_github_login("bad--name"), false)

  // Live admin succeeds for RepoAdmin / ReleaseManager / SecurityOfficer.
  let admin_json =
    #|{"permission":"admin","role_name":"admin","user":{"login":"Damian"}}
  assert_eq(
    verify_github_actor_authority_response(
      admin_json,
      actor=admin_actor,
      claimed_role=RepoAdmin,
    ),
    None,
  )
  assert_eq(
    verify_github_actor_authority_response(
      admin_json,
      actor=admin_actor,
      claimed_role=ReleaseManager,
    ),
    None,
  )
  assert_eq(
    verify_github_actor_authority_response(
      admin_json,
      actor=admin_actor,
      claimed_role=SecurityOfficer,
    ),
    None,
  )
  // CiVerifier is refused for SSH-signed human attestations.
  assert_true(
    verify_github_actor_authority_response(
      admin_json,
      actor=admin_actor,
      claimed_role=CiVerifier,
    )
    is Some(AuthorityInsufficient(..)),
  )
  // Former admin downgraded to write/read/none is rejected as UntrustedSigner.
  for perm in ["write", "read", "none", "maintain"] {
    let downgraded = "{\"permission\":\"\{perm}\",\"user\":{\"login\":\"former-admin\"}}"
    assert_eq(
      verify_github_actor_authority_response(
        downgraded,
        actor=former_actor,
        claimed_role=RepoAdmin,
      ),
      Some(UntrustedSigner(principal="github:former-admin")),
    )
  }
  // Mismatched user.login in response fails closed.
  assert_true(
    verify_github_actor_authority_response(
      admin_json,
      actor=former_actor,
      claimed_role=RepoAdmin,
    )
    is Some(PrincipalMismatch(..)),
  )
  // Non-GitHub actor, malformed JSON, or missing permission field all fail closed.
  assert_true(
    verify_github_actor_authority_response(
      admin_json,
      actor=non_gh_actor,
      claimed_role=RepoAdmin,
    )
    is Some(SignatureVerificationFailed(..)),
  )
  assert_true(
    verify_github_actor_authority_response(
      "not-json",
      actor=admin_actor,
      claimed_role=RepoAdmin,
    )
    is Some(SignatureVerificationFailed(..)),
  )
  assert_true(
    verify_github_actor_authority_response(
      "{}",
      actor=admin_actor,
      claimed_role=RepoAdmin,
    )
    is Some(SignatureVerificationFailed(..)),
  )
}
