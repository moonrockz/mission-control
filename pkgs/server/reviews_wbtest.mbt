// End-to-end server acceptance tests for `list_workspace_reviews`,
// `submit_review_response`, `.mission-control/reviews-history.jsonl` safeguards
// (per-workspace lock, dangling-symlink rejection, 4 MiB limit, hand-edited and
// corrupt lines, restart replay), and `InternalRpcOnly` tool-surface rejection.

///|
let server_reviews_fixture : String =
  #|{
  #|  "workflow_owner": "owner-lead",
  #|  "directory": {
  #|    "actors": [
  #|      {"id": "ada", "display_name": "Ada Lovelace", "kind": "human", "active": true},
  #|      {"id": "sam", "display_name": "Sam Rivera", "kind": "human", "active": true}
  #|    ],
  #|    "teams": [],
  #|    "roles": [
  #|      {"role": "component-architect", "actor": "ada"}
  #|    ],
  #|    "delegations": []
  #|  },
  #|  "rules": [
  #|    {
  #|      "id": "rule-adr-08",
  #|      "policy_version": "pol-v2",
  #|      "role": "Accountable",
  #|      "target": {"kind": "role", "id": "component-architect"},
  #|      "participation": {"kind": "quorum", "required": 1},
  #|      "required_tier": 3,
  #|      "scope": {"artifact_ref": "ADR-08"},
  #|      "rationale": "Component architect approves ADR-08"
  #|    }
  #|  ],
  #|  "requests": [
  #|    {
  #|      "id": "req-adr-08",
  #|      "artifact_id": "ADR-08",
  #|      "artifact_title": "Append-only review history",
  #|      "artifact_kind": "ADR",
  #|      "revision": "v4",
  #|      "author": "sam",
  #|      "policy_version": "pol-v2",
  #|      "required_tier": 3,
  #|      "activity": "adr-approval",
  #|      "previous_revision_label": "v3",
  #|      "previous_revision_summary": "Snapshot file",
  #|      "requested_change_summary": "Append-only JSONL log",
  #|      "workflow_trail": "Architecture · ADR approval",
  #|      "requester": "Sam",
  #|      "question": "Approve append-only history?",
  #|      "progress_effect": "Unblocks Wave 6."
  #|    }
  #|  ],
  #|  "notices": []
  #|}

///|
async test "submit_review_response persists JSONL, serializes concurrent duplicates, replays on restart, and handles hand-edited/corrupt lines" {
  with_folder("mc-reviews-server-", async fn(folder) {
    let ws_root = below(folder, "ws")
    @fs.mkdir("\{ws_root}/fixtures", recursive=true, allow_exist=true)
    @fs.write_file(
      "\{ws_root}/mission-control.toml",
      "[reviews]\nreviews_fixture = \"fixtures/reviews.json\"\nactor = \"ada\"\n",
    )
    @fs.write_file("\{ws_root}/fixtures/reviews.json", server_reviews_fixture)

    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(test_platform(), home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let clock = Ref(1_734_000_000_000L)

    @async.with_task_group(async fn(group) {
      let app = comments_app(instance, group, clock)
      let ws = add_workspace(app, ws_root)

      // 1. Concurrent submissions with equal idempotency_key serialize under reviews_locks
      let req : @app.SubmitReviewResponse = {
        workspace: ws,
        request_id: "req-adr-08",
        expected_revision: "v4",
        idempotency_key: "concurrent-key-1",
        response_kind: Approve,
        note: "Approved concurrently",
      }
      let r1_task = group.spawn(() => app.submit_review_response(req))
      let r2_task = group.spawn(() => app.submit_review_response(req))
      let r1 = r1_task.wait()
      let r2 = r2_task.wait()
      let accepted_count = (if r1 is Accepted(..) { 1 } else { 0 }) +
        (if r2 is Accepted(..) { 1 } else { 0 })
      let dup_count = (if r1 is Duplicate(..) { 1 } else { 0 }) +
        (if r2 is Duplicate(..) { 1 } else { 0 })
      assert_eq(accepted_count, 1)
      assert_eq(dup_count, 1)

      // Exactly 1 line written to .mission-control/reviews-history.jsonl + .gitattributes created
      let history_path = "\{ws_root}/.mission-control/reviews-history.jsonl"
      let raw = @fs.read_file(history_path).text()
      let non_empty_lines = raw
        .split("\n")
        .map(s => s.to_owned().trim().to_owned())
        .filter(s => !s.is_empty())
        .collect()
      assert_eq(non_empty_lines.length(), 1)
      assert_true(@fs.exists("\{ws_root}/.mission-control/.gitattributes"))

      // 2. Restart replay (fresh App instance) loads persisted decision and marks participation satisfied
      let home2 = { "MISSION_CONTROL_HOME": below(folder, "home2") }
      let instance2 = @core.BaseFolder::of_env(test_platform(), home2).instance(
        @app.InstanceName::dev(),
      )
      make_private_folder(instance2.path())
      let app2 = comments_app(instance2, group, clock)
      let ws2 = add_workspace(app2, ws_root)
      let replayed = app2.list_workspace_reviews(ws2)
      assert_eq(replayed.requests.length(), 1)
      assert_true(replayed.requests[0].participation.satisfied)
      assert_eq(replayed.requests[0].decisions.length(), 1)
      assert_eq(
        replayed.requests[0].decisions[0].trusted_writer_source,
        "history-log",
      )

      // 3. Hand-edited valid line + corrupt line -> valid loads, corrupt surfaces in problems without crashing
      let hand_edited : @core.PersistedReviewResponse = {
        schema_version: 1,
        request_id: "req-adr-08",
        artifact_revision: "v3",
        policy_version: "pol-v1",
        idempotency_key: "hand-key-1",
        actual_actor: "ada",
        actor_authority_kind: Configured,
        represented_principal: "ada",
        delegation_id: None,
        selection_reason: "Hand edited entry",
        authority_basis: "Direct role holder",
        response_kind: Approve,
        independence_verdict: Verified,
        independence_summary: "Verified",
        agent_evidence: None,
        note: "Hand appended",
        recorded_at_ms: 1_733_000_000_000L,
      }
      @fs.write_file(
        history_path,
        raw + hand_edited.to_jsonl_line() + "\n{corrupt json line}\n",
      )
      let after_edit = app2.list_workspace_reviews(ws2)
      assert_eq(after_edit.requests[0].decisions.length(), 2)
      assert_true(
        after_edit.problems
        .iter()
        .any(p => p.contains("Ignored invalid line 3")),
      )
    })
  })
}

///|
async test "reviews history refuses dangling symlinks and oversized >4 MiB logs without mutating files" {
  with_folder("mc-reviews-safeguards-", async fn(folder) {
    let ws_root = below(folder, "ws")
    @fs.mkdir("\{ws_root}/fixtures", recursive=true, allow_exist=true)
    @fs.mkdir("\{ws_root}/.mission-control", recursive=true, allow_exist=true)
    @fs.write_file(
      "\{ws_root}/mission-control.toml",
      "[reviews]\nreviews_fixture = \"fixtures/reviews.json\"\nactor = \"ada\"\n",
    )
    @fs.write_file("\{ws_root}/fixtures/reviews.json", server_reviews_fixture)

    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(test_platform(), home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let clock = Ref(1_734_000_000_000L)

    @async.with_task_group(async fn(group) {
      let app = comments_app(instance, group, clock)
      let ws = add_workspace(app, ws_root)
      let history_path = "\{ws_root}/.mission-control/reviews-history.jsonl"

      // 1. Dangling symlink at .mission-control/reviews-history.jsonl -> refused BEFORE open/append
      let outside_target = below(folder, "outside-nonexistent.jsonl")
      let symlink_made = try {
        @fs.symlink(history_path, target=outside_target, force_symlink=true)
        true
      } catch {
        _ => false
      }
      if symlink_made {
        let sym_reply = app.submit_review_response({
          workspace: ws,
          request_id: "req-adr-08",
          expected_revision: "v4",
          idempotency_key: "sym-key",
          response_kind: Approve,
          note: "Should be refused",
        })
        guard sym_reply is Unavailable(reason~) else {
          fail("expected Unavailable for dangling symlink")
        }
        assert_true(reason.contains("link"))
        assert_false(@fs.exists(outside_target))
        @fs.remove(history_path)
      }

      // 2. Oversized (> 4 MiB) history log -> refused without modifying file
      let chunk = String::make(65536, ' ')
      let buf = StringBuilder()
      for _ in 0..<65 {
        buf.write_string(chunk)
      }
      let big_content = buf.to_string()
      @fs.write_file(history_path, big_content)
      let before_size = @fs.read_file(history_path).binary().length()
      let big_reply = app.submit_review_response({
        workspace: ws,
        request_id: "req-adr-08",
        expected_revision: "v4",
        idempotency_key: "big-key",
        response_kind: Approve,
        note: "Should not append over 4 MiB",
      })
      guard big_reply is Unavailable(reason~) else {
        fail("expected Unavailable for >4 MiB history file")
      }
      assert_true(reason.contains("4 MiB"))
      let after_size = @fs.read_file(history_path).binary().length()
      assert_eq(after_size, before_size)
    })
  })
}
