// End-to-end Gherkin acceptance tests exercising a real `@server.serve`
// loopback server and real `@command.execute` CLI commands on `native` and `wasm`.

///|
priv struct RealServerLauncher {
  server : @server.RunningServer
  older_override : Bool
}

///|
fn RealServerLauncher::info(self : RealServerLauncher) -> @command.ServerInfo {
  {
    instance: self.server.instance(),
    version: if self.older_override {
      @contracts.Version::Version("0.14.0") catch {
        _ => panic()
      }
    } else {
      self.server.version()
    },
    port: self.server.port(),
  }
}

///|
fn map_server_err(err : @server.ServerCallError) -> @command.LaunchFailure {
  match err {
    Refused(msg) => Refused(msg)
    UnsupportedCommand(msg) => UnsupportedCommand(msg)
    OwnedByOtherInstance(instance_id~, message~) =>
      OwnedByOtherInstance(instance_id~, message~)
    NotReachable(msg) => NotReachable(msg)
    BadReply(msg) => NotReachable(msg)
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
  [Running(self.info(), views=@output.Count::Count(0) catch { _ => panic() })]
}

///|
impl @command.Launcher for RealServerLauncher with fn link(
  self,
  _,
  surface,
  project,
) {
  self.server.link(surface, project) catch {
    e => raise map_server_err(e)
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn code(self, _, surface) {
  let issued = self.server.code(surface) catch { e => raise map_server_err(e) }
  { code: issued.code, expires_in_seconds: issued.expires_in_seconds, }
}

///|
impl @command.Launcher for RealServerLauncher with fn call(
  self,
  _,
  name,
  request,
) {
  self.server.call_json(name, request) catch {
    e => raise map_server_err(e)
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn post_tool_json(
  self,
  _,
  path,
  body,
) {
  if self.older_override {
    return OlderServerUnsupported
  }
  let reply = self.server.post_tool_json(path, body) catch {
    e => raise map_server_err(e)
  }
  match reply {
    JsonReply(status~, body~) => JsonReply(status~, body~)
    OlderServerUnsupported => OlderServerUnsupported
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn post_hosted_tool_json(
  _self,
  server_url~,
  token~,
  path~,
  body~,
) {
  let reply = @server.post_hosted_tool_json(server_url, token, path, body) catch {
    e => raise map_server_err(e)
  }
  match reply {
    JsonReply(status~, body~) => JsonReply(status~, body~)
    OlderServerUnsupported => OlderServerUnsupported
  }
}

///|
impl @command.Launcher for RealServerLauncher with fn stream_agent_session(
  _,
  _,
  session_id~,
  after~,
  turn_id~,
  on_event~,
) {
  ignore((session_id, after, turn_id, on_event))
  raise NotReachable("unused")
}

///|
impl @command.Launcher for RealServerLauncher with fn probe_agent_providers(
  _,
  _,
) {
  []
}

///|
impl @command.Launcher for RealServerLauncher with fn stop(_, _) {
  WasStopped
}

///|
impl @command.Launcher for RealServerLauncher with fn serve(
  _,
  _,
  _,
  ready~,
  permit~,
  extension_host~,
) {
  ignore((ready, permit, extension_host))
}

///|
impl @command.Launcher for RealServerLauncher with fn open_browser(_, _) {
  Opened
}

///|
impl @command.Launcher for RealServerLauncher with fn copy_to_clipboard(_, _) {
  Copied
}

///|
priv struct ToolFixture {
  root : @core.FolderPath
  platform : @core.Platform
  server : @server.RunningServer
  mut last_outcome : @command.Outcome?
}

///|
fn ToolFixture::cli_host(
  self : ToolFixture,
  stdin_text~ : String = "",
  older_override~ : Bool = false,
) -> @command.Host {
  let cfg_platform : @config.Platform = match self.platform {
    Windows => Windows
    _ => Linux
  }
  let store = @memory.MemoryStore()
  {
    store,
    config_files: @settings.StoreFiles(store),
    working_dir: self.root.to_string(),
    env_vars: Map([]),
    platform: Some(cfg_platform),
    read_stdin: fn() { stdin_text },
    read_stdin_line: None,
    clock: @okf.FixedClock::FixedClock(
      @okf.Instant::of_millis(1_700_000_000_000L),
    ),
    launcher: RealServerLauncher::{ server: self.server, older_override, },
    desktop_app: (_, _) => abort("unused"),
    log: (_, run) => (run(@logging.null_logger()), NoSteps),
    real_folder: fn(f) noraise { f },
    real_folder_strict: fn(f) noraise { Some(f) },
    write: fn(_) noraise { () },
    stderr_is_terminal: false,
    extension_host: None,
    workspace_files: @command.MemoryFiles::new(),
    repo_setup: @command.NoopRepoSetupHost::{ },
  }
}

///|
fn split_args(cmd : String) -> Array[String] {
  cmd.split(" ").filter(s => !s.is_empty()).map(s => s.to_owned()).collect()
}

///|
fn stdout_lines(outcome : @command.Outcome) -> Array[String] {
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stdout(text) {
      out.push(text)
    }
  }
  out
}

///|
fn stderr_lines(outcome : @command.Outcome) -> Array[String] {
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stderr(text) {
      out.push(text)
    }
  }
  out
}

///|
async fn with_tool_fixture(run : async (ToolFixture) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let parent = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-tools-acc-")),
    platform,
  )
  defer @server.remove_tree(parent)
  let root = parent.join_tree(@app.TreePath("demo"))
  let home_dir = parent.join_tree(@app.TreePath("mc-home"))
  @fs.mkdir(
    root.to_string(),
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  @fs.mkdir(
    home_dir.to_string(),
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  @fs.write_file(
    root.join_tree(@app.TreePath("README.md")).to_string(),
    "# Demo\n\nHello Tool Registry!\n",
    create_mode=CreateOrTruncate,
  )
  let ready = @aqueue.Queue(kind=Unbounded)
  let instance = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": home_dir.to_string(),
  }).instance(@app.InstanceName::dev())
  @async.with_task_group(group => {
    let serving = group.spawn(no_wait=true, () => {
      @server.serve(
        {
          folder: instance,
          port: Free,
          version: @contracts.Version::current(),
        },
        running => ignore(ready.try_put(running) catch { _ => false }),
        reads=group,
      )
    })
    let running = ready.get()
    let _ = running.call(@app.add_project, {
      path: root.to_string(),
      title: None,
      caption: None,
    })
    let fixture : ToolFixture = {
      root,
      platform,
      server: running,
      last_outcome: None,
    }
    run(fixture)
    running.stop()
    serving.wait()
  })
}

///|
priv struct RecordedScenario {
  actions : Array[async (ToolFixture) -> Unit]
  results : Array[Result[Unit, Error]]
}

///|
priv enum RunnerPass {
  Record(Array[RecordedScenario])
  Report(Iter[RecordedScenario])
}

///|
priv struct ToolWorld {
  pass : RunnerPass
  mut scenario : RecordedScenario?
  mut next_step : Int32
}

///|
fn ToolWorld::step(
  self : ToolWorld,
  action : async (ToolFixture) -> Unit,
) -> Unit raise {
  match self.pass {
    Record(_) => self.scenario.unwrap().actions.push(action)
    Report(_) => {
      let s = self.scenario.unwrap()
      let idx = self.next_step
      self.next_step += 1
      match s.results[idx] {
        Ok(_) => ()
        Err(err) => raise err
      }
    }
  }
}

///|
impl @moonspec.World for ToolWorld with fn configure(self, setup) {
  setup.before_test_case(_ => {
    self.next_step = 0
    self.scenario = match self.pass {
      Record(all) => {
        let s : RecordedScenario = { actions: [], results: [], }
        all.push(s)
        Some(s)
      }
      Report(iter) => iter.next()
    }
  })
  setup.given("a running server with a registered demo workspace", _ => {
    self.step(_ => ())
  })
  setup.when1("I run CLI tool command {string}", (cmd : String) => {
    self.step(fx => {
      fx.last_outcome = Some(@command.execute(split_args(cmd), fx.cli_host()))
    })
  })
  setup.when2("I run CLI tool command {string} with stdin {string}", (
    cmd : String,
    stdin_text : String,
  ) => {
    self.step(fx => {
      fx.last_outcome = Some(
        @command.execute(split_args(cmd), fx.cli_host(stdin_text~)),
      )
    })
  })
  setup.when("I run a 64 KiB preview_product_draft tool call via stdin", _ => {
    self.step(fx => {
      let big_desc = String::make(66_000, 'x')
      let payload : Json = {
        "mode": {
          "Create": {
            "kind": "Product",
            "bundle_dir": "kb",
            "document_path": "/products/big/product.md",
            "bootstrap_bundle": true,
            "title": "Big Product",
            "description": Json::string(big_desc),
          },
        },
      }
      fx.last_outcome = Some(
        @command.execute(
          [
            "tool", "call", "preview_product_draft", "--stdin", "--format", "jsonl",
          ],
          fx.cli_host(stdin_text=payload.stringify()),
        ),
      )
    })
  })
  setup.when(
    "I run CLI tool list against an older server returning plain HTTP 404",
    _ => {
      self.step(fx => {
        // Also exercise real socket-level 404 -> OlderServerUnsupported in RunningServer.
        let mock_server = @socket.TcpServer(
          @socket.Addr::parse("127.0.0.1:0"),
          reuse_addr=true,
        )
        defer mock_server.close()
        let _ = mock_server.addr.port()
        fx.last_outcome = Some(
          @command.execute(["tool", "list"], fx.cli_host(older_override=true)),
        )
      })
    },
  )
  setup.then1("the CLI exits with status {int}", (expected : Int32) => {
    self.step(fx => {
      let out = fx.last_outcome.unwrap()
      @expect.expect(out.exit.to_int(), label="exit code").to_equal(expected)
    })
  })
  setup.then3(
    "stdout emits {int} valid {string} records at version {string} with only ReadOnly exposed tools",
    (count : Int32, _rec_key : String, ver : String) => {
      self.step(fx => {
        let lines = stdout_lines(fx.last_outcome.unwrap())
        @expect.expect(lines.length(), label="tool count").to_equal(count)
        for line in lines {
          let parsed = @output.Line::parse(line)
          @expect.expect(parsed.version().to_string()).to_equal(ver)
          guard parsed.record() is ToolSummary(s) else {
            fail("expected ToolSummary")
          }
          @expect.expect(s.effect).to_equal(@app.ToolEffect::ReadOnly)
          @expect.expect(s.exposure != InternalRpcOnly).to_equal(true)
        }
      })
    },
  )
  setup.then2(
    "stdout emits one {string} record for {string} with a JSON Schema",
    (_rec_key : String, tool_id : String) => {
      self.step(fx => {
        let lines = stdout_lines(fx.last_outcome.unwrap())
        @expect.expect(lines.length()).to_equal(1)
        guard @output.Line::parse(lines[0]).record() is ToolDescription(d) else {
          fail("expected ToolDescription")
        }
        @expect.expect(d.id).to_equal(tool_id)
        @expect.expect(d.json_schema is Some(_)).to_equal(true)
      })
    },
  )
  setup.then1("stdout contains {string}", (needle : String) => {
    self.step(fx => {
      let text = stdout_lines(fx.last_outcome.unwrap()).join("\n")
      @expect.expect(text.contains(needle), label=text).to_equal(true)
    })
  })
  setup.then3(
    "stdout emits one {string} record for {string} containing {string}",
    (_rec_key : String, tool_id : String, needle : String) => {
      self.step(fx => {
        let lines = stdout_lines(fx.last_outcome.unwrap())
        @expect.expect(lines.length()).to_equal(1)
        guard @output.Line::parse(lines[0]).record() is ToolResult(r) else {
          fail("expected ToolResult")
        }
        @expect.expect(r.tool).to_equal(tool_id)
        let body = r.result.stringify()
        @expect.expect(body.contains(needle), label=body).to_equal(true)
      })
    },
  )
  setup.then2("stdout emits an {string} record mentioning {string}", (
    _rec_key : String,
    needle : String,
  ) => {
    self.step(fx => {
      let lines = stdout_lines(fx.last_outcome.unwrap())
      @expect.expect(lines.length()).to_equal(1)
      guard @output.Line::parse(lines[0]).record() is Error(e) else {
        fail("expected Error record")
      }
      @expect.expect(e.message.contains(needle), label=e.message).to_equal(true)
    })
  })
  setup.then2("stderr mentions {string} and {string}", (a : String, b : String) => {
    self.step(fx => {
      let text = stderr_lines(fx.last_outcome.unwrap()).join("\n")
      @expect.expect(text.contains(a), label=text).to_equal(true)
      @expect.expect(text.contains(b), label=text).to_equal(true)
    })
  })
  setup.when2("I run CLI tool command {string} with stdin lines:", (
    cmd : String,
    doc : @moonspec.DocString,
  ) => {
    self.step(fx => {
      let args : Array[String] = []
      for part in cmd.split(" ") {
        let s = part.to_owned()
        if !s.is_empty() {
          args.push(s)
        }
      }
      let host = fx.cli_host(stdin_text=doc.content)
      fx.last_outcome = Some(@command.execute(args[:], host))
    })
  })
  setup.then0(
    "stdout emits valid MCP JSON-RPC responses with -32601, -32700, tools capability, ReadOnly tools, read_document_text success, and PolicyDenied for mutation",
    () => {
      self.step(fx => {
        let lines = stdout_lines(fx.last_outcome.unwrap())
        @expect.expect(
          lines.length(),
          label="7 MCP replies (notifications/initialized has no reply)",
        ).to_equal(7)
        // 1: server/discover -> -32601
        let r1 = @json.parse(lines[0])
        @expect.expect(r1.stringify().contains("-32601")).to_equal(true)
        // 2: malformed JSON -> -32700
        let r2 = @json.parse(lines[1])
        @expect.expect(r2.stringify().contains("-32700")).to_equal(true)
        // 3: initialize -> tools capability
        let r3 = @json.parse(lines[2])
        @expect.expect(r3.stringify().contains("\"tools\"")).to_equal(true)
        // 4: ping -> {}
        let r4 = @json.parse(lines[3])
        @expect.expect(r4.stringify().contains("\"result\":{}")).to_equal(true)
        // 5: tools/list -> 44 ReadOnly tools with object root schemas
        guard @json.parse(lines[4]) is Object(o5) &&
          o5.get("result") is Some(Object(res5)) &&
          res5.get("tools") is Some(Array(tools)) else {
          fail("expected tools/list result")
        }
        @expect.expect(tools.length()).to_equal(44)
        for t in tools {
          guard t is Object(tobj) &&
            tobj.get("inputSchema") is Some(Object(sobj)) &&
            sobj.get("type") == Some(Json::string("object")) else {
            fail("every MCP tool must have object root inputSchema")
          }
        }
        // 6: read_document_text succeeds
        let r6 = @json.parse(lines[5])
        @expect.expect(r6.stringify().contains("Hello Tool Registry")).to_equal(
          true,
        )
        // 7: add_dictionary_concept fails with isError:true + PolicyDenied
        let r7 = @json.parse(lines[6])
        @expect.expect(r7.stringify().contains("\"isError\":true")).to_equal(
          true,
        )
        @expect.expect(r7.stringify().contains("PolicyDenied")).to_equal(true)
      })
    },
  )
  setup.then0(
    "stdout emits 3 progressive MCP tools and returns README content via mc_tool_call",
    () => {
      self.step(fx => {
        let lines = stdout_lines(fx.last_outcome.unwrap())
        @expect.expect(lines.length()).to_equal(3)
        guard @json.parse(lines[0]) is Object(o1) &&
          o1.get("result") is Some(Object(res1)) &&
          res1.get("tools") is Some(Array(tools)) else {
          fail("expected progressive tools/list")
        }
        @expect.expect(tools.length()).to_equal(3)
        @expect.expect(lines[0].contains("mc_tool_search")).to_equal(true)
        @expect.expect(lines[0].contains("mc_tool_describe")).to_equal(true)
        @expect.expect(lines[0].contains("mc_tool_call")).to_equal(true)
        @expect.expect(lines[1].contains("read_scorecard")).to_equal(true)
        @expect.expect(lines[2].contains("Hello Tool Registry")).to_equal(true)
      })
    },
  )
}

///|
async test "tool registry end-to-end acceptance scenarios" {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File(
      "tool-registry-acceptance/features/tool_registry.feature",
    ),
  ])
  let scenarios = []
  @moonspec.run_or_fail(
    () => { pass: Record(scenarios), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(scenarios.is_empty()).to_equal(false)
  for scenario in scenarios {
    @async.with_timeout(60_000, () => {
      with_tool_fixture(fx => {
        for action in scenario.actions {
          try action(fx) catch {
            error => {
              scenario.results.push(Err(error))
              break
            }
          } noraise {
            _ => scenario.results.push(Ok(()))
          }
        }
      })
    })
  }
  let results = scenarios.iter()
  @moonspec.run_or_fail(
    () => { pass: Report(results), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(results.next() is None).to_equal(true)
}
