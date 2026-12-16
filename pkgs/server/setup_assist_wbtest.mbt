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
async test "Assist setup refuses managed policy, Windows registry and WSL" {
  with_folder("setup-policy-", async fn(dir) {
    let path = @core.FolderPath(dir, test_platform()).child(
      "managed-settings.json",
    )
    let absent = setup_policy_absent(path)
    @fs.write_file(path.to_string(), "{}")
    let present = setup_policy_absent(path)
    let windows = setup_unmanaged_host(@core.HostEnv::empty(Windows))
    let wsl = setup_unmanaged_host({
      ..@core.HostEnv::empty(Linux),
      env_vars: [("WSL_DISTRO_NAME", "example")],
    })
    @expect.expect_all(s => {
      s.expect(absent).to_be_true()
      s.expect(present).to_be_false()
      s.expect(windows).to_be_false()
      s.expect(wsl).to_be_false()
    })
  })
}

///|
async test "Assist setup does not start a session or submit credentials, paths, deselected sources or existing answers" {
  // This fixture is a POSIX executable. Provider-independent tests also run on Windows.
  if test_platform() is Windows {
    return
  }
  with_folder("setup-provider-", async fn(bin) {
    let exe = below(bin, "claude")
    let script =
      #|#!/bin/sh
      #|case "$1" in
      #|  --version) echo 'claude 2-test'; exit 0 ;;
      #|  --help) echo '--restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --json-schema --bare --no-session-persistence --system-prompt'; exit 0 ;;
      #|esac
      #|printf '%s\n' "$@" > "$0.args"
      #|/usr/bin/env > "$0.env"
      #|pwd > "$0.cwd"
      #|/bin/cat > "$0.stdin"
      #|if [ -f "$0.wait" ]; then echo active > "$0.started"; exec /bin/sleep 90; fi
      #|echo '{"type":"result","subtype":"success","is_error":false,"session_id":"setup","result":"Discard this reply","structured_output":{"picks":["product-0","owner-0","owner-0","invalid","repository"]}}'
    @fs.write_file(exe, script, permission=0o755)
    with_workspace_app("private-checkout", setup_assist_workspace, async fn(
      original,
      ws,
      root,
    ) {
      let app = {
        ..original,
        host_env: {
          ..original.host_env,
          env_vars: [
            ("PATH", bin + ":" + root),
            ("ANTHROPIC_API_KEY", "synthetic-for-offline-test"),
            ("OPENAI_API_KEY", "other-provider"),
            ("MISSION_CONTROL_HOME", "private-instance"),
            ("HOME", "private-home"),
            ("TMPDIR", root),
            ("SENTINEL", "host-variable"),
          ],
        },
      }
      let request : @app.SetupAssistRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Inspect,
      }
      let offer : @app.SetupAssistOffer = @json.from_json(
        app.call(@app.setup_assist.name(), ToJson::to_json(request)),
      )
      guard offer.providers is ["claude"] else {
        fail("Expected Claude provider")
      }
      let selected = offer.initial_selection().toggle("readme")
      let bad : @app.SetupAssistSelection = {
        ..selected,
        work: "token=do-not-send",
      }
      let refused = (Some(
          app.setup_assist({ ..request, action: Suggest(bad), }),
        ) catch {
          _ => None
        })
        is None
      let sent = @fs.exists(exe + ".stdin")
      let result = app.setup_assist({ ..request, action: Suggest(selected), })
      let args = @fs.read_file(exe + ".args").text()
      let cwd = @fs.read_file(exe + ".cwd").text().trim().to_owned()
      let env = @fs.read_file(exe + ".env").text()
      let input = @fs.read_file(exe + ".stdin").text()
      let saved = @fs.exists(app.folder.file("setup.json"))
      let nonce = @fs.exists(app.folder.file("agent-run.nonce"))
      let scratch_exists = @fs.exists(cwd)
      let packet = args + env + cwd + input
      @expect.expect_all(s => {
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
        s.expect(env.contains("PATH=/usr/bin:/bin\n")).to_be_true()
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
        s.expect(saved).to_be_false()
        s.expect(nonce).to_be_false()
        s.expect(app.agents.store.val is None).to_be_true()
        s.expect(scratch_exists).to_be_false()
      })
      @fs.write_file(
        exe,
        script.replace_all(
          old="--system-prompt",
          new="--system-prompt-snapshot",
        ),
        permission=0o755,
      )
      let missing_flag = app.setup_assist(request)
      @expect.expect(missing_flag.providers.is_empty()).to_be_true()
      @fs.write_file(exe, script, permission=0o755)
      let separate = app.setup_assist(request)
      @fs.write_file(exe + ".wait", "")
      @async.with_task_group(group => {
        let pending = group.spawn(() => {
          (Some(
            app.setup_assist({
              ..request,
              action: Suggest(separate.initial_selection()),
            }),
          ) catch {
            _ => None
          })
          is None
        })
        @async.with_timeout(60000, () => {
          while !@fs.exists(exe + ".started") {
            @async.sleep(10)
          }
        })
        ignore(
          app.setup_assist({
            ..request,
            action: CancelSetupAssist(separate.stamp),
          }),
        )
        let cancelled = pending.wait()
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
      let stale = (Some(
          app.setup_assist({ ..request, action: Recheck(result.stamp), }),
        ) catch {
          _ => None
        })
        is None
      @expect.expect(stale).to_be_true()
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
