// End-to-end acceptance tests for `mission-control flag list|show|set|enable|disable|evaluate|publish`
// verifying signed authorization, kill-switch disablement, `flags/ledger`
// publication, and `InternalRpcOnly` tool exposure (Task 5.2).

///|
priv struct TestAdminAuthorityVerifier {}

///|
impl @server.ActorAuthorityVerifier for TestAdminAuthorityVerifier with fn fetch_collaborator_permission(
  _self,
  repo_dir~ : @core.FolderPath,
  github_login~ : String,
) {
  ignore(repo_dir)
  if github_login.to_lower() == "damian" {
    "{\"permission\":\"admin\",\"user\":{\"login\":\"damian\"}}"
  } else {
    "{\"permission\":\"read\",\"user\":{\"login\":\"\{github_login.to_lower()}\"}}"
  }
}

///|
priv struct RealServerLauncher {
  server : @server.RunningServer
}

///|
fn RealServerLauncher::info(self : RealServerLauncher) -> @command.ServerInfo {
  {
    instance: self.server.instance(),
    port: self.server.port(),
    version: self.server.version(),
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn start(self, _, _, late~) {
  ignore(late)
  self.info()
}

///|
impl @command.Launcher for RealServerLauncher with fn start_desktop(
  self,
  _,
  folder~,
  late~,
) {
  ignore((folder, late))
  self.info()
}

///|
impl @command.Launcher for RealServerLauncher with fn running(self, _) {
  ignore(self)
  []
}

///|
impl @command.Launcher for RealServerLauncher with fn link(self, _, _, _) {
  self.server.address()
}

///|
impl @command.Launcher for RealServerLauncher with fn call(self, _, name, req) {
  self.server.call_json(name, req) catch {
    @server.ServerCallError::Refused(msg) => raise @command.Refused(msg)
    err => raise @command.NotReachable(@debug.to_string(err))
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn stop(self, _) {
  ignore(self)
  @command.StopOutcome::WasStopped
}

///|
impl @command.Launcher for RealServerLauncher with fn post_tool_json(_, _, _, _) {
  raise NotReachable("no tool")
}

///|
impl @command.Launcher for RealServerLauncher with fn post_hosted_tool_json(
  _,
  server_url~,
  token~,
  path~,
  body~,
) {
  ignore((server_url, token, path, body))
  raise NotReachable("no hosted tool")
}

///|
impl @command.Launcher for RealServerLauncher with fn serve(
  self,
  _,
  _,
  ready~,
  permit~,
  extension_host~,
) {
  ignore((self, ready, permit, extension_host))
}

///|
impl @command.Launcher for RealServerLauncher with fn open_browser(self, _) {
  ignore(self)
  @command.BrowserOutcome::Opened
}

///|
impl @command.Launcher for RealServerLauncher with fn code(self, _, _) {
  ignore(self)
  {
    code: @core.AccessCode("1234-5678") catch {
      _ => panic()
    },
    expires_in_seconds: 60,
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn copy_to_clipboard(self, _) {
  ignore(self)
  @command.ClipboardOutcome::Copied
}

///|
impl @command.Launcher for RealServerLauncher with fn probe_agent_providers(
  self,
  _,
) {
  ignore(self)
  []
}

///|
impl @command.Launcher for RealServerLauncher with fn stream_agent_session(
  self,
  _,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore((self, session_id, after, turn_id, on_event))
}

///|
fn config_platform_of(platform : @core.Platform) -> @config.Platform {
  match platform {
    Linux => Linux
    MacOs => MacOs
    Windows => Windows
  }
}

///|
async fn run_git_ok(
  dir : String,
  args : Array[String],
  extra_env : Map[String, String],
) -> String {
  let (code, out, err) = @process.collect_output(
    "git",
    args,
    extra_env~,
    cwd=dir,
    no_console_window=true,
  )
  let joined = args.join(" ")
  guard code == 0 else { fail("git \{joined} failed: \{err.text()}") }
  out.text()
}

///|
fn stdout_of(outcome : @command.Outcome) -> Array[String] {
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stdout(text) {
      out.push(text)
    }
  }
  out
}

///|
fn stderr_of(outcome : @command.Outcome) -> String {
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stderr(text) {
      out.push(text)
    }
  }
  out.join("\n")
}

///|
async test "end-to-end CLI feature flag authorization, evaluation, kill switch, flags/ledger publish, and InternalRpcOnly exposure" {
  for mut_id in ["flag_set", "flag_enable", "flag_disable", "flag_publish"] {
    match @app.find_tool_spec(mut_id) {
      Some(spec) => {
        @expect.expect(spec.effect).to_equal(@app.ToolEffect::AdminOrControl)
        @expect.expect(spec.exposure).to_equal(
          @app.ToolExposure::InternalRpcOnly,
        )
      }
      None => fail("missing \{mut_id}")
    }
  }
  for ro_id in ["flag_list", "flag_show", "flag_evaluate"] {
    match @app.find_tool_spec(ro_id) {
      Some(spec) => {
        @expect.expect(spec.effect).to_equal(@app.ToolEffect::ReadOnly)
        @expect.expect(spec.exposure).to_equal(@app.ToolExposure::ExternalOnly)
      }
      None => fail("missing \{ro_id}")
    }
  }

  let platform = @server.machine_platform()
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-flags-e2e-")),
    platform,
  )
  defer @server.remove_tree(temp_root)
  let bare_dir = temp_root.child("origin.git").to_string()
  let repo_dir = temp_root.child("repo").to_string()
  let home_root = temp_root.child("home")
  @fs.mkdir(bare_dir, recursive=true, allow_exist=true)
  let git_env : Map[String, String] = Map([
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_ATTR_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", temp_root.child("empty-gitconfig").to_string()),
    ("GIT_TERMINAL_PROMPT", "0"),
  ])
  ignore(run_git_ok(bare_dir, ["init", "--bare"], git_env))
  ignore(
    run_git_ok(temp_root.to_string(), ["clone", bare_dir, repo_dir], git_env),
  )
  ignore(run_git_ok(repo_dir, ["config", "user.name", "Owner"], git_env))
  ignore(
    run_git_ok(repo_dir, ["config", "user.email", "owner@example.com"], git_env),
  )
  let key_path = temp_root.child("owner_ed25519").to_string()
  let (kc, _, ke) = @process.collect_output("ssh-keygen", [
    "-t", "ed25519", "-N", "", "-C", "owner@test", "-f", key_path,
  ])
  @expect.expect(kc, label=ke.text()).to_equal(0)
  let pub_key = @fs.read_file(key_path + ".pub").text().trim().to_owned()
  @fs.mkdir(repo_dir + "/.config", recursive=true, allow_exist=true)
  @fs.write_file(
    repo_dir + "/.config/mission-control-signers",
    @utf8.encode(
      "github:damian namespaces=\"mission-control-attestation\" \{pub_key}\n",
    ),
    create_mode=CreateOrTruncate,
  )
  @fs.write_file(
    repo_dir + "/mission-control.toml",
    @utf8.encode("[state_store]\nenabled = true\n"),
    create_mode=CreateOrTruncate,
  )
  ignore(run_git_ok(repo_dir, ["add", "."], git_env))
  ignore(run_git_ok(repo_dir, ["commit", "-m", "init"], git_env))
  ignore(run_git_ok(repo_dir, ["branch", "-M", "main"], git_env))
  ignore(run_git_ok(repo_dir, ["push", "-u", "origin", "main"], git_env))
  let head_sha = run_git_ok(repo_dir, ["rev-parse", "HEAD"], git_env)
    .trim()
    .to_owned()

  let instance = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": home_root.to_string(),
  }).instance(@app.InstanceName::dev())
  let ready = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(group => {
    let current_ver = @contracts.version().to_string()
    let serving = group.spawn(no_wait=true, () => {
      @server.serve(
        { folder: instance, port: Free, version: @contracts.version(), },
        running => ignore(ready.try_put(running) catch { _ => false }),
        reads=group,
        authority_verifier=TestAdminAuthorityVerifier::{ },
      )
    })
    let server = ready.get()
    let added = server.call(@app.add_project, {
      path: repo_dir,
      title: Some(@app.ProjectTitle("Flags E2E")),
      caption: None,
    })
    let project_id = added.project.id.to_string()
    let run_cli = async fn(args : Array[String]) -> @command.Outcome {
      let store = @memory.MemoryStore()
      let host : @command.Host = {
        store,
        config_files: @settings.StoreFiles(store),
        working_dir: repo_dir,
        env_vars: Map([
          ("MISSION_CONTROL_HOME", home_root.to_string()),
          ("MISSION_CONTROL_INSTANCE", "dev"),
        ]),
        platform: Some(config_platform_of(platform)),
        read_stdin: fn() { "" },
        read_stdin_line: None,
        clock: @okf.FixedClock(@okf.Instant::of_millis(0L)),
        launcher: RealServerLauncher::{ server, },
        desktop_app: (_, _) => {
          raise @desktop.ProviderError::Failed("no desktop")
        },
        log: (_, work) => (work(@logging.null_logger()), NoSteps),
        real_folder: fn(folder) noraise { folder },
        real_folder_strict: fn(folder) noraise { Some(folder) },
        write: fn(_) noraise {  },
        stderr_is_terminal: false,
        extension_host: None,
        workspace_files: @command.MemoryFiles::new(),
        repo_setup: @command.NoopRepoSetupHost::{ },
      }
      @command.execute(args[:], host)
    }

    // 1. Unsigned flag enable is refused with UnauthorizedFlagChange!
    let unauth = run_cli([
      "flag", "enable", "desktop.auto-update", "--project", project_id, "--channel",
      "stable", "--format", "jsonl",
    ])
    @expect.expect(unauth.exit != @command.ExitCode::success()).to_equal(true)
    @expect.expect(stderr_of(unauth).contains("attestation")).to_equal(true)

    // 2. Record SSH-signed rule-bound `flag:desktop.auto-update:<rule_digest>` attestation for current binary version.
    let fk = @app.WireFlagKey("desktop.auto-update")
    let enable_rule : @app.WireFlagRule = Scoped(
      channels=[Stable],
      platforms=Some([DarwinArm64]),
      min_version=None,
      require_verified_release=true,
    )
    let enable_scope = "flag:desktop.auto-update:\{@app.wire_flag_rule_digest(fk, enable_rule).to_string()}"
    let flag_att = run_cli([
      "attest", "record", "--project", project_id, "--id", "att-flag-e2e-1", "--actor",
      "github:damian", "--role", "repo-admin", "--target", "commit", "--commit",
      head_sha, "--version", current_ver, "--scope", enable_scope, "--disposition",
      "approved", "--policy", "pre-1.0", "--rationale", "Enable desktop.auto-update for verified release",
      "--sign-key", key_path, "--format", "jsonl",
    ])
    @expect.expect(flag_att.exit, label=stderr_of(flag_att)).to_equal(
      @command.ExitCode::success(),
    )

    // 3. Enable flag with signed attestation -> evaluate returns Enabled!
    let en = run_cli([
      "flag", "enable", "desktop.auto-update", "--project", project_id, "--channel",
      "stable", "--platform", "darwin-arm64", "--attestation", "att-flag-e2e-1",
      "--format", "jsonl",
    ])
    @expect.expect(en.exit, label=stderr_of(en)).to_equal(
      @command.ExitCode::success(),
    )
    let ev1 = run_cli([
      "flag", "evaluate", "desktop.auto-update", "--project", project_id, "--platform",
      "darwin-arm64", "--version", current_ver, "--format", "jsonl",
    ])
    @expect.expect(ev1.exit, label=stderr_of(ev1)).to_equal(
      @command.ExitCode::success(),
    )
    guard @output.Line::parse(stdout_of(ev1)[0]).record() is FlagEvaluation(e1) else {
      fail("expected flag.evaluation")
    }
    @expect.expect(e1.evaluation is Enabled(..)).to_equal(true)

    // 4. Publish flags/ledger via preview + confirm + sync!
    let prev = run_cli([
      "flag", "publish", "preview", "--project", project_id, "--format", "jsonl",
    ])
    @expect.expect(prev.exit, label=stderr_of(prev)).to_equal(
      @command.ExitCode::success(),
    )
    guard @output.Line::parse(stdout_of(prev)[0]).record()
      is FlagPublish(p_view) else {
      fail("expected flag.publish")
    }
    guard p_view.selection_digest is Some(sel_digest) else {
      fail("expected selection_digest")
    }
    let conf = run_cli([
      "flag",
      "publish",
      "confirm",
      "--project",
      project_id,
      "--digest",
      sel_digest.to_string(),
      "--format",
      "jsonl",
    ])
    @expect.expect(conf.exit, label=stderr_of(conf)).to_equal(
      @command.ExitCode::success(),
    )
    let synced = run_cli([
      "flag", "publish", "sync", "--project", project_id, "--format", "jsonl",
    ])
    @expect.expect(synced.exit, label=stderr_of(synced)).to_equal(
      @command.ExitCode::success(),
    )

    // 5. Reusing the enable attestation for a kill-switch (different rule) MUST be refused!
    let dis_reused = run_cli([
      "flag", "disable", "desktop.auto-update", "--project", project_id, "--reason",
      "MSI path regression", "--attestation", "att-flag-e2e-1", "--format", "jsonl",
    ])
    @expect.expect(dis_reused.exit != @command.ExitCode::success()).to_equal(
      true,
    )
    // Recording a rule-bound kill-switch attestation allows immediate kill switch without rebuilding!
    let kill_rule : @app.WireFlagRule = Disabled(
      reason=@app.WireAttestationText("MSI path regression"),
    )
    let kill_scope = "flag:desktop.auto-update:\{@app.wire_flag_rule_digest(fk, kill_rule).to_string()}"
    let kill_att = run_cli([
      "attest", "record", "--project", project_id, "--id", "att-flag-e2e-kill-1",
      "--actor", "github:damian", "--role", "repo-admin", "--target", "commit", "--commit",
      head_sha, "--version", current_ver, "--scope", kill_scope, "--disposition",
      "approved", "--policy", "pre-1.0", "--rationale", "Kill switch desktop.auto-update",
      "--sign-key", key_path, "--format", "jsonl",
    ])
    @expect.expect(kill_att.exit, label=stderr_of(kill_att)).to_equal(
      @command.ExitCode::success(),
    )
    let dis = run_cli([
      "flag", "disable", "desktop.auto-update", "--project", project_id, "--reason",
      "MSI path regression", "--attestation", "att-flag-e2e-kill-1", "--format",
      "jsonl",
    ])
    @expect.expect(dis.exit, label=stderr_of(dis)).to_equal(
      @command.ExitCode::success(),
    )
    let ev2 = run_cli([
      "flag", "evaluate", "desktop.auto-update", "--project", project_id, "--platform",
      "darwin-arm64", "--version", current_ver, "--format", "jsonl",
    ])
    @expect.expect(ev2.exit, label=stderr_of(ev2)).to_equal(
      @command.ExitCode::success(),
    )
    guard @output.Line::parse(stdout_of(ev2)[0]).record() is FlagEvaluation(e2) else {
      fail("expected flag.evaluation")
    }
    @expect.expect(
      e2.evaluation is Disabled(source="flags-ledger-kill-switch", ..),
    ).to_equal(true)

    // 6. Local overrides in mission-control.local.toml are ignored on Stable by
    // default, and honored only when --allow-local-flag-overrides is passed (P1-5).
    @fs.write_file(
      repo_dir + "/mission-control.local.toml",
      @utf8.encode("[feature_flags]\n\"desktop.auto-update\" = true\n"),
      create_mode=CreateOrTruncate,
    )
    let ev_stable_no_override = run_cli([
      "flag", "evaluate", "desktop.auto-update", "--project", project_id, "--platform",
      "darwin-arm64", "--version", current_ver, "--format", "jsonl",
    ])
    @expect.expect(
      ev_stable_no_override.exit,
      label=stderr_of(ev_stable_no_override),
    ).to_equal(@command.ExitCode::success())
    guard @output.Line::parse(stdout_of(ev_stable_no_override)[0]).record()
      is FlagEvaluation(e3) else {
      fail("expected flag.evaluation")
    }
    @expect.expect(e3.evaluation is Disabled(..)).to_equal(true)

    let ev_stable_override = run_cli([
      "flag", "evaluate", "desktop.auto-update", "--project", project_id, "--platform",
      "darwin-arm64", "--version", current_ver, "--allow-local-flag-overrides", "--format",
      "jsonl",
    ])
    @expect.expect(ev_stable_override.exit, label=stderr_of(ev_stable_override)).to_equal(
      @command.ExitCode::success(),
    )
    guard @output.Line::parse(stdout_of(ev_stable_override)[0]).record()
      is FlagEvaluation(e4) else {
      fail("expected flag.evaluation")
    }
    @expect.expect(e4.evaluation is Enabled(source="local-override", ..)).to_equal(
      true,
    )

    server.stop()
    serving.wait()
  })
}
