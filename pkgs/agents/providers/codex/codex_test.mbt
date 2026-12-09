///|
async fn make_codex_temp_dir(name : String) -> String {
  @fs.tmpdir(prefix="mc-agents-codex-\{name}-")
}

///|
async test "probe_codex verifies exec flags and CodexCliProvider streams worktree + cumulative usage" {
  let platform = @common.HostPlatform::current()
  // POSIX shell script fixtures require `/bin/sh` and POSIX executable bits.
  if platform is Windows {
    return
  }
  let root = make_codex_temp_dir("stream")
  let bin_dir = "\{root}/bin"
  let ws_dir = "\{root}/ws"
  @fs.mkdir(bin_dir, permission=0o700, recursive=true)
  @fs.mkdir(ws_dir, permission=0o700, recursive=true)
  let fake_codex = "\{bin_dir}/codex"
  @fs.write_file(
    fake_codex,
    @utf8.encode(
      "#!/bin/sh\n" +
      "if [ \"$1\" = \"--version\" ]; then echo 'codex-cli 0.174.0'; exit 0; fi\n" +
      "if [ \"$1\" = \"exec\" ] && [ \"$2\" = \"--help\" ]; then echo 'exec -s -C --ignore-rules --json --worktree resume'; exit 0; fi\n" +
      "echo '{\"type\":\"thread.started\",\"thread_id\":\"th-live-1\",\"worktree_path\":\"/tmp/wt-live-1\"}'\n" +
      "echo '{\"type\":\"item.completed\",\"item\":{\"id\":\"m1\",\"type\":\"agent_message\",\"text\":\"codex reply\"}}'\n" +
      "echo '{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":100,\"cached_input_tokens\":20,\"output_tokens\":30}}'\n",
    ),
    create_mode=CreateOrTruncate,
    permission=0o755,
  )
  let env_map : Map[String, String] = { "PATH": bin_dir }
  let avail = @codex.probe_codex(
    @codex.CodexProviderConfig(),
    env_map,
    platform,
  )
  guard avail is Available(supported_mutations~, ..) else {
    fail("expected Available codex probe")
  }
  let provider = @codex.CodexCliProvider(
    availability=avail,
    config=@codex.CodexProviderConfig(),
    env_vars=env_map,
    platform~,
  )
  let req = @core.TurnRequest(
    turn_id=@core.TurnId("turn-1"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("-check docs"),
    ),
    mutation_policy=IsolatedWorktree,
    working_dir=@core.WorkingDir(ws_dir),
  )
  let seen : Array[@core.AgentStreamItem] = []
  let outcome = @core.AgentProvider::run_turn(provider, req, item => {
    seen.push(item)
  })
  let _ = @fs.rmdir(root, recursive=true) catch { _ => () }
  @expect.expect_all(s => {
    s.expect(supported_mutations.contains(IsolatedWorktree)).to_be_true()
    s.expect(outcome.status()).to_equal(@core.Completed)
    s.expect(outcome.answer()).to_equal("codex reply")
    s.expect(outcome.worktree_binding() is Some(_)).to_be_true()
    s
    .expect(outcome.usage().map(u => u.scope()))
    .to_equal(Some(@core.CumulativeSessionSnapshot))
    s.expect(seen.length() >= 3).to_be_true()
  })
}

///|
async test "CodexCliProvider fails closed on missing isolated worktree resume and spawns inside bound worktree when present" {
  let platform = @common.HostPlatform::current()
  // POSIX shell script fixtures require `/bin/sh` and POSIX executable bits.
  if platform is Windows {
    return
  }
  let root = make_codex_temp_dir("wt-resume")
  defer (@async.protect_from_cancel(() => @fs.rmdir(root, recursive=true)) catch {
    _ => ()
  })
  let bin_dir = "\{root}/bin"
  let ws_dir = "\{root}/ws"
  let wt_dir = "\{root}/wt-checkout"
  @fs.mkdir(bin_dir, permission=0o700, recursive=true)
  @fs.mkdir(ws_dir, permission=0o700, recursive=true)
  @fs.mkdir(wt_dir, permission=0o700, recursive=true)
  let fake_codex = "\{bin_dir}/codex"
  @fs.write_file(
    fake_codex,
    @utf8.encode(
      "#!/bin/sh\n" +
      "if [ \"$1\" = \"--version\" ]; then echo 'codex-cli 0.174.0'; exit 0; fi\n" +
      "if [ \"$1\" = \"exec\" ] && [ \"$2\" = \"--help\" ]; then echo 'exec -s -C --ignore-rules --json --worktree resume'; exit 0; fi\n" +
      "echo '{\"type\":\"thread.started\",\"thread_id\":\"th-live-1\"}'\n" +
      "echo '{\"type\":\"item.completed\",\"item\":{\"id\":\"m1\",\"type\":\"agent_message\",\"text\":\"cwd='\"$(pwd)\"'\"}}'\n" +
      "echo '{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":10,\"cached_input_tokens\":0,\"output_tokens\":5}}'\n",
    ),
    create_mode=CreateOrTruncate,
    permission=0o755,
  )
  let env_map : Map[String, String] = { "PATH": bin_dir }
  let avail = @codex.probe_codex(
    @codex.CodexProviderConfig(),
    env_map,
    platform,
  )
  let provider = @codex.CodexCliProvider(
    availability=avail,
    config=@codex.CodexProviderConfig(),
    env_vars=env_map,
    platform~,
  )
  // 1. Missing worktree checkout MUST fail closed without spawning Codex.
  let missing_req = @core.TurnRequest(
    turn_id=@core.TurnId("turn-missing"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("resume missing"),
    ),
    mutation_policy=IsolatedWorktree,
    working_dir=@core.WorkingDir(ws_dir),
    external_handle=Some(@core.ExternalSessionHandle("th-live-1")),
    worktree_binding=Some(
      @core.WorktreeBinding(
        checkout_root="\{root}/does-not-exist",
        base_workspace=ws_dir,
      ),
    ),
  )
  let missing_outcome = @core.AgentProvider::run_turn(provider, missing_req, _ => {
    ()
  })
  // 2. Existing worktree checkout MUST spawn Codex with cwd = wt_dir.
  let ok_req = @core.TurnRequest(
    turn_id=@core.TurnId("turn-ok"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("resume ok"),
    ),
    mutation_policy=IsolatedWorktree,
    working_dir=@core.WorkingDir(ws_dir),
    external_handle=Some(@core.ExternalSessionHandle("th-live-1")),
    worktree_binding=Some(
      @core.WorktreeBinding(checkout_root=wt_dir, base_workspace=ws_dir),
    ),
  )
  let ok_outcome = @core.AgentProvider::run_turn(provider, ok_req, _ => ())
  let missing_failed = match missing_outcome.status() {
    Failed(msg) => msg.contains("missing")
    _ => false
  }
  @expect.expect_all(s => {
    s.expect(missing_failed).to_be_true()
    s.expect(ok_outcome.status()).to_equal(@core.Completed)
    s.expect(ok_outcome.answer().contains("wt-checkout")).to_be_true()
  })
}

///|
test "temp_dir_from_env looks up Windows TEMP and TMP case-insensitively" {
  let env_mixed : Map[String, String] = { "Temp": "C:\\Users\\Dev\\Temp" }
  let env_tmp : Map[String, String] = { "tmp": "D:\\Scratch" }
  let env_empty : Map[String, String] = Map([])
  @expect.expect_all(s => {
    s
    .expect(@codex.temp_dir_from_env(env_mixed, Windows))
    .to_equal("C:\\Users\\Dev\\Temp")
    s.expect(@codex.temp_dir_from_env(env_tmp, Windows)).to_equal("D:\\Scratch")
    s
    .expect(@codex.temp_dir_from_env(env_empty, Windows))
    .to_equal("C:\\Windows\\Temp")
  })
}

///|
async test "real codex binary probe verifies exec/resume flags and exact initial and resume argv" {
  let host_env = @env.get_env_vars()
  let platform = @common.HostPlatform::current()
  let avail = @codex.probe_codex(
    @codex.CodexProviderConfig(),
    host_env,
    platform,
  )
  // Skip cleanly on CI runners without a locally installed Codex CLI binary.
  guard avail is Available(version~, supported_mutations~, ..) else { return }
  let ws = @fs.tmpdir(prefix="mc-real-codex-ws-")
  let wt = @fs.tmpdir(prefix="mc-real-codex-wt-")
  defer (@async.protect_from_cancel(() => @fs.rmdir(ws, recursive=true)) catch {
    _ => ()
  })
  defer (@async.protect_from_cancel(() => @fs.rmdir(wt, recursive=true)) catch {
    _ => ()
  })
  let init_req = @core.TurnRequest(
    turn_id=@core.TurnId("turn-1"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.SubjectRef::Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("Inspect"),
    ),
    mutation_policy=ReadOnly,
    working_dir=@core.WorkingDir(ws),
  )
  let init_args = @codex_dialect.build_args(init_req)
  let binding = @core.WorktreeBinding(checkout_root=wt, base_workspace=ws)
  let resume_req = @core.TurnRequest(
    turn_id=@core.TurnId("turn-2"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.SubjectRef::Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("Follow up"),
    ),
    mutation_policy=IsolatedWorktree,
    working_dir=@core.WorkingDir(ws),
    external_handle=Some(@core.ExternalSessionHandle("thr-real-1")),
    worktree_binding=Some(binding),
  )
  let resume_args = @codex_dialect.build_args(resume_req)
  @expect.expect_all(s => {
    s.expect(!version.is_empty()).to_be_true()
    s.expect(supported_mutations.contains(@core.ReadOnly)).to_be_true()
    s.expect(init_args[0]).to_equal("exec")
    s.expect(init_args.contains("--ignore-rules")).to_be_true()
    s.expect(init_args.contains("--json")).to_be_true()
    s.expect(resume_args[0]).to_equal("exec")
    s.expect(resume_args.contains("resume")).to_be_true()
    s.expect(resume_args.contains(wt)).to_be_true()
    s.expect(resume_args.contains("--worktree")).to_be_false()
  })
}

///|
async test "concurrent CodexCliProvider structured-output turns with same turn_id use distinct schema files" {
  let platform = @common.HostPlatform::current()
  if platform is Windows {
    return
  }
  let root = make_codex_temp_dir("concurrent-schema")
  defer (@async.protect_from_cancel(() => @fs.rmdir(root, recursive=true)) catch {
    _ => ()
  })
  let bin_dir = "\{root}/bin"
  let ws_dir = "\{root}/ws"
  let tmp_dir = "\{root}/tmp"
  @fs.mkdir(bin_dir, permission=0o700, recursive=true)
  @fs.mkdir(ws_dir, permission=0o700, recursive=true)
  @fs.mkdir(tmp_dir, permission=0o700, recursive=true)
  let fake_codex = "\{bin_dir}/codex"
  @fs.write_file(
    fake_codex,
    @utf8.encode(
      "#!/bin/sh\n" +
      "if [ \"$1\" = \"--version\" ]; then echo 'codex-cli 0.174.0'; exit 0; fi\n" +
      "if [ \"$1\" = \"exec\" ] && [ \"$2\" = \"--help\" ]; then echo 'exec -s -C --ignore-rules --json --output-schema resume'; exit 0; fi\n" +
      "SCHEMA_PATH=\"\"\n" +
      "PREV=\"\"\n" +
      "for ARG in \"$@\"; do\n" +
      "  if [ \"$PREV\" = \"--output-schema\" ]; then SCHEMA_PATH=\"$ARG\"; fi\n" +
      "  PREV=\"$ARG\"\n" +
      "done\n" +
      "sleep 0.15\n" +
      "CONTENT=$(tr -d '\"' < \"$SCHEMA_PATH\" 2>/dev/null || echo MISSING)\n" +
      "printf '{\"type\":\"item.completed\",\"item\":{\"id\":\"m1\",\"type\":\"agent_message\",\"text\":\"%s\"}}\\n' \"$CONTENT\"\n" +
      "echo '{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":5,\"cached_input_tokens\":0,\"output_tokens\":5}}'\n",
    ),
    create_mode=CreateOrTruncate,
    permission=0o755,
  )
  let env_map : Map[String, String] = {
    "PATH": "\{bin_dir}:/usr/bin:/bin",
    "TMPDIR": tmp_dir,
  }
  let avail = @codex.probe_codex(
    @codex.CodexProviderConfig(),
    env_map,
    platform,
  )
  let provider = @codex.CodexCliProvider(
    availability=avail,
    config=@codex.CodexProviderConfig(),
    env_vars=env_map,
    platform~,
  )
  let req_a = @core.TurnRequest(
    turn_id=@core.TurnId("turn-1"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.SubjectRef::Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("Run A"),
      output_schema=Some("SCHEMA_A"),
    ),
    mutation_policy=ReadOnly,
    working_dir=@core.WorkingDir(ws_dir),
  )
  let req_b = @core.TurnRequest(
    turn_id=@core.TurnId("turn-1"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.SubjectRef::Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("Run B"),
      output_schema=Some("SCHEMA_B"),
    ),
    mutation_policy=ReadOnly,
    working_dir=@core.WorkingDir(ws_dir),
  )
  let ans_a : Ref[String] = Ref("")
  let ans_b : Ref[String] = Ref("")
  @async.with_task_group(tg => {
    tg.spawn_bg(() => {
      let out = provider.run_turn_with_cancel(req_a, _ => ())
      ans_a.val = out.answer()
    })
    tg.spawn_bg(() => {
      let out = provider.run_turn_with_cancel(req_b, _ => ())
      ans_b.val = out.answer()
    })
  })
  @expect.expect_all(s => {
    s.expect(ans_a.val).to_equal("SCHEMA_A")
    s.expect(ans_b.val).to_equal("SCHEMA_B")
  })
}
