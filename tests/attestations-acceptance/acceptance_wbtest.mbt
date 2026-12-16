// End-to-end acceptance tests for `mission-control attest` CLI, unified server
// RPCs, versioned JSONL output records, host-side SSH signing against
// `origin/main:.config/mission-control-signers`, PrivatePath exclusion,
// digest-bound publication to `attest/<YYYY>`, append-only revocation, and
// fail-closed `InternalRpcOnly` tool exposure (Task 3.4).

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
impl @command.Launcher for RealServerLauncher with fn start(
  self,
  _name,
  _port,
  late~,
) {
  ignore(late)
  self.info()
}

///|
impl @command.Launcher for RealServerLauncher with fn start_desktop(
  self,
  _name,
  folder~,
  late~,
) {
  ignore((folder, late))
  self.info()
}

///|
impl @command.Launcher for RealServerLauncher with fn running(self, _base) {
  ignore(self)
  []
}

///|
impl @command.Launcher for RealServerLauncher with fn link(
  self,
  _server,
  _surface,
  _project,
) {
  self.server.address()
}

///|
impl @command.Launcher for RealServerLauncher with fn call(
  self,
  _server,
  name,
  request,
) {
  self.server.call_json(name, request) catch {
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
async fn run_git_checked(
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
fn cli_stdout(outcome : @command.Outcome) -> Array[String] {
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stdout(text) {
      out.push(text)
    }
  }
  out
}

///|
async test "end-to-end CLI attest record, list, show, verify, publish, revoke, and InternalRpcOnly exposure" {
  // 1. Verify fail-closed tool registry exposure (P2-4, Task 3.4).
  for ro_id in ["attest_list", "attest_show", "attest_verify"] {
    match @app.find_tool_spec(ro_id) {
      Some(spec) => {
        @expect.expect(spec.effect).to_equal(@app.ToolEffect::ReadOnly)
        @expect.expect(spec.exposure).to_equal(@app.ToolExposure::ExternalOnly)
      }
      None => fail("missing read-only tool \{ro_id}")
    }
  }
  for mut_id in ["attest_record", "attest_revoke", "attest_publish"] {
    match @app.find_tool_spec(mut_id) {
      Some(spec) => {
        @expect.expect(spec.effect).to_equal(@app.ToolEffect::AdminOrControl)
        @expect.expect(spec.exposure).to_equal(
          @app.ToolExposure::InternalRpcOnly,
        )
      }
      None => fail("missing mutating tool \{mut_id}")
    }
  }

  let platform = @server.machine_platform()
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-attest-e2e-")),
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
  ignore(run_git_checked(bare_dir, ["init", "--bare"], git_env))
  ignore(
    run_git_checked(
      temp_root.to_string(),
      ["clone", bare_dir, repo_dir],
      git_env,
    ),
  )
  ignore(run_git_checked(repo_dir, ["config", "user.name", "Owner"], git_env))
  ignore(
    run_git_checked(
      repo_dir,
      ["config", "user.email", "owner@example.com"],
      git_env,
    ),
  )

  // Generate a real temporary Ed25519 keypair and commit `.config/mission-control-signers` on `origin/main`.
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
  // Configure [state_store] enabled with the default canonical `__mission-control__` branch.
  @fs.write_file(
    repo_dir + "/mission-control.toml",
    @utf8.encode("[state_store]\nenabled = true\n"),
    create_mode=CreateOrTruncate,
  )
  ignore(run_git_checked(repo_dir, ["add", "."], git_env))
  ignore(run_git_checked(repo_dir, ["commit", "-m", "init"], git_env))
  ignore(run_git_checked(repo_dir, ["branch", "-M", "main"], git_env))
  ignore(run_git_checked(repo_dir, ["push", "-u", "origin", "main"], git_env))
  let head_sha = run_git_checked(repo_dir, ["rev-parse", "HEAD"], git_env)
    .trim()
    .to_owned()

  let instance = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": home_root.to_string(),
  }).instance(@app.InstanceName::dev())
  let ready = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(group => {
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
      title: Some(@app.ProjectTitle("Attest E2E")),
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

    // 2. Empty rationale is refused cleanly before writing anything.
    let bad_rec = run_cli([
      "attest", "record", "--project", project_id, "--id", "att-bad", "--actor",
      "github:Damian", "--commit", head_sha, "--scope", "smoke:macos", "--disposition",
      "waived", "--rationale", "   ", "--format", "jsonl",
    ])
    @expect.expect(bad_rec.exit != @command.ExitCode::success()).to_equal(true)

    // 3. Record a real SSH-signed attestation with mixed-case actor `github:Damian`.
    let rec1 = run_cli([
      "attest", "record", "--project", project_id, "--id", "att-e2e-1", "--actor",
      "github:Damian", "--role", "repo-admin", "--target", "commit", "--commit",
      head_sha, "--version", "0.19.0", "--scope", "smoke:macos", "--disposition",
      "waived", "--policy", "pre-1.0", "--rationale", "macOS runner starved pre-1.0",
      "--evidence", "https://github.com/moonrockz/mission-control/actions/runs/777",
      "--sign-key", key_path, "--format", "jsonl",
    ])
    @expect.expect(rec1.exit).to_equal(@command.ExitCode::success())
    let rec1_lines = cli_stdout(rec1)
    @expect.expect(rec1_lines.length()).to_equal(1)
    let rec1_parsed = @output.Line::parse(rec1_lines[0])
    @expect.expect(rec1_parsed.version().to_string()).to_equal("0.1.0")
    guard rec1_parsed.record() is AttestationRecord(rec1_view) else {
      fail("expected attestation.record JSONL line")
    }
    @expect.expect(rec1_view.attestation.actor.to_string()).to_equal(
      "github:damian",
    )

    // 4. Record a second signed attestation containing a host-local PrivatePath.
    let rec2 = run_cli([
      "attest", "record", "--project", project_id, "--id", "att-e2e-leaky", "--actor",
      "github:damian", "--commit", head_sha, "--scope", "smoke:windows", "--disposition",
      "waived", "--rationale", "local check", "--evidence", "/Users/damian/private/smoke.log",
      "--sign-key", key_path, "--format", "jsonl",
    ])
    @expect.expect(rec2.exit).to_equal(@command.ExitCode::success())

    // 5. Verify att-e2e-1 via CLI -> exits 0 with Active!
    let ver1 = run_cli([
      "attest", "verify", "--project", project_id, "--id", "att-e2e-1", "--format",
      "jsonl",
    ])
    @expect.expect(ver1.exit).to_equal(@command.ExitCode::success())
    let ver1_parsed = @output.Line::parse(cli_stdout(ver1)[0])
    guard ver1_parsed.record() is AttestationVerification(v1) else {
      fail("expected attestation.verification JSONL line")
    }
    @expect.expect(v1.status).to_equal(@app.WireAttestationStatus::Active)

    // 6. Preview publication excludes att-e2e-leaky (PrivatePath) and returns selection_digest.
    let prev = run_cli([
      "attest", "publish", "preview", "--project", project_id, "--format", "jsonl",
    ])
    @expect.expect(prev.exit).to_equal(@command.ExitCode::success())
    let prev_parsed = @output.Line::parse(cli_stdout(prev)[0])
    guard prev_parsed.record() is AttestationPublish(p_view) else {
      fail("expected attestation.publish JSONL line")
    }
    @expect.expect(p_view.eligible_ids.length()).to_equal(1)
    @expect.expect(p_view.eligible_ids[0].to_string()).to_equal("att-e2e-1")
    @expect.expect(p_view.excluded.length()).to_equal(1)
    @expect.expect(p_view.excluded[0].code).to_equal("PrivatePath")
    guard p_view.selection_digest is Some(sel_digest) else {
      fail("expected selection_digest in publish preview")
    }

    // 7. Confirm + Sync publishes att-e2e-1 to bare origin!
    let conf = run_cli([
      "attest",
      "publish",
      "confirm",
      "--project",
      project_id,
      "--digest",
      sel_digest.to_string(),
      "--format",
      "jsonl",
    ])
    @expect.expect(conf.exit).to_equal(@command.ExitCode::success())
    let synced = run_cli([
      "attest", "publish", "sync", "--project", project_id, "--format", "jsonl",
    ])
    @expect.expect(synced.exit).to_equal(@command.ExitCode::success())
    let synced_parsed = @output.Line::parse(cli_stdout(synced)[0])
    guard synced_parsed.record() is AttestationPublish(s_view) else {
      fail("expected attestation.publish JSONL line")
    }
    @expect.expect(s_view.outcome).to_equal("Confirmed")
    @expect.expect(s_view.published_count).to_equal(1)

    // 8. Append a signed Revoked attestation -> verify att-e2e-1 now fails closed as Revoked!
    let rev = run_cli([
      "attest", "revoke", "--project", project_id, "--id", "att-e2e-rev-1", "--replaces",
      "att-e2e-1", "--actor", "github:damian", "--role", "repo-admin", "--rationale",
      "superseded by full smoke pass", "--sign-key", key_path, "--format", "jsonl",
    ])
    @expect.expect(rev.exit).to_equal(@command.ExitCode::success())
    let ver2 = run_cli([
      "attest", "verify", "--project", project_id, "--id", "att-e2e-1", "--format",
      "jsonl",
    ])
    @expect.expect(ver2.exit).to_equal(@command.ExitCode::failure())
    let ver2_parsed = @output.Line::parse(cli_stdout(ver2)[0])
    guard ver2_parsed.record() is AttestationVerification(v2) else {
      fail("expected attestation.verification JSONL line")
    }
    @expect.expect(v2.status).to_equal(
      @app.WireAttestationStatus::Revoked(
        revoked_by=@app.WireAttestationId("att-e2e-rev-1"),
      ),
    )

    // 9. `attest list` still shows all 3 immutable records in audit history!
    let listed = run_cli([
      "attest", "list", "--project", project_id, "--format", "jsonl",
    ])
    @expect.expect(listed.exit).to_equal(@command.ExitCode::success())
    @expect.expect(cli_stdout(listed).length()).to_equal(3)

    server.stop()
    serving.wait()
  })
}
