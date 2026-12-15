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

    // Preview excludes PrivatePath record and produces deterministic digest.
    // Note: uses a non-leading-underscore branch until `eventing-git@0.6.1`
    // publishes; `WireJournalBranchName` and `JournalBranchName` already accept
    // `__mission-control__`.
    let branch = @workflow_ledger.JournalBranchName("mission-control-state")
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
