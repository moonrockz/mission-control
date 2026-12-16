///|
fn claude_session_request(
  workspace_id : String,
) -> @app.StartAgentSessionRequest {
  {
    workspace_id,
    provider_id: Some("claude"),
    view_context: None,
    prompt: "Describe this workspace",
    mutation_policy: Some(ReadOnly),
    action: None,
    target: None,
    model: None,
    effort: None,
    client_request_id: None,
  }
}

///|
async fn expect_claude_start_refused(
  running : RunningServer,
  request : @app.StartAgentSessionRequest,
  notice : String,
) -> Unit {
  try ignore(running.call(@app.start_agent_session, request)) catch {
    Refused(message) => @expect.expect(message.contains(notice)).to_be_true()
    other => raise other
  } noraise {
    _ => fail("Unexpected session start")
  }
}

///|
async fn expect_claude_resume_refused(
  running : RunningServer,
  request : @app.SendAgentTurnRequest,
) -> Unit {
  try ignore(running.call(@app.send_agent_turn, request)) catch {
    Refused(message) =>
      @expect.expect(message.contains("connection changed")).to_be_true()
    other => raise other
  } noraise {
    _ => fail("Unexpected change to the connection of an existing session")
  }
}

///|
async test "Claude account connections keep Agents and Studio independent of Assist overrides" {
  with_bridge_place(async fn(place) {
    let bin = bridge_provider_folder(place.make("bin"))
    let workspace = place.make("workspace")
    let config = place.make("config")
    write_trusted_mcp_mode_config(config, "off")
    let calls = Ref(0)
    let runner = async fn(
      req : @agents_core.TurnRequest,
      _sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.sleep(0)
      calls.val += 1
      let form = req.context().action_id().as_string() == "assist-form"
      let envelope : @app.HostedBridgeEnvelope = {
        kind: Final,
        calls: [],
        final_answer: if form {
          None
        } else {
          Some("Done")
        },
        final_structured_json: if form {
          Some(fa_candidate_answer_json([]))
        } else {
          None
        },
      }
      @agents_core.TurnOutcome(
        status=Completed,
        structured_output=Some(envelope.to_json()),
      )
    }
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: claude_fixture_host(
          {
            ..place.machine.host_env,
            user_config_dir: Some(@core.FolderPath(config, test_platform())),
            env_vars: [("PATH", bin)],
          },
          place.folder,
        ),
        test_provider_runner: Some(runner),
      },
    }
    let session = Ref("")
    place.serve(place.options(), (running, _) => {
      let ws = fa_add_project_and_ws(running, workspace)
      let ordinary = claude_session_request(ws.workspace.to_string())
      let studio = {
        ..ordinary,
        action: Some("assist-form"),
        target: Some(ProductForm(fa_create_product_form(ws))),
        view_context: Some("Products"),
      }
      let started = running.call(@app.start_agent_session, ordinary)
      session.val = started.session_id
      ignore(wait_for_agent_session_settled(running, started.session_id))
      let initial = running.call(@app.claude_preferences, ReadPreferences)
      let saved = running.call(
        @app.claude_preferences,
        SaveMethod(ApiKey, initial.revision),
      )
      let follow : @app.SendAgentTurnRequest = {
        session_id: started.session_id,
        prompt: "Continue",
        model: None,
        effort: None,
        client_request_id: None,
      }
      ignore(running.call(@app.send_agent_turn, follow))
      let detail = wait_for_agent_session_settled(
        running,
        started.session_id,
        expected_turns=2,
      )
      let form = running.call(@app.start_agent_session, studio)
      ignore(wait_for_agent_session_settled(running, form.session_id))
      @expect.expect_all(s => {
        s.expect(saved.account_default).to_equal(None)
        s.expect(saved.account_profile_id is Some(_)).to_be_true()
        s.expect(detail.turns[1].status).to_equal(Completed)
        s.expect(calls.val).to_equal(3)
      })
      let existing = running.call(
        @app.claude_preferences,
        SaveDefault(ExistingConnection, saved.revision),
      )
      ignore(running.call(@app.send_agent_turn, follow))
      ignore(
        wait_for_agent_session_settled(
          running,
          started.session_id,
          expected_turns=3,
        ),
      )
      let changed = running.call(
        @app.claude_preferences,
        SaveDefault(Subscription, existing.revision),
      )
      @expect.expect(changed.override_method).to_equal(Some(ApiKey))
      for req in [ordinary, studio] {
        expect_claude_start_refused(running, req, "subscription login")
      }
      let missing = running.call(
        @app.claude_preferences,
        SaveDefault(ApiKey, changed.revision),
      )
      for req in [ordinary, studio] {
        expect_claude_start_refused(running, req, "ANTHROPIC_API_KEY")
      }
      @expect.expect(calls.val).to_equal(4)
      ignore(
        running.call(@app.claude_preferences, ResetDefault(missing.revision)),
      )
    })
    // Same launcher, different durable account in the shared session store.
    place.serve(place.options(instance="stable"), (running, _) => {
      ignore(fa_add_project_and_ws(running, workspace))
      let initial = running.call(@app.claude_preferences, ReadPreferences)
      ignore(
        running.call(
          @app.claude_preferences,
          SaveMethod(Subscription, initial.revision),
        ),
      )
      expect_claude_resume_refused(running, {
        session_id: session.val,
        prompt: "Continue in another account",
        effort: None,
        model: None,
        client_request_id: None,
      })
      @expect.expect(calls.val).to_equal(4)
    })
  })
}

///|
test "Claude account connections reject ambiguous API routes and pin selectors without credentials" {
  let key = ("ANTHROPIC_API_KEY", "synthetic")
  let host : @core.HostEnv = { ..@core.HostEnv::empty(Linux), env_vars: [key], }
  require_agent_api_key(host)
  for
    vars in [
      [],
      [("ANTHROPIC_API_KEY", " ")],
      [key, key],
      [key, ("anthropic_api_key", "other")],
      [key, ("ANTHROPIC_BASE_URL", "invalid")],
      [key, ("ANTHROPIC_AUTH_TOKEN", "other")],
      [key, ("CLAUDE_CODE_OAUTH_TOKEN", "other")],
      [key, ("CLAUDE_CODE_USE_BEDROCK", "1")],
      [key, ("CLAUDE_CODE_USE_VERTEX", "1")],
      [key, ("ANTHROPIC_CUSTOM_HEADERS", "other")],
    ] {
    try
      require_agent_api_key({
        ..host,
        env_vars: ReadOnlyArray::from_array(vars),
      })
    catch {
      Refusal(msg) => @expect.expect(msg.contains("synthetic")).to_be_false()
    } noraise {
      _ => fail("Expected refusal of missing or ambiguous credentials")
    }
  }
  let exe = @agent_common.AbsoluteExecutable("/bin/claude", Linux)
  let cfg = @agent_claude.ClaudeProviderConfig(env_passthrough=["AWS_REGION"])
  let fingerprint = fn(env_vars : ReadOnlyArray[(String, String)]) {
    agent_claude_route({ ..host, env_vars, }, exe, cfg, false)
  }
  let region = ("AWS_REGION", "us-east-1")
  let route = fingerprint([key, region])
  @expect.expect_all(s => {
    s
    .expect(fingerprint([region, ("ANTHROPIC_API_KEY", "rotated")]))
    .to_equal(route)
    s
    .expect(fingerprint([key, ("AWS_REGION", "us-west-2")]) == route)
    .to_be_false()
    s.expect(fingerprint([region]) == route).to_be_false()
    s
    .expect(
      fingerprint([key, region, ("WSL_DISTRO_NAME", "synthetic")]) == route,
    )
    .to_be_false()
  })
}

///|
async test "Claude account connections require bare support only for an explicit API default and never rebind a session" {
  // The planted POSIX executable checks actual argv. Windows runs the
  // shared Agents and Studio boundary test with the native fixture.
  guard !(test_platform() is Windows) else { return }
  with_place(async fn(place) {
    let bin = place.make("bin")
    let workspace = place.make("workspace")
    let marker = below(place.folder, "started")
    let fixture =
      #|#!/bin/sh
      #|if [ "$1" = "--version" ]; then echo "claude fixture"; exit 0; fi
      #|if [ "$1" = "--help" ]; then
      #|  echo 'Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages'
      #|  echo '  --bare-other  A description mentioning --bare'
      #|  exit 0
      #|fi
      #|[ "$ANTHROPIC_API_KEY" = "synthetic" ] || exit 1
      #|case " $* " in
      #|  *" --no-session-persistence "*) exit 1 ;;
      #|  *" --bare "*) route=api ;;
      #|  *) route=trusted ;;
      #|esac
      #|case " $* " in
      #|  *" --resume external-1 "*) route="$route-resume" ;;
      #|esac
      #|echo "$route" >> "$HOME/started"
      #|echo '{"type":"system","subtype":"init","session_id":"external-1"}'
      #|echo '{"type":"result","subtype":"success","is_error":false,"result":"ok","session_id":"external-1"}'
    ignore(write_planted_agent_script(bin, "claude", fixture))
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: claude_fixture_host(
          {
            ..place.machine.host_env,
            env_vars: [
              ("HOME", place.folder),
              ("PATH", bin),
              ("ANTHROPIC_API_KEY", "synthetic"),
            ],
          },
          place.folder,
        ),
      },
    }
    let req = claude_session_request(workspace)
    let session = Ref("")
    place.serve(place.options(), (running, _) => {
      let started = running.call(@app.start_agent_session, req)
      ignore(wait_for_agent_session_settled(running, started.session_id))
      let initial = running.call(@app.claude_preferences, ReadPreferences)
      let saved = running.call(
        @app.claude_preferences,
        SaveDefault(ApiKey, initial.revision),
      )
      expect_claude_start_refused(running, req, "--bare")
      ignore(
        write_planted_agent_script(
          bin,
          "claude",
          fixture.replace(old="--bare-other", new="--bare"),
        ),
      )
      let follow : @app.SendAgentTurnRequest = {
        session_id: started.session_id,
        prompt: "Continue",
        effort: None,
        model: None,
        client_request_id: None,
      }
      expect_claude_resume_refused(running, follow)
      let api = running.call(@app.start_agent_session, req)
      session.val = api.session_id
      ignore(wait_for_agent_session_settled(running, api.session_id))
      ignore(
        running.call(
          @app.claude_preferences,
          SaveMethod(Subscription, saved.revision),
        ),
      )
      ignore(
        running.call(@app.send_agent_turn, {
          ..follow,
          session_id: api.session_id,
        }),
      )
      ignore(
        wait_for_agent_session_settled(
          running,
          api.session_id,
          expected_turns=2,
        ),
      )
    })
    place.serve(place.options(), (running, _) => {
      let current = running.call(@app.claude_preferences, ReadPreferences)
      ignore(
        running.call(@app.claude_preferences, ResetDefault(current.revision)),
      )
      expect_claude_resume_refused(running, {
        session_id: session.val,
        prompt: "Continue",
        effort: None,
        model: None,
        client_request_id: None,
      })
      @expect.expect(@fs.read_file(marker).text()).to_equal(
        "trusted\napi\napi-resume\n",
      )
    })
  })
}
