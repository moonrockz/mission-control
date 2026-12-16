// Pure unit tests for `parse_github_repo_slug_from_remote_url` and
// `verify_ci_run_job_response` (all 4 targets).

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
    #|{"jobs":[{"id":101,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"success"}]}
  let jobs_failed =
    #|{"jobs":[{"id":101,"name":"Verify macOS (darwin-arm64)","status":"completed","conclusion":"failure"}]}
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
}
