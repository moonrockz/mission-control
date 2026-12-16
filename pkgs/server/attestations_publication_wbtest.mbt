// Native unit and two-clone integration tests for private outside-Git JSONL
// attestation storage, PrivatePath scrubbing, digest-bound preview/confirm
// publication to `attest/<YYYY>`, and `AdapterUnavailable` refusal (Task 3.2).

///|
fn make_signed_test_attestation(
  id : String,
  issued_at_ms : Int64,
  rationale : String,
  evidence : ReadOnlyArray[String],
) -> @state_store.Attestation raise {
  let ev_refs : Array[@state_store.EvidenceRef] = []
  for e in evidence {
    ev_refs.push(@state_store.EvidenceRef(e))
  }
  let body = @state_store.AttestationBody(
    id=@state_store.AttestationId(id),
    actor=@state_store.ActorIdentity("github:Damian"),
    authority_role=RepoAdmin,
    target=Commit(
      commit_sha=@state_store.GitCommitId("a".repeat(40)),
      version=Some(@contracts.Version::Version("0.19.0")),
    ),
    scope=SmokePlatform(platform=Macos),
    disposition=Waived,
    policy_context=Pre1_0,
    rationale=@state_store.AttestationRationale(rationale),
    evidence_refs=ReadOnlyArray::from_array(ev_refs),
    issued_at_ms~,
    expires_at_ms=Some(issued_at_ms + 86400000L),
  )
  let sig : @state_store.AttestationSignature = SshSig(
    key_fingerprint=@state_store.Sha256Digest("sha256:" + "b".repeat(64)),
    principal=@state_store.NonEmptyText("github:damian"),
    namespace_name=@state_store.NonEmptyText(@app.attestation_ssh_namespace),
    armored_sig=@state_store.NonEmptyText(
      "-----BEGIN SSH SIGNATURE-----\nMOCK\n-----END SSH SIGNATURE-----",
    ),
  )
  @state_store.Attestation::with_signature(body, sig)
}

///|
async fn init_bare_and_two_clones(
  root : String,
) -> (@core.FolderPath, @core.FolderPath) {
  let platform = test_platform()
  let bare = below(root, "origin.git")
  let clone_a = below(root, "clone-a")
  let clone_b = below(root, "clone-b")
  @fs.mkdir(bare)
  run_git(bare, ["init", "--bare"])
  let (c1, _, e1) = @process.collect_output(
    "git",
    ["clone", bare, clone_a],
    extra_env=clean_git_env(below(root, "empty-gitconfig")),
  )
  assert_eq(c1, 0, msg=e1.text())
  run_git(clone_a, ["config", "user.name", "Test User"])
  run_git(clone_a, ["config", "user.email", "test@example.com"])
  @fs.write_file(below(clone_a, "README.md"), "# repo\n")
  run_git(clone_a, ["add", "README.md"])
  run_git(clone_a, ["commit", "-m", "init"])
  run_git(clone_a, ["branch", "-M", "main"])
  run_git(clone_a, ["push", "-u", "origin", "main"])
  let (c2, _, e2) = @process.collect_output(
    "git",
    ["clone", bare, clone_b],
    extra_env=clean_git_env(below(root, "empty-gitconfig")),
  )
  assert_eq(c2, 0, msg=e2.text())
  (@core.FolderPath(clone_a, platform), @core.FolderPath(clone_b, platform))
}

///|
async test "private outside-Git JSONL attestation store scrubs PrivatePath and publishes across two clones" {
  with_limited_folder("mc-attest-pub-", async fn(tmp) {
    let platform = test_platform()
    let instance_dir = @core.FolderPath(
      below(tmp, "private-instance"),
      platform,
    )
    let store = JsonlAttestationStore(instance_dir)
    let project = @app.ProjectId("urn:mc:proj:attest-11223344")
    let (clone_a, clone_b) = init_bare_and_two_clones(tmp)

    // 2026-06-01T00:00:00Z = 1780272000000 ms
    let att_clean = make_signed_test_attestation(
      "att-2026-clean",
      1780272000000L,
      "macOS runner starved pre-1.0",
      ["https://github.com/moonrockz/mission-control/actions/runs/555"],
    )
    let att_leaky = make_signed_test_attestation(
      "att-2026-leaky",
      1780272001000L,
      "local smoke checked",
      ["/Users/damian/private/smoke.log"],
    )
    store.append(project, att_clean)
    store.append(project, att_clean) // idempotent retry
    store.append(project, att_leaky)
    assert_eq(store.read_all(project).length(), 2)

    // Conflicting duplicate ID with different body fails closed.
    let att_conflict = make_signed_test_attestation(
      "att-2026-clean",
      1780272000000L,
      "tampered rationale",
      [],
    )
    let dup_res : Result[Unit, AttestationStoreError] = Ok(
      store.append(project, att_conflict),
    ) catch {
      e => Err(e)
    }
    assert_true(dup_res is Err(DuplicateAttestationConflict(..)))

    // Preview excludes PrivatePath record and produces deterministic digest on
    // the canonical consolidated `__mission-control__` branch (`eventing-git@0.6.1`).
    let branch = @workflow_ledger.JournalBranchName("__mission-control__")
    let svc_a = AttestationPublishService(store, NativeEventingGitJournal())
    let preview = svc_a.preview(project~, repo_dir=clone_a, branch~)
    assert_eq(preview.eligible.length(), 1)
    assert_eq(preview.eligible[0].id(), att_clean.id())
    assert_eq(preview.excluded.length(), 1)
    assert_true(preview.excluded[0].reason is PrivatePath(..))
    assert_eq(preview.target_streams.iter().map(s => s.as_str()).collect(), [
      "attest/2026",
    ])

    // Mismatched selection_digest is refused with zero Git writes.
    let wrong_digest = @state_store.Sha256Digest("sha256:" + "0".repeat(64))
    let bad_confirm : Result[AttestationPublishReceipt, AttestationStoreError] = Ok(
      svc_a.confirm(
        project~,
        repo_dir=clone_a,
        branch~,
        expected_selection_digest=wrong_digest,
      ),
    ) catch {
      e => Err(e)
    }
    assert_true(bad_confirm is Err(SelectionDigestMismatch(..)))

    // Confirm with exact selection_digest and sync to bare origin.
    let receipt = svc_a.confirm(
      project~,
      repo_dir=clone_a,
      branch~,
      expected_selection_digest=preview.selection_digest,
    )
    assert_eq(receipt.published_count, 1)
    let sync_a = svc_a.sync(repo_dir=clone_a, branch~)
    assert_true(sync_a.outcome is Confirmed)

    // Second clone syncs and reads back the exact published attestation from `attest/2026`.
    let svc_b = AttestationPublishService(
      JsonlAttestationStore(
        @core.FolderPath(below(tmp, "private-instance-b"), platform),
      ),
      NativeEventingGitJournal(),
    )
    let _ = svc_b.sync(repo_dir=clone_b, branch~)
    let (published_b, warnings_b) = svc_b.read_published(
      repo_dir=clone_b,
      branch~,
    )
    assert_eq(warnings_b.length(), 0)
    assert_eq(published_b.length(), 1)
    assert_eq(published_b[0], att_clean)

    // Re-preview on clone A sees att_clean as AlreadyPublished.
    let preview2 = svc_a.preview(project~, repo_dir=clone_a, branch~)
    assert_eq(preview2.eligible.length(), 0)
    assert_true(
      preview2.excluded
      .iter()
      .any(ex => ex.id == att_clean.id() && ex.reason is AlreadyPublished),
    )
  })
}

///|
async test "unsupported journal adapter refuses attestation publication with AdapterUnavailable and zero writes" {
  with_limited_folder("mc-attest-unavail-", async fn(tmp) {
    let platform = test_platform()
    let store = JsonlAttestationStore(
      @core.FolderPath(below(tmp, "private-inst"), platform),
    )
    let project = @app.ProjectId("urn:mc:proj:unavail-11223344")
    let repo_dir = @core.FolderPath(tmp, platform)
    let branch = @workflow_ledger.JournalBranchName::default_state_store_branch()
    let stub = UnsupportedGitJournalAdapter(
      target="wasm",
      reason="git journal unavailable on wasm",
    )
    let svc = AttestationPublishService(store, stub)
    let p_res : Result[
      @state_store.AttestationPublishPreview,
      AttestationStoreError,
    ] = Ok(svc.preview(project~, repo_dir~, branch~)) catch { e => Err(e) }
    assert_true(p_res is Err(JournalFailed(code=AdapterUnavailable, ..)))
    let r_res : Result[
      (ReadOnlyArray[@state_store.Attestation], ReadOnlyArray[String]),
      AttestationStoreError,
    ] = Ok(svc.read_published(repo_dir~, branch~)) catch { e => Err(e) }
    assert_true(r_res is Err(JournalFailed(code=AdapterUnavailable, ..)))
  })
}

///|
priv struct FakeCiRunJobVerifier {
  run_json : String
  jobs_json : String
  repo_slug : String?
}

///|
impl CiRunJobVerifier for FakeCiRunJobVerifier with fn fetch_run_and_jobs(
  self,
  repo_dir~ : @core.FolderPath,
  workflow_run_id~ : String,
) {
  ignore(repo_dir)
  ignore(workflow_run_id)
  (self.run_json, self.jobs_json, self.repo_slug)
}

///|
priv struct FakeActorAuthorityVerifier {
  permissions : Map[String, String]
}

///|
impl ActorAuthorityVerifier for FakeActorAuthorityVerifier with fn fetch_collaborator_permission(
  self,
  repo_dir~ : @core.FolderPath,
  github_login~ : String,
) {
  ignore(repo_dir)
  match self.permissions.get(github_login.to_lower()) {
    Some(perm) =>
      "{\"permission\":\"\{perm}\",\"user\":{\"login\":\"\{github_login.to_lower()}\"}}"
    None =>
      raise ApiFailed(
        detail="no mock permission configured for `\{github_login}`",
      )
  }
}

///|
async fn make_instance_app(
  group : @async.TaskGroup[Unit],
  home_dir : String,
  repo_dir : @core.FolderPath,
  title : String,
  now~ : () -> @app.UnixMillis,
  authority_verifier~ : &ActorAuthorityVerifier = FakeActorAuthorityVerifier::{
    permissions: Map([("damian", "admin")]),
  },
) -> (App, @app.ProjectId) {
  let platform = test_platform()
  let home = { "MISSION_CONTROL_HOME": home_dir }
  let instance = @core.BaseFolder::of_env(platform, home).instance(
    @app.InstanceName::dev(),
  )
  make_private_folder(instance.path())
  let (list1, admission, _) = @core.ProjectList::empty().admit(
    PlainFolder(@core.ValidatedFolder::of_path(repo_dir)),
    title=@app.ProjectTitle::ProjectTitle(title),
    caption=None,
    millis(1000L),
  )
  let proj_id = match admission {
    Added(entry, _) | Existing(entry, _) => entry.id
  }
  let app = App(
    instance,
    @contracts.Version::Version("0.19.0"),
    list1,
    states=FolderStates(group, check=folder_state),
    machine=RealMachine::RealMachine(group) as &Machine,
    authority_verifier~,
    publish=(_, _) => (),
    has_view=_ => false,
    stop=() => (),
    now~,
  )
  (app, proj_id)
}

///|
async test "two-instance flag kill switch overrides instance A already-published enable" {
  with_limited_folder("mc-flags-two-inst-", async fn(tmp) {
    let platform = test_platform()
    let (clone_a, clone_b) = init_bare_and_two_clones(tmp)
    let key_path = below(tmp, "owner_ed25519")
    let (kc, _, ke) = @process.collect_output("ssh-keygen", [
      "-t", "ed25519", "-N", "", "-C", "owner@test", "-f", key_path,
    ])
    assert_eq(kc, 0, msg=ke.text())
    let pub_key = @fs.read_file(key_path + ".pub").text().trim().to_owned()
    // Configure [state_store] and origin/main:.config/mission-control-signers on both clones.
    @fs.mkdir(below(clone_a.to_string(), ".config"))
    @fs.write_file(
      below(clone_a.to_string(), ".config/mission-control-signers"),
      "github:damian namespaces=\"\{@app.attestation_ssh_namespace}\" \{pub_key}\n",
    )
    @fs.write_file(
      below(clone_a.to_string(), "mission-control.toml"),
      "[state_store]\nenabled = true\n",
    )
    run_git(clone_a.to_string(), [
      "add", ".config/mission-control-signers", "mission-control.toml",
    ])
    run_git(clone_a.to_string(), ["commit", "-m", "add signers and state_store"])
    run_git(clone_a.to_string(), ["push", "origin", "main"])
    run_git(clone_b.to_string(), ["pull", "--ff-only", "origin", "main"])

    let now_ref : Ref[@app.UnixMillis] = Ref(
      @app.UnixMillis(1_780_272_000_000L),
    )
    @async.with_task_group(async fn(group) {
      let (app_a, proj_a_id) = make_instance_app(
        group,
        below(tmp, "inst-a"),
        clone_a,
        "inst-a",
        now=() => now_ref.val,
      )
      let (app_b, proj_b_id) = make_instance_app(
        group,
        below(tmp, "inst-b"),
        clone_b,
        "inst-b",
        now=() => now_ref.val,
      )

      // Instance A records & signs a rule-bound flag:desktop.auto-update enable attestation
      // and a separate rule-bound kill-switch attestation, and publishes both.
      let flag_key = @app.WireFlagKey("desktop.auto-update")
      let enable_rule : @app.WireFlagRule = Scoped(
        channels=[Preview, Stable],
        platforms=Some([DarwinArm64]),
        min_version=None,
        require_verified_release=false,
      )
      let kill_reason = @app.WireAttestationText("emergency kill switch")
      let kill_rule : @app.WireFlagRule = Disabled(reason=kill_reason)
      let enable_digest = @app.wire_flag_rule_digest(flag_key, enable_rule)
      let kill_digest = @app.wire_flag_rule_digest(flag_key, kill_rule)
      let rec_a : @app.WireAttestRecordReply = @json.from_json(
        app_a.call(
          @app.attest_record.name(),
          @app.WireAttestRecordRequest::{
            project: proj_a_id,
            id: @app.WireAttestationId("att-flag-a"),
            actor: @app.WireActorIdentity("github:damian"),
            authority_role: RepoAdmin,
            target: Commit(
              commit_sha=@app.WireGitCommitId("a".repeat(40)),
              version=None,
            ),
            scope: FeatureFlag(flag_key~, rule_digest=Some(enable_digest)),
            disposition: Approved,
            policy_context: Pre1_0,
            rationale: @app.WireAttestationRationale("enable rollout"),
            evidence_refs: [],
            expires_at_ms: None,
            sign_key_path: Some(key_path),
          }.to_json(),
        ),
      )
      assert_true(rec_a.attestation.signature is SshSig(..))
      let att_prev : @app.WireAttestPublishReply = @json.from_json(
        app_a.call(
          @app.attest_publish.name(),
          @app.WireAttestPublishRequest::{
            project: proj_a_id,
            action: Preview(selected_ids=None, allow_unsigned=false),
          }.to_json(),
        ),
      )
      let _ : @app.WireAttestPublishReply = @json.from_json(
        app_a.call(
          @app.attest_publish.name(),
          @app.WireAttestPublishRequest::{
            project: proj_a_id,
            action: Confirm(
              selection_digest=att_prev.selection_digest.unwrap(),
              selected_ids=None,
              allow_unsigned=false,
            ),
          }.to_json(),
        ),
      )
      let _ : @app.WireAttestPublishReply = @json.from_json(
        app_a.call(
          @app.attest_publish.name(),
          @app.WireAttestPublishRequest::{
            project: proj_a_id,
            action: Sync(attempts=Some(4)),
          }.to_json(),
        ),
      )

      // Instance A enables the flag and publishes to flags/ledger.
      let _ : @app.WireFlagShowReply = @json.from_json(
        app_a.call(
          @app.flag_enable.name(),
          @app.WireFlagEnableRequest::{
            project: proj_a_id,
            key: flag_key,
            channels: [Preview, Stable],
            platforms: Some([DarwinArm64]),
            min_version: None,
            require_verified_release: false,
            attestation_id: Some(@app.WireAttestationId("att-flag-a")),
          }.to_json(),
        ),
      )
      let fp_prev_a : @app.WireFlagPublishReply = @json.from_json(
        app_a.call(
          @app.flag_publish.name(),
          @app.WireFlagPublishRequest::{ project: proj_a_id, action: Preview, }.to_json(),
        ),
      )
      let _ : @app.WireFlagPublishReply = @json.from_json(
        app_a.call(
          @app.flag_publish.name(),
          @app.WireFlagPublishRequest::{
            project: proj_a_id,
            action: Confirm(
              selection_digest=fp_prev_a.selection_digest.unwrap(),
            ),
          }.to_json(),
        ),
      )
      let _ : @app.WireFlagPublishReply = @json.from_json(
        app_a.call(
          @app.flag_publish.name(),
          @app.WireFlagPublishRequest::{
            project: proj_a_id,
            action: Sync(attempts=Some(4)),
          }.to_json(),
        ),
      )

      // Instance B syncs __mission-control__, publishes a kill switch (Disabled), and pushes.
      let _ : @app.WireFlagPublishReply = @json.from_json(
        app_b.call(
          @app.flag_publish.name(),
          @app.WireFlagPublishRequest::{
            project: proj_b_id,
            action: Sync(attempts=Some(4)),
          }.to_json(),
        ),
      )
      now_ref.val = @app.UnixMillis(1_780_272_060_000L)
      let _ : @app.WireAttestRecordReply = @json.from_json(
        app_b.call(
          @app.attest_record.name(),
          @app.WireAttestRecordRequest::{
            project: proj_b_id,
            id: @app.WireAttestationId("att-flag-kill-b"),
            actor: @app.WireActorIdentity("github:damian"),
            authority_role: RepoAdmin,
            target: Commit(
              commit_sha=@app.WireGitCommitId("a".repeat(40)),
              version=None,
            ),
            scope: FeatureFlag(flag_key~, rule_digest=Some(kill_digest)),
            disposition: Approved,
            policy_context: Pre1_0,
            rationale: @app.WireAttestationRationale("emergency kill switch"),
            evidence_refs: [],
            expires_at_ms: None,
            sign_key_path: Some(key_path),
          }.to_json(),
        ),
      )
      let att_prev_b : @app.WireAttestPublishReply = @json.from_json(
        app_b.call(
          @app.attest_publish.name(),
          @app.WireAttestPublishRequest::{
            project: proj_b_id,
            action: Preview(selected_ids=None, allow_unsigned=false),
          }.to_json(),
        ),
      )
      let _ : @app.WireAttestPublishReply = @json.from_json(
        app_b.call(
          @app.attest_publish.name(),
          @app.WireAttestPublishRequest::{
            project: proj_b_id,
            action: Confirm(
              selection_digest=att_prev_b.selection_digest.unwrap(),
              selected_ids=None,
              allow_unsigned=false,
            ),
          }.to_json(),
        ),
      )
      let _ : @app.WireAttestPublishReply = @json.from_json(
        app_b.call(
          @app.attest_publish.name(),
          @app.WireAttestPublishRequest::{
            project: proj_b_id,
            action: Sync(attempts=Some(4)),
          }.to_json(),
        ),
      )
      let _ : @app.WireFlagShowReply = @json.from_json(
        app_b.call(
          @app.flag_disable.name(),
          @app.WireFlagDisableRequest::{
            project: proj_b_id,
            key: flag_key,
            reason: kill_reason,
            attestation_id: Some(@app.WireAttestationId("att-flag-kill-b")),
          }.to_json(),
        ),
      )
      let fp_prev_b : @app.WireFlagPublishReply = @json.from_json(
        app_b.call(
          @app.flag_publish.name(),
          @app.WireFlagPublishRequest::{ project: proj_b_id, action: Preview, }.to_json(),
        ),
      )
      let _ : @app.WireFlagPublishReply = @json.from_json(
        app_b.call(
          @app.flag_publish.name(),
          @app.WireFlagPublishRequest::{
            project: proj_b_id,
            action: Confirm(
              selection_digest=fp_prev_b.selection_digest.unwrap(),
            ),
          }.to_json(),
        ),
      )
      let _ : @app.WireFlagPublishReply = @json.from_json(
        app_b.call(
          @app.flag_publish.name(),
          @app.WireFlagPublishRequest::{
            project: proj_b_id,
            action: Sync(attempts=Some(4)),
          }.to_json(),
        ),
      )

      // Instance A syncs __mission-control__ so it sees B's kill switch; its local
      // copy of its own already-published enable must NOT override B's kill switch!
      let _ : @app.WireFlagPublishReply = @json.from_json(
        app_a.call(
          @app.flag_publish.name(),
          @app.WireFlagPublishRequest::{
            project: proj_a_id,
            action: Sync(attempts=Some(4)),
          }.to_json(),
        ),
      )
      let eval_a : @app.WireFlagEvaluateReply = @json.from_json(
        app_a.call(
          @app.flag_evaluate.name(),
          @app.WireFlagEvaluateRequest::{
            project: proj_a_id,
            key: flag_key,
            platform: DarwinArm64,
            version: Some(@contracts.Version::Version("0.19.0")),
            allow_local_overrides: None,
          }.to_json(),
        ),
      )
      assert_true(eval_a.evaluation is Disabled(..))
    })
    ignore(platform)
  })
}

///|
async test "server read path verifies CiRunJobRef attestations online and unlocks release/flag projections" {
  with_limited_folder("mc-ci-readpath-", async fn(tmp) {
    let (clone_a, _) = init_bare_and_two_clones(tmp)
    let key_path = below(tmp, "owner_ed25519")
    let (kc, _, ke) = @process.collect_output("ssh-keygen", [
      "-t", "ed25519", "-N", "", "-C", "owner@test", "-f", key_path,
    ])
    assert_eq(kc, 0, msg=ke.text())
    let pub_key = @fs.read_file(key_path + ".pub").text().trim().to_owned()
    @fs.mkdir(below(clone_a.to_string(), ".config"))
    @fs.write_file(
      below(clone_a.to_string(), ".config/mission-control-signers"),
      "github:damian namespaces=\"\{@app.attestation_ssh_namespace}\" \{pub_key}\n",
    )
    @fs.write_file(
      below(clone_a.to_string(), "mission-control.toml"),
      "[state_store]\nenabled = true\n",
    )
    run_git(clone_a.to_string(), [
      "add", ".config/mission-control-signers", "mission-control.toml",
    ])
    run_git(clone_a.to_string(), ["commit", "-m", "init state_store"])
    run_git(clone_a.to_string(), ["push", "origin", "main"])

    let fixed_now = @app.UnixMillis(1_780_272_000_000L)
    @async.with_task_group(async fn(group) {
      let (app, proj_id) = make_instance_app(
        group,
        below(tmp, "inst-ci"),
        clone_a,
        "inst-ci",
        now=() => fixed_now,
      )
      let sha = "a".repeat(40)
      let dig = "sha256:" + "c".repeat(64)
      let v = @contracts.Version::Version("0.19.0")
      let ci_body = @state_store.AttestationBody(
        id=@state_store.AttestationId("att-ci-macos-1"),
        actor=@state_store.ActorIdentity(
          "github-actions:moonrockz/mission-control",
        ),
        authority_role=CiVerifier,
        target=Commit(commit_sha=@state_store.GitCommitId(sha), version=Some(v)),
        scope=SmokePlatform(platform=Macos),
        disposition=Verified,
        policy_context=Pre1_0,
        rationale=@state_store.AttestationRationale(
          "post-release verify passed",
        ),
        evidence_refs=[],
        issued_at_ms=1_780_272_000_000L,
        expires_at_ms=None,
      )
      let ci_att = @state_store.Attestation::with_signature(
        ci_body,
        CiRunJobRef(
          workflow_run_id=@state_store.NonEmptyText(
            "7777",
            field="workflow_run_id",
          ),
          job_id=@state_store.NonEmptyText("101", field="job_id"),
          job_name=@state_store.NonEmptyText(
            "Verify macOS (darwin-arm64)",
            field="job_name",
          ),
          workflow_ref=@state_store.NonEmptyText(
            ".github/workflows/post-release-verify.yml",
            field="workflow_ref",
          ),
          expected_platform=Macos,
        ),
      )
      // Publish ChannelReleasePublished + PostReleaseVerificationRecorded + CiRunJobRef
      // directly into __mission-control__ (matching post-release-verify.yml output).
      let journal = app.workflow_ledger.git_journal()
      let branch = @workflow_ledger.JournalBranchName::default_state_store_branch()
      let att_stream = @eventing.StreamId("attest/2026")
      let rel_stream = @eventing.StreamId("release/ledger")
      let snap0 = journal.published(repo_dir=clone_a, branch~)
      let att_payload = @utf8.encode(ci_att.to_wire().to_json().stringify())
      let att_batch = @journal.Batch(
        @journal.BatchId("ci-att-1"),
        att_stream,
        snap0.history.tail(att_stream),
        [@journal.Event(@eventing.EventId("att:att-ci-macos-1"), att_payload)][:],
      )
      ignore(journal.append(repo_dir=clone_a, branch~, batch=att_batch))
      let _ : @app.WireAttestRecordReply = @json.from_json(
        app.call(
          @app.attest_record.name(),
          @app.WireAttestRecordRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-pub-preview-019"),
            actor: @app.WireActorIdentity("github:damian"),
            authority_role: RepoAdmin,
            target: Release(
              version=v,
              commit_sha=@app.WireGitCommitId(sha),
              artifact_digest=@app.WireSha256Digest(dig),
            ),
            scope: ChannelPublish(channel=Preview),
            disposition: Approved,
            policy_context: Pre1_0,
            rationale: @app.WireAttestationRationale("publish preview 0.19.0"),
            evidence_refs: [],
            expires_at_ms: None,
            sign_key_path: Some(key_path),
          }.to_json(),
        ),
      )
      let rel_pub : @app.WireReleaseLedgerEvent = ChannelReleasePublished(
        version=v,
        channel=Preview,
        commit_sha=@app.WireGitCommitId(sha),
        artifact_digest=@app.WireSha256Digest(dig),
        attestation_id=@app.WireAttestationId("att-pub-preview-019"),
        mooncakes_published=false,
        published_at_ms=@app.UnixMillis(1_780_271_900_000L),
      )
      let rel_ver : @app.WireReleaseLedgerEvent = PostReleaseVerificationRecorded(
        version=v,
        platform=Macos,
        outcome=Passed,
        attestation_id=@app.WireAttestationId("att-ci-macos-1"),
        recorded_at_ms=@app.UnixMillis(1_780_272_000_000L),
      )
      let rel_batch = @journal.Batch(
        @journal.BatchId("ci-rel-1"),
        rel_stream,
        snap0.history.tail(rel_stream),
        [
          @journal.Event(
            @eventing.EventId("rel:pub:v0.19.0"),
            @utf8.encode(rel_pub.to_json().stringify()),
          ),
          @journal.Event(
            @eventing.EventId("rel:ver:v0.19.0:macos"),
            @utf8.encode(rel_ver.to_json().stringify()),
          ),
        ][:],
      )
      ignore(journal.append(repo_dir=clone_a, branch~, batch=rel_batch))
      ignore(
        journal.sync(repo_dir=clone_a, branch~, attempts=4, replay=(_, _) => {
          @journal.Decision::AcceptReplay
        }),
      )

      // Configure an authorized EnabledAfterVerification flag requiring Macos.
      let flag_key = @app.WireFlagKey("desktop.fast-sync")
      let sync_rule : @app.WireFlagRule = Scoped(
        channels=[Preview, Stable],
        platforms=Some([DarwinArm64]),
        min_version=None,
        require_verified_release=true,
      )
      let sync_rule_digest = @app.wire_flag_rule_digest(flag_key, sync_rule)
      let _ : @app.WireAttestRecordReply = @json.from_json(
        app.call(
          @app.attest_record.name(),
          @app.WireAttestRecordRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-flag-sync"),
            actor: @app.WireActorIdentity("github:damian"),
            authority_role: RepoAdmin,
            target: Commit(commit_sha=@app.WireGitCommitId(sha), version=None),
            scope: FeatureFlag(flag_key~, rule_digest=Some(sync_rule_digest)),
            disposition: Approved,
            policy_context: Pre1_0,
            rationale: @app.WireAttestationRationale("enable after macos smoke"),
            evidence_refs: [],
            expires_at_ms: None,
            sign_key_path: Some(key_path),
          }.to_json(),
        ),
      )
      let _ : @app.WireFlagShowReply = @json.from_json(
        app.call(
          @app.flag_enable.name(),
          @app.WireFlagEnableRequest::{
            project: proj_id,
            key: flag_key,
            channels: [Preview, Stable],
            platforms: Some([DarwinArm64]),
            min_version: None,
            require_verified_release: true,
            attestation_id: Some(@app.WireAttestationId("att-flag-sync")),
          }.to_json(),
        ),
      )

      // 1) With unavailable verifier -> fail closed (Rejected & flag Disabled).
      app.ci_job_verifier.val = StubCiRunJobVerifier()
      let v_unavail : @app.WireAttestVerifyReply = @json.from_json(
        app.call(
          @app.attest_verify.name(),
          @app.WireAttestVerifyRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-ci-macos-1"),
            now_ms: None,
          }.to_json(),
        ),
      )
      assert_true(v_unavail.status is Rejected(..))
      let eval_unavail : @app.WireFlagEvaluateReply = @json.from_json(
        app.call(
          @app.flag_evaluate.name(),
          @app.WireFlagEvaluateRequest::{
            project: proj_id,
            key: flag_key,
            platform: DarwinArm64,
            version: Some(v),
            allow_local_overrides: None,
          }.to_json(),
        ),
      )
      assert_true(eval_unavail.evaluation is Disabled(..))

      // 2) With valid GitHub Actions run+jobs response -> Active, Passed, and flag Enabled!
      app.ci_job_verifier.val = FakeCiRunJobVerifier::{
        run_json: "{\"id\":7777,\"head_sha\":\"\{sha}\",\"path\":\".github/workflows/post-release-verify.yml\",\"head_repository\":{\"full_name\":\"moonrockz/mission-control\"}}",
        jobs_json: "{\"jobs\":[{\"id\":101,\"run_id\":7777,\"name\":\"Verify macOS (darwin-arm64)\",\"status\":\"completed\",\"conclusion\":\"success\",\"completed_at\":\"2026-06-01T00:00:00Z\"}]}",
        repo_slug: Some("moonrockz/mission-control"),
      }
      let v_ok : @app.WireAttestVerifyReply = @json.from_json(
        app.call(
          @app.attest_verify.name(),
          @app.WireAttestVerifyRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-ci-macos-1"),
            now_ms: None,
          }.to_json(),
        ),
      )
      assert_eq(v_ok.status, Active)
      let rel_st : @app.WireReleaseStatusReply = @json.from_json(
        app.call(
          @app.release_status.name(),
          @app.WireReleaseStatusRequest::{ project: proj_id, version: Some(v), }.to_json(),
        ),
      )
      assert_eq(rel_st.effective_channel, Preview)
      assert_eq(rel_st.releases.length(), 1)
      assert_eq(rel_st.releases[0].verifications.length(), 1)
      assert_eq(rel_st.releases[0].verifications[0].outcome, Passed)
      let eval_ok : @app.WireFlagEvaluateReply = @json.from_json(
        app.call(
          @app.flag_evaluate.name(),
          @app.WireFlagEvaluateRequest::{
            project: proj_id,
            key: flag_key,
            platform: DarwinArm64,
            version: Some(v),
            allow_local_overrides: None,
          }.to_json(),
        ),
      )
      assert_true(eval_ok.evaluation is Enabled(..))
    })
  })
}

///|
test "evaluate_state_store_replay dispatches wf/ to workflow replay policy and rejects discovery conflicts" {
  let empty_hist = @journal.History::from_committed([])
  let wf_disc_stream = @eventing.StreamId("wf/p_11223344/d/offline-search")
  let wf_batch = @journal.Batch(
    @journal.BatchId("wf-b1"),
    wf_disc_stream,
    empty_hist.tail(wf_disc_stream),
    [@journal.Event(@eventing.EventId("ev-disc-1"), @utf8.encode("{}"))][:],
  )
  assert_true(evaluate_state_store_replay(wf_batch, []) is RejectReplay)

  let att_stream = @eventing.StreamId("attest/2026")
  let att_batch = @journal.Batch(
    @journal.BatchId("att-b1"),
    att_stream,
    empty_hist.tail(att_stream),
    [@journal.Event(@eventing.EventId("att:1"), @utf8.encode("{\"a\":1}"))][:],
  )
  assert_true(evaluate_state_store_replay(att_batch, []) is AcceptReplay)

  let unknown_stream = @eventing.StreamId("unknown/stream")
  let unknown_batch = @journal.Batch(
    @journal.BatchId("unk-b1"),
    unknown_stream,
    empty_hist.tail(unknown_stream),
    [@journal.Event(@eventing.EventId("u:1"), @utf8.encode("{}"))][:],
  )
  assert_true(evaluate_state_store_replay(unknown_batch, []) is RejectReplay)
}

///|
async test "local JSONL stores serialize concurrent flag, attestation, and release writes without losing events" {
  with_folder("mc-jsonl-lock-", async fn(tmp) {
    let (clone_a, _) = init_bare_and_two_clones(tmp)
    let key_path = below(tmp, "owner_ed25519")
    let (kc, _, ke) = @process.collect_output("ssh-keygen", [
      "-t", "ed25519", "-N", "", "-C", "owner@test", "-f", key_path,
    ])
    assert_eq(kc, 0, msg=ke.text())
    let pub_key = @fs.read_file(key_path + ".pub").text().trim().to_owned()
    @fs.mkdir(below(clone_a.to_string(), ".config"))
    @fs.write_file(
      below(clone_a.to_string(), ".config/mission-control-signers"),
      "github:damian namespaces=\"\{@app.attestation_ssh_namespace}\" \{pub_key}\n",
    )
    @fs.write_file(
      below(clone_a.to_string(), "mission-control.toml"),
      "[state_store]\nenabled = true\n",
    )
    run_git(clone_a.to_string(), [
      "add", ".config/mission-control-signers", "mission-control.toml",
    ])
    run_git(clone_a.to_string(), ["commit", "-m", "init state_store"])
    run_git(clone_a.to_string(), ["push", "origin", "main"])

    let fixed_now = @app.UnixMillis(1_780_272_000_000L)
    @async.with_task_group(async fn(group) {
      let (app, proj_id) = make_instance_app(
        group,
        below(tmp, "inst-lock"),
        clone_a,
        "inst-lock",
        now=() => fixed_now,
      )
      let sha = "a".repeat(40)
      let dig = "sha256:" + "c".repeat(64)
      let count = 8
      // 1. 8 concurrent attest_record RPCs -> all 8 attestations persist!
      @async.with_task_group(fn(g) {
        for i in 0..<count {
          g.spawn_bg(async fn() {
            let fk = @app.WireFlagKey("desktop.conc-flag-\{i}")
            let rule : @app.WireFlagRule = Disabled(
              reason=@app.WireAttestationText("kill-\{i}"),
            )
            let d = @app.wire_flag_rule_digest(fk, rule)
            let _ : @app.WireAttestRecordReply = @json.from_json(
              app.call(
                @app.attest_record.name(),
                @app.WireAttestRecordRequest::{
                  project: proj_id,
                  id: @app.WireAttestationId("att-conc-\{i}"),
                  actor: @app.WireActorIdentity("github:damian"),
                  authority_role: RepoAdmin,
                  target: Commit(
                    commit_sha=@app.WireGitCommitId(sha),
                    version=None,
                  ),
                  scope: FeatureFlag(flag_key=fk, rule_digest=Some(d)),
                  disposition: Approved,
                  policy_context: Pre1_0,
                  rationale: @app.WireAttestationRationale(
                    "concurrent att \{i}",
                  ),
                  evidence_refs: [],
                  expires_at_ms: None,
                  sign_key_path: Some(key_path),
                }.to_json(),
              ),
            )
          })
        }
      })
      let stored_atts = app.attestation_store().read_all(proj_id)
      assert_eq(stored_atts.length(), count)

      // 2. 8 concurrent flag_disable RPCs -> all 8 kill-switch events persist!
      @async.with_task_group(fn(g) {
        for i in 0..<count {
          g.spawn_bg(async fn() {
            let fk = @app.WireFlagKey("desktop.conc-flag-\{i}")
            let _ : @app.WireFlagShowReply = @json.from_json(
              app.call(
                @app.flag_disable.name(),
                @app.WireFlagDisableRequest::{
                  project: proj_id,
                  key: fk,
                  reason: @app.WireAttestationText("kill-\{i}"),
                  attestation_id: Some(@app.WireAttestationId("att-conc-\{i}")),
                }.to_json(),
              ),
            )
          })
        }
      })
      let stored_flags = app.feature_flag_store().read_all(proj_id)
      assert_eq(stored_flags.length(), count)
      let flag_list_reply : @app.WireFlagListReply = @json.from_json(
        app.call(
          @app.flag_list.name(),
          @app.WireFlagListRequest::{ project: proj_id, }.to_json(),
        ),
      )
      assert_eq(flag_list_reply.flags.length(), count)

      // 3. 8 concurrent release_verify_post_release RPCs -> all 8 releases persist!
      @async.with_task_group(fn(g) {
        for i in 0..<count {
          g.spawn_bg(async fn() {
            let ver = @contracts.Version::Version("0.20.\{i}")
            let pub_id = @app.WireAttestationId("att-pub-conc-\{i}")
            let _ : @app.WireAttestRecordReply = @json.from_json(
              app.call(
                @app.attest_record.name(),
                @app.WireAttestRecordRequest::{
                  project: proj_id,
                  id: pub_id,
                  actor: @app.WireActorIdentity("github:damian"),
                  authority_role: RepoAdmin,
                  target: Release(
                    version=ver,
                    commit_sha=@app.WireGitCommitId(sha),
                    artifact_digest=@app.WireSha256Digest(dig),
                  ),
                  scope: ChannelPublish(channel=Preview),
                  disposition: Approved,
                  policy_context: Pre1_0,
                  rationale: @app.WireAttestationRationale(
                    "concurrent publish \{i}",
                  ),
                  evidence_refs: [],
                  expires_at_ms: None,
                  sign_key_path: Some(key_path),
                }.to_json(),
              ),
            )
            let _ : @app.WireReleaseVersionStatus = @json.from_json(
              app.call(
                @app.release_verify_post_release.name(),
                @app.WireReleaseRecordEventRequest::{
                  project: proj_id,
                  event: ChannelReleasePublished(
                    version=ver,
                    channel=Preview,
                    commit_sha=@app.WireGitCommitId(sha),
                    artifact_digest=@app.WireSha256Digest(dig),
                    attestation_id=pub_id,
                    mooncakes_published=false,
                    published_at_ms=fixed_now,
                  ),
                }.to_json(),
              ),
            )
          })
        }
      })
      let stored_rels = app.release_ledger_store().read_all(proj_id)
      assert_eq(stored_rels.length(), count)
    })
  })
}

///|
test "quota admission measures exact base64-encoded journal stream and manifest/archive bytes" {
  // 5 `wf/` streams of 3.6 MiB raw payloads = 18.0 MiB raw (< 28 MiB),
  // but base64 + JSON framing expands each stream to ~4.8 MiB (~24.0 MiB total).
  // Adding a 6th 3.6 MiB raw `wf/` batch would only be 21.6 MiB raw (< 28 MiB),
  // yet its encoded tree size is ~28.8 MiB (> 28 MiB non-governance cap).
  // Exact encoded quota admission MUST refuse the 6th `wf/` batch while STILL
  // admitting a governance `flags/ledger` kill switch inside the reserved 4 MiB!
  let payload_bytes = Bytes::make(3_600_000, b'x')
  let mut hist = @journal.History::from_committed([])
  for i in 0..<5 {
    let sid = @eventing.StreamId("wf/p_11223344/d/big-\{i}")
    let batch = @journal.Batch(
      @journal.BatchId("wf-big-\{i}"),
      sid,
      hist.tail(sid),
      [@journal.Event(@eventing.EventId("ev-big-\{i}"), payload_bytes)][:],
    )
    hist = hist.append(batch)
  }
  let usage = estimate_journal_usage(
    hist,
    branch="__mission-control__",
    archive_count=1,
    archive_bytes=50_000,
    largest_archive_bytes=50_000,
    archive_ids=["a".repeat(64)],
  )
  // Encoded non-governance bytes MUST strictly exceed raw 18 MiB (~24 MiB encoded)
  // and account for manifest.json + archive file/bytes!
  assert_true(usage.non_governance_bytes() > 24_000_000)
  assert_eq(usage.non_governance_files(), 7) // manifest + 1 archive + 5 wf streams

  let sid6 = @eventing.StreamId("wf/p_11223344/d/big-5")
  let batch6 = @journal.Batch(
    @journal.BatchId("wf-big-5"),
    sid6,
    hist.tail(sid6),
    [@journal.Event(@eventing.EventId("ev-big-5"), payload_bytes)][:],
  )
  let batches_by_stream : Map[String, Array[@journal.Batch]] = Map([])
  let wf_res : Result[@state_store.StateStoreUsage, String] = Ok(
    admit_encoded_journal_batch(usage, hist, batches_by_stream, batch6),
  ) catch {
    err => Err(err.message())
  }
  assert_true(wf_res is Err(_))

  // Governance kill switch on `flags/ledger` MUST STILL be admitted!
  let flags_sid = @eventing.StreamId("flags/ledger")
  let kill_batch = @journal.Batch(
    @journal.BatchId("flags-kill-1"),
    flags_sid,
    hist.tail(flags_sid),
    [
      @journal.Event(
        @eventing.EventId("flag:kill:1"),
        @utf8.encode("{\"FlagRuleUpdated\":{}}"),
      ),
    ][:],
  )
  let gov_res : Result[@state_store.StateStoreUsage, String] = Ok(
    admit_encoded_journal_batch(usage, hist, batches_by_stream, kill_batch),
  ) catch {
    err => Err(err.message())
  }
  assert_true(gov_res is Ok(_))

  // Consecutive queue-only confirmations MUST include already-queued `pending`
  // batches in quota admission: 3 published streams (~14.4 MiB) + 2 pending
  // queued streams (~9.6 MiB) = ~24.0 MiB, so adding a 6th queued stream (~4.8 MiB)
  // MUST be rejected (exceeds 28 MiB cap)!
  let mut pub3 = @journal.History::from_committed([])
  for i in 0..<3 {
    let sid = @eventing.StreamId("wf/p_11223344/d/pub-\{i}")
    let b = @journal.Batch(
      @journal.BatchId("wf-pub-\{i}"),
      sid,
      pub3.tail(sid),
      [@journal.Event(@eventing.EventId("ev-pub-\{i}"), payload_bytes)][:],
    )
    pub3 = pub3.append(b)
  }
  let pend_batches : Array[@journal.Batch] = []
  for i in 0..<2 {
    let sid = @eventing.StreamId("wf/p_11223344/d/pend-\{i}")
    pend_batches.push(
      @journal.Batch(
        @journal.BatchId("wf-pend-\{i}"),
        sid,
        pub3.tail(sid),
        [@journal.Event(@eventing.EventId("ev-pend-\{i}"), payload_bytes)][:],
      ),
    )
  }
  let snap3 : JournalRevisionSnapshot = {
    commit_id: None,
    history: pub3,
    archive_count: 0,
    archive_bytes: 0,
    largest_archive_bytes: 0,
    archive_ids: [],
  }
  let (eff_usage, eff_streams) = effective_journal_usage_with_pending(
    snap3,
    ReadOnlyArray::from_array(pend_batches),
  )
  assert_true(eff_usage.non_governance_bytes() > 24_000_000)
  assert_eq(eff_usage.non_governance_files(), 6) // manifest + 3 published + 2 pending
  let pend_overflow_sid = @eventing.StreamId("wf/p_11223344/d/pend-overflow")
  let pend_overflow_batch = @journal.Batch(
    @journal.BatchId("wf-pend-overflow"),
    pend_overflow_sid,
    pub3.tail(pend_overflow_sid),
    [@journal.Event(@eventing.EventId("ev-pend-overflow"), payload_bytes)][:],
  )
  let pend_res : Result[@state_store.StateStoreUsage, String] = Ok(
    admit_encoded_journal_batch(
      eff_usage, pub3, eff_streams, pend_overflow_batch,
    ),
  ) catch {
    err => Err(err.message())
  }
  assert_true(pend_res is Err(_))
}

///|
async test "NativeEventingGitJournal::sync rechecks merged 28 MiB non-governance quota across two clones before pushing" {
  with_folder("mc-server-sync-quota-", async fn(tmp) {
    let (repo_a, repo_b) = init_bare_and_two_clones(tmp)
    let bare = below(tmp, "origin.git")
    let branch = @workflow_ledger.JournalBranchName("__mission-control__")
    let journal : &WorkflowLedgerGitJournal = NativeEventingGitJournal()

    // Seed exact 25.0 MiB of non-governance workflow streams on `__mission-control__`
    // (five `wf/pad-<i>` streams, 4 x 983,040 B events each -> 5.0 MiB encoded each,
    // staying below both the 1 MiB per-event limit and the 4 MiB per-batch limit).
    let empty_hist = @journal.History::from_committed([])
    let wf_chunk = Bytes::make(983_040, b'w')
    for idx in 0..<5 {
      let sid = @eventing.StreamId("wf/pad-\{idx}")
      let evs : Array[@journal.Event] = []
      for ev_idx in 0..<4 {
        evs.push(
          @journal.Event(
            @eventing.EventId("ev-srv-wf-\{idx}-\{ev_idx}"),
            wf_chunk,
          ),
        )
      }
      let batch = @journal.Batch(
        @journal.BatchId("srv-seed-wf-\{idx}"),
        sid,
        empty_hist.tail(sid),
        evs[:],
      )
      ignore(journal.append(repo_dir=repo_a, branch~, batch~))
      let synced = journal.sync(
        repo_dir=repo_a,
        branch~,
        attempts=2,
        replay=evaluate_state_store_replay,
      )
      assert_true(synced.outcome is Confirmed)
    }

    // Clone B syncs the same ~25.6 MiB baseline.
    let init_b = journal.sync(
      repo_dir=repo_b,
      branch~,
      attempts=2,
      replay=evaluate_state_store_replay,
    )
    assert_true(init_b.outcome is Confirmed)

    // Both clones independently queue disjoint ~2.0 MiB `wf/` streams against
    // the ~25.6 MiB baseline (each passes local 28.0 MiB quota: ~27.6 MiB <= 28.0 MiB).
    let add_chunk = Bytes::make(524_288, b'z') // 3 x 512 KiB raw -> ~2.0 MiB base64
    let sid_a = @eventing.StreamId("wf/p_11111111/d/disjoint-a")
    let sid_b = @eventing.StreamId("wf/p_22222222/d/disjoint-b")
    let evs_a : Array[@journal.Event] = []
    let evs_b : Array[@journal.Event] = []
    for k in 0..<3 {
      evs_a.push(@journal.Event(@eventing.EventId("ev-disj-a-\{k}"), add_chunk))
      evs_b.push(@journal.Event(@eventing.EventId("ev-disj-b-\{k}"), add_chunk))
    }
    let batch_a = @journal.Batch(
      @journal.BatchId("srv-disj-a"),
      sid_a,
      empty_hist.tail(sid_a),
      evs_a[:],
    )
    let batch_b = @journal.Batch(
      @journal.BatchId("srv-disj-b"),
      sid_b,
      empty_hist.tail(sid_b),
      evs_b[:],
    )
    ignore(journal.append(repo_dir=repo_a, branch~, batch=batch_a))
    ignore(journal.append(repo_dir=repo_b, branch~, batch=batch_b))

    // Clone A syncs first -> succeeds (~27.5 MiB <= 28.0 MiB).
    let sync_a = journal.sync(
      repo_dir=repo_a,
      branch~,
      attempts=2,
      replay=evaluate_state_store_replay,
    )
    assert_true(sync_a.outcome is Confirmed)
    let origin_tip_after_a = run_git(bare, [
      "rev-parse", "refs/heads/__mission-control__",
    ])

    // Clone B syncs -> merged history is ~29.0 MiB > 28.0 MiB non-governance cap!
    // MUST fail closed with JournalLimitExceeded BEFORE pushing, leaving origin untouched!
    let sync_b_res : Result[JournalSyncSnapshot, JournalAdapterError] = Ok(
      journal.sync(
        repo_dir=repo_b,
        branch~,
        attempts=2,
        replay=evaluate_state_store_replay,
      ),
    ) catch {
      err => Err(err)
    }
    assert_true(sync_b_res is Err(JournalLimitExceeded(..)))
    let origin_tip_after_b = run_git(bare, [
      "rev-parse", "refs/heads/__mission-control__",
    ])
    assert_eq(origin_tip_after_b, origin_tip_after_a)
  })
}

///|
async test "SSH-signed attestation from trusted signer who lost GitHub admin permission fails closed on verify, flags, and revocation" {
  with_limited_folder("mc-former-admin-", async fn(tmp) {
    let (clone_a, _) = init_bare_and_two_clones(tmp)
    let admin_key = below(tmp, "admin_ed25519")
    let former_key = below(tmp, "former_ed25519")
    let (kc1, _, ke1) = @process.collect_output("ssh-keygen", [
      "-t", "ed25519", "-N", "", "-C", "admin@test", "-f", admin_key,
    ])
    assert_eq(kc1, 0, msg=ke1.text())
    let (kc2, _, ke2) = @process.collect_output("ssh-keygen", [
      "-t", "ed25519", "-N", "", "-C", "former@test", "-f", former_key,
    ])
    assert_eq(kc2, 0, msg=ke2.text())
    let admin_pub = @fs.read_file(admin_key + ".pub").text().trim().to_owned()
    let former_pub = @fs.read_file(former_key + ".pub").text().trim().to_owned()
    // BOTH principals remain listed in origin/main:.config/mission-control-signers,
    // but only `damian` holds live GitHub `admin` permission (`former-admin` is downgraded to `write`).
    @fs.mkdir(below(clone_a.to_string(), ".config"))
    @fs.write_file(
      below(clone_a.to_string(), ".config/mission-control-signers"),
      "github:damian namespaces=\"\{@app.attestation_ssh_namespace}\" \{admin_pub}\n" +
      "github:former-admin namespaces=\"\{@app.attestation_ssh_namespace}\" \{former_pub}\n",
    )
    @fs.write_file(
      below(clone_a.to_string(), "mission-control.toml"),
      "[state_store]\nenabled = true\n",
    )
    run_git(clone_a.to_string(), [
      "add", ".config/mission-control-signers", "mission-control.toml",
    ])
    run_git(clone_a.to_string(), ["commit", "-m", "init two signers"])
    run_git(clone_a.to_string(), ["push", "origin", "main"])

    let fixed_now = @app.UnixMillis(1_780_272_000_000L)
    let authority = FakeActorAuthorityVerifier::{
      permissions: Map([("damian", "admin"), ("former-admin", "write")]),
    }
    @async.with_task_group(async fn(group) {
      let (app, proj_id) = make_instance_app(
        group,
        below(tmp, "inst-auth"),
        clone_a,
        "inst-auth",
        now=() => fixed_now,
        authority_verifier=authority,
      )
      let sha = "a".repeat(40)
      let flag_key = @app.WireFlagKey("prod.authority-gate")
      let enable_rule : @app.WireFlagRule = Scoped(
        channels=[Stable],
        platforms=None,
        min_version=None,
        require_verified_release=false,
      )
      let enable_digest = @app.wire_flag_rule_digest(flag_key, enable_rule)

      // 1) Active admin `github:damian` records a valid SSH-signed attestation -> Active!
      let _ : @app.WireAttestRecordReply = @json.from_json(
        app.call(
          @app.attest_record.name(),
          @app.WireAttestRecordRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-admin-ok"),
            actor: @app.WireActorIdentity("github:damian"),
            authority_role: RepoAdmin,
            target: Commit(commit_sha=@app.WireGitCommitId(sha), version=None),
            scope: Gate(gate=Release),
            disposition: Approved,
            policy_context: Production,
            rationale: @app.WireAttestationRationale("active admin approval"),
            evidence_refs: [],
            expires_at_ms: None,
            sign_key_path: Some(admin_key),
          }.to_json(),
        ),
      )
      let admin_verify : @app.WireAttestVerifyReply = @json.from_json(
        app.call(
          @app.attest_verify.name(),
          @app.WireAttestVerifyRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-admin-ok"),
            now_ms: None,
          }.to_json(),
        ),
      )
      assert_eq(admin_verify.status, Active)

      // 2) Former admin `github:former-admin` (valid SSH key still in signers file,
      //    but live permission = "write") signs a Production flag attestation -> Rejected(UntrustedSigner)!
      let _ : @app.WireAttestRecordReply = @json.from_json(
        app.call(
          @app.attest_record.name(),
          @app.WireAttestRecordRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-former-flag"),
            actor: @app.WireActorIdentity("github:former-admin"),
            authority_role: RepoAdmin,
            target: Commit(commit_sha=@app.WireGitCommitId(sha), version=None),
            scope: FeatureFlag(flag_key~, rule_digest=Some(enable_digest)),
            disposition: Approved,
            policy_context: Production,
            rationale: @app.WireAttestationRationale("former admin enable"),
            evidence_refs: [],
            expires_at_ms: None,
            sign_key_path: Some(former_key),
          }.to_json(),
        ),
      )
      let former_verify : @app.WireAttestVerifyReply = @json.from_json(
        app.call(
          @app.attest_verify.name(),
          @app.WireAttestVerifyRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-former-flag"),
            now_ms: None,
          }.to_json(),
        ),
      )
      assert_true(former_verify.status is Rejected(code="UntrustedSigner", ..))

      // 3) Attempting to enable the Production feature flag with the former admin's
      //    attestation MUST be refused!
      let enable_res : Result[Json, Error] = Ok(
        app.call(
          @app.flag_enable.name(),
          @app.WireFlagEnableRequest::{
            project: proj_id,
            key: flag_key,
            channels: [Stable],
            platforms: None,
            min_version: None,
            require_verified_release: false,
            attestation_id: Some(@app.WireAttestationId("att-former-flag")),
          }.to_json(),
        ),
      ) catch {
        err => Err(err)
      }
      assert_true(enable_res is Err(_))

      // 4) Former admin attempts to revoke `damian`'s active attestation -> ignored;
      //    `damian`'s attestation MUST remain Active!
      let _ : @app.WireAttestRecordReply = @json.from_json(
        app.call(
          @app.attest_revoke.name(),
          @app.WireAttestRevokeRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-former-revoke"),
            replaces: @app.WireAttestationId("att-admin-ok"),
            actor: @app.WireActorIdentity("github:former-admin"),
            authority_role: RepoAdmin,
            rationale: @app.WireAttestationRationale("unauthorized revoke"),
            sign_key_path: Some(former_key),
          }.to_json(),
        ),
      )
      let admin_still_active : @app.WireAttestVerifyReply = @json.from_json(
        app.call(
          @app.attest_verify.name(),
          @app.WireAttestVerifyRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-admin-ok"),
            now_ms: None,
          }.to_json(),
        ),
      )
      assert_eq(admin_still_active.status, Active)

      // 5) When live authority verification is unavailable (e.g. offline/non-GitHub),
      //    even `damian`'s valid SSH-signed attestation MUST fail closed!
      app.authority_verifier.val = StubActorAuthorityVerifier()
      let unavail_verify : @app.WireAttestVerifyReply = @json.from_json(
        app.call(
          @app.attest_verify.name(),
          @app.WireAttestVerifyRequest::{
            project: proj_id,
            id: @app.WireAttestationId("att-admin-ok"),
            now_ms: None,
          }.to_json(),
        ),
      )
      assert_true(
        unavail_verify.status
        is Rejected(code="SignatureVerificationFailed", ..),
      )
    })
  })
}

///|
async test "a revoked approval changes no flag and gives no release, also among unrelated attestations" {
  with_folder("mc-revoked-", async fn(tmp) {
    let (clone, _) = init_bare_and_two_clones(tmp)
    let key_path = below(tmp, "owner_ed25519")
    let (code, _, err) = @process.collect_output("ssh-keygen", [
      "-t", "ed25519", "-N", "", "-C", "owner@test", "-f", key_path,
    ])
    assert_eq(code, 0, msg=err.text())
    let pub_key = @fs.read_file(key_path + ".pub").text().trim().to_owned()
    @fs.mkdir(below(clone.to_string(), ".config"))
    @fs.write_file(
      below(clone.to_string(), ".config/mission-control-signers"),
      "github:damian namespaces=\"\{@app.attestation_ssh_namespace}\" \{pub_key}\n",
    )
    @fs.write_file(
      below(clone.to_string(), "mission-control.toml"),
      "[state_store]\nenabled = true\n",
    )
    run_git(clone.to_string(), [
      "add", ".config/mission-control-signers", "mission-control.toml",
    ])
    run_git(clone.to_string(), ["commit", "-m", "init state_store"])
    run_git(clone.to_string(), ["push", "origin", "main"])
    let fixed_now = @app.UnixMillis(1_780_272_000_000L)
    @async.with_task_group(async fn(group) {
      let (app, project) = make_instance_app(
        group,
        below(tmp, "inst-revoked"),
        clone,
        "inst-revoked",
        now=() => fixed_now,
      )
      let sha = @app.WireGitCommitId("a".repeat(40))
      let digest = @app.WireSha256Digest("sha256:" + "c".repeat(64))
      let version = @contracts.Version::Version("0.20.0")
      let flag_key = @app.WireFlagKey("desktop.revoked")
      let rule : @app.WireFlagRule = Disabled(
        reason=@app.WireAttestationText("stop"),
      )
      let record = async fn(
        id : String,
        target : @app.WireAttestationTarget,
        scope : @app.WireAttestationScope,
      ) {
        ignore(
          app.call(
            @app.attest_record.name(),
            @app.WireAttestRecordRequest::{
              project,
              id: @app.WireAttestationId(id),
              actor: @app.WireActorIdentity("github:damian"),
              authority_role: RepoAdmin,
              target,
              scope,
              disposition: Approved,
              policy_context: Pre1_0,
              rationale: @app.WireAttestationRationale("approval \{id}"),
              evidence_refs: [],
              expires_at_ms: None,
              sign_key_path: Some(key_path),
            }.to_json(),
          ),
        )
      }
      let revoke = async fn(id : String) {
        ignore(
          app.call(
            @app.attest_revoke.name(),
            @app.WireAttestRevokeRequest::{
              project,
              id: @app.WireAttestationId("revoke-\{id}"),
              replaces: @app.WireAttestationId(id),
              actor: @app.WireActorIdentity("github:damian"),
              authority_role: RepoAdmin,
              rationale: @app.WireAttestationRationale("taken back"),
              sign_key_path: Some(key_path),
            }.to_json(),
          ),
        )
      }
      // `None` when the server accepts the change, else its reason.
      let disable = async fn(id : String) -> String? {
        ignore(
          app.call(
            @app.flag_disable.name(),
            @app.WireFlagDisableRequest::{
              project,
              key: flag_key,
              reason: @app.WireAttestationText("stop"),
              attestation_id: Some(@app.WireAttestationId(id)),
            }.to_json(),
          ),
        ) catch {
          err => return Some(@debug.to_string(err))
        }
        None
      }
      let flags = async fn() -> Int32 {
        let reply : @app.WireFlagListReply = @json.from_json(
          app.call(
            @app.flag_list.name(),
            @app.WireFlagListRequest::{ project, }.to_json(),
          ),
        )
        reply.flags.length()
      }
      let releases = async fn() -> ReadOnlyArray[@app.WireReleaseVersionStatus] {
        app.release_status({ project, version: None, }).releases
      }
      let flag_scope : @app.WireAttestationScope = FeatureFlag(
        flag_key~,
        rule_digest=Some(@app.wire_flag_rule_digest(flag_key, rule)),
      )
      let commit : @app.WireAttestationTarget = Commit(
        commit_sha=sha,
        version=None,
      )
      record("gate", commit, Gate(gate=Release))
      record("flag-old", commit, flag_scope)
      record("flag-new", commit, flag_scope)
      revoke("flag-old")
      guard disable("flag-old") is Some(reason) else {
        fail("a revoked approval changed the flag")
      }
      assert_true(reason.contains("UnauthorizedFlagChange"), msg=reason)
      assert_eq(flags(), 0)
      assert_eq(disable("flag-new"), None)
      assert_eq(flags(), 1)

      let target : @app.WireAttestationTarget = Release(
        version~,
        commit_sha=sha,
        artifact_digest=digest,
      )
      record("publish", target, ChannelPublish(channel=Preview))
      let published : @app.WireReleaseVersionStatus = app.release_verify_post_release({
          project,
          event: ChannelReleasePublished(
            version~,
            channel=Preview,
            commit_sha=sha,
            artifact_digest=digest,
            attestation_id=@app.WireAttestationId("publish"),
            mooncakes_published=false,
            published_at_ms=fixed_now,
          ),
        },
      )
      // The reply after a write is the same as a new read of the ledger.
      assert_eq(releases(), [published])
      // The proofs of a release read do not change what the flags say.
      assert_eq(flags(), 1)
      revoke("publish")
      assert_eq(releases(), [])
      revoke("flag-new")
      assert_eq(flags(), 0)
    })
  })
}

///|
async test "a reader without the lock always sees each saved attestation" {
  with_folder("mc-att-read-", async fn(tmp) {
    let store = JsonlAttestationStore(
      @core.FolderPath(below(tmp, "attestations"), test_platform()),
    )
    let project = @app.ProjectId("urn:mc:proj:attest-11223344")
    let make = (id : String) => {
      make_signed_test_attestation(id, 1000L, "one of many", [])
    }
    store.append(project, make("att-0"))
    let saved = Ref(1)
    @async.with_task_group(async fn(group) {
      group.spawn_bg(async fn() {
        for i in 1..<60 {
          store.append(project, make("att-\{i}"))
          saved.val += 1
        }
      })
      group.spawn_bg(async fn() {
        while saved.val < 60 {
          let before = saved.val
          let seen = store.read_all(project).length()
          assert_true(seen >= before, msg="\{seen} of \{before}")
        }
      })
    })
  })
}
