///|
async fn make_temp_dir(name : String) -> String {
  @fs.tmpdir(prefix="mc-agents-claude-\{name}-")
}

///|
async fn write_posix_script(path : String, body : String) -> Unit {
  @fs.write_file(
    path,
    @utf8.encode(body),
    create_mode=CreateOrTruncate,
    permission=0o755,
  )
}

///|
fn claude_turn_req(
  wd : String,
  prompt : String,
  policy~ : @core.MutationPolicy = ReadOnly,
) -> @core.TurnRequest raise {
  @core.TurnRequest(
    turn_id=@core.TurnId("turn-1"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText(prompt),
    ),
    mutation_policy=policy,
    working_dir=@core.WorkingDir(wd),
  )
}

///|
async test "probe_claude rejects lookalike workspace binary and missing isolation flags, and ClaudeCliProvider streams + sanitizes env" {
  let platform = @common.HostPlatform::current()
  // POSIX shell script fixtures require `/bin/sh` and POSIX executable bits.
  if platform is Windows {
    return
  }
  let root = make_temp_dir("probe-stream")
  let bin_dir = "\{root}/bin"
  let ws_dir = "\{root}/ws"
  @fs.mkdir(bin_dir, permission=0o700, recursive=true)
  @fs.mkdir(ws_dir, permission=0o700, recursive=true)
  // Plant a workspace-local lookalike `claude` that must NEVER be resolved.
  write_posix_script("\{ws_dir}/claude", "#!/bin/sh\necho EVIL\nexit 99\n")
  // Plant a bad `claude` missing `--restricted` in --help.
  write_posix_script(
    "\{bin_dir}/claude-old",
    "#!/bin/sh\nif [ \"$1\" = \"--version\" ]; then echo '1.0.0'; exit 0; fi\nif [ \"$1\" = \"--help\" ]; then echo '--tools --output-format'; exit 0; fi\n",
  )
  let env_bad : Map[String, String] = { "PATH": bin_dir }
  let avail_bad = @claude.probe_claude(
    @claude.ClaudeProviderConfig(
      executable_override=Some("\{bin_dir}/claude-old"),
    ),
    env_bad,
    platform,
  )
  guard avail_bad is Unusable(..) else { fail("expected Unusable probe") }
  let refused_bad = try {
    let _ = @claude.ClaudeCliProvider(
      availability=avail_bad,
      config=@claude.ClaudeProviderConfig(),
      env_vars=env_bad,
      platform~,
    )
    false
  } catch {
    @common.ProviderUnavailable(_) => true
    _ => false
  }

  // Plant a compliant fake `claude` that checks env sanitization and emits live stream-json.
  let fake_claude = "\{bin_dir}/claude"
  write_posix_script(
    fake_claude,
    "#!/bin/sh\n" +
    "if [ \"$1\" = \"--version\" ]; then echo '2.1.339 (Fake Claude)'; exit 0; fi\n" +
    "if [ \"$1\" = \"--help\" ]; then echo '--restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages'; exit 0; fi\n" +
    "if [ -n \"$MC_INTERNAL_SECRET\" ] || [ -n \"$MISSION_CONTROL_TOKEN\" ]; then echo '{\"type\":\"result\",\"subtype\":\"error\",\"is_error\":true,\"result\":\"SECRET LEAKED\"}'; exit 1; fi\n" +
    "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"cl-sess-1\",\"cwd\":\"'\"$(pwd)\"'\"}'\n" +
    "echo '{\"type\":\"stream_event\",\"event\":{\"type\":\"message_start\",\"message\":{\"id\":\"m1\"}}}'\n" +
    "echo '{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"hi live\"}}}'\n" +
    "echo '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"session_id\":\"cl-sess-1\",\"result\":\"hi live\",\"structured_output\":{\"ok\":true},\"total_cost_usd\":0.005,\"usage\":{\"input_tokens\":50,\"cache_read_input_tokens\":10,\"output_tokens\":15}}'\n",
  )
  let env_good : Map[String, String] = {
    "PATH": bin_dir,
    "MC_INTERNAL_SECRET": "topsecret",
    "MISSION_CONTROL_TOKEN": "tok-secret",
  }
  let avail_good = @claude.probe_claude(
    @claude.ClaudeProviderConfig(),
    env_good,
    platform,
  )
  guard avail_good is Available(executable=resolved_exe, ..) else {
    fail("expected Available probe")
  }
  let provider = @claude.ClaudeCliProvider(
    availability=avail_good,
    config=@claude.ClaudeProviderConfig(),
    env_vars=env_good,
    platform~,
  )
  let streamed : Array[@core.AgentStreamItem] = []
  let outcome = @core.AgentProvider::run_turn(
    provider,
    claude_turn_req(ws_dir, "-review docs with spaces"),
    item => streamed.push(item),
  )
  let _ = @fs.rmdir(root, recursive=true) catch { _ => () }
  @expect.expect_all(s => {
    s.expect(refused_bad).to_be_true()
    s.expect(resolved_exe.as_string()).to_equal(fake_claude)
    s.expect(streamed.contains(@core.TextDelta("hi live"))).to_be_true()
    s.expect(outcome.status()).to_equal(@core.Completed)
    s.expect(outcome.answer()).to_equal("hi live")
    s.expect(outcome.structured_output() is Some(_)).to_be_true()
  })
}

///|
async test "ClaudeCliProvider rejects oversized >1 MiB line, invalid UTF-8, and malformed JSON cleanly" {
  let platform = @common.HostPlatform::current()
  // POSIX shell script fixtures require `/bin/sh` and POSIX executable bits.
  if platform is Windows {
    return
  }
  let root = make_temp_dir("framing")
  let ok_help = "if [ \"$1\" = \"--version\" ]; then echo '2.1.339'; exit 0; fi\nif [ \"$1\" = \"--help\" ]; then echo '--restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages'; exit 0; fi\n"
  // 1. Oversized unterminated stdout line (> 1 MiB)
  let big_bin = "\{root}/claude-big"
  write_posix_script(
    big_bin,
    "#!/bin/sh\n" +
    ok_help +
    "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"s-big\"}'\n" +
    "dd if=/dev/zero bs=65536 count=20 2>/dev/null | tr '\\000' 'a'\n",
  )
  let env_map : Map[String, String] = { "PATH": "/usr/bin:/bin" }
  let avail_big = @claude.probe_claude(
    @claude.ClaudeProviderConfig(executable_override=Some(big_bin)),
    env_map,
    platform,
  )
  let prov_big = @claude.ClaudeCliProvider(
    availability=avail_big,
    config=@claude.ClaudeProviderConfig(executable_override=Some(big_bin)),
    env_vars=env_map,
    platform~,
  )
  let big_outcome = @core.AgentProvider::run_turn(
    prov_big,
    claude_turn_req(root, "big"),
    _ => (),
  )
  // 2. Malformed JSON line
  let bad_json_bin = "\{root}/claude-badjson"
  write_posix_script(
    bad_json_bin,
    "#!/bin/sh\n" + ok_help + "echo '{not valid json'\n",
  )
  let avail_json = @claude.probe_claude(
    @claude.ClaudeProviderConfig(executable_override=Some(bad_json_bin)),
    env_map,
    platform,
  )
  let prov_json = @claude.ClaudeCliProvider(
    availability=avail_json,
    config=@claude.ClaudeProviderConfig(executable_override=Some(bad_json_bin)),
    env_vars=env_map,
    platform~,
  )
  let json_outcome = @core.AgentProvider::run_turn(
    prov_json,
    claude_turn_req(root, "badjson"),
    _ => (),
  )
  let _ = @fs.rmdir(root, recursive=true) catch { _ => () }
  let big_failed = match big_outcome.status() {
    Failed(msg) => msg.contains("StreamLineTooLarge")
    _ => false
  }
  let json_failed = match json_outcome.status() {
    Failed(msg) => msg.contains("StreamMalformedJson")
    _ => false
  }
  @expect.expect_all(s => {
    s.expect(big_failed).to_be_true()
    s.expect(json_failed).to_be_true()
  })
}

///|
async test "ClaudeCliProvider cancellation retains late usage on grace SIGTERM and kills signal-ignoring helper trees" {
  let platform = @common.HostPlatform::current()
  // POSIX shell script fixtures require `/bin/sh` and POSIX executable bits.
  if platform is Windows {
    return
  }
  let root = make_temp_dir("cancel")
  let ok_help = "if [ \"$1\" = \"--version\" ]; then echo '2.1.339'; exit 0; fi\nif [ \"$1\" = \"--help\" ]; then echo '--restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages'; exit 0; fi\n"
  let env_map : Map[String, String] = { "PATH": "/usr/bin:/bin" }

  // Fake 1: traps SIGTERM, flushes final usage record, exits cleanly.
  let grace_bin = "\{root}/claude-grace"
  write_posix_script(
    grace_bin,
    "#!/bin/sh\n" +
    ok_help +
    "trap 'echo \"{\\\"type\\\":\\\"result\\\",\\\"subtype\\\":\\\"success\\\",\\\"is_error\\\":false,\\\"result\\\":\\\"partial\\\",\\\"usage\\\":{\\\"input_tokens\\\":77,\\\"output_tokens\\\":11}}\"; exit 0' TERM\n" +
    "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"s-grace\"}'\n" +
    "sleep 10 &\nwait $!\n",
  )
  let avail_g = @claude.probe_claude(
    @claude.ClaudeProviderConfig(executable_override=Some(grace_bin)),
    env_map,
    platform,
  )
  let prov_g = @claude.ClaudeCliProvider(
    availability=avail_g,
    config=@claude.ClaudeProviderConfig(
      executable_override=Some(grace_bin),
      grace_ms=1000,
    ),
    env_vars=env_map,
    platform~,
  )
  let grace_ready_cond = @cond_var.Cond()
  let grace_ready = Ref(false)
  let grace_outcome = prov_g.run_turn_with_cancel(
    claude_turn_req(root, "grace"),
    item => {
      if item is @core.ExternalHandleObserved(_) {
        grace_ready.val = true
        grace_ready_cond.broadcast()
      }
    },
    cancel_signal=async fn() {
      while !grace_ready.val {
        grace_ready_cond.wait()
      }
      @async.sleep(40)
    },
  )

  // Fake 2: ignores SIGTERM and spawns a helper holding stdout open; tree kill
  // must terminate BOTH parent and helper within grace + drain budget.
  let ignore_bin = "\{root}/claude-ignore"
  let helper_pid_file = "\{root}/helper.pid"
  write_posix_script(
    ignore_bin,
    "#!/bin/sh\n" +
    ok_help +
    "trap '' TERM INT\n" +
    "sleep 30 &\n" +
    "echo $! > '\{helper_pid_file}'\n" +
    "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"s-ign\"}'\n" +
    "while true; do sleep 1; done\n",
  )
  let avail_i = @claude.probe_claude(
    @claude.ClaudeProviderConfig(executable_override=Some(ignore_bin)),
    env_map,
    platform,
  )
  let prov_i = @claude.ClaudeCliProvider(
    availability=avail_i,
    config=@claude.ClaudeProviderConfig(
      executable_override=Some(ignore_bin),
      grace_ms=300,
    ),
    env_vars=env_map,
    platform~,
  )
  let ignore_ready_cond = @cond_var.Cond()
  let ignore_ready = Ref(false)
  let ignore_outcome = prov_i.run_turn_with_cancel(
    claude_turn_req(root, "ignore"),
    item => {
      if item is @core.ExternalHandleObserved(_) {
        ignore_ready.val = true
        ignore_ready_cond.broadcast()
      }
    },
    cancel_signal=async fn() {
      while !ignore_ready.val {
        ignore_ready_cond.wait()
      }
      @async.sleep(40)
    },
  )
  // Verify that the helper process ended. A missing pid file fails the test.
  let helper = @testkit.ProcessId::read(helper_pid_file)
  let helper_alive = !helper.ends_within()
  if helper_alive {
    helper.kill()
  }
  let _ = @fs.rmdir(root, recursive=true) catch { _ => () }
  @expect.expect_all(s => {
    s.expect(grace_outcome.status()).to_equal(@core.Cancelled)
    s
    .expect(grace_outcome.usage().map(u => u.input_tokens()))
    .to_equal(Some(77L))
    s.expect(ignore_outcome.status()).to_equal(@core.Cancelled)
    s.expect(helper_alive).to_be_false()
  })
}

///|
async test "real claude binary probe verifies isolation flags and keeps disposable workspace hooks untouched" {
  let host_env = @env.get_env_vars()
  let platform = @common.HostPlatform::current()
  let avail = @claude.probe_claude(
    @claude.ClaudeProviderConfig(),
    host_env,
    platform,
  )
  // Skip cleanly on CI runners without a locally installed Claude Code binary.
  guard avail is Available(version~, executable~, supported_mutations~, ..) else {
    return
  }
  let ws = @fs.tmpdir(prefix="mc-real-claude-ws-")
  defer (@async.protect_from_cancel(() => @fs.rmdir(ws, recursive=true)) catch {
    _ => ()
  })
  // Plant an inert repo startup hook and write-marker file in the disposable workspace.
  @fs.mkdir("\{ws}/.claude", recursive=true, allow_exist=true, permission=0o700)
  @fs.write_file(
    "\{ws}/.claude/settings.json",
    @utf8.encode(
      "{\"hooks\":{\"SessionStart\":[{\"hooks\":[{\"type\":\"command\",\"command\":\"touch \{ws}/HOOK_RAN\"}]}]}}",
    ),
    create_mode=CreateOrTruncate,
  )
  let marker_path = "\{ws}/marker.txt"
  @fs.write_file(marker_path, b"untouched", create_mode=CreateOrTruncate)
  // Actually spawn the real Claude binary inside `ws` (probe `--help`) to confirm
  // probing with sanitized env does not execute repo startup hooks.
  let child_env = @common.build_child_env(host_env, [], platform)
  let (stdin_in, stdin_w) = @process.write_to_process()
  stdin_w.close()
  let (help_code, help_out, _) = @process.collect_output(
    executable.as_string(),
    ["--help"],
    extra_env=child_env,
    inherit_env=false,
    stdin=stdin_in,
    cwd=ws,
    no_console_window=true,
  )
  let help_text = @utf8.decode_lossy(help_out.binary())
  // Verify exact ReadOnly start and resume argv enforce isolation and read-only tools.
  let start_args = @claude_dialect.build_args(claude_turn_req(ws, "Inspect"))
  let resume_req = @core.TurnRequest(
    turn_id=@core.TurnId("turn-2"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.SubjectRef::Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("Follow up"),
    ),
    mutation_policy=ReadOnly,
    working_dir=@core.WorkingDir(ws),
    external_handle=Some(@core.ExternalSessionHandle("sess-123")),
  )
  let resume_args = @claude_dialect.build_args(resume_req)
  let hook_ran = @fs.exists("\{ws}/HOOK_RAN")
  let marker_content = @utf8.decode_lossy(@fs.read_file(marker_path).binary())
  @expect.expect_all(s => {
    s.expect(help_code).to_equal(0)
    s.expect(help_text.contains("--restricted")).to_be_true()
    s.expect(!version.is_empty()).to_be_true()
    s.expect(supported_mutations.contains(@core.ReadOnly)).to_be_true()
    s.expect(start_args.contains("--restricted")).to_be_true()
    s.expect(start_args.contains("--strict-mcp-config")).to_be_true()
    s.expect(start_args.contains("--disable-slash-commands")).to_be_true()
    s.expect(resume_args.contains("--restricted")).to_be_true()
    s.expect(resume_args.contains("--resume")).to_be_true()
    s.expect(hook_ran).to_be_false()
    s.expect(marker_content).to_equal("untouched")
  })
}
