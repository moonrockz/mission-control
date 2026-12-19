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
  // Planted `/bin/sh` provider scripts and POSIX symlinks require a POSIX host.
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
      // Action registry returns all 8 built-in actions with ReadOnly defaults.
      let actions = running.call(@app.list_agent_actions, {
        workspace_id: Some(ws_dir),
      })
      assert_eq(actions.length(), 8)
      assert_true(actions.iter().any(a => a.id == "general"))
      assert_true(actions.iter().any(a => a.id == "author-document"))
      assert_true(actions.iter().any(a => a.id == "author-data-dictionary"))
      assert_true(actions.iter().any(a => a.id == "author-rego-rule"))
      assert_true(actions.iter().any(a => a.id == "resolve-findings"))
      assert_true(actions.iter().any(a => a.id == "assist-form"))
      assert_true(actions.iter().any(a => a.id == "link-work"))
      assert_true(actions.iter().any(a => a.id == "repair-records"))
      for a in actions {
        assert_eq(a.default_mutation_policy, ReadOnly)
      }

      // Escaping file symlink refused BEFORE launching provider.
      let mut escaped_refused = false
      try
        ignore(
          running.call(@app.start_agent_session, {
            view_context: None,
            provider_id: Some("claude"),
            workspace_id: ws_dir,
            prompt: "Edit escaped symlink",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("author-document"),
            target: Some(
              DocumentPath(workspace_id=ws_dir, path="docs/escape.md"),
            ),
            effort: None,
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
            view_context: None,
            provider_id: Some("claude"),
            workspace_id: ws_dir,
            prompt: "Edit under symlinked parent",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("author-document"),
            target: Some(
              DocumentPath(workspace_id=ws_dir, path="linked_dir/secret.md"),
            ),
            effort: None,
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
            view_context: None,
            provider_id: Some("claude"),
            workspace_id: ws_dir,
            prompt: "Edit non-UTF-8 file",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("author-document"),
            target: Some(
              DocumentPath(workspace_id=ws_dir, path="docs/binary.md"),
            ),
            effort: None,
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
  // Planted `/bin/sh` provider scripts and POSIX symlink swaps require a POSIX host.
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
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Fix EARS requirement",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(
          DocumentPath(workspace_id=ws_dir, path="openspec/specs/auth/spec.md"),
        ),
        effort: None,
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
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Fix EARS requirement cleanly",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(
          DocumentPath(workspace_id=ws_dir, path="openspec/specs/auth/spec.md"),
        ),
        effort: None,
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
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Try editing outside rule pack",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-rego-rule"),
        target: Some(
          RulePackTarget(workspace_id=ws_dir, pack_path="rules/check.rego"),
        ),
        effort: None,
        client_request_id: None,
      })
      let detail_oos = wait_for_authoring_turn(running, s_oos.session_id)
      let prop_oos = detail_oos.turns[0].proposals[0]
      guard prop_oos.admission is BlockedByVerification(..) else {
        fail("expected BlockedByVerification for out-of-scope proposal")
      }
      let apply_oos = running.call(@app.apply_agent_proposal, {
        session_id: s_oos.session_id,
        turn_id: s_oos.turn_id,
        proposal_id: prop_oos.proposal_id,
        expected_fingerprint: prop_oos.base_fingerprint,
      })
      guard apply_oos is OutOfScope(..) else {
        fail("expected OutOfScope on apply, got \{@debug.to_string(apply_oos)}")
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
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Write broken rego",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-rego-rule"),
        target: Some(
          RulePackTarget(workspace_id=ws_dir, pack_path="rules/check.rego"),
        ),
        effort: None,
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
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Edit swap_dir/doc.md",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(DocumentPath(workspace_id=ws_dir, path="swap_dir/doc.md")),
        effort: None,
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
  // Planted `/bin/sh` provider scripts require a POSIX host.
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
        after_proposal_staged_hook: None,
        after_proposal_rename_hook: Some(crash_hook),
        tool_tokens: ToolTokens::empty(),
      },
    }
    // Part 1: Fault injection right between atomic rename and `ProposalApplied` append.
    let crashed_session_id : Ref[String] = Ref("")
    let crashed_turn_id : Ref[String] = Ref("")
    let crashed_prop_id : Ref[String] = Ref("")
    place_crash.serve(place_crash.options(), (running, _) => {
      let started = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Upgrade guide",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(DocumentPath(workspace_id=ws_dir, path="docs/guide.md")),
        effort: None,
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
      // Verify file already has v2 on disk; inspecting via read_agent_session
      // automatically reconciles Applying -> Applied with exactly one ProposalApplied!
      assert_eq(@fs.read_file("\{ws_dir}/docs/guide.md").text(), "# Guide v2\n")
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

      // Subsequent retry returns AlreadyApplied idempotently.
      let retry_after = running.call(@app.apply_agent_proposal, {
        session_id: started.session_id,
        turn_id: started.turn_id,
        proposal_id: prop.proposal_id,
        expected_fingerprint: prop.base_fingerprint,
      })
      guard retry_after is AlreadyApplied(..) else {
        fail(
          "expected AlreadyApplied after auto-recovery, got \{@debug.to_string(retry_after)}",
        )
      }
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
        after_proposal_staged_hook: None,
        after_proposal_rename_hook: None,
        tool_tokens: ToolTokens::empty(),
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
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_dir,
          prompt: "Contended guide update",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("author-document"),
          target: Some(DocumentPath(workspace_id=ws_dir, path="docs/guide.md")),
          effort: None,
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
  // Planted `/bin/sh` provider scripts require a POSIX host.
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
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Create a new note in workspace",
        mutation_policy: Some(WorkspaceWrite),
        model: None,
        action: Some("general"),
        target: Some(WorkspaceTarget(workspace_id=ws_dir)),
        effort: None,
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
        view_context: None,
        provider_id: Some("codex"),
        workspace_id: ws_dir,
        prompt: "Create a new note in isolated worktree",
        mutation_policy: Some(IsolatedWorktree),
        model: None,
        action: Some("general"),
        target: Some(WorkspaceTarget(workspace_id=ws_dir)),
        effort: None,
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

///|
async test "exclusive staging skips planted symlink at .new-1, preserves executable mode, and real git worktree isolates dirty main checkout" {
  // Planted `/bin/sh` scripts, symlinks, and POSIX chmod bits require a POSIX host.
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
    let ws_dir = place.make("git-ws")
    let outside_dir = place.make("outside")
    @fs.write_file(
      "\{outside_dir}/pwned.txt",
      @utf8.encode("UNTOUCHED"),
      create_mode=CreateOrTruncate,
    )
    @fs.mkdir("\{ws_dir}/docs", recursive=true, allow_exist=true)
    @fs.write_file(
      "\{ws_dir}/docs/script.md",
      @utf8.encode("# Script v1\n"),
      create_mode=CreateOrTruncate,
      permission=0o755,
    )
    // Plant a malicious symlink right at the first sibling staging name `.new-1`!
    let _ = @process.run("ln", [
      "-s",
      "\{outside_dir}/pwned.txt",
      "\{ws_dir}/docs/script.md.new-1",
    ])
    // Initialize a real Git repo with one commit, one dirty file in main checkout,
    // and one real `git worktree add` checkout!
    let git_env : Map[String, String] = Map([
      ("GIT_AUTHOR_NAME", "Test"),
      ("GIT_AUTHOR_EMAIL", "test@example.com"),
      ("GIT_COMMITTER_NAME", "Test"),
      ("GIT_COMMITTER_EMAIL", "test@example.com"),
      ("GIT_CONFIG_NOSYSTEM", "1"),
      ("GIT_CONFIG_GLOBAL", "/dev/null"),
    ])
    ignore(
      @process.collect_output(
        "git",
        ["-C", ws_dir, "init", "-b", "main"],
        extra_env=git_env,
        inherit_env=true,
      ),
    )
    ignore(
      @process.collect_output(
        "git",
        ["-C", ws_dir, "add", "docs/script.md"],
        extra_env=git_env,
        inherit_env=true,
      ),
    )
    ignore(
      @process.collect_output(
        "git",
        ["-C", ws_dir, "commit", "-m", "initial"],
        extra_env=git_env,
        inherit_env=true,
      ),
    )
    let real_wt = "\{place.folder}/real-git-wt"
    ignore(
      @process.collect_output(
        "git",
        ["-C", ws_dir, "worktree", "add", "-b", "agent-wt", real_wt],
        extra_env=git_env,
        inherit_env=true,
      ),
    )
    // Main checkout now has a pre-existing dirty/untracked file NOT present in `real_wt`!
    @fs.write_file(
      "\{ws_dir}/main-only-dirty.md",
      @utf8.encode("dirty in main checkout only\n"),
      create_mode=CreateOrTruncate,
    )

    let prop_json = Json::object({
      "path": Json::string("docs/script.md"),
      "summary": Json::string("Update script v2"),
      "content": Json::string("# Script v2\n"),
    }).stringify()
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_proposal_script(prop_json),
      ),
    )
    let codex_wt_script = "#!/bin/sh\n" +
      "if [ \"$1\" = \"--version\" ]; then echo 'codex-cli 0.174.0'; exit 0; fi\n" +
      "if [ \"$1\" = \"exec\" ] && [ \"$2\" = \"--help\" ]; then echo 'exec -s -C --ignore-rules --json --worktree resume'; exit 0; fi\n" +
      "printf '%s' 'new file in real git worktree\n' > \"\{real_wt}/wt-only.md\"\n" +
      "echo '{\"type\":\"thread.started\",\"thread_id\":\"th-real-wt\",\"worktree_path\":\"\{real_wt}\"}'\n" +
      "echo '{\"type\":\"item.completed\",\"item\":{\"id\":\"m1\",\"type\":\"agent_message\",\"text\":\"done\"}}'\n" +
      "echo '{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":10,\"output_tokens\":5}}'\n"
    ignore(write_planted_agent_script(bin_dir, "codex", codex_wt_script))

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
      // 1. Exclusive staging skips `.new-1` symlink, never writes outside root, preserves +x!
      let s1 = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Update script.md",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(DocumentPath(workspace_id=ws_dir, path="docs/script.md")),
        effort: None,
        client_request_id: None,
      })
      let d1 = wait_for_authoring_turn(running, s1.session_id)
      let p1 = d1.turns[0].proposals[0]
      assert_eq(p1.admission, Eligible)
      let applied = running.call(@app.apply_agent_proposal, {
        session_id: s1.session_id,
        turn_id: s1.turn_id,
        proposal_id: p1.proposal_id,
        expected_fingerprint: p1.base_fingerprint,
      })
      guard applied is Applied(..) else {
        fail("expected Applied, got \{@debug.to_string(applied)}")
      }
      assert_eq(@fs.read_file("\{outside_dir}/pwned.txt").text(), "UNTOUCHED")
      assert_eq(
        @fs.read_file("\{ws_dir}/docs/script.md").text(),
        "# Script v2\n",
      )
      assert_true(@fs.can_execute("\{ws_dir}/docs/script.md"))

      // 2. Real git worktree isolates turn changes without marking `main-only-dirty.md` as deleted!
      let s2 = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("codex"),
        workspace_id: ws_dir,
        prompt: "Add file in real git worktree",
        mutation_policy: Some(IsolatedWorktree),
        model: None,
        action: Some("general"),
        target: Some(WorkspaceTarget(workspace_id=ws_dir)),
        effort: None,
        client_request_id: None,
      })
      let d2 = wait_for_authoring_turn(running, s2.session_id)
      guard d2.turns[0].verification is Some(v2) else {
        fail("expected manifest diff report for real git worktree")
      }
      assert_true(v2.checks.iter().any(c => c.path == Some("wt-only.md")))
      assert_false(
        v2.checks.iter().any(c => c.path == Some("main-only-dirty.md")),
      )
    })
  })
}

///|
async test "YAML rule pack failing fixture is blocked via shared loader and ResolveFindings enforces FindingRef fingerprint" {
  // Planted `/bin/sh` provider scripts require a POSIX host.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    @fs.mkdir("\{ws_dir}/openspec/specs/auth", recursive=true, allow_exist=true)
    @fs.mkdir("\{ws_dir}/rules/fixtures/bad", recursive=true, allow_exist=true)
    let spec_text =
      #|# Auth Spec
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
    @fs.write_file(
      "\{ws_dir}/openspec/specs/auth/spec.md",
      @utf8.encode(spec_text),
      create_mode=CreateOrTruncate,
    )
    // YAML rule pack whose test fixture intentionally fails!
    @fs.write_file(
      "\{ws_dir}/rules/fixtures/bad/index.md",
      @utf8.encode("---\ntitle: Bad Fixture\n---\n\n# Bad Fixture\n"),
      create_mode=CreateOrTruncate,
    )
    let pack_yaml =
      #|id: team-pack
      #|version: "0.1.0"
      #|rules:
      #|  - name: require-owner
      #|    severity: error
      #|    check:
      #|      type: field-present
      #|      field: owner
      #|tests:
      #|  - name: bad-fixture-expects-zero-errors
      #|    fixture: fixtures/bad
      #|    expect:
      #|      errors: 0
      #|
    @fs.write_file(
      "\{ws_dir}/rules/team.yaml",
      @utf8.encode(pack_yaml),
      create_mode=CreateOrTruncate,
    )
    let prop_pack = Json::object({
      "path": Json::string("rules/team.yaml"),
      "summary": Json::string("Keep failing fixture pack"),
      "content": Json::string(pack_yaml),
    }).stringify()
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_proposal_script(prop_pack),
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
      // 1. YAML pack with failing fixture MUST fail verification via shared loader!
      let s_pack = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Check YAML rule pack",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-rego-rule"),
        target: Some(
          RulePackTarget(workspace_id=ws_dir, pack_path="rules/team.yaml"),
        ),
        effort: None,
        client_request_id: None,
      })
      let d_pack = wait_for_authoring_turn(running, s_pack.session_id)
      let p_pack = d_pack.turns[0].proposals[0]
      guard p_pack.admission is BlockedByVerification(..) else {
        fail(
          "expected BlockedByVerification for failing YAML pack fixture, got \{@debug.to_string(p_pack.admission)}",
        )
      }

      // 2. ResolveFindings refuses a stale FindingRef document_fingerprint BEFORE launch!
      let mut stale_refused = false
      try
        ignore(
          running.call(@app.start_agent_session, {
            view_context: None,
            provider_id: Some("claude"),
            workspace_id: ws_dir,
            prompt: "Resolve stale finding",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("resolve-findings"),
            target: Some(
              FindingRef(
                workspace_id=ws_dir,
                document_path="openspec/specs/auth/spec.md",
                document_fingerprint="fnv1a64:0000000000000000:1",
                rule_id="openspec-requirement-no-shall",
                part_id_or_ordinal="Requirement: Session Login",
                occurrence_index=0,
              ),
            ),
            effort: None,
            client_request_id: None,
          }),
        )
      catch {
        Refused(msg) => stale_refused = msg.contains("Stale FindingRef")
        other => fail("unexpected error: \{@debug.to_string(other)}")
      } noraise {
        _ => fail("expected Refused on stale FindingRef fingerprint")
      }
      assert_true(stale_refused)
    })
  })
}

///|
async test "apply_agent_proposal rechecks target fingerprint after staging and preserves external edits" {
  if @async.platform is Windows {
    return
  }
  with_place(async fn(place) {
    let ws_dir = "\{place.folder}/ws_staged_race"
    let bin_dir = "\{place.folder}/bin_staged_race"
    @fs.mkdir(
      "\{ws_dir}/docs",
      permission=0o755,
      recursive=true,
      allow_exist=true,
    )
    @fs.mkdir(bin_dir, permission=0o755, recursive=true, allow_exist=true)
    let guide_path = "\{ws_dir}/docs/guide.md"
    @fs.write_file(
      guide_path,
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
    let external_content = "# External edit during staging\n"
    let staged_hook : async (String) -> Unit raise Refusal = async fn(
      _rel,
    ) raise Refusal {
      @fs.write_file(
        guide_path,
        @utf8.encode(external_content),
        create_mode=CreateOrTruncate,
      ) catch {
        err => raise Refusal("hook write failed: \{reason_of(err)}")
      }
    }
    let place_race = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
        after_proposal_staged_hook: Some(staged_hook),
        after_proposal_rename_hook: None,
        tool_tokens: ToolTokens::empty(),
      },
    }
    place_race.serve(place_race.options(), (running, _) => {
      let started = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Upgrade guide",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-document"),
        target: Some(DocumentPath(workspace_id=ws_dir, path="docs/guide.md")),
        effort: None,
        client_request_id: None,
      })
      let detail = wait_for_authoring_turn(running, started.session_id)
      let prop = detail.turns[0].proposals[0]
      assert_eq(prop.admission, Eligible)
      let apply_reply = running.call(@app.apply_agent_proposal, {
        session_id: started.session_id,
        turn_id: started.turn_id,
        proposal_id: prop.proposal_id,
        expected_fingerprint: prop.base_fingerprint,
      })
      guard apply_reply is StaleConflict(target_path~, ..) else {
        fail(
          "expected StaleConflict when target changed during staging, got \{@debug.to_string(apply_reply)}",
        )
      }
      assert_eq(target_path, "docs/guide.md")
      // External edit is preserved intact on disk.
      assert_eq(@fs.read_file(guide_path).text(), external_content)
      // Staged sibling temp file was cleaned up (no leftover `.new-*` files).
      let entries = @fs.readdir("\{ws_dir}/docs")
      assert_eq(entries.length(), 1)
      assert_eq(entries[0], "guide.md")
    })
  })
}

///|
async test "author-data-dictionary refuses non-local and mounted graph identities instead of retargeting local.ttl" {
  if @async.platform is Windows {
    return
  }
  with_place(async fn(place) {
    let ws_dir = "\{place.folder}/ws_dict_guard"
    let bin_dir = "\{place.folder}/bin_dict_guard"
    @fs.mkdir(
      "\{ws_dir}/.mission-control/dictionary",
      permission=0o755,
      recursive=true,
    )
    @fs.mkdir(bin_dir, permission=0o755, recursive=true, allow_exist=true)
    let local_ttl_path = "\{ws_dir}/.mission-control/dictionary/local.ttl"
    let original_ttl = "@prefix skos: <http://www.w3.org/2004/02/skos/core#> .\n"
    @fs.write_file(
      local_ttl_path,
      @utf8.encode(original_ttl),
      create_mode=CreateOrTruncate,
    )
    let prop_json = Json::object({
      "path": Json::string(".mission-control/dictionary/local.ttl"),
      "summary": Json::string("Add concept"),
      "content": Json::string(
        "@prefix skos: <http://www.w3.org/2004/02/skos/core#> .\n<urn:test:term> a skos:Concept ; skos:prefLabel \"Term\"@en .\n",
      ),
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
    let place_env = {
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
    place_env.serve(place_env.options(), (running, _) => {
      // Mounted / bundle / unknown URNs MUST be refused instead of silently retargeting local.ttl.
      for
        bad_graph in [
          "urn:mc:dict:mount:shared", "urn:mc:bundle:team", "urn:example:external",
        ] {
        let mut refused = false
        try
          ignore(
            running.call(@app.start_agent_session, {
              view_context: None,
              provider_id: Some("claude"),
              workspace_id: ws_dir,
              prompt: "Add term",
              mutation_policy: Some(ReadOnly),
              model: None,
              action: Some("author-data-dictionary"),
              target: Some(
                DictionaryTarget(workspace_id=ws_dir, graph_id=Some(bad_graph)),
              ),
              effort: None,
              client_request_id: None,
            }),
          )
        catch {
          Refused(_) => refused = true
          other => fail("unexpected error: \{@debug.to_string(other)}")
        } noraise {
          _ =>
            fail("expected Refused for non-local dictionary graph \{bad_graph}")
        }
        assert_true(refused)
      }
      assert_eq(@fs.read_file(local_ttl_path).text(), original_ttl)
      // Explicit `urn:mc:dict:local` still targets local.ttl cleanly.
      let ok_started = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Add term to local dictionary",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("author-data-dictionary"),
        target: Some(
          DictionaryTarget(
            workspace_id=ws_dir,
            graph_id=Some("urn:mc:dict:local"),
          ),
        ),
        effort: None,
        client_request_id: None,
      })
      let ok_detail = wait_for_authoring_turn(running, ok_started.session_id)
      assert_eq(ok_detail.turns[0].proposals[0].admission, Eligible)
    })
  })
}

///|
async test "workspace-write turn writing invalid UTF-8 fails domain verification" {
  if @async.platform is Windows {
    return
  }
  with_place(async fn(place) {
    let ws_dir = "\{place.folder}/ws_bad_utf8"
    let bin_dir = "\{place.folder}/bin_bad_utf8"
    @fs.mkdir(
      "\{ws_dir}/openspec/specs/auth",
      permission=0o755,
      recursive=true,
      allow_exist=true,
    )
    @fs.mkdir(bin_dir, permission=0o755, recursive=true, allow_exist=true)
    @fs.write_file(
      "\{ws_dir}/openspec/specs/auth/spec.md",
      @utf8.encode("# Auth Spec\n"),
      create_mode=CreateOrTruncate,
    )
    // Provider modifies the spec with invalid UTF-8 bytes under WorkspaceWrite.
    let script =
      #|#!/bin/sh
      #|if [ "$1" = "--version" ]; then
      #|  echo "claude 2.1.339-test"
      #|  exit 0
      #|fi
      #|if [ "$1" = "--help" ]; then
      #|  echo "Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --worktree --permission-mode"
      #|  exit 0
      #|fi
      #|echo '{"type":"system","subtype":"init","session_id":"ext-utf8-1","cwd":"'"$(pwd)"'"}'
      #|printf '\377\376\200' > openspec/specs/auth/spec.md
      #|echo '{"type":"result","subtype":"success","is_error":false,"session_id":"ext-utf8-1","result":"Wrote spec","usage":{"input_tokens":10,"output_tokens":5}}'
      #|
    ignore(write_planted_agent_script(bin_dir, "claude", script))
    let user_cfg = "\{place.folder}/user-config-utf8"
    @fs.mkdir(user_cfg, recursive=true, allow_exist=true)
    @fs.write_file(
      "\{user_cfg}/mission-control.toml",
      @utf8.encode("[agents]\nmax_mutation_policy = \"workspace-write\"\n"),
      create_mode=CreateOrTruncate,
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place_env = {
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
    place_env.serve(place_env.options(), (running, _) => {
      let started = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Edit auth spec",
        mutation_policy: Some(WorkspaceWrite),
        model: None,
        action: Some("author-document"),
        target: Some(
          DocumentPath(workspace_id=ws_dir, path="openspec/specs/auth/spec.md"),
        ),
        effort: None,
        client_request_id: None,
      })
      let detail = wait_for_authoring_turn(running, started.session_id)
      guard detail.turns[0].verification is Some(report) else {
        fail("expected verification report for WorkspaceWrite turn")
      }
      assert_eq(report.status, Failed)
      let has_utf8_failure = report.checks
        .iter()
        .any(c => {
          c.id == "workspace.file_utf8" &&
          c.status == Failed &&
          c.path == Some("openspec/specs/auth/spec.md")
        })
      assert_true(has_utf8_failure)
    })
  })
}

///|
async test "resolve-findings follow-up rebase turn refreshes stale FindingRef and applies cleanly" {
  if @async.platform is Windows {
    return
  }
  with_place(async fn(place) {
    let ws_dir = "\{place.folder}/ws_rebase_finding"
    let bin_dir = "\{place.folder}/bin_rebase_finding"
    @fs.mkdir(
      "\{ws_dir}/openspec/specs/auth",
      permission=0o755,
      recursive=true,
      allow_exist=true,
    )
    @fs.mkdir(bin_dir, permission=0o755, recursive=true, allow_exist=true)
    let spec_rel = "openspec/specs/auth/spec.md"
    let spec_path = "\{ws_dir}/\{spec_rel}"
    let v1_spec =
      #|# Auth Capability
      #|
      #|## Purpose
      #|
      #|Authenticate sessions.
      #|
      #|## Requirements
      #|
      #|### Requirement: Session Login
      #|
      #|The system logs in users.
      #|
      #|#### Scenario: Valid login
      #|
      #|- **WHEN** a user submits valid credentials
      #|- **THEN** the system issues a session token
      #|
    @fs.write_file(
      spec_path,
      @utf8.encode(v1_spec),
      create_mode=CreateOrTruncate,
    )
    let v1_fp = @core.raw_byte_fingerprint(@utf8.encode(v1_spec))
    let fixed_spec =
      #|# Auth Capability
      #|
      #|## Purpose
      #|
      #|Authenticate sessions with notes.
      #|
      #|## Requirements
      #|
      #|### Requirement: Session Login
      #|
      #|WHEN a user submits valid credentials, the system SHALL issue a session token.
      #|
      #|#### Scenario: Valid login
      #|
      #|- **WHEN** a user submits valid credentials
      #|- **THEN** the system issues a session token
      #|
    let prop_json = Json::object({
      "path": Json::string(spec_rel),
      "summary": Json::string("Rewrite requirement in EARS form"),
      "content": Json::string(fixed_spec),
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
    let place_env = {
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
    place_env.serve(place_env.options(), (running, _) => {
      let started = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Fix EARS requirement",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("resolve-findings"),
        target: Some(
          FindingRef(
            workspace_id=ws_dir,
            document_path=spec_rel,
            document_fingerprint=v1_fp,
            rule_id="openspec-requirement-no-shall",
            part_id_or_ordinal="Requirement: Session Login",
            occurrence_index=0,
          ),
        ),
        effort: None,
        client_request_id: None,
      })
      let detail1 = wait_for_authoring_turn(running, started.session_id)
      let prop1 = detail1.turns[0].proposals[0]
      assert_eq(prop1.admission, Eligible)
      // External editor modifies the file on disk before apply.
      let v2_external =
        #|# Auth Capability
        #|
        #|## Purpose
        #|
        #|Authenticate sessions with notes.
        #|
        #|## Requirements
        #|
        #|### Requirement: Session Login
        #|
        #|The system logs in users.
        #|
        #|#### Scenario: Valid login
        #|
        #|- **WHEN** a user submits valid credentials
        #|- **THEN** the system issues a session token
        #|
      @fs.write_file(
        spec_path,
        @utf8.encode(v2_external),
        create_mode=CreateOrTruncate,
      )
      // Applying turn 1 fails with StaleConflict.
      let stale = running.call(@app.apply_agent_proposal, {
        session_id: started.session_id,
        turn_id: started.turn_id,
        proposal_id: prop1.proposal_id,
        expected_fingerprint: prop1.base_fingerprint,
      })
      guard stale is StaleConflict(..) else {
        fail("expected StaleConflict, got \{@debug.to_string(stale)}")
      }
      // Follow-up rebase turn refreshes against the latest file fingerprint and succeeds!
      let turn2 = running.call(@app.send_agent_turn, {
        session_id: started.session_id,
        prompt: "Rebase the previous proposal onto the latest file content on disk.",
        model: None,
        effort: None,
        client_request_id: None,
      })
      // Wait for turn 2 to complete.
      let mut detail2 = running.call(@app.read_agent_session, {
        session_id: started.session_id,
        after_sequence: Some(0L),
      })
      for _ in 0..<200 {
        if detail2.turns.length() >= 2 &&
          detail2.turns[1].status is (Completed | Failed(..) | Cancelled) &&
          detail2.turns[1].proposals.length() > 0 &&
          !(detail2.turns[1].proposals[0].admission is PendingVerification) {
          break
        }
        @async.sleep(25)
        detail2 = running.call(@app.read_agent_session, {
          session_id: started.session_id,
          after_sequence: Some(0L),
        })
      }
      assert_eq(detail2.turns.length(), 2)
      let prop2 = detail2.turns[1].proposals[0]
      assert_eq(prop2.admission, Eligible)
      let applied = running.call(@app.apply_agent_proposal, {
        session_id: started.session_id,
        turn_id: turn2.turn_id,
        proposal_id: prop2.proposal_id,
        expected_fingerprint: prop2.base_fingerprint,
      })
      guard applied is Applied(..) else {
        fail(
          "expected Applied after rebase follow-up turn, got \{@debug.to_string(applied)}",
        )
      }
      assert_eq(@fs.read_file(spec_path).text(), fixed_spec)
    })
  })
}
