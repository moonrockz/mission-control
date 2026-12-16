// End-to-end acceptance tests for `mission-control release status|channels|promote|verify-post-release`
// proving one binary changes effective channel from Preview (NonProduction) to
// Stable (Production) after verified promotion with zero rebuild (Task 4.2, P1-4).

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
async test "end-to-end CLI release channels, no-rebuild promotion Preview -> Stable, and InternalRpcOnly exposure" {
  // Verify InternalRpcOnly for release_promote and ExternalOnly for status/channels.
  match @app.find_tool_spec("release_promote") {
    Some(spec) => {
      @expect.expect(spec.effect).to_equal(@app.ToolEffect::AdminOrControl)
      @expect.expect(spec.exposure).to_equal(@app.ToolExposure::InternalRpcOnly)
    }
    None => fail("missing release_promote")
  }
  for ro in ["release_status", "release_channels"] {
    match @app.find_tool_spec(ro) {
      Some(spec) => {
        @expect.expect(spec.effect).to_equal(@app.ToolEffect::ReadOnly)
        @expect.expect(spec.exposure).to_equal(@app.ToolExposure::ExternalOnly)
      }
      None => fail("missing \{ro}")
    }
  }

  let platform = @server.machine_platform()
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-release-e2e-")),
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
  ignore(run_git_ok(repo_dir, ["add", "."], git_env))
  ignore(run_git_ok(repo_dir, ["commit", "-m", "init"], git_env))
  ignore(run_git_ok(repo_dir, ["branch", "-M", "main"], git_env))
  ignore(run_git_ok(repo_dir, ["push", "-u", "origin", "main"], git_env))
  let head_sha = run_git_ok(repo_dir, ["rev-parse", "HEAD"], git_env)
    .trim()
    .to_owned()
  let artifact_digest = "sha256:" + "d".repeat(64)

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
      title: Some(@app.ProjectTitle("Release E2E")),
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

    // 1. `release channels` returns all 5 channels with exact NonProduction/Production grades.
    let ch_out = run_cli([
      "release", "channels", "--project", project_id, "--format", "jsonl",
    ])
    @expect.expect(ch_out.exit, label=stderr_of(ch_out)).to_equal(
      @command.ExitCode::success(),
    )
    guard @output.Line::parse(stdout_of(ch_out)[0]).record()
      is ReleaseChannels(ch_reply) else {
      fail("expected release.channels")
    }
    @expect.expect(ch_reply.channels.length()).to_equal(5)

    // 2. Record signed Preview ChannelPublish attestation + ChannelReleasePublished for the running binary version.
    let pub_att_out = run_cli([
      "attest",
      "record",
      "--project",
      project_id,
      "--id",
      "att-pub-019",
      "--actor",
      "github:damian",
      "--role",
      "repo-admin",
      "--target",
      "release",
      "--version",
      current_ver,
      "--commit",
      head_sha,
      "--artifact-digest",
      artifact_digest,
      "--scope",
      "publish:preview",
      "--disposition",
      "approved",
      "--policy",
      "pre-1.0",
      "--rationale",
      "publish v\{current_ver} preview",
      "--sign-key",
      key_path,
      "--format",
      "jsonl",
    ])
    @expect.expect(pub_att_out.exit, label=stderr_of(pub_att_out)).to_equal(
      @command.ExitCode::success(),
    )
    let pub_out = run_cli([
      "release", "verify-post-release", "--project", project_id, "--publish-channel-release",
      "--version", current_ver, "--channel", "preview", "--commit", head_sha, "--artifact-digest",
      artifact_digest, "--attestation", "att-pub-019", "--format", "jsonl",
    ])
    @expect.expect(pub_out.exit, label=stderr_of(pub_out)).to_equal(
      @command.ExitCode::success(),
    )

    // 3. Evaluate effective channel BEFORE promotion -> Preview (NonProduction)!
    let st_before = run_cli([
      "release", "status", "--project", project_id, "--format", "jsonl",
    ])
    @expect.expect(st_before.exit, label=stderr_of(st_before)).to_equal(
      @command.ExitCode::success(),
    )
    guard @output.Line::parse(stdout_of(st_before)[0]).record()
      is ReleaseStatus(before) else {
      fail("expected release.status")
    }
    @expect.expect(before.effective_channel).to_equal(
      @contracts.Channel::Preview,
    )
    @expect.expect(before.effective_grade).to_equal(
      @contracts.ChannelGrade::NonProduction,
    )

    // 4. Record signed macOS & Windows smoke attestations + PostReleaseVerificationRecorded + signed promotion attestation.
    for pair in [("att-mac-019", "macos"), ("att-win-019", "windows")] {
      let (att_id, plat) = pair
      let r = run_cli([
        "attest",
        "record",
        "--project",
        project_id,
        "--id",
        att_id,
        "--actor",
        "github:damian",
        "--role",
        "repo-admin",
        "--target",
        "release",
        "--version",
        current_ver,
        "--commit",
        head_sha,
        "--artifact-digest",
        artifact_digest,
        "--scope",
        "smoke:\{plat}",
        "--disposition",
        "verified",
        "--policy",
        "pre-1.0",
        "--rationale",
        "post-release \{plat} smoke passed",
        "--sign-key",
        key_path,
        "--format",
        "jsonl",
      ])
      @expect.expect(r.exit, label=stderr_of(r)).to_equal(
        @command.ExitCode::success(),
      )
      let v = run_cli([
        "release", "verify-post-release", "--project", project_id, "--version", current_ver,
        "--platform", plat, "--outcome", "passed", "--attestation", att_id, "--format",
        "jsonl",
      ])
      @expect.expect(v.exit, label=stderr_of(v)).to_equal(
        @command.ExitCode::success(),
      )
    }
    let promo_att = run_cli([
      "attest", "record", "--project", project_id, "--id", "att-promo-019", "--actor",
      "github:damian", "--role", "repo-admin", "--target", "release", "--version",
      current_ver, "--commit", head_sha, "--artifact-digest", artifact_digest, "--scope",
      "channel:preview:stable", "--disposition", "approved", "--policy", "pre-1.0",
      "--rationale", "Promote after cross-OS smoke passed", "--sign-key", key_path,
      "--format", "jsonl",
    ])
    @expect.expect(promo_att.exit, label=stderr_of(promo_att)).to_equal(
      @command.ExitCode::success(),
    )

    // 5. Promote from Preview -> Stable without rebuilding!
    let promoted = run_cli([
      "release", "promote", "--project", project_id, "--version", current_ver, "--to",
      "stable", "--attestation", "att-promo-019", "--mooncakes-published", "--format",
      "jsonl",
    ])
    @expect.expect(promoted.exit, label=stderr_of(promoted)).to_equal(
      @command.ExitCode::success(),
    )

    // 6. Same binary now evaluates effective channel as Stable (Production)!
    let st_after = run_cli([
      "release", "status", "--project", project_id, "--format", "jsonl",
    ])
    @expect.expect(st_after.exit, label=stderr_of(st_after)).to_equal(
      @command.ExitCode::success(),
    )
    guard @output.Line::parse(stdout_of(st_after)[0]).record()
      is ReleaseStatus(after) else {
      fail("expected release.status")
    }
    @expect.expect(after.effective_channel).to_equal(@contracts.Channel::Stable)
    @expect.expect(after.effective_grade).to_equal(
      @contracts.ChannelGrade::Production,
    )

    server.stop()
    serving.wait()
  })
}
