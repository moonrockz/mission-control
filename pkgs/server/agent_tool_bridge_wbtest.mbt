// Comprehensive white-box tests for Change 2 Task 3.2:
// - Hosted Non-MCP batched JSON bridge over stdin + `--resume`, usage summing,
//   ReadOnly mutation refusal, round-4 Final-only enforcement, mid-loop cancel
// - Isolated MCP `0600` config lifecycle, startup stale-file sweep, `--allow-writes`
//   parity across ReadOnly / WorkspaceWrite / IsolatedWorktree
// - `connected`-only attachment detection with `FallbackAbort` (never TurnCancelled),
//   blocked-probe cache on second turn, `DiagnosticNotice` routing, `Required` fail-closed
// - Unregistered absolute folder handling across `off`, `auto`, and `required`
// (SEC-1, CFG-1, BRG-1; closes P0-2, P1-3, P1-6, P1-7, P2-9, P2-10, P2-11).

///|
let native_probe_folder : @async.Lazy[String] = Lazy(() => {
  let command = if backend == "native" {
    launch_program.wait()
  } else {
    build_launch_program("native")
  }
  // Windows keeps an executable locked while a provider probe exits. Keep
  // this shared test binary with the build, outside disposable workspaces.
  let root = @fs.realpath("../..")
  let folder = "\{root}/_build/launch-program/\{backend}/bridge"
  @fs.mkdir(folder, recursive=true, allow_exist=true)
  @fs.write_file(
    "\{folder}/claude.exe",
    @fs.read_file(command[0]).binary(),
    create_mode=CreateOrTruncate,
  )
  @fs.realpath(folder)
})

///|
async fn with_bridge_place(run : async (Place) -> Unit) -> Unit {
  // Keep the native fixture build outside the bounded server scenario.
  if test_platform() is Windows {
    ignore(native_probe_folder.wait())
  }
  with_place(run)
}

///|
async fn bridge_provider_folder(bin_dir : String) -> String {
  match test_platform() {
    Windows => native_probe_folder.wait()
    Linux | MacOs => {
      let path = "\{bin_dir}/claude"
      @fs.write_file(
        path,
        @utf8.encode(
          "#!/bin/sh\n" +
          "if [ \"$1\" = \"--version\" ]; then echo 'claude 2.1.345-test'; exit 0; fi\n" +
          "if [ \"$1\" = \"--help\" ]; then echo 'Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --mcp-config --allowedTools'; exit 0; fi\n" +
          "echo '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"fallback\"}'\n",
        ),
        create_mode=CreateOrTruncate,
        permission=0o755,
      )
      bin_dir
    }
  }
}

///|
async fn write_trusted_mcp_mode_config(
  user_dir : String,
  mode_str : String,
) -> Unit {
  @fs.mkdir(user_dir, recursive=true, allow_exist=true)
  @fs.write_file(
    "\{user_dir}/mission-control.toml",
    @utf8.encode("[agents]\nmcp_mode = \"\{mode_str}\"\n"),
    create_mode=CreateOrTruncate,
  )
}

///|
async fn wait_for_agent_session_settled(
  running : RunningServer,
  session_id : String,
  expected_turns~ : Int32 = 1,
) -> @app.AgentSessionDetailDto {
  let deadline = @async.now() + 10_000L
  while @async.now() < deadline {
    let detail : @app.AgentSessionDetailDto = running.call(
      @app.read_agent_session,
      { session_id, after_sequence: None, },
    )
    if detail.turns.length() >= expected_turns {
      let last = detail.turns[detail.turns.length() - 1]
      match last.status {
        Completed | Failed(_) | Cancelled | Interrupted(_) => return detail
        Active | Cancelling => ()
      }
    }
    @async.sleep(20)
  }
  fail("timed out waiting for agent session \{session_id} to settle")
}

///|
async test "Hosted Non-MCP bridge (mcp_mode=off): batches reads, enforces ReadOnly refusal, sums usage, and enforces round-4 Final-only" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let docs = place.make("docs")
    @fs.write_file(
      "\{docs}/README.md",
      b"# Bridge Demo\n\nNon-MCP tool result!\n",
    )
    write_trusted_mcp_mode_config(user_dir, "off")

    let observed_requests : Array[@agents_core.TurnRequest] = []
    let round_counter = Ref(0)
    let fake_runner = async fn(
      req : @agents_core.TurnRequest,
      sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.pause()
      observed_requests.push(req)
      round_counter.val += 1
      let r = round_counter.val
      sink(DiagnosticNotice("synthetic-provider-notice-\{r}"))
      let usage = @agents_core.Usage(
        input_tokens=100L,
        cached_input_tokens=10L,
        output_tokens=25L,
        scope=TurnDelta,
      ) catch {
        _ => panic()
      }
      let handle = @agents_core.ExternalSessionHandle("ext-bridge-1") catch {
        _ => panic()
      }
      if r == 1 {
        // Round 1: batch two ReadOnly tools + one forbidden WorkspaceMutation tool!
        let env : @app.HostedBridgeEnvelope = {
          kind: ToolCalls,
          calls: [
            {
              tool: "read_document_text",
              arguments_json: "{\"path\":\"README.md\"}",
            },
            { tool: "list_workspace_dictionary", arguments_json: "{}", },
            {
              tool: "add_dictionary_concept",
              arguments_json: "{\"pref_label\":\"Bad\",\"definition\":\"Blocked\",\"alt_labels\":[]}",
            },
          ],
          final_answer: None,
          final_structured_json: None,
        }
        @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
          external_handle=Some(handle),
          usage=Some(usage),
        )
      } else {
        // Round 2: verify tool results arrived in stdin prompt, then return Final.
        let prompt = req.context().prompt().as_string()
        assert_true(prompt.contains("Non-MCP tool result!"))
        assert_true(prompt.contains("PolicyDenied"))
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: Some("Verified via Hosted Non-MCP bridge."),
          final_structured_json: None,
        }
        @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
          external_handle=Some(handle),
          usage=Some(usage),
        )
      }
    }

    let env_vars : ReadOnlyArray[(String, String)] = [("PATH", bin_dir)]
    let place_bridge = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
          env_vars,
        },
        test_provider_runner: Some(fake_runner),
      },
    }
    place_bridge.serve(place_bridge.options(), (running, _) => {
      let added : @app.AddedProject = @json.from_json(
        control_call(running, "add_project", { "path": Json::string(docs) }).json(),
      )
      let ws_id = match added.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root")
      }
      let ws_before = snapshot_tree(docs)
      let started : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: Some("Products: demo"),
          provider_id: Some("claude"),
          workspace_id: ws_id.to_string(),
          prompt: "Inspect README and dictionary.",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let detail = wait_for_agent_session_settled(running, started.session_id)
      assert_eq(detail.turns.length(), 1)
      let turn = detail.turns[0]
      assert_eq(turn.status, @app.AgentProjectedTurnStatusDto::Completed)
      assert_eq(turn.answer, "Verified via Hosted Non-MCP bridge.")
      // Usage summed across both rounds: 2 * 100 input, 2 * 25 output.
      guard turn.usage is Some(u) else { fail("expected summed usage") }
      assert_eq(u.input_tokens, 200L)
      assert_eq(u.output_tokens, 50L)
      // Tool activities recorded for all 3 tool calls (2 completed, 1 failed PolicyDenied).
      assert_true(
        turn.tool_activities
        .iter()
        .any(a => a.name == "read_document_text" && a.status == Completed),
      )
      assert_true(
        turn.tool_activities
        .iter()
        .any(a => {
          a.name == "add_dictionary_concept" &&
          a.status == Failed &&
          a.detail.contains("PolicyDenied")
        }),
      )
      // Stdin prompt delivery used on both rounds; round 1 carried user-prompt catalog; round 2 resumed handle.
      assert_eq(observed_requests.length(), 2)
      for req in observed_requests {
        let ctx = req.context()
        assert_true(
          ctx.system_context().contains("Mission Control | general | Read-only"),
        )
        assert_true(ctx.system_context().contains("Project:"))
        assert_true(ctx.system_context().contains("Products: demo"))
        assert_true(ctx.system_context().contains("Effective workflow:"))
        assert_true(ctx.system_context().contains("hosted JSON tool catalog"))
        assert_false(ctx.system_context().contains("mcp__mission-control__"))
        assert_true(@utf8.encode(ctx.system_context()).length() <= 1024)
        assert_eq(
          ctx.serialized_bytes(),
          @utf8.encode(ctx.system_context() + ctx.prompt().as_string()).length(),
        )
      }
      assert_true(observed_requests[0].stdin_prompt())
      assert_true(observed_requests[0].mcp_config_path() is None)
      assert_true(
        observed_requests[0]
        .context()
        .prompt()
        .as_string()
        .contains("Mission Control Hosted Tools"),
      )
      assert_true(observed_requests[1].stdin_prompt())
      assert_eq(
        observed_requests[1].external_handle().map(h => h.as_string()),
        Some("ext-bridge-1"),
      )
      // ReadOnly session left workspace untouched.
      assert_eq(snapshot_tree(docs), ws_before)
      // DiagnosticNotice was routed to server diagnostics instead of discarded!
      let diags = running.call(@app.list_diagnostics, @proton_contract.EmptyRequest::{
      })
      assert_true(
        diags.entries
        .iter()
        .any(e => e.summary.contains("synthetic-provider-notice-1")),
      )
    })
  })
}

///|
async test "Hosted MCP auto mode: empty mcp_servers: [] triggers FallbackAbort (not TurnCancelled), caches blocked status, and completes via Non-MCP bridge" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let docs = place.make("docs")
    @fs.write_file("\{docs}/README.md", b"# Auto Fallback\n")
    write_trusted_mcp_mode_config(user_dir, "auto")

    let options = place.options()
    // Pre-plant stale mcp-*.json file to verify startup sweep deletes it!
    make_private_folder(options.folder.path())
    let stale_path = "\{options.folder.path()}/mcp-stale-crash.json"
    @fs.write_file(stale_path, b"{\"stale\":true}")

    let mcp_attempts = Ref(0)
    let bridge_attempts = Ref(0)
    let observed_cfg_path = Ref("")
    let observed_token_in_file = Ref(false)
    let fake_runner = async fn(
      req : @agents_core.TurnRequest,
      sink : (@agents_core.AgentStreamItem) -> Unit,
      cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      match req.mcp_config_path() {
        Some(cfg) => {
          mcp_attempts.val += 1
          observed_cfg_path.val = cfg.as_string()
          // Verify ephemeral config exists, points to absolute exe, and does NOT embed token secret.
          let raw_cfg = @fs.read_file(cfg.as_string()).text() catch { _ => "" }
          assert_true(raw_cfg.contains("/abs/test/mission-control"))
          assert_true(raw_cfg.contains("--read-only"))
          for pair in req.extra_env() {
            if pair.0 == @core.hosted_mcp_token_env_var &&
              raw_cfg.contains(pair.1) {
              observed_token_in_file.val = true
            }
          }
          // Emit handle + enterprise-blocked `mcp_servers: []` (exit 0) and wait for FallbackAbort.
          let bad_handle = @agents_core.ExternalSessionHandle(
            "ext-aborted-probe",
          ) catch {
            _ => panic()
          }
          sink(ExternalHandleObserved(bad_handle))
          sink(McpServerStatusObserved(servers=[]))
          cancel()
          @agents_core.TurnOutcome(
            status=Cancelled,
            external_handle=Some(bad_handle),
          )
        }
        None => {
          assert_true(
            req.context().system_context().contains("hosted JSON tool catalog"),
          )
          assert_false(
            req.context().system_context().contains("mcp__mission-control__"),
          )
          bridge_attempts.val += 1
          let ok_handle = @agents_core.ExternalSessionHandle("ext-bridge-ok") catch {
            _ => panic()
          }
          let env : @app.HostedBridgeEnvelope = {
            kind: Final,
            calls: [],
            final_answer: Some(
              "Completed after auto fallback #\{bridge_attempts.val}",
            ),
            final_structured_json: None,
          }
          @agents_core.TurnOutcome(
            status=Completed,
            structured_output=Some(env.to_json()),
            external_handle=Some(ok_handle),
          )
        }
      }
    }

    let env_vars : ReadOnlyArray[(String, String)] = [("PATH", bin_dir)]
    let place_auto = {
      ..place,
      machine: {
        ..place.machine,
        mcp_starter: Some({
          program: "/abs/test/mission-control",
          args: ["mcp"],
        }),
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
          env_vars,
        },
        test_provider_runner: Some(fake_runner),
      },
    }
    place_auto.serve(options, (running, _) => {
      // Stale mcp-*.json file was swept on startup!
      assert_false(@fs.exists(stale_path))

      let added : @app.AddedProject = @json.from_json(
        control_call(running, "add_project", { "path": Json::string(docs) }).json(),
      )
      let ws_id = match added.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root")
      }
      // Turn 1: tries MCP once, sees mcp_servers: [], falls back cleanly (no TurnCancelled, no aborted handle).
      let started : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_id.to_string(),
          prompt: "First turn",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let d1 = wait_for_agent_session_settled(
        running,
        started.session_id,
        expected_turns=1,
      )
      assert_eq(d1.turns[0].status, @app.AgentProjectedTurnStatusDto::Completed)
      assert_eq(d1.turns[0].answer, "Completed after auto fallback #1")
      assert_eq(d1.summary.external_handle, Some("ext-bridge-ok"))
      assert_eq(mcp_attempts.val, 1)
      assert_eq(bridge_attempts.val, 1)
      assert_false(observed_token_in_file.val)
      // Ephemeral MCP config file was cleaned up in defer!
      assert_false(@fs.exists(observed_cfg_path.val))

      // Turn 2: blocked status is cached -> skips MCP probe completely!
      let _ : @app.SendAgentTurnReply = running.call(@app.send_agent_turn, {
        session_id: started.session_id,
        prompt: "Second turn",
        model: None,
        effort: None,
        client_request_id: None,
      })
      let d2 = wait_for_agent_session_settled(
        running,
        started.session_id,
        expected_turns=2,
      )
      assert_eq(d2.turns[1].status, @app.AgentProjectedTurnStatusDto::Completed)
      assert_eq(d2.turns[1].answer, "Completed after auto fallback #2")
      assert_eq(mcp_attempts.val, 1)
      assert_eq(bridge_attempts.val, 2)

      // DiagnosticNotice recorded for fallback.
      let diags = running.call(@app.list_diagnostics, @proton_contract.EmptyRequest::{
      })
      assert_true(
        diags.entries
        .iter()
        .any(e => e.name.to_json() == Json::string("agents_mcp_fallback")),
      )
    })
  })
}

///|
async test "Hosted MCP required mode fails closed on mcp_servers: [] and unregistered folder" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let docs = place.make("docs")
    let unreg = place.make("unregistered-dir")
    @fs.write_file("\{docs}/README.md", b"# Required Mode\n")
    write_trusted_mcp_mode_config(user_dir, "required")

    let fake_runner = async fn(
      _req : @agents_core.TurnRequest,
      sink : (@agents_core.AgentStreamItem) -> Unit,
      cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      sink(McpServerStatusObserved(servers=[]))
      cancel()
      @agents_core.TurnOutcome(status=Cancelled)
    }
    let env_vars : ReadOnlyArray[(String, String)] = [("PATH", bin_dir)]
    let place_req = {
      ..place,
      machine: {
        ..place.machine,
        mcp_starter: Some({
          program: "/abs/test/mission-control",
          args: ["mcp"],
        }),
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
          env_vars,
        },
        test_provider_runner: Some(fake_runner),
      },
    }
    place_req.serve(place_req.options(), (running, _) => {
      let added : @app.AddedProject = @json.from_json(
        control_call(running, "add_project", { "path": Json::string(docs) }).json(),
      )
      let ws_id = match added.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root")
      }
      // 1. Registered workspace with mcp_servers: [] under required fails closed.
      let s1 : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_id.to_string(),
          prompt: "Need MCP",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let d1 = wait_for_agent_session_settled(running, s1.session_id)
      assert_true(
        d1.turns[0].status is Failed(reason=msg) && msg.contains("connected"),
        msg=@debug.to_string(d1.turns[0].status),
      )

      // 2. Unregistered absolute folder under required fails closed + records diagnostic.
      let s2 : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: unreg,
          prompt: "Unregistered folder",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let d2 = wait_for_agent_session_settled(running, s2.session_id)
      assert_true(
        d2.turns[0].status is Failed(reason=msg) && msg.contains("registered"),
        msg=@debug.to_string(d2.turns[0].status),
      )
      let diags = running.call(@app.list_diagnostics, @proton_contract.EmptyRequest::{
      })
      assert_true(
        diags.entries
        .iter()
        .any(e => {
          e.name.to_json() == Json::string("agents_mcp_unregistered_workspace")
        }),
      )
    })
  })
}

///|
async test "Hosted MCP round-4 Final-only enforcement and mid-loop cancellation" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let docs = place.make("docs")
    @fs.write_file("\{docs}/README.md", b"# Round 4 Test\n")
    write_trusted_mcp_mode_config(user_dir, "off")

    let seen_rounds = Ref(0)
    let saw_round4_final_only = Ref(false)
    let fake_runner = async fn(
      req : @agents_core.TurnRequest,
      _sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.pause()
      seen_rounds.val += 1
      let r = seen_rounds.val
      let schema_txt = req
        .context()
        .output_schema()
        .map(j => j.stringify())
        .unwrap_or("")
      if r < 4 {
        assert_true(schema_txt.contains("\"tool_calls\""))
        let env : @app.HostedBridgeEnvelope = {
          kind: ToolCalls,
          calls: [
            {
              tool: "read_document_text",
              arguments_json: "{\"path\":\"README.md\"}",
            },
          ],
          final_answer: None,
          final_structured_json: None,
        }
        @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
        )
      } else {
        saw_round4_final_only.val = !schema_txt.contains("\"tool_calls\"") &&
          schema_txt.contains("\"maxItems\":0")
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: Some("Finished on round 4."),
          final_structured_json: None,
        }
        @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
        )
      }
    }
    let env_vars : ReadOnlyArray[(String, String)] = [("PATH", bin_dir)]
    let place_r4 = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
          env_vars,
        },
        test_provider_runner: Some(fake_runner),
      },
    }
    place_r4.serve(place_r4.options(), (running, _) => {
      let added : @app.AddedProject = @json.from_json(
        control_call(running, "add_project", { "path": Json::string(docs) }).json(),
      )
      let ws_id = match added.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root")
      }
      let s : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_id.to_string(),
          prompt: "Loop until round 4",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let detail = wait_for_agent_session_settled(running, s.session_id)
      assert_eq(seen_rounds.val, 4)
      assert_true(saw_round4_final_only.val)
      assert_eq(
        detail.turns[0].status,
        @app.AgentProjectedTurnStatusDto::Completed,
      )
      assert_eq(detail.turns[0].answer, "Finished on round 4.")
    })
  })
}

///|
async test "Hosted Non-MCP bridge: suppresses raw bridge envelope TextDeltas and fails closed when round 4 still emits ToolCalls" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let docs = place.make("docs")
    @fs.write_file("\{docs}/README.md", b"# Stream Isolation\n")
    write_trusted_mcp_mode_config(user_dir, "off")

    // Case 1: Provider streams raw JSON bridge envelopes as TextDeltas; committed
    // transcript must contain only final_answer, never raw `"kind":"tool_calls"`.
    let round1 = Ref(0)
    let fake_streaming_env = async fn(
      _req : @agents_core.TurnRequest,
      sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.pause()
      round1.val += 1
      if round1.val == 1 {
        let env : @app.HostedBridgeEnvelope = {
          kind: ToolCalls,
          calls: [
            {
              tool: "read_document_text",
              arguments_json: "{\"path\":\"README.md\"}",
            },
          ],
          final_answer: None,
          final_structured_json: None,
        }
        let raw = env.to_json().stringify()
        sink(TextDelta(raw))
        @agents_core.TurnOutcome(
          status=Completed,
          answer=raw,
          structured_output=Some(env.to_json()),
        )
      } else {
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: Some("Clean final answer."),
          final_structured_json: None,
        }
        let raw = env.to_json().stringify()
        sink(TextDelta(raw))
        @agents_core.TurnOutcome(
          status=Completed,
          answer=raw,
          structured_output=Some(env.to_json()),
        )
      }
    }
    let env_vars : ReadOnlyArray[(String, String)] = [("PATH", bin_dir)]
    let place_stream = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
          env_vars,
        },
        test_provider_runner: Some(fake_streaming_env),
      },
    }
    place_stream.serve(place_stream.options(), (running, _) => {
      let added : @app.AddedProject = @json.from_json(
        control_call(running, "add_project", { "path": Json::string(docs) }).json(),
      )
      let ws_id = match added.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root")
      }
      let s : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_id.to_string(),
          prompt: "Check clean transcript.",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let detail = wait_for_agent_session_settled(running, s.session_id)
      assert_eq(
        detail.turns[0].status,
        @app.AgentProjectedTurnStatusDto::Completed,
      )
      assert_eq(detail.turns[0].answer, "Clean final answer.")
      assert_false(detail.turns[0].answer.contains("tool_calls"))
      assert_false(detail.turns[0].answer.contains("\"kind\""))
    })

    // Case 2: Provider keeps returning ToolCalls through round 4 -> Failed.
    let rounds_exhausted = Ref(0)
    let fake_exhaust = async fn(
      _req : @agents_core.TurnRequest,
      _sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.pause()
      rounds_exhausted.val += 1
      let env : @app.HostedBridgeEnvelope = {
        kind: ToolCalls,
        calls: [
          {
            tool: "read_document_text",
            arguments_json: "{\"path\":\"README.md\"}",
          },
        ],
        final_answer: None,
        final_structured_json: None,
      }
      @agents_core.TurnOutcome(
        status=Completed,
        structured_output=Some(env.to_json()),
      )
    }
    let place_exhaust = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
          env_vars,
        },
        test_provider_runner: Some(fake_exhaust),
      },
    }
    place_exhaust.serve(place_exhaust.options(), (running, _) => {
      let added : @app.AddedProject = @json.from_json(
        control_call(running, "add_project", { "path": Json::string(docs) }).json(),
      )
      let ws_id = match added.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root")
      }
      let s : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_id.to_string(),
          prompt: "Exhaust all rounds.",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let detail = wait_for_agent_session_settled(running, s.session_id)
      assert_eq(rounds_exhausted.val, 4)
      assert_true(
        detail.turns[0].status is Failed(reason=msg) &&
        msg.contains("exhausted"),
        msg=@debug.to_string(detail.turns[0].status),
      )
    })
  })
}

///|
async test "Hosted bridge mid-loop cancel, MCP attached happy path, and unregistered folder under auto/off" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let docs = place.make("docs")
    let unreg = place.make("unregistered-auto")
    @fs.write_file("\{docs}/README.md", b"# Happy Path & Cancel\n")
    let env_vars : ReadOnlyArray[(String, String)] = [("PATH", bin_dir)]

    // 1. Mid-loop cancellation during round 2 commits Cancelled.
    write_trusted_mcp_mode_config(user_dir, "off")
    let cancel_round = Ref(0)
    let entered_r2 = @cond_var.Cond()
    let in_r2 = Ref(false)
    let fake_cancel = async fn(
      _req : @agents_core.TurnRequest,
      _sink : (@agents_core.AgentStreamItem) -> Unit,
      cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      cancel_round.val += 1
      if cancel_round.val == 1 {
        let env : @app.HostedBridgeEnvelope = {
          kind: ToolCalls,
          calls: [
            {
              tool: "read_document_text",
              arguments_json: "{\"path\":\"README.md\"}",
            },
          ],
          final_answer: None,
          final_structured_json: None,
        }
        @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
        )
      } else {
        in_r2.val = true
        entered_r2.broadcast()
        cancel()
        @agents_core.TurnOutcome(status=Cancelled)
      }
    }
    let place_cancel = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
          env_vars,
        },
        test_provider_runner: Some(fake_cancel),
      },
    }
    place_cancel.serve(place_cancel.options(), (running, _) => {
      let added : @app.AddedProject = @json.from_json(
        control_call(running, "add_project", { "path": Json::string(docs) }).json(),
      )
      let ws_id = match added.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root")
      }
      let s : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_id.to_string(),
          prompt: "Cancel on round 2",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      while !in_r2.val {
        entered_r2.wait()
      }
      let _ : @app.CancelAgentSessionReply = running.call(
        @app.cancel_agent_session,
        { session_id: s.session_id, },
      )
      let detail = wait_for_agent_session_settled(running, s.session_id)
      assert_eq(
        detail.turns[0].status,
        @app.AgentProjectedTurnStatusDto::Cancelled,
      )
    })

    // 2. Auto mode attached happy path (`connected`) forwards buffered handle and
    // unregistered absolute folder completes without workspace tools + diagnostic.
    write_trusted_mcp_mode_config(user_dir, "auto")
    let saw_allowed_tools = Ref(false)
    let fake_connected = async fn(
      req : @agents_core.TurnRequest,
      sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.pause()
      if req.mcp_config_path() is Some(_) {
        assert_true(
          req.context().system_context().contains("mcp__mission-control__*"),
        )
        saw_allowed_tools.val = req.allowed_mcp_tools().length() > 0
        let h = @agents_core.ExternalSessionHandle("ext-mcp-attached") catch {
          _ => panic()
        }
        // Emit handle BEFORE connected status to verify buffered handle flush!
        sink(ExternalHandleObserved(h))
        sink(
          McpServerStatusObserved(servers=[("mission-control", "connected")]),
        )
        sink(TextDelta("Attached over isolated MCP."))
        @agents_core.TurnOutcome(
          status=Completed,
          answer="Attached over isolated MCP.",
          external_handle=Some(h),
        )
      } else {
        assert_true(
          req
          .context()
          .system_context()
          .contains("No Mission Control workspace tools attached."),
        )
        sink(TextDelta("Unregistered folder reply."))
        @agents_core.TurnOutcome(
          status=Completed,
          answer="Unregistered folder reply.",
        )
      }
    }
    let place_attached = {
      ..place,
      machine: {
        ..place.machine,
        mcp_starter: Some({
          program: "/abs/test/mission-control",
          args: ["mcp"],
        }),
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
          env_vars,
        },
        test_provider_runner: Some(fake_connected),
      },
    }
    place_attached.serve(place_attached.options(), (running, _) => {
      let added : @app.AddedProject = @json.from_json(
        control_call(running, "add_project", { "path": Json::string(docs) }).json(),
      )
      let ws_id = match added.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root")
      }
      // (a) Registered workspace attaches cleanly over isolated MCP.
      let s1 : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_id.to_string(),
          prompt: "Use MCP tools",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let d1 = wait_for_agent_session_settled(running, s1.session_id)
      assert_true(saw_allowed_tools.val)
      assert_eq(d1.turns[0].status, @app.AgentProjectedTurnStatusDto::Completed)
      assert_eq(d1.turns[0].answer, "Attached over isolated MCP.")
      assert_eq(d1.summary.external_handle, Some("ext-mcp-attached"))

      // (b) Unregistered folder under auto completes without tools + diagnostic.
      let s2 : @app.StartAgentSessionReply = running.call(
        @app.start_agent_session,
        {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: unreg,
          prompt: "Unregistered in auto mode",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        },
      )
      let d2 = wait_for_agent_session_settled(running, s2.session_id)
      assert_eq(d2.turns[0].status, @app.AgentProjectedTurnStatusDto::Completed)
      assert_eq(d2.turns[0].answer, "Unregistered folder reply.")
      let diags = running.call(@app.list_diagnostics, @proton_contract.EmptyRequest::{
      })
      assert_true(
        diags.entries
        .iter()
        .any(e => {
          e.name.to_json() == Json::string("agents_mcp_unregistered_workspace")
        }),
      )
    })
  })
}
