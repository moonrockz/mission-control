///|
/// Writes a fake `claude` POSIX script that emits a structured single-file
/// authoring proposal (optionally pausing until `wait_marker` exists).
fn fake_claude_proposal_script(
  structured_json : String,
  wait_marker~ : String? = None,
  cwd_override~ : String? = None,
  write_file_rel~ : String? = None,
  write_file_content~ : String = "",
) -> String {
  let sb = StringBuilder()
  sb.write_string("#!/bin/sh\n")
  sb.write_string("if [ \"$1\" = \"--version\" ]; then\n")
  sb.write_string("  echo \"claude 2.1.339-test\"\n")
  sb.write_string("  exit 0\n")
  sb.write_string("fi\n")
  sb.write_string("if [ \"$1\" = \"--help\" ]; then\n")
  sb.write_string(
    "  echo \"Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --worktree --permission-mode\"\n",
  )
  sb.write_string("  exit 0\n")
  sb.write_string("fi\n")
  match cwd_override {
    Some(cwd_dir) =>
      sb.write_string(
        "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-auth-1\",\"cwd\":\"\{cwd_dir}\"}'\n",
      )
    None =>
      sb.write_string(
        "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-auth-1\",\"cwd\":\"'\"$(pwd)\"'\"}'\n",
      )
  }
  if wait_marker is Some(marker) {
    sb.write_string("i=0\n")
    sb.write_string("while [ ! -f \"\{marker}\" ] && [ $i -lt 250 ]; do\n")
    sb.write_string("  sleep 0.02\n")
    sb.write_string("  i=$((i + 1))\n")
    sb.write_string("done\n")
  }
  if write_file_rel is Some(rel) {
    let target_dir = cwd_override.unwrap_or(".")
    sb.write_string(
      "printf '%s' '\{write_file_content}' > \"\{target_dir}/\{rel}\"\n",
    )
  }
  sb.write_string("cat <<'MC_RESULT_EOF'\n")
  sb.write_string(
    "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"session_id\":\"ext-auth-1\",\"result\":\"Proposal ready.\",\"structured_output\":\{structured_json},\"usage\":{\"input_tokens\":20,\"output_tokens\":10}}\n",
  )
  sb.write_string("MC_RESULT_EOF\n")
  sb.write_string("exit 0\n")
  sb.to_string()
}

///|
/// Polls `read_agent_session` until the session is no longer `Running` AND
/// (when `expect_verification` is true) turn 1 has a `verification` report.
async fn wait_for_authoring_turn(
  running : RunningServer,
  session_id : String,
  expect_verification~ : Bool = true,
) -> @app.AgentSessionDetailDto {
  for _ in 0..<150 {
    let detail = running.call(@app.read_agent_session, {
      session_id,
      after_sequence: None,
    })
    let done_status = !(detail.summary.status is Running)
    let has_verif = !expect_verification ||
      (detail.turns.length() > 0 && detail.turns[0].verification is Some(_))
    if done_status && has_verif {
      return detail
    }
    @async.sleep(25)
  }
  running.call(@app.read_agent_session, { session_id, after_sequence: None, })
}

///|
async test "list_agent_actions lists all built-in recipes and pre-turn rejects escaping symlinks and malformed UTF-8" {
  // Symlink creation and planted `/bin/sh` scripts are POSIX-only; Windows uses native fixtures.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    let outside_dir = place.make("outside")
    @fs.write_file(
      "\{outside_dir}/secret.md",
      @utf8.encode("# Secret outside workspace\n"),
      create_mode=CreateOrTruncate,
    )
    @fs.mkdir("\{ws_dir}/docs", recursive=true, allow_exist=true)
    // 1. Direct escaping symlink inside workspace
    let _ = @process.run("ln", [
      "-s",
      "\{outside_dir}/secret.md",
      "\{ws_dir}/docs/escape.md",
    ])
    // 2. Parent directory symlink escaping workspace
    let _ = @process.run("ln", ["-s", outside_dir, "\{ws_dir}/linked_dir"])
    // 3. Malformed non-UTF-8 file inside workspace
    @fs.write_file(
      "\{ws_dir}/docs/binary.md",
      Bytes::from_array([b'\xff', b'\xfe', b'\x00', b'\x80']),
      create_mode=CreateOrTruncate,
    )
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_proposal_script(
          "{\"path\":\"docs/ok.md\",\"summary\":\"ok\",\"content\":\"ok\"}",
        ),
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
      },
    }
    place.serve(place.options(), (running, _) => {
      // Action registry returns all 5 built-in actions with ReadOnly defaults.
      let actions = running.call(@app.list_agent_actions, {
        workspace_id: Some(ws_dir),
      })
      assert_eq(actions.length(), 5)
      assert_true(actions.iter().any(a => a.id == "general"))
      assert_true(actions.iter().any(a => a.id == "author-document"))
      assert_true(actions.iter().any(a => a.id == "author-data-dictionary"))
      assert_true(actions.iter().any(a => a.id == "author-rego-rule"))
      assert_true(actions.iter().any(a => a.id == "resolve-findings"))
      for a in actions {
        assert_eq(a.default_mutation_policy, ReadOnly)
      }

      // Escaping file symlink refused BEFORE launching provider.
      let mut escaped_refused = false
      try
        ignore(
          running.call(@app.start_agent_session, {
            provider_id: Some("claude"),
            workspace_id: ws_dir,
            prompt: "Edit escaped symlink",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("author-document"),
            target: Some(
              DocumentPath(workspace_id=ws_dir, path="docs/escape.md"),
            ),
            client_request_id: None,
          }),
        )
      catch {
        Refused(msg) =>
          escaped_refused = msg.contains("symlink") || msg.contains("escapes")
        other => fail("unexpected error: \{@debug.to_string(other)}")
      } noraise {
        _ => fail("expected Refused for escaping symlink")
      }
      assert_true(escaped_refused)

      // Symlinked parent directory refused BEFORE launching provider.
      let mut parent_link_refused = false
      try
        ignore(
          running.call(@app.start_agent_session, {
            provider_id: Some("claude"),
            workspace_id: ws_dir,
            prompt: "Edit under symlinked parent",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("author-document"),
            target: Some(
              DocumentPath(workspace_id=ws_dir, path="linked_dir/secret.md"),
            ),
            client_request_id: None,
          }),
        )
      catch {
        Refused(msg) =>
          parent_link_refused = msg.contains("symlink") ||
            msg.contains("escapes")
        other => fail("unexpected error: \{@debug.to_string(other)}")
      } noraise {
        _ => fail("expected Refused for symlinked parent")
      }
      assert_true(parent_link_refused)

      // Malformed non-UTF-8 file refused BEFORE launching provider.
      let mut bad_utf8_refused = false
      try
        ignore(
          running.call(@app.start_agent_session, {
            provider_id: Some("claude"),
            workspace_id: ws_dir,
            prompt: "Edit non-UTF-8 file",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("author-document"),
            target: Some(
              DocumentPath(workspace_id=ws_dir, path="docs/binary.md"),
            ),
            client_request_id: None,
          }),
        )
      catch {
        Refused(msg) => bad_utf8_refused = msg.contains("UTF-8")
        other => fail("unexpected error: \{@debug.to_string(other)}")
      } noraise {
        _ => fail("expected Refused for non-UTF-8 file")
      }
      assert_true(bad_utf8_refused)
    })
  })
}

///|
async test "author-document verifies, applies atomically, refuses stale edits, out-of-scope proposals, failed verification, and parent symlink swaps" {
  // Planted `/bin/sh` scripts and symlink swaps are POSIX-only; Windows uses native fixtures.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    let outside_dir = place.make("outside")
    @fs.mkdir("\{ws_dir}/openspec/specs/auth", recursive=true, allow_exist=true)
    @fs.mkdir("\{ws_dir}/rules", recursive=true, allow_exist=true)
    let before_spec =
      #|# Auth Spec
      #|
      #|## Purpose
      #|
      #|Authentication rules.
      #|
      #|## Requirements
      #|
      #|### Requirement: Session Login
      #|Users can log in cleanly.
      #|
      #|#### Scenario: Happy login
      #|- **WHEN** a user submits valid credentials
      #|- **THEN** the system creates a session
      #|
    let after_spec =
      #|# Auth Spec
      #|
      #|## Purpose
      #|
      #|Authentication rules.
      #|
      #|## Requirements
      #|
      #|### Requirement: Session Login
      #|WHEN a user submits valid credentials, the Auth service SHALL create an authenticated session.
      #|
      #|#### Scenario: Happy login
      #|- **WHEN** a user submits valid credentials
      #|- **THEN** the system creates a session
      #|
    @fs.write_file(
      "\{ws_dir}/openspec/specs/auth/spec.md",
      @utf8.encode(before_spec),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/rules/check.rego",
      @utf8.encode("package okf\n"),
      create_mode=CreateOrTruncate,
    )

    let marker = "\{place.folder}/release-stale"
    let proposal_ok = Json::object({
      "path": Json::string("openspec/specs/auth/spec.md"),
      "summary": Json::string("Rewrite requirement in EARS form"),
      "content": Json::string(after_spec),
    }).stringify()

    // Script 1: emits eligible proposal after optional marker wait.
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_proposal_script(proposal_ok, wait_marker=Some(marker)),
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
      },
    }
    place.serve(place.options(), (running, _) => {
      // Scenario A: Mid-turn user edit -> StaleConflict without overwriting user edit.
      let s_stale = running.call(@app.start_agent_session, {
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Fix EARS requirement",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(
          DocumentPath(workspace_id=ws_dir, path="openspec/specs/auth/spec.md"),
        ),
        client_request_id: None,
      })
      @async.sleep(100)
      // Simulate user editing the target file while the turn is running!
      let user_edit = before_spec + "\n<!-- user edit during turn -->\n"
      @fs.write_file(
        "\{ws_dir}/openspec/specs/auth/spec.md",
        @utf8.encode(user_edit),
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(marker, @utf8.encode("go"), create_mode=CreateOrTruncate)
      let detail_stale = wait_for_authoring_turn(running, s_stale.session_id)
      assert_eq(detail_stale.turns.length(), 1)
      assert_eq(detail_stale.turns[0].proposals.length(), 1)
      let prop = detail_stale.turns[0].proposals[0]
      assert_eq(prop.admission, Eligible)
      let stale_reply = running.call(@app.apply_agent_proposal, {
        session_id: s_stale.session_id,
        turn_id: s_stale.turn_id,
        proposal_id: prop.proposal_id,
        expected_fingerprint: prop.base_fingerprint,
      })
      guard stale_reply is StaleConflict(..) else {
        fail("expected StaleConflict, got \{@debug.to_string(stale_reply)}")
      }
      // User's edited content on disk MUST remain completely untouched.
      let disk_after_stale = @fs.read_file(
        "\{ws_dir}/openspec/specs/auth/spec.md",
      ).text()
      assert_eq(disk_after_stale, user_edit)

      // Scenario B: Restore clean spec, run eligible proposal, apply atomically,
      // then verify idempotent AlreadyApplied on second apply.
      @fs.write_file(
        "\{ws_dir}/openspec/specs/auth/spec.md",
        @utf8.encode(before_spec),
        create_mode=CreateOrTruncate,
      )
      let s_ok = running.call(@app.start_agent_session, {
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Fix EARS requirement cleanly",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(
          DocumentPath(workspace_id=ws_dir, path="openspec/specs/auth/spec.md"),
        ),
        client_request_id: None,
      })
      let detail_ok = wait_for_authoring_turn(running, s_ok.session_id)
      let prop_ok = detail_ok.turns[0].proposals[0]
      assert_eq(prop_ok.admission, Eligible)
      let applied = running.call(@app.apply_agent_proposal, {
        session_id: s_ok.session_id,
        turn_id: s_ok.turn_id,
        proposal_id: prop_ok.proposal_id,
        expected_fingerprint: prop_ok.base_fingerprint,
      })
      guard applied is Applied(target_path~, ..) else {
        fail("expected Applied, got \{@debug.to_string(applied)}")
      }
      assert_eq(target_path, "openspec/specs/auth/spec.md")
      assert_eq(
        @fs.read_file("\{ws_dir}/openspec/specs/auth/spec.md").text(),
        after_spec,
      )
      // Second apply returns AlreadyApplied without mutating disk.
      let second = running.call(@app.apply_agent_proposal, {
        session_id: s_ok.session_id,
        turn_id: s_ok.turn_id,
        proposal_id: prop_ok.proposal_id,
        expected_fingerprint: prop_ok.base_fingerprint,
      })
      guard second is AlreadyApplied(..) else {
        fail("expected AlreadyApplied, got \{@debug.to_string(second)}")
      }

      // Scenario C: Out-of-scope in-tree proposal (`author-rego-rule` targeting
      // `rules/check.rego` proposes editing `openspec/specs/auth/spec.md`).
      let s_oos = running.call(@app.start_agent_session, {
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Try editing outside rule pack",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-rego-rule"),
        target: Some(
          RulePackTarget(workspace_id=ws_dir, pack_path="rules/check.rego"),
        ),
        client_request_id: None,
      })
      let detail_oos = wait_for_authoring_turn(running, s_oos.session_id)
      let prop_oos = detail_oos.turns[0].proposals[0]
      guard prop_oos.admission is BlockedByVerification(reason~) else {
        fail("expected BlockedByVerification for out-of-scope proposal")
      }
      assert_true(reason.contains("OutOfScope"))
      let apply_oos = running.call(@app.apply_agent_proposal, {
        session_id: s_oos.session_id,
        turn_id: s_oos.turn_id,
        proposal_id: prop_oos.proposal_id,
        expected_fingerprint: prop_oos.base_fingerprint,
      })
      guard apply_oos is BlockedByVerification(..) else {
        fail(
          "expected BlockedByVerification on apply, got \{@debug.to_string(apply_oos)}",
        )
      }

      // Scenario D: Failed Rego syntax verification blocks apply cleanly.
      let bad_rego = Json::object({
        "path": Json::string("rules/check.rego"),
        "summary": Json::string("Broken rego syntax"),
        "content": Json::string("package okf\nthis is not valid rego {{{\n"),
      }).stringify()
      ignore(
        write_planted_agent_script(
          bin_dir,
          "claude",
          fake_claude_proposal_script(bad_rego),
        ),
      )
      let s_bad = running.call(@app.start_agent_session, {
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Write broken rego",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-rego-rule"),
        target: Some(
          RulePackTarget(workspace_id=ws_dir, pack_path="rules/check.rego"),
        ),
        client_request_id: None,
      })
      let detail_bad = wait_for_authoring_turn(running, s_bad.session_id)
      let prop_bad = detail_bad.turns[0].proposals[0]
      guard prop_bad.admission is BlockedByVerification(..) else {
        fail("expected BlockedByVerification on broken Rego")
      }
      let apply_bad = running.call(@app.apply_agent_proposal, {
        session_id: s_bad.session_id,
        turn_id: s_bad.turn_id,
        proposal_id: prop_bad.proposal_id,
        expected_fingerprint: prop_bad.base_fingerprint,
      })
      guard apply_bad is BlockedByVerification(..) else {
        fail(
          "expected BlockedByVerification on apply, got \{@debug.to_string(apply_bad)}",
        )
      }
      assert_eq(
        @fs.read_file("\{ws_dir}/rules/check.rego").text(),
        "package okf\n",
      )

      // Scenario E: Parent symlink swap AFTER verification and BEFORE apply -> OutOfScope!
      @fs.mkdir("\{ws_dir}/swap_dir", recursive=true, allow_exist=true)
      @fs.write_file(
        "\{ws_dir}/swap_dir/doc.md",
        @utf8.encode("# Before\n"),
        create_mode=CreateOrTruncate,
      )
      let swap_prop = Json::object({
        "path": Json::string("swap_dir/doc.md"),
        "summary": Json::string("Safe edit"),
        "content": Json::string("# After\n"),
      }).stringify()
      ignore(
        write_planted_agent_script(
          bin_dir,
          "claude",
          fake_claude_proposal_script(swap_prop),
        ),
      )
      let s_swap = running.call(@app.start_agent_session, {
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Edit swap_dir/doc.md",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(DocumentPath(workspace_id=ws_dir, path="swap_dir/doc.md")),
        client_request_id: None,
      })
      let detail_swap = wait_for_authoring_turn(running, s_swap.session_id)
      let prop_swap = detail_swap.turns[0].proposals[0]
      assert_eq(prop_swap.admission, Eligible)
      // Swap `swap_dir` to a symlink pointing outside the workspace!
      let _ = @process.run("rm", ["-rf", "\{ws_dir}/swap_dir"])
      let _ = @process.run("ln", ["-s", outside_dir, "\{ws_dir}/swap_dir"])
      let apply_swap = running.call(@app.apply_agent_proposal, {
        session_id: s_swap.session_id,
        turn_id: s_swap.turn_id,
        proposal_id: prop_swap.proposal_id,
        expected_fingerprint: prop_swap.base_fingerprint,
      })
      guard apply_swap is OutOfScope(..) else {
        fail(
          "expected OutOfScope on parent symlink swap, got \{@debug.to_string(apply_swap)}",
        )
      }
      assert_false(@fs.exists("\{outside_dir}/doc.md"))
    })
  })
}

///|
async test "synchronized two-instance apply contention and mid-apply crash recovery commit at most one ProposalApplied" {
  // Planted `/bin/sh` scripts are POSIX-only; Windows uses native fixtures.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    @fs.mkdir("\{ws_dir}/docs", recursive=true, allow_exist=true)
    @fs.write_file(
      "\{ws_dir}/docs/guide.md",
      @utf8.encode("# Guide v1\n"),
      create_mode=CreateOrTruncate,
    )
    let prop_json = Json::object({
      "path": Json::string("docs/guide.md"),
      "summary": Json::string("Update guide to v2"),
      "content": Json::string("# Guide v2\n"),
    }).stringify()
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_proposal_script(prop_json),
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let fail_once : Ref[Bool] = Ref(true)
    let crash_hook : (String) -> Unit raise Refusal = _path => {
      if fail_once.val {
        fail_once.val = false
        raise Refusal(
          "Simulated crash between atomic rename and ProposalApplied",
        )
      }
    }
    let place_crash = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
        after_proposal_rename_hook: Some(crash_hook),
      },
    }
    // Part 1: Fault injection right between atomic rename and `ProposalApplied` append.
    let crashed_session_id : Ref[String] = Ref("")
    let crashed_turn_id : Ref[String] = Ref("")
    let crashed_prop_id : Ref[String] = Ref("")
    place_crash.serve(place_crash.options(), (running, _) => {
      let started = running.call(@app.start_agent_session, {
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Upgrade guide",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(DocumentPath(workspace_id=ws_dir, path="docs/guide.md")),
        client_request_id: None,
      })
      let detail = wait_for_authoring_turn(running, started.session_id)
      let prop = detail.turns[0].proposals[0]
      assert_eq(prop.admission, Eligible)
      crashed_session_id.val = started.session_id
      crashed_turn_id.val = started.turn_id
      crashed_prop_id.val = prop.proposal_id
      // First apply crashes right after atomic rename!
      let mut saw_crash = false
      try
        ignore(
          running.call(@app.apply_agent_proposal, {
            session_id: started.session_id,
            turn_id: started.turn_id,
            proposal_id: prop.proposal_id,
            expected_fingerprint: prop.base_fingerprint,
          }),
        )
      catch {
        Refused(msg) => saw_crash = msg.contains("Simulated crash")
        other => fail("unexpected error: \{@debug.to_string(other)}")
      } noraise {
        _ => fail("expected simulated crash error")
      }
      assert_true(saw_crash)
      // Verify file already has v2 on disk while stream is in Applying state.
      assert_eq(@fs.read_file("\{ws_dir}/docs/guide.md").text(), "# Guide v2\n")
      let mid = running.call(@app.read_agent_session, {
        session_id: started.session_id,
        after_sequence: None,
      })
      assert_eq(mid.turns[0].proposals[0].admission, Applying)

      // Retry after crash recovers idempotently and commits ProposalApplied once.
      let recovered = running.call(@app.apply_agent_proposal, {
        session_id: started.session_id,
        turn_id: started.turn_id,
        proposal_id: prop.proposal_id,
        expected_fingerprint: prop.base_fingerprint,
      })
      guard recovered is Applied(target_path~, ..) else {
        fail(
          "expected Applied on crash recovery, got \{@debug.to_string(recovered)}",
        )
      }
      assert_eq(target_path, "docs/guide.md")
      let after_rec = running.call(@app.read_agent_session, {
        session_id: started.session_id,
        after_sequence: Some(0L),
      })
      assert_eq(after_rec.turns[0].proposals[0].admission, Applied)
      let applied_event_count = after_rec.events
        .iter()
        .filter(e => e.payload is ProposalApplied(..))
        .count()
      assert_eq(applied_event_count, 1)
    })

    // Part 2: Synchronized two-instance apply contention under workspace lockfile.
    @fs.write_file(
      "\{ws_dir}/docs/guide.md",
      @utf8.encode("# Guide v1\n"),
      create_mode=CreateOrTruncate,
    )
    let place_dual = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
        after_proposal_rename_hook: None,
      },
    }
    let stable_name = @app.InstanceName("stable")
    let dev_name = @app.InstanceName::dev()
    let base = place_dual.options().folder.base()
    let stable_opts : ServeOptions = {
      folder: base.instance(stable_name),
      port: Free,
      version: @contracts.Version::Version("1.2.3"),
    }
    let dev_opts : ServeOptions = {
      folder: base.instance(dev_name),
      port: Free,
      version: @contracts.Version::Version("1.2.3"),
    }
    place_dual.serve(stable_opts, (stable_srv, _) => {
      place_dual.serve(dev_opts, (dev_srv, _) => {
        let started = stable_srv.call(@app.start_agent_session, {
          provider_id: Some("claude"),
          workspace_id: ws_dir,
          prompt: "Contended guide update",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("author-document"),
          target: Some(DocumentPath(workspace_id=ws_dir, path="docs/guide.md")),
          client_request_id: None,
        })
        let detail = wait_for_authoring_turn(stable_srv, started.session_id)
        let prop = detail.turns[0].proposals[0]
        assert_eq(prop.admission, Eligible)

        let res_a : Ref[@app.ApplyAgentProposalReply?] = Ref(None)
        let res_b : Ref[@app.ApplyAgentProposalReply?] = Ref(None)
        @async.with_task_group(tg => {
          tg.spawn_bg(() => {
            res_a.val = Some(
              stable_srv.call(@app.apply_agent_proposal, {
                session_id: started.session_id,
                turn_id: started.turn_id,
                proposal_id: prop.proposal_id,
                expected_fingerprint: prop.base_fingerprint,
              }),
            )
          })
          tg.spawn_bg(() => {
            res_b.val = Some(
              dev_srv.call(@app.apply_agent_proposal, {
                session_id: started.session_id,
                turn_id: started.turn_id,
                proposal_id: prop.proposal_id,
                expected_fingerprint: prop.base_fingerprint,
              }),
            )
          })
        })
        guard (res_a.val, res_b.val) is (Some(ra), Some(rb)) else {
          fail("both concurrent instance applies must complete")
        }
        let applied_count = (if ra is Applied(..) { 1 } else { 0 }) +
          (if rb is Applied(..) { 1 } else { 0 })
        let already_count = (if ra is AlreadyApplied(..) { 1 } else { 0 }) +
          (if rb is AlreadyApplied(..) { 1 } else { 0 })
        assert_eq(applied_count, 1)
        assert_eq(already_count, 1)
        assert_eq(
          @fs.read_file("\{ws_dir}/docs/guide.md").text(),
          "# Guide v2\n",
        )
      })
    })
  })
}

///|
async test "WorkspaceWrite and IsolatedWorktree manifest diffs isolate turn changes from untouched dirty files" {
  // Planted `/bin/sh` scripts are POSIX-only; Windows uses native fixtures.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let user_cfg = "\{place.folder}/user-config"
    @fs.mkdir(user_cfg, recursive=true, allow_exist=true)
    @fs.write_file(
      "\{user_cfg}/mission-control.toml",
      @utf8.encode("[agents]\nmax_mutation_policy = \"workspace-write\"\n"),
      create_mode=CreateOrTruncate,
    )
    let ws_dir = place.make("workspace")
    let wt_dir = place.make("isolated-wt")
    // Pre-existing dirty file in workspace (and mirrored in isolated worktree).
    @fs.write_file(
      "\{ws_dir}/dirty.md",
      @utf8.encode("pre-existing dirty content\n"),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{wt_dir}/dirty.md",
      @utf8.encode("pre-existing dirty content\n"),
      create_mode=CreateOrTruncate,
    )

    // 1. WorkspaceWrite turn creates untracked `agent_created.md` without touching `dirty.md`.
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_proposal_script(
          "null",
          write_file_rel=Some("agent_created.md"),
          write_file_content="created in workspace\n",
        ),
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_cfg, test_platform())),
          env_vars,
        },
      },
    }
    place.serve(place.options(), (running, _) => {
      let s_ws = running.call(@app.start_agent_session, {
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Create a new note in workspace",
        mutation_policy: Some(WorkspaceWrite),
        model: None,
        action: Some("general"),
        target: Some(WorkspaceTarget(workspace_id=ws_dir)),
        client_request_id: None,
      })
      let d_ws = wait_for_authoring_turn(running, s_ws.session_id)
      guard d_ws.turns[0].verification is Some(v_ws) else {
        fail("expected manifest verification report for WorkspaceWrite")
      }
      assert_true(
        v_ws.checks
        .iter()
        .any(c => c.message.contains("observed workspace changes")),
      )
      assert_true(
        v_ws.checks.iter().any(c => c.path == Some("agent_created.md")),
      )
      // Untouched pre-existing dirty file MUST NOT appear in changed_file checks!
      assert_false(v_ws.checks.iter().any(c => c.path == Some("dirty.md")))

      // 2. IsolatedWorktree turn via codex creates `wt_new.md` inside `wt_dir`.
      @fs.remove("\{ws_dir}/agent_created.md", allow_missing=true)
      let codex_wt_script = "#!/bin/sh\n" +
        "if [ \"$1\" = \"--version\" ]; then echo 'codex-cli 0.174.0'; exit 0; fi\n" +
        "if [ \"$1\" = \"exec\" ] && [ \"$2\" = \"--help\" ]; then echo 'exec -s -C --ignore-rules --json --worktree resume'; exit 0; fi\n" +
        "printf '%s' 'created in worktree\n' > \"\{wt_dir}/wt_new.md\"\n" +
        "echo '{\"type\":\"thread.started\",\"thread_id\":\"th-wt-1\",\"worktree_path\":\"\{wt_dir}\"}'\n" +
        "echo '{\"type\":\"item.completed\",\"item\":{\"id\":\"m1\",\"type\":\"agent_message\",\"text\":\"created wt_new.md\"}}'\n" +
        "echo '{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":40,\"output_tokens\":10}}'\n"
      ignore(write_planted_agent_script(bin_dir, "codex", codex_wt_script))
      let s_wt = running.call(@app.start_agent_session, {
        provider_id: Some("codex"),
        workspace_id: ws_dir,
        prompt: "Create a new note in isolated worktree",
        mutation_policy: Some(IsolatedWorktree),
        model: None,
        action: Some("general"),
        target: Some(WorkspaceTarget(workspace_id=ws_dir)),
        client_request_id: None,
      })
      let d_wt = wait_for_authoring_turn(running, s_wt.session_id)
      guard d_wt.turns[0].verification is Some(v_wt) else {
        fail("expected manifest verification report for IsolatedWorktree")
      }
      assert_true(
        v_wt.checks
        .iter()
        .any(c => c.message.contains("isolated worktree changes")),
      )
      assert_true(v_wt.checks.iter().any(c => c.path == Some("wt_new.md")))
      assert_false(v_wt.checks.iter().any(c => c.path == Some("dirty.md")))
    })
  })
}
