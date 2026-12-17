///|
let setup_assist_charter = "---\ntype: Product\ntitle: Moonbase\ndescription: Public knowledge and reusable resources for Moonrockz.\nowner: moonrockz\n---\n\nNot part of the packet.\n"

///|
async fn setup_assist_workspace(root : String) -> Unit {
  write_workspace_file(
    root, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Library\n---\n",
  )
  write_workspace_file(
    root, "kb/products/moonbase/product.md", setup_assist_charter,
  )
  write_workspace_file(
    root, "README.md", "[Charter](./kb/products/moonbase/product.md#what)\n\nOther private text.",
  )
}

///|
async test "Assist setup verifies actual Markdown links, treats missing evidence conservatively and rejects a stale draft" {
  with_workspace_app("setup-evidence", setup_assist_workspace, async fn(
    app,
    ws,
    root,
  ) {
    let request : @app.SetupAssistRequest = {
      project: Some(ws.project),
      workspace: Some(ws.workspace),
      action: Inspect,
    }
    app.bump_workspace_generation(ws.workspace)
    let offer = app.setup_assist(request)
    let (_, pending) = app.take_workspace_generation(ws.workspace)
    @expect.expect(pending).to_be_true()
    guard offer.report.catalog is [product] && product.name == "Moonbase" else {
      fail("Expected a single Studio product")
    }
    let file = "kb/products/moonbase/product.md"
    let false_refs = "![Image](\{file})\n\n`[Code](\{file})`\n\n[Site](https://example.test/\{file})"
    @expect.expect_all(s => {
      s.expect(offer.readme).to_equal([0])
      s.expect(offer.providers.is_empty()).to_be_true()
      s.expect(offer.notice is Some(_)).to_be_true()
      s
      .expect(
        setup_readme_products(false_refs, offer.report.catalog).is_empty(),
      )
      .to_be_true()
    })
    let recheck = { ..request, action: Recheck(offer.stamp), }
    ignore(app.setup_assist(recheck))
    write_workspace_file(root, "README.md", false_refs)
    let stale = (Some(app.setup_assist(recheck)) catch { _ => None }) is None
    let updated = app.setup_assist(request)
    let saved = @fs.exists(app.folder.file("setup.json"))
    @expect.expect_all(s => {
      s.expect(stale).to_be_true()
      s.expect(updated.readme.is_empty()).to_be_true()
      s.expect(saved).to_be_false()
    })
  })
}

///|
async test "Assist setup skips oversized, linked and nonregular README evidence" {
  with_folder("setup-readme-", async fn(dir) {
    let folder = real_path(@core.FolderPath(dir, test_platform()))
    let path = folder.child("README.md").to_string()
    @fs.write_file(path, "x".repeat(65537))
    let large = setup_readme_bytes(folder)
    @expect.expect(large is None).to_be_true()
    @fs.remove(path)
    @fs.mkdir(path)
    let directory = setup_readme_bytes(folder)
    @expect.expect(directory is None).to_be_true()
    @fs.rmdir(path)
    if !(test_platform() is Windows) {
      with_folder("setup-outside-", async fn(other) {
        let target = below(other, "private")
        @fs.write_file(target, "external")
        @fs.symlink(target~, path)
        let linked = setup_readme_bytes(folder)
        @expect.expect(linked is None).to_be_true()
        @fs.remove(path)
      })
      guard @process.run("mkfifo", [path]) == 0 else {
        fail("Cannot create test FIFO")
      }
      let fifo = @async.with_timeout(60000, () => setup_readme_bytes(folder))
      @expect.expect(fifo is None).to_be_true()
      @fs.remove(path)
    }
  })
}

///|
async test "Assist setup refuses each managed policy file or directory" {
  with_folder("setup-policy-", async fn(dir) {
    let root = @core.FolderPath(dir, test_platform())
    let empty = assist_policy_files_absent(root)
    @expect.expect(empty).to_be_true()
    for
      name in [
        "managed-settings.json", "managed-mcp.json", "managed-settings.d",
      ] {
      let path = root.child(name).to_string()
      if name == "managed-settings.d" {
        @fs.mkdir(path)
      } else {
        @fs.write_file(path, "{}")
      }
      let absent = assist_policy_files_absent(root)
      @expect.expect(absent).to_be_false()
      if name == "managed-settings.d" {
        @fs.rmdir(path)
      } else {
        @fs.remove(path)
      }
    }
  })
}

///|
test "Assist setup requires consistent kernel identity even without WSL markers" {
  let wsl = "6.6.87.2-microsoft-standard-WSL2"
  let linux = "6.8.0-52-generic"
  let build = "Linux version " + linux + " (test)"
  @expect.expect_all(s => {
    s
    .expect(linux_assist_host(linux, build, false) is Some(NativeLinux))
    .to_be_true()
    s.expect(linux_assist_host(linux, build, true) is Some(Wsl)).to_be_true()
    s
    .expect(
      linux_assist_host(wsl, "Linux version " + wsl + " (test)", false)
      is Some(Wsl),
    )
    .to_be_true()
    s
    .expect(linux_assist_host(linux, build + " Microsoft", false) is Some(Wsl))
    .to_be_true()
    for invalid in ["", "unknown", "6.12", wsl] {
      s.expect(linux_assist_host(invalid, build, false) is None).to_be_true()
    }
    s.expect(linux_assist_host(linux, "", true) is None).to_be_true()
  })
}

///|
test "Assist setup requires the actual Windows drive and an unambiguous policy probe" {
  let drive = "22 18 0:42 / /mnt/c rw - 9p drvfs rw,aname=drvfs;path=C:\\;uid=1000"
  @expect.expect_all(s => {
    s.expect(assist_windows_mount(drive)).to_be_true()
    for other in ["/mnt/C", "/MNT/c"] {
      let other_mount = drive.replace_all(old="/mnt/c", new=other)
      s.expect(assist_windows_mount(other_mount)).to_be_false()
      s.expect(assist_windows_mount(other_mount + "\n" + drive)).to_be_false()
    }
    s
    .expect(assist_windows_mount("22 18 0:42 / /mnt/c rw - drvfs C:\\ rw"))
    .to_be_true()
    s
    .expect(assist_windows_mount("22 18 0:42 / /mnt/c rw - ext4 /dev/loop0 rw"))
    .to_be_false()
    s
    .expect(
      assist_windows_mount(
        drive + "\n22 18 0:42 / /mnt/c/Windows rw - tmpfs tmpfs rw",
      ),
    )
    .to_be_false()
    s
    .expect(assist_windows_absent(Some((0, "policy-absent-v1", ""))))
    .to_be_true()
    for
      failure in [
        None,
        Some((0, "", "")),
        Some((0, "policy-absent-v1", "warning")),
        Some((1, "policy-absent-v1", "")),
        Some((0, "policy-absent-v1\n", "")),
      ] {
      s.expect(assist_windows_absent(failure)).to_be_false()
    }
  })
}

///|
test "Assist setup blocks wrappers and Windows interop for the provider" {
  @expect.expect_all(s => {
    s.expect(assist_native_image(Linux, "claude", b"\x7fELF")).to_be_true()
    s
    .expect(assist_native_image(MacOs, "claude", b"\xcf\xfa\xed\xfe"))
    .to_be_true()
    s.expect(assist_native_image(Windows, "claude.exe", b"MZxx")).to_be_true()
    s.expect(assist_native_image(Windows, "claude.cmd", b"MZxx")).to_be_false()
    s.expect(assist_native_image(Linux, "claude.exe", b"MZxx")).to_be_false()
    for platform in [@core.Platform::MacOs, Linux, Windows] {
      s.expect(assist_native_image(platform, "claude", b"#!/b")).to_be_false()
    }
  })
}

///|
/// A Windows TEMP can grant Modify to unrelated principals. Protect only
/// newly created, empty test directories, never the runner's TEMP itself.
async fn prepare_assist_fixture_parent(parent : @core.FolderPath) -> Unit {
  guard parent.platform() is Windows else { return }
  let private_parent =
    #|$ErrorActionPreference='Stop'
    #|$path=$env:MC_ASSIST_SCRATCH
    #|if ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) {exit 2}
    #|if ([IO.Directory]::GetFileSystemEntries($path).Length) {exit 2}
    #|$me=[Security.Principal.WindowsIdentity]::GetCurrent().User
    #|$acl=[Security.AccessControl.DirectorySecurity]::new()
    #|$acl.SetAccessRuleProtection($true,$false)
    #|$acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($me,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
    #|[IO.Directory]::SetAccessControl($path,$acl)
    #|[Console]::Write('prepared')
  guard assist_windows_command(NativeWindows, [], private_parent, Some(parent))
    is Some((0, "prepared", "")) else {
    fail("Could not prepare a private fixture parent")
  }
}

///|
async fn App::prepare_assist_fixture_scratch(self : App) -> Unit {
  guard test_platform() is Windows else { return }
  let root = @core.FolderPath(self.folder.path(), Windows)
  ensure_private_folder(root.to_string())
  let scratch = root.child("assist-scratch")
  @fs.mkdir(scratch.to_string())
  prepare_assist_fixture_parent(scratch)
}

///|
async fn offline_assist_provider(bin : String) -> String {
  let platform = test_platform()
  let dir = @core.FolderPath(bin, platform)
  prepare_assist_fixture_parent(dir)
  let exe = dir
    .child(if platform is Windows { "claude.exe" } else { "claude" })
    .to_string()
  guard @agent_common.find_executable(
      "bun",
      @agent_common.host_env_map(),
      agent_host_platform(platform),
    )
    is Some(bun) else {
    fail("The test needs the pinned Bun compiler")
  }
  let source = "tests/launch-browser/fixtures/assist-provider.js"
  let cwd = @core.FolderPath(@env.current_dir().unwrap_or(""), platform)
  let fixture = if @fs.exists(source) { source } else { "../../" + source }
  let content = @fs.read_file(
    @core.FolderPath::resolve(fixture, cwd).to_string(),
  ).text()
  // Mark even a help or version probe. The test can hold the probe or
  // turn open while the saved preference changes.
  let barrier =
    #|import { existsSync, writeFileSync } from "node:fs";
    #|const phase = ["--help", "--version"].includes(process.argv[2]) ? ".probe" : ".turn";
    #|writeFileSync(process.execPath + phase, "");
    #|while (existsSync(process.execPath + phase + ".hold")) await Bun.sleep(10);
  @fs.write_file(dir.child("fixture.js").to_string(), barrier + "\n" + content)
  let tmp = dir.child("tmp")
  @fs.mkdir(tmp.to_string())
  let (code, _, err) = @process.collect_output(
    bun.as_string(),
    [
      "build", "--compile", "--no-compile-autoload-dotenv", "--no-compile-autoload-bunfig",
      "fixture.js", "--outfile", exe,
    ],
    inherit_env=false,
    extra_env=restricted_env(tmp),
    cwd=bin,
    no_console_window=true,
  )
  guard code == 0 else { fail("Cannot compile test double: " + err.text()) }
  exe
}

///|
async fn App::setup_fixture_app(
  original : App,
  bin : String,
  root : String,
) -> App {
  original.prepare_assist_fixture_scratch()
  let app = {
    ..original,
    host_env: {
      ..original.host_env,
      env_vars: [
        (
          "PATH",
          bin + (if test_platform() is Windows { ";" } else { ":" }) + root,
        ),
        ("ANTHROPIC_API_KEY", "synthetic-for-offline-test"),
        ("OPENAI_API_KEY", "other-provider"),
        ("MISSION_CONTROL_HOME", "private-instance"),
        ("HOME", "private-home"),
        ("TMPDIR", root),
        ("SENTINEL", "host-variable"),
      ],
    },
  }
  app.with_claude_fixture_host()
}

///|
/// Each scenario launches multiple probes and turns. Windows checks policy
/// and protects each scratch directory in separate processes. Bound the whole
/// fixture independently of each probe, turn and cancellation deadline.
async fn with_setup_processes(
  run : async (App, @app.WorkspaceRef, String) -> Unit,
) -> Unit {
  with_workspace_app(
    "private-checkout",
    setup_assist_workspace,
    run,
    fixture_timeout_ms=300_000,
  )
}

///|
async test "Assist setup native host does not start a session or submit credentials, paths, deselected sources or existing answers" {
  with_folder("setup-provider-", async fn(bin) {
    let exe = offline_assist_provider(bin)
    with_setup_processes(async fn(original, ws, root) {
      let app = original.setup_fixture_app(bin, root)
      let request : @app.SetupAssistRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Inspect,
      }
      let trusted = @core.FolderPath(bin, test_platform())
      let config = trusted.child("mission-control.toml").to_string()
      let passthrough =
        #|[agents.providers.claude]
        #|env_passthrough = ["CLAUDE_CODE_USE_BEDROCK", "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "ANTHROPIC_MODEL"]
      @fs.write_file(config, passthrough)
      let inherited_app = {
        ..app,
        host_env: {
          ..bedrock_fixture([
            ("PATH", bin),
            ("AWS_ACCESS_KEY_ID", "fixture-id"),
            ("AWS_SECRET_ACCESS_KEY", "fixture-secret"),
          ]),
          user_config_dir: Some(trusted),
        },
      }
      let inherited_app = inherited_app.with_claude_fixture_host()
      let inherited = inherited_app.setup_assist(request)
      let checked = inherited_app.setup_assist({
        ..request,
        action: Recheck(inherited.stamp),
      })
      let unreviewed = { ..inherited.initial_selection(), sources: [], }
      let rejected = inherited_app.setup_refused(request, Suggest(unreviewed))
      @fs.remove(config)
      let invalidated = inherited_app.setup_refused(
        request,
        Recheck(inherited.stamp),
      )
      @expect.expect_all(s => {
        s.expect(inherited.usage).to_equal(Some(ExistingConnection))
        s.expect(inherited.guided).to_be_false()
        s.expect(inherited.providers).to_equal(["claude"])
        s.expect(inherited.notice).to_equal(None)
        s.expect(checked).to_equal(inherited)
        s.expect(rejected).to_be_true()
        s.expect(invalidated).to_be_true()
      })
      let unset = app.setup_assist(request)
      let forged = { ..unset.initial_selection(), provider: "claude", }
      let denied = app.setup_refused(request, Suggest(forged))
      let initial = app.claude_preferences(ReadPreferences)
      let subscription = app.claude_preferences(
        SaveMethod(Subscription, initial.revision),
      )
      let guided = app.setup_assist(request)
      let guided_denied = app.setup_refused(
        request,
        Suggest({ ..forged, stamp: guided.stamp, }),
      )
      let saved = app.claude_preferences(
        SaveMethod(ApiKey, subscription.revision),
      )
      let stale_guided = app.setup_refused(
        request,
        Suggest({ ..forged, stamp: guided.stamp, }),
      )
      let setup_path = app.folder.file("setup.json")
      let before = @fs.read_file(setup_path).binary()
      let offer : @app.SetupAssistOffer = @json.from_json(
        app.call(@app.setup_assist.name(), ToJson::to_json(request)),
      )
      guard offer.providers is ["claude"] && offer.notice is None else {
        fail("Expected Claude provider")
      }
      let current = app.setup_assist({
        ..request,
        action: Recheck(offer.stamp),
      })
      let selected = offer.initial_selection().toggle("readme")
      let bad : @app.SetupAssistSelection = {
        ..selected,
        work: "token=do-not-send",
      }
      let refused = app.setup_refused(request, Suggest(bad))
      let sent = @fs.exists(exe + ".stdin")
      let probed = @fs.exists(exe + ".probe")
      let result = app.setup_assist({ ..request, action: Suggest(selected), })
      let args = @fs.read_file(exe + ".args").text()
      let cwd = @fs.read_file(exe + ".cwd").text().trim().to_owned()
      let env = @fs.read_file(exe + ".env").text()
      let input = @fs.read_file(exe + ".stdin").text()
      let after = @fs.read_file(setup_path).binary()
      let qualified = @fs.exists(exe + ".probe")
      let nonce = @fs.exists(app.folder.file("agent-run.nonce"))
      let scratch_exists = @fs.exists(cwd)
      let packet = args + env + cwd + input
      @expect.expect_all(s => {
        s.expect(unset.usage).to_equal(None)
        s.expect(unset.providers.is_empty()).to_be_true()
        s.expect(unset.notice is Some(_)).to_be_true()
        s.expect(denied).to_be_true()
        s.expect(guided.guided).to_be_true()
        s.expect(guided.providers.is_empty()).to_be_true()
        s.expect(guided_denied).to_be_true()
        s.expect(stale_guided).to_be_true()
        s.expect(offer.usage).to_equal(Some(ApiKey))
        s.expect(offer.guided).to_be_false()
        s.expect(offer.host).to_equal(saved.host)
        s.expect(current).to_equal(offer)
        s.expect(probed).to_be_false()
        s.expect(qualified).to_be_true()
        s.expect(refused).to_be_true()
        s.expect(sent).to_be_false()
        s.expect(result.picks).to_equal(["product-0", "owner-0"])
        s.expect(result.notice is Some(_)).to_be_true()
        s
        .expect(args.contains("--tools\n\n--bare\n--no-session-persistence\n"))
        .to_be_true()
        s.expect(args.contains("--mcp-config")).to_be_false()
        s.expect(args.contains("--system-prompt\n")).to_be_true()
        s.expect(args.contains("--append-system-prompt")).to_be_false()
        if test_platform() is Windows {
          s.expect(env.contains("PATH=C:\\Windows\\System32\n")).to_be_true()
          s.expect(env.contains("APPDATA=" + cwd)).to_be_true()
        } else {
          s.expect(env.contains("PATH=/usr/bin:/bin\n")).to_be_true()
        }
        s.expect(env.contains("OPENAI_API_KEY")).to_be_false()
        s.expect(env.contains("SENTINEL")).to_be_false()
        s.expect(args.contains("product-0")).to_be_false()
        s.expect(input.contains("product-0")).to_be_true()
        s.expect(cwd.contains("assist-scratch")).to_be_true()
        s.expect(env.contains("TMPDIR=" + cwd)).to_be_true()
        for
          forbidden in [
            "private-checkout", "private-instance", "private-home", "other-provider",
            "host-variable", "README.md", "moonrockz", "Moonbase", "Other private text",
            "do-not-send", "agent-run.nonce",
          ] {
          s.expect(packet.contains(forbidden)).to_be_false()
        }
        s.expect(after).to_equal(before)
        s.expect(nonce).to_be_false()
        s.expect(app.agents.store.val is None).to_be_true()
        s.expect(scratch_exists).to_be_false()
      })
      for
        name in [
          "--system-prompt", "--tools", "--bare", "--no-session-persistence", "--strict-mcp-config",
        ] {
        @fs.write_file(exe + ".missing", name)
        let fresh = app.setup_assist(request)
        let missing_flag = app.setup_refused(
          request,
          Suggest({ ..selected, stamp: fresh.stamp, }),
        )
        @expect.expect(missing_flag).to_be_true()
      }
      @fs.remove(exe + ".missing")
      @fs.write_file(exe + ".failure", "billing_error")
      let billing = app.restricted_assist_result(
        Some(ws),
        ActiveAgentTurn::new(),
        Some(setup_input([], selected)),
        () => (),
      )
      @expect.expect(billing is Err(Billing)).to_be_true()
      @fs.remove(exe + ".failure")
      @fs.write_file(exe + ".exit", "")
      let failed = app.restricted_assist_result(
        Some(ws),
        ActiveAgentTurn::new(),
        Some(setup_input([], selected)),
        () => (),
      )
      @expect.expect(failed is Err(ProviderFailed)).to_be_true()
      @fs.remove(exe + ".exit")
      for name in ["Read", "orphan-delta", "StructuredOutput"] {
        @fs.write_file(exe + ".tool", name)
        let result = app.restricted_assist_result(
          Some(ws),
          ActiveAgentTurn::new(),
          Some(setup_input([], selected)),
          () => (),
        )
        if name == "StructuredOutput" {
          @expect.expect(result is Ok(Some(_))).to_be_true()
        } else {
          @expect.expect(result is Err(ProviderFailed)).to_be_true()
        }
      }
      @fs.remove(exe + ".tool")
    })
  })
}

///|
async test "Assist setup native host cancels a pending turn and invalidates consent during probe and dispatch" {
  with_folder("setup-provider-", async fn(bin) {
    let exe = offline_assist_provider(bin)
    with_setup_processes(async fn(original, ws, root) {
      let app = original.setup_fixture_app(bin, root)
      let request : @app.SetupAssistRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Inspect,
      }
      let initial = app.claude_preferences(ReadPreferences)
      ignore(app.claude_preferences(SaveMethod(ApiKey, initial.revision)))
      let offer = app.setup_assist(request)
      let selected = offer.initial_selection().toggle("readme")
      let result = app.setup_assist({ ..request, action: Suggest(selected), })
      let separate = app.setup_assist(request)
      @fs.write_file(exe + ".wait", "")
      @async.with_task_group(group => {
        let pending = group.spawn(() => {
          try {
            ignore(
              app.setup_assist({
                ..request,
                action: Suggest({ ..selected, stamp: separate.stamp, }),
              }),
            )
            false
          } catch {
            Refusal(reason) =>
              reason == AssistUnavailable::RequestCancelled.notice()
          }
        })
        @async.with_timeout(60000, () => {
          while !@fs.exists(exe + ".started") {
            if pending.try_wait() is Some(_) {
              fail("The cancellation request ended before the provider started")
            }
            @async.sleep(10)
          }
        })
        ignore(
          app.setup_assist({
            ..request,
            action: CancelSetupAssist(separate.stamp),
          }),
        )
        // Start the watchdog only after the double acknowledges startup.
        // The 40-second provider timeout must never count as cancellation.
        let cancelled = @async.with_timeout(15000, () => pending.wait())
        @expect.expect_all(s => {
          s.expect(cancelled).to_be_true()
          s.expect(app.agents.active_turns.is_empty()).to_be_true()
          s
          .expect(app.agents.setup_offers.contains(separate.stamp))
          .to_be_false()
          s.expect(app.agents.setup_offers.contains(result.stamp)).to_be_true()
        })
      })
      write_workspace_file(
        root,
        "kb/products/moonbase/product.md",
        setup_assist_charter.replace_all(old="Moonbase", new="Changed"),
      )
      let stale = app.setup_refused(request, Recheck(result.stamp))
      @expect.expect(stale).to_be_true()
      @fs.remove(exe + ".wait")
      for phase in [".probe", ".turn"] {
        let marker = exe + phase
        @fs.remove(marker)
        @fs.write_file(marker + ".hold", "")
        let preview = app.setup_assist(request)
        let input_before = @fs.read_file(exe + ".stdin").binary()
        @async.with_task_group(group => {
          let pending = group.spawn(() => {
            app.setup_refused(request, Suggest(preview.initial_selection()))
          })
          @async.with_timeout(60000, () => {
            while !@fs.exists(marker) {
              if pending.try_wait() is Some(_) {
                fail("The provider ended before the " + phase + " barrier")
              }
              @async.sleep(10)
            }
          })
          let start = app.claude_preferences(ReadPreferences)
          let other = app.claude_preferences(
            SaveMethod(Subscription, start.revision),
          )
          ignore(app.claude_preferences(SaveMethod(ApiKey, other.revision)))
          @fs.remove(marker + ".hold")
          let rejected = pending.wait()
          @expect.expect_all(s => {
            s.expect(rejected).to_be_true()
            s
            .expect(app.agents.setup_offers.contains(preview.stamp))
            .to_be_false()
          })
        })
        let input_after = @fs.read_file(exe + ".stdin").binary()
        @expect.expect(input_after == input_before).to_equal(phase == ".probe")
      }
    })
  })
}

///|
async test "Assist setup CLI posts privately without a repository and cancellation revokes only its own stamp" {
  with_place(async fn(place) {
    let isolated = {
      ..place,
      machine: {
        ..place.machine,
        host_env: @core.HostEnv::empty(test_platform()),
      },
    }
    isolated.serve(isolated.options(), (running, _) => {
      let request : @app.SetupAssistRequest = {
        project: None,
        workspace: None,
        action: Inspect,
      }
      let first = running.call(@app.setup_assist, request)
      let second = running.call(@app.setup_assist, request)
      let unauthenticated = send(running.port, "POST /api/setup/assist", headers=[
        ("Content-Type", "application/json"),
      ])
      let cross_origin = send(running.port, "POST /api/setup/assist", headers=[
        secret_of(running),
        ("Content-Type", "application/json"),
        ("Origin", "https://example.test"),
      ])
      let query = control_call(
        running,
        @app.setup_assist.name(),
        ToJson::to_json(request),
      )
      ignore(
        running.call(@app.setup_assist, {
          ..request,
          action: CancelSetupAssist(first.stamp),
        }),
      )
      let late = (Some(
          running.call(@app.setup_assist, {
            ..request,
            action: Suggest(first.initial_selection()),
          }),
        ) catch {
          _ => None
        })
        is None
      let current = running.call(@app.setup_assist, {
        ..request,
        action: Recheck(second.stamp),
      })
      @expect.expect_all(s => {
        s.expect(first.stamp != second.stamp).to_be_true()
        s.expect(first.report.workspace is None).to_be_true()
        s.expect(first.providers.is_empty()).to_be_true()
        s.expect(query.status).to_equal(400)
        s.expect(unauthenticated.status).to_equal(403)
        s.expect(cross_origin.status).to_equal(403)
        s.expect(late).to_be_true()
        s.expect(current.stamp).to_equal(second.stamp)
      })
    })
  })
}

///|
async test "Assist setup requests fresh pooled product reads without consuming pending refreshes" {
  with_workspace_app("setup-worker", setup_assist_workspace, async fn(
    app,
    ws,
    root,
  ) {
    let request : @app.SetupAssistRequest = {
      project: Some(ws.project),
      workspace: Some(ws.workspace),
      action: Inspect,
    }
    @async.with_task_group(group => {
      let driver = FakeWorkerDriver::new(ApplicationRefusal)
      let pool = WorkerPool(
        group,
        driver as &WorkerDriver,
        app_version=app.version.to_string(),
      )
      app.worker_pool.val = Some(pool)
      let refused = app.setup_assist(request)
      let cancelled = app.setup_assist({
        ..request,
        action: CancelSetupAssist(refused.stamp),
      })
      ignore(
        app.list_products(ws) catch {
          Refusal(reason) => @app.WorkspaceProducts::Unavailable(reason)
        },
      )
      pool.shutdown()
      app.worker_pool.val = None
      @expect.expect_all(s => {
        s.expect(refused.report.catalog.is_empty()).to_be_true()
        s.expect(cancelled.stamp).to_equal(refused.stamp)
        s.expect(cancelled.report.project is None).to_be_true()
        s.expect(cancelled.report.data).to_equal(@app.SetupData::empty())
        s
        .expect(driver.requests.map(req => req.op))
        .to_equal([ListProducts, ListProducts])
        s
        .expect(driver.requests.map(req => req.force_rehash))
        .to_equal([true, false])
        s.expect(app.in_process_cache.stats.product_bundle_loads).to_equal(0)
      })
    })
    @async.with_task_group(group => {
      let driver = InMemoryPipeWorkerDriver::{
        group,
        app_version: app.version.to_string(),
        frame_limit: @core.FrameByteLimit::default(),
        next_pid: Ref(9201),
      }
      let pool = WorkerPool(
        group,
        driver as &WorkerDriver,
        app_version=app.version.to_string(),
      )
      app.worker_pool.val = Some(pool)
      app.bump_workspace_generation(ws.workspace)
      let offer = app.setup_assist(request)
      let pending = app.workspace_refresh(ws.workspace).pending
      ignore(app.list_products(ws))
      let consumed = !app.workspace_refresh(ws.workspace).pending
      write_workspace_file(
        root,
        "kb/products/moonbase/product.md",
        setup_assist_charter.replace_all(old="Moonbase", new="Otherone"),
      )
      let stale = (Some(
          app.setup_assist({ ..request, action: Recheck(offer.stamp), }),
        ) catch {
          _ => None
        })
        is None
      pool.shutdown()
      app.worker_pool.val = None
      @expect.expect_all(s => {
        s
        .expect(offer.report.catalog.map(product => product.name))
        .to_equal(["Moonbase"])
        s.expect(pending).to_be_true()
        s.expect(consumed).to_be_true()
        s.expect(stale).to_be_true()
        s.expect(app.in_process_cache.stats.product_bundle_loads).to_equal(0)
      })
    })
  })
}

///|
test "Assist setup rejects trusted configuration that widens access" {
  let config : @core.AgentsConfigResult = {
    trusted: @core.AgentsTrustedConfig::default(),
    advisory: @core.AgentsAdvisoryConfig::empty(),
    diagnostics: [],
    problems: [],
  }
  let provider = @core.AgentProviderConfig::default()
  @expect.expect_all(s => {
    s.expect(restricted_config(config)).to_be_true()
    for
      invalid in [
        { ..provider, enabled: false, },
        { ..provider, extra_args: ["--resume"], },
        { ..provider, env_passthrough: ["NODE_OPTIONS"], },
        { ..provider, mcp_mode: Some(Required), },
      ] {
      s
      .expect(
        restricted_config({
          ..config,
          trusted: { ..config.trusted, providers: [("claude", invalid)], },
        }),
      )
      .to_be_false()
    }
  })
}

///|
async test "Assist setup refuses endpoint overrides, missing keys and storage in the checkout before a request" {
  with_workspace_app("setup-refusal", setup_assist_workspace, async fn(
    app,
    ws,
    root,
  ) {
    let endpoint = {
      ..app,
      host_env: {
        ..app.host_env,
        env_vars: [("Anthropic_Base_Url", "https://private.example.invalid")],
      },
    }
    let unavailable = endpoint.restricted_assist_result(
      Some(ws),
      ActiveAgentTurn::new(),
      None,
      () => (),
    )
    let empty = { ..app, host_env: { ..app.host_env, env_vars: [], }, }
    let missing = empty.restricted_assist_result(
      Some(ws),
      ActiveAgentTurn::new(),
      None,
      () => (),
    )
    let path = @core.FolderPath(root, test_platform())
    let storage = verify_assist_storage_and_scratch_on_machine(
      app.machine,
      path.child("store").to_string(),
      path,
      Map([]),
      [path],
    )
    @expect.expect_all(s => {
      s.expect(unavailable is Err(UnsupportedEndpoint)).to_be_true()
      s.expect(missing is Err(MissingCredential)).to_be_true()
      s.expect(storage is Err(_)).to_be_true()
      s
      .expect(
        AssistUnavailable::UnsupportedEndpoint
        .notice()
        .contains("private.example"),
      )
      .to_be_false()
    })
  })
}

///|
async test "Assist setup native host protects a new Windows directory and refuses a permissive parent" {
  // Only Windows has NTFS ACLs and ignores the requested 0700 mode.
  guard test_platform() is Windows else { return }
  with_folder("assist-acl-", async fn(bin) {
    let parent = @core.FolderPath(bin, Windows).child("parent")
    let child = parent.child("new")
    @fs.mkdir(parent.to_string())
    prepare_assist_fixture_parent(parent)
    @fs.mkdir(child.to_string())
    let secured = restrict_assist_directory(child, [])
    @expect.expect(secured).to_be_true()
    let expose_parent =
      #|$ErrorActionPreference='Stop'
      #|$path=$env:MC_ASSIST_SCRATCH
      #|$all=[Security.Principal.SecurityIdentifier]::new('S-1-1-0')
      #|$acl=[IO.Directory]::GetAccessControl($path)
      #|$acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($all,'DeleteSubdirectoriesAndFiles','Allow'))
      #|[IO.Directory]::SetAccessControl($path,$acl)
      #|[Console]::Write('exposed')
    let exposed = assist_windows_command(
      NativeWindows,
      [],
      expose_parent,
      Some(parent),
    )
    guard exposed is Some((0, "exposed", "")) else {
      fail("Could not exercise an unsafe parent")
    }
    let refused = !restrict_assist_directory(child, [])
    @expect.expect(refused).to_be_true()
  })
}

///|
async test "Assist setup binds multiple anonymous Studio picks to current paths and does not retry a changed owner" {
  with_folder("association-provider-", async fn(bin) {
    let exe = offline_assist_provider(bin)
    @fs.write_file(exe + ".associations", "")
    with_setup_processes(async fn(original, ws, root) {
      let app = original.setup_fixture_app(bin, root)
      let request : @app.SetupAssistRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Inspect,
      }
      let initial = app.claude_preferences(ReadPreferences)
      ignore(app.claude_preferences(SaveMethod(ApiKey, initial.revision)))
      let saved = app.folder.file("setup.json")
      let before = @fs.read_file(saved).binary()
      write_workspace_file(
        root, "kb/suite.md", "---\ntype: Product Suite\ntitle: Private Suite\nproducts: [/products/moonbase/product.md]\n---\n",
      )
      let component = "---\ntype: Component\ntitle: Private Library\nproduct: /suite.md\n---\n"
      write_workspace_file(root, "kb/library.md", component)
      write_workspace_file(root, "README.md", "[Library](kb/library.md)\n")
      let offer = app.setup_assist(request)
      let selected = offer.initial_selection()
      let response = app.setup_assist({ ..request, action: Suggest(selected), })
      let advice = response.review(selected)
      let packet = @fs.read_file(exe + ".stdin").text()
      let report = response.report
      guard advice is [_, _, _] &&
        advice.iter().find_first(item => item.evidence == "kb/library.md")
        is Some(row) &&
        row.choice is Link(library, None) else {
        fail("Expected one link per Studio document with its own citation")
      }
      let original_path = report.resolve_products([library])
      ignore(app.setup_assist({ ..request, action: Recheck(response.stamp), }))
      write_workspace_file(
        root,
        "kb/library.md",
        component.replace_all(
          old="/suite.md",
          new="/products/moonbase/product.md",
        ),
      )
      let changed = app.setup_refused(request, Recheck(response.stamp))
      let replay = app.setup_refused(request, Suggest(selected))
      let fresh = app.setup_assist(request)
      let current_path = fresh.report.resolve_products([library])
      let after = @fs.read_file(saved).binary()
      let sent = @fs.read_file(exe + ".stdin").text()
      @expect.expect_all(s => {
        s
        .expect(response.picks)
        .to_equal(["product-0", "product-1", "product-2"])
        s.expect(response.notice is Some(_)).to_be_true()
        s.expect(advice.iter().any(item => item.selected)).to_be_false()
        s.expect(row.detail.contains("README.md")).to_be_true()
        s.expect(row.preview(report).contains("Private Suite")).to_be_true()
        s.expect(original_path.products.length()).to_equal(1)
        s.expect(current_path.products).to_equal(original_path.products)
        s.expect(original_path.paths[0].items.length()).to_equal(3)
        s.expect(current_path.paths[0].items.length()).to_equal(2)
        s.expect(changed).to_be_true()
        s.expect(replay).to_be_true()
        s.expect(after).to_equal(before)
        s.expect(sent).to_equal(packet)
        for fact in ["Product Suite", "Component", "README.md"] {
          s.expect(packet.contains(fact)).to_be_true()
        }
        for
          hidden in [
            "Private Suite", "Private Library", "Moonbase", "moonrockz", "kb/", "library.md",
            "suite.md", "private-checkout",
          ] {
          s.expect(packet.contains(hidden)).to_be_false()
        }
      })
    })
  })
}
