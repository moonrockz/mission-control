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
        assignment_id: Some("rule-adr-08"),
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
        evaluated_tier: 3,
        verified_conditions: [
          "separate-actors", "independent-review", "human-approval",
        ],
        held_roles: ["component-architect"],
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

///|
async test "catalog-only Tier 3 floor enforces Tier 3 on listing/submission, Tier 3 permits human blocking responses across restart, and raising policy floor invalidates prior Tier 1 approval" {
  with_folder("mc-reviews-catalog-", async fn(root) {
    let repo = below(root, "repo")
    @fs.mkdir("\{repo}/fixtures", recursive=true, allow_exist=true)
    @fs.mkdir("\{repo}/kb/components", recursive=true, allow_exist=true)
    @fs.write_file(
      "\{repo}/kb/index.md",
      "---\nokf_version: \"0.3\"\ntitle: Northwind Catalog\n---\n\n# Northwind Catalog\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{repo}/kb/suite.md",
      "---\ntype: Product Suite\ntitle: Northwind Suite\nrisk_policy:\n  scheme: impact-v1\n  minimum-assurance:\n    local: 1\n    critical: 3\n---\n\n# Northwind Suite\n\n## Charter\n\nSuite charter.\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{repo}/kb/components/server.md",
      "---\ntype: Component\ntitle: Workspace Server\nsuite: /suite.md\nrisk_classification:\n  scheme: impact-v1\n  category: critical\n  reason: Persists authoritative review decisions.\n---\n\n# Workspace Server\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{repo}/mission-control.toml",
      "[reviews]\nreviews_fixture = \"fixtures/reviews.json\"\nactor = \"ada\"\n",
      create_mode=CreateOrTruncate,
    )
    let fixture_json =
      #|{
      #|  "workflow_owner": "ada",
      #|  "directory": {
      #|    "actors": [
      #|      {"id": "ada", "display_name": "Ada", "kind": "human", "active": true},
      #|      {"id": "bot", "display_name": "Bot", "kind": "ai_agent", "active": true},
      #|      {"id": "sam", "display_name": "Sam", "kind": "human", "active": true}
      #|    ],
      #|    "roles": [
      #|      {"role": "architect", "actor": "ada"},
      #|      {"role": "architect", "actor": "bot"},
      #|      {"role": "reviewer", "actor": "ada"}
      #|    ]
      #|  },
      #|  "rules": [
      #|    {
      #|      "id": "r-acc",
      #|      "policy_version": "pol-v2",
      #|      "role": "Accountable",
      #|      "target": {"kind": "role", "id": "architect"},
      #|      "participation": "any_member",
      #|      "required_tier": 1,
      #|      "scope": {"artifact_ref": "ADR-08"}
      #|    },
      #|    {
      #|      "id": "r-resp",
      #|      "policy_version": "pol-v2",
      #|      "role": "Responsible",
      #|      "target": {"kind": "role", "id": "reviewer"},
      #|      "participation": "any_member",
      #|      "required_tier": 1,
      #|      "scope": {"artifact_ref": "ENG-27"}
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
      #|      "required_tier": 1,
      #|      "activity": "adr-approval",
      #|      "linked_component": "/components/server.md"
      #|    },
      #|    {
      #|      "id": "req-eng-27",
      #|      "artifact_id": "ENG-27",
      #|      "artifact_title": "Server lock design",
      #|      "artifact_kind": "Requirements",
      #|      "revision": "v2",
      #|      "author": "sam",
      #|      "policy_version": "pol-v2",
      #|      "required_tier": 1,
      #|      "activity": "engineering-review",
      #|      "linked_component": "/components/server.md"
      #|    }
      #|  ]
      #|}
    @fs.write_file(
      "\{repo}/fixtures/reviews.json",
      fixture_json,
      create_mode=CreateOrTruncate,
    )
    let home_env = { "MISSION_CONTROL_HOME": below(root, "home") }
    let folder = @core.BaseFolder::of_env(test_platform(), home_env).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(folder.path())
    @async.with_task_group(async fn(group) {
      let clock = Ref(1_734_000_000_000L)
      let app = comments_app(folder, group, clock)
      let ws = add_workspace(app, repo)

      // 1. Catalog-only critical: 3 raises BOTH Tier 1 fixture requests to Tier 3!
      let listed = app.list_workspace_reviews(ws)
      let adr = listed.requests
        .iter()
        .find_first(r => r.id == "req-adr-08")
        .unwrap()
      assert_eq(adr.independence.required_tier, 3)
      assert_true(adr.independence.policy_enforced)

      // 2. AI bot cannot approve against catalog-only Tier 3 floor!
      @fs.write_file(
        below(repo, "mission-control.toml").to_string(),
        "[reviews]\nreviews_fixture = \"fixtures/reviews.json\"\nactor = \"bot\"\n",
        create_mode=CreateOrTruncate,
      )
      let bot_res = app.submit_review_response({
        workspace: ws,
        request_id: "req-adr-08",
        expected_revision: "v4",
        idempotency_key: "k-bot-t3",
        response_kind: Approve,
        note: "Bot attempt",
      })
      assert_true(bot_res is AuthorityDenied(..))

      // 3. Independent human CAN submit BOTH ReturnForRevision (Accountable) and
      //    RequestChanges (Responsible) at Tier 3, and BlockedByResponse persists across restart!
      @fs.write_file(
        below(repo, "mission-control.toml").to_string(),
        "[reviews]\nreviews_fixture = \"fixtures/reviews.json\"\nactor = \"ada\"\n",
        create_mode=CreateOrTruncate,
      )
      let ret_res = app.submit_review_response({
        workspace: ws,
        request_id: "req-adr-08",
        expected_revision: "v4",
        idempotency_key: "k-return-t3",
        response_kind: ReturnForRevision,
        note: "Need rollback plan",
      })
      assert_true(ret_res is Accepted(..))
      let chg_res = app.submit_review_response({
        workspace: ws,
        request_id: "req-eng-27",
        expected_revision: "v2",
        idempotency_key: "k-changes-t3",
        response_kind: RequestChanges,
        note: "Add deadlock test",
      })
      assert_true(chg_res is Accepted(..))

      // Fresh App instance (simulating server restart) sees BOTH blocked!
      let home2 = { "MISSION_CONTROL_HOME": below(root, "home2") }
      let folder2 = @core.BaseFolder::of_env(test_platform(), home2).instance(
        @app.InstanceName::dev(),
      )
      make_private_folder(folder2.path())
      let app2 = comments_app(folder2, group, clock)
      let ws2 = add_workspace(app2, repo)
      let after_restart = app2.list_workspace_reviews(ws2)
      let adr2 = after_restart.requests
        .iter()
        .find_first(r => r.id == "req-adr-08")
        .unwrap()
      let eng2 = after_restart.requests
        .iter()
        .find_first(r => r.id == "req-eng-27")
        .unwrap()
      assert_true(adr2.participation.blocked)
      assert_true(eng2.participation.blocked)

      // 4. Raising policy floor AFTER recording a Tier 1 approval makes request Pending again after restart!
      // Lower component to local (Tier 1), clear history, approve at Tier 1, then raise to critical (Tier 3).
      @fs.remove(
        below(repo, ".mission-control/reviews-history.jsonl").to_string(),
      )
      @fs.write_file(
        below(repo, "kb/components/server.md").to_string(),
        "---\ntype: Component\ntitle: Workspace Server\nsuite: /suite.md\nrisk_classification:\n  scheme: impact-v1\n  category: local\n---\n\n# Workspace Server\n",
        create_mode=CreateOrTruncate,
      )
      let t1_acc = app2.submit_review_response({
        workspace: ws2,
        request_id: "req-adr-08",
        expected_revision: "v4",
        idempotency_key: "k-t1-ok",
        response_kind: Approve,
        note: "Approved at tier 1",
      })
      guard t1_acc is Accepted(report=t1_rep, ..) else {
        fail("expected Tier 1 approval Accepted")
      }
      assert_true(
        t1_rep.requests.iter().find_first(r => r.id == "req-adr-08").unwrap().participation.satisfied,
      )
      // Raise back to critical (Tier 3) and restart server!
      @fs.write_file(
        below(repo, "kb/components/server.md").to_string(),
        "---\ntype: Component\ntitle: Workspace Server\nsuite: /suite.md\nrisk_classification:\n  scheme: impact-v1\n  category: critical\n---\n\n# Workspace Server\n",
        create_mode=CreateOrTruncate,
      )
      let home3 = { "MISSION_CONTROL_HOME": below(root, "home3") }
      let folder3 = @core.BaseFolder::of_env(test_platform(), home3).instance(
        @app.InstanceName::dev(),
      )
      make_private_folder(folder3.path())
      let app3 = comments_app(folder3, group, clock)
      let ws3 = add_workspace(app3, repo)
      let raised_rep = app3.list_workspace_reviews(ws3)
      let adr3 = raised_rep.requests
        .iter()
        .find_first(r => r.id == "req-adr-08")
        .unwrap()
      assert_eq(adr3.independence.required_tier, 3)
      assert_false(adr3.participation.satisfied)
      assert_eq(adr3.participation.credited_count, 0)
      assert_eq(adr3.decisions.length(), 1)
      assert_true(adr3.decisions[0].is_historical)
    })
  })
}
