///|
async fn write_planted_agent_script(
  dir : String,
  name : String,
  body : String,
) -> String {
  @fs.mkdir(dir, recursive=true, allow_exist=true, permission=0o700)
  let path = "\{dir}/\{name}"
  @fs.write_file(
    path,
    @utf8.encode(body),
    create_mode=CreateOrTruncate,
    permission=0o755,
  )
  path
}

///|
fn fake_claude_streaming_script(marker_file : String) -> String {
  let sb = StringBuilder()
  sb.write_string("#!/bin/sh\n")
  sb.write_string("if [ \"$1\" = \"--version\" ]; then\n")
  sb.write_string("  echo \"claude 2.1.339-test\"\n")
  sb.write_string("  exit 0\n")
  sb.write_string("fi\n")
  sb.write_string("if [ \"$1\" = \"--help\" ]; then\n")
  sb.write_string(
    "  echo \"Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages\"\n",
  )
  sb.write_string("  exit 0\n")
  sb.write_string("fi\n")
  sb.write_string(
    "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-claude-42\"}'\n",
  )
  sb.write_string(
    "echo '{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Hello \"}}}'\n",
  )
  sb.write_string(
    "echo '{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"streaming\"}}}'\n",
  )
  sb.write_string("i=0\n")
  sb.write_string("while [ ! -f \"\{marker_file}\" ] && [ $i -lt 200 ]; do\n")
  sb.write_string("  sleep 0.02\n")
  sb.write_string("  i=$((i + 1))\n")
  sb.write_string("done\n")
  sb.write_string(
    "echo '{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\" world!\"}}}'\n",
  )
  sb.write_string(
    "echo '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"Hello streaming world!\",\"session_id\":\"ext-claude-42\",\"usage\":{\"input_tokens\":10,\"cache_read_input_tokens\":2,\"output_tokens\":5},\"total_cost_usd\":0.002}'\n",
  )
  sb.write_string("exit 0\n")
  sb.to_string()
}

///|
fn fake_claude_long_running_script(pid_file : String) -> String {
  let sb = StringBuilder()
  sb.write_string("#!/bin/sh\n")
  sb.write_string("if [ \"$1\" = \"--version\" ]; then\n")
  sb.write_string("  echo \"claude 2.1.339-test\"\n")
  sb.write_string("  exit 0\n")
  sb.write_string("fi\n")
  sb.write_string("if [ \"$1\" = \"--help\" ]; then\n")
  sb.write_string(
    "  echo \"Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages\"\n",
  )
  sb.write_string("  exit 0\n")
  sb.write_string("fi\n")
  sb.write_string("echo $$ > \"\{pid_file}\"\n")
  sb.write_string(
    "trap 'echo \"{\\\"type\\\":\\\"result\\\",\\\"subtype\\\":\\\"error\\\",\\\"usage\\\":{\\\"input_tokens\\\":7,\\\"output_tokens\\\":3}}\"; exit 143' TERM\n",
  )
  sb.write_string(
    "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-long-1\"}'\n",
  )
  sb.write_string("i=0\n")
  sb.write_string("while [ $i -lt 300 ]; do\n")
  sb.write_string("  sleep 0.05\n")
  sb.write_string("  i=$((i + 1))\n")
  sb.write_string("done\n")
  sb.write_string("exit 0\n")
  sb.to_string()
}

///|
async test "private eventing-jsonl store passes permissions, safe stream IDs, optimistic concurrency, and torn-tail recovery gate" {
  with_limited_folder("mc-agent-store-gate-", async fn(root) {
    let clock = @eventing.Clock(() => {
      @eventing.Timestamp(1_764_720_000_000L) catch {
        _ => abort("valid ts")
      }
    })
    let store_a = open_private_agent_store(root, clock)
    let store_b = open_private_agent_store(root, clock)
    defer (@async.protect_from_cancel(() => store_b.close()) catch { _ => () })
    let s1 = @eventing.StreamId("agent-session/Session-A")
    let s2 = @eventing.StreamId("agent-session/session-a")
    let ev1 = @eventing.ProposedEvent(
      event_id=@eventing.EventId("evt-1"),
      event_type=@eventing.EventType("agent.test.v1"),
      payload=@eventing.Payload::Json({ "n": 1 }),
    )
    let ev2 = @eventing.ProposedEvent(
      event_id=@eventing.EventId("evt-2"),
      event_type=@eventing.EventType("agent.test.v1"),
      payload=@eventing.Payload::Json({ "n": 2 }),
    )
    // Case-distinct stream IDs stay isolated via SafeFileStem.
    ignore(store_a.event_store().append(s1, NoStream, [ev1], stream_type=None))
    ignore(store_b.event_store().append(s2, NoStream, [ev2], stream_type=None))
    assert_eq(store_a.event_store().read_stream(s1).length(), 1)
    assert_eq(store_a.event_store().read_stream(s2).length(), 1)

    // Competing optimistic concurrency append on s1 at Exact(1).
    let ev3a = @eventing.ProposedEvent(
      event_id=@eventing.EventId("evt-3a"),
      event_type=@eventing.EventType("agent.test.v1"),
      payload=@eventing.Payload::Json({ "n": 3 }),
    )
    let ev3b = @eventing.ProposedEvent(
      event_id=@eventing.EventId("evt-3b"),
      event_type=@eventing.EventType("agent.test.v1"),
      payload=@eventing.Payload::Json({ "n": 4 }),
    )
    let v1 = @eventing.StreamVersion(1L)
    ignore(
      store_a.event_store().append(s1, Exact(v1), [ev3a], stream_type=None),
    )
    let mut saw_conflict = false
    try
      ignore(
        store_b.event_store().append(s1, Exact(v1), [ev3b], stream_type=None),
      )
    catch {
      @eventing.EventStoreError::ConcurrencyConflict(..) => saw_conflict = true
      other =>
        fail("expected ConcurrencyConflict, got \{@debug.to_string(other)}")
    } noraise {
      _ => fail("expected ConcurrencyConflict")
    }
    assert_true(saw_conflict)

    // Verify 0700 dirs and 0600 files on POSIX.
    if !(@async.platform is Windows) {
      assert_eq(mode_of("\{root}/manifest.json"), "600")
      assert_eq(mode_of("\{root}/store.lock"), "600")
      assert_eq(mode_of("\{root}/streams"), "700")
      let stem = @jsonl_core.SafeFileStem::for_stream(s1).as_string()
      assert_eq(mode_of("\{root}/streams/\{stem}.jsonl"), "600")
    }
    store_a.close() catch {
      _ => ()
    }
    store_b.close() catch {
      _ => ()
    }

    // Torn-tail recovery: append partial line directly to s1's stream file and reopen.
    let stem = @jsonl_core.SafeFileStem::for_stream(s1).as_string()
    let stream_path = "\{root}/streams/\{stem}.jsonl"
    @fs.write_file(
      stream_path,
      b"{\"v\":1,\"torn_partial",
      create_mode=OpenOrCreate,
      append=true,
    )
    let repaired = open_private_agent_store(root, clock)
    defer (@async.protect_from_cancel(() => repaired.close()) catch { _ => () })
    assert_eq(repaired.event_store().read_stream(s1).length(), 2)
    let ev4 = @eventing.ProposedEvent(
      event_id=@eventing.EventId("evt-4"),
      event_type=@eventing.EventType("agent.test.v1"),
      payload=@eventing.Payload::Json({ "n": 5 }),
    )
    ignore(
      repaired
      .event_store()
      .append(s1, Exact(@eventing.StreamVersion(2L)), [ev4], stream_type=None),
    )
    assert_eq(repaired.event_store().read_stream(s1).length(), 3)
  })
}

///|
async test "workspace Sessions orders registered paths and IDs across restart and checks overrides only on new requests" {
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let path = place.make("workspace")
    let other = place.make("other")
    let id = @core.workspace_id_of(@core.FolderPath(path, test_platform())).to_string()
    let cfg = place.make("user")
    let bin = "\{place.folder}/bin"
    let marker = "\{place.folder}/go"
    @fs.write_file(marker, b"go", create_mode=CreateOrTruncate)
    let script = fake_claude_streaming_script(marker).replace(
      old="Usage: claude",
      new="Usage: claude --effort",
    )
    ignore(write_planted_agent_script(bin, "claude", script))
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(cfg, test_platform())),
          env_vars: [("HOME", place.folder), ("PATH", "\{bin}:/usr/bin:/bin")],
        },
      },
    }
    let req : @app.StartAgentSessionRequest = {
      view_context: None,
      workspace_id: path,
      provider_id: Some("claude"),
      prompt: "Private test prompt",
      mutation_policy: Some(ReadOnly),
      action: None,
      target: None,
      model: Some("claude-sonnet-4-6"),
      effort: Some(High),
      client_request_id: Some("first"),
    }
    let ids = []
    place.serve(place.options(), (running, _) => {
      ignore(
        running.call(@app.add_project, { path, title: None, caption: None, }),
      )
      let options = running.call(@app.list_agent_providers, {
        workspace_id: Some(id),
      })
      assert_true(
        options[0].models
        .iter()
        .any(m => m.id == "claude-sonnet-4-6" && m.efforts.contains(High)),
      )
      for ws in [path, id, other] {
        let started = running.call(@app.start_agent_session, {
          ..req,
          workspace_id: ws,
          client_request_id: if ws == path {
            Some("first")
          } else {
            None
          },
        })
        ids.push(started.session_id)
        running.stream_agent_session(
          started.session_id,
          after=started.start_sequence - 1L,
          turn_id=Some(started.turn_id),
          _ => (),
        )
      }
      let follow : @app.SendAgentTurnRequest = {
        session_id: ids[0],
        prompt: "Continue",
        model: Some("claude-opus-4-6"),
        effort: Some(Medium),
        client_request_id: Some("again"),
      }
      try
        ignore(
          running.call(@app.send_agent_turn, {
            ..follow,
            model: Some("unknown"),
          }),
        )
      catch {
        Refused(message) => assert_true(message.contains("Unsupported effort"))
        other => raise other
      } noraise {
        _ => fail("unknown model must not accept explicit effort")
      }
      let sent = running.call(@app.send_agent_turn, follow)
      assert_eq(sent.turn_id, "turn-2")
      running.stream_agent_session(
        sent.session_id,
        after=sent.start_sequence - 1L,
        turn_id=Some(sent.turn_id),
        _ => (),
      )
      @fs.write_file(
        "\{cfg}/mission-control.toml",
        b"[agents.providers.claude]\nenabled = false\n",
        create_mode=CreateOrTruncate,
      )
      assert_eq(running.call(@app.start_agent_session, req).session_id, ids[0])
      assert_eq(running.call(@app.send_agent_turn, follow), sent)
      try
        ignore(
          running.call(@app.start_agent_session, {
            ..req,
            client_request_id: Some("fresh"),
          }),
        )
      catch {
        Refused(_) => ()
        other => raise other
      } noraise {
        _ => fail("a new request needs an enabled provider")
      }
    })
    place.serve(place.options(), (running, _) => {
      for ws in [path, id] {
        let sessions = running.call(@app.list_agent_sessions, {
          workspace_id: Some(ws),
        })
        assert_eq(sessions.map(s => s.session_id), [ids[0], ids[1]])
        assert_eq(sessions[0].turn_count, 2)
        assert_false(
          sessions[0].to_json().stringify().contains("Private test prompt"),
        )
      }
      assert_eq(
        running
        .call(@app.list_agent_sessions, { workspace_id: Some(other), })
        .length(),
        1,
      )
    })
  })
}

///|
async test "resolve_advisory_context_paths rejects symlink escaping workspace root" {
  // POSIX symlinks without Developer Mode/SeCreateSymbolicLinkPrivilege are skipped on Windows.
  guard !(@async.platform is Windows) else { return }
  with_limited_folder("mc-ctx-contain-", async fn(root) {
    let ws = "\{root}/repo"
    let outside = "\{root}/outside"
    @fs.mkdir("\{ws}/docs", recursive=true, allow_exist=true, permission=0o700)
    @fs.mkdir(outside, recursive=true, allow_exist=true, permission=0o700)
    @fs.write_file("\{ws}/docs/ok.md", b"ok", create_mode=CreateOrTruncate)
    @fs.write_file(
      "\{outside}/secret.txt",
      b"secret",
      create_mode=CreateOrTruncate,
    )
    @fs.symlink(target="\{outside}/secret.txt", "\{ws}/docs/escape.txt")
    let ws_fp = @core.FolderPath(ws, test_platform())
    let ok_rel = @app.TreePath("docs/ok.md")
    let esc_rel = @app.TreePath("docs/escape.txt")
    let (allowed, diags) = resolve_advisory_context_paths(ws_fp, [
      ok_rel, esc_rel,
    ])
    assert_eq(allowed.length(), 1)
    assert_eq(diags.length(), 1)
    assert_true(diags[0].contains("escapes workspace root"))
  })
}

///|
async test "authenticated NDJSON stream delivers early events before exit, recovers on cursor reconnect, and leaves concurrent RPCs responsive" {
  // Planted `/bin/sh` provider scripts are POSIX-only; Windows uses native `.exe` launch fixtures.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    let marker = "\{place.folder}/release-child"
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_streaming_script(marker),
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
      },
    }
    let options = place.options()
    place.serve(options, (running, _) => {
      // Unauthenticated request to stream endpoint is rejected with 403.
      let unauth_client = @http.Client(running.address())
      defer unauth_client.close()
      unauth_client.request(Get, "/api/agents/sessions/missing/stream?after=0")
      let unauth_resp = unauth_client.end_request()
      assert_eq(unauth_resp.code, 403)
      ignore(unauth_client.read_all())

      // Discover providers.
      let providers = running.call(@app.list_agent_providers, {
        workspace_id: Some(ws_dir),
      })
      assert_eq(providers.length(), 2)
      assert_eq(providers[0].id, "claude")
      assert_true(providers[0].availability is Available(..))

      // Start session (returns immediately while child waits on marker file).
      let started = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Say hello",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: None,
        target: None,
        effort: None,
        client_request_id: Some("req-stream-1"),
      })
      // Idempotent retry with same client_request_id returns identical reply.
      let retried = running.call(@app.start_agent_session, {
        view_context: None,
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "Say hello",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: None,
        target: None,
        effort: None,
        client_request_id: Some("req-stream-1"),
      })
      assert_eq(retried, started)

      // Open raw HTTP stream BEFORE releasing the child process and confirm
      // early events arrive immediately while the child is still running!
      let client1 = @http.Client(running.address(), headers={
        "X-Mission-Control-Secret": running.secret.to_text(),
      })
      let encoded_id = @percent.encode(started.session_id)
      client1.request(
        Get,
        "/api/agents/sessions/\{encoded_id}/stream?after=\{started.start_sequence - 1L}&turn_id=\{started.turn_id}",
      )
      let resp1 = client1.end_request()
      assert_eq(resp1.code, 200)

      // Read first 3 committed events (TurnSubmitted, ExternalHandleCaptured, TextDelta) BEFORE marker exists!
      let first_batch : Array[@app.AgentSessionEvent] = []
      while first_batch.length() < 3 {
        match client1.read_until("\n") {
          Some(line) if !line.trim().is_empty() => {
            let ev : @app.AgentSessionEvent = @json.from_json(
              @json.parse(line.trim().to_owned()),
            )
            first_batch.push(ev)
          }
          _ => fail("stream ended before first 3 events arrived")
        }
      }
      // Verify concurrent RPCs remain responsive while stream & child are active!
      assert_eq(running.views(), 0)
      let listed = running.call(@app.list_agent_sessions, {
        workspace_id: None,
      })
      assert_eq(listed.length(), 1)

      // Disconnect mid-stream at cursor k!
      let cursor_k = first_batch[first_batch.length() - 1].sequence
      client1.close()

      // Release child so it finishes and emits TurnCompleted.
      @fs.write_file(marker, b"go", create_mode=CreateOrTruncate)

      // Reconnect with after=k and verify every remaining event arrives through TurnCompleted with zero gaps/duplicates.
      let tail_events : Array[@app.AgentSessionEvent] = []
      running.stream_agent_session(
        started.session_id,
        after=cursor_k,
        turn_id=Some(started.turn_id),
        ev => tail_events.push(ev),
      )
      let combined : Array[@app.AgentSessionEvent] = first_batch + tail_events
      let mut prev_seq = started.start_sequence - 1L
      let mut saw_completed = false
      for ev in combined {
        assert_eq(ev.sequence, prev_seq + 1L)
        prev_seq = ev.sequence
        if ev.payload is TurnCompleted(answer~, ..) {
          assert_eq(answer, "Hello streaming world!")
          saw_completed = true
        }
      }
      assert_true(saw_completed)
      // Verify the host captured FreshContext provenance in the durable session event stream.
      let sessions_dir = "\{place.folder}/home/agents/sessions"
      let prov_clock = @eventing.Clock(() => {
        @eventing.Timestamp(1_700_000_000_000L) catch {
          _ => abort("ts")
        }
      })
      let check_store = open_private_agent_store(sessions_dir, prov_clock)
      let recorded = check_store
        .event_store()
        .read_stream(@eventing.StreamId("agent-session/\{started.session_id}"))
      let codec = @agents_core.session_event_codec()
      let mut saw_fresh_prov = false
      for ev in recorded {
        let dec = codec.decode(ev.event_type(), ev.data())
        if dec is ProvenanceRecorded(provenance~) &&
          provenance.context_preparation() is FreshContext(..) {
          saw_fresh_prov = true
        }
      }
      check_store.close() catch {
        _ => ()
      }
      assert_true(saw_fresh_prov)
    })
  })
}

///|
async test "two instances sharing storage enforce TurnOwner arbitration and recover orphaned turns after crash" {
  // Planted `/bin/sh` provider scripts are POSIX-only; Windows uses native `.exe` launch fixtures.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    let pid_file = "\{place.folder}/child.pid"
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_long_running_script(pid_file),
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let base = @core.BaseFolder::of_env(
      test_platform(),
      Map([("MISSION_CONTROL_HOME", "\{place.folder}/home")]),
    )
    let stable_opts : ServeOptions = {
      folder: base.instance(@app.InstanceName("stable")),
      port: Free,
      version: @contracts.Version("1.2.3"),
    }
    let dev_opts : ServeOptions = {
      folder: base.instance(@app.InstanceName::dev()),
      port: Free,
      version: @contracts.Version("1.2.3"),
    }
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
      },
    }
    place.serve(stable_opts, (stable_srv, _) => {
      place.serve(dev_opts, (dev_srv, _) => {
        // Stable starts a long-running turn in shared `<BaseFolder>/agents/sessions/`.
        let started = stable_srv.call(@app.start_agent_session, {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id: ws_dir,
          prompt: "Hold open",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: None,
          target: None,
          effort: None,
          client_request_id: None,
        })
        // Wait briefly for child to start.
        @async.sleep(150)
        // Dev can inspect read-only.
        let detail = dev_srv.call(@app.read_agent_session, {
          session_id: started.session_id,
          after_sequence: None,
        })
        assert_eq(detail.summary.session_id, started.session_id)
        assert_eq(detail.summary.status, Running)
        // Dev refuses cancel and send with typed OwnedByOtherInstance(stable).
        let mut saw_cancel_refused = false
        try
          ignore(
            dev_srv.call(@app.cancel_agent_session, {
              session_id: started.session_id,
            }),
          )
        catch {
          OwnedByOtherInstance(instance_id="stable", ..) =>
            saw_cancel_refused = true
          other => fail("unexpected error: \{@debug.to_string(other)}")
        } noraise {
          _ => fail("expected OwnedByOtherInstance refusal")
        }
        assert_true(saw_cancel_refused)

        let mut saw_send_refused = false
        try
          ignore(
            dev_srv.call(@app.send_agent_turn, {
              session_id: started.session_id,
              prompt: "Second turn",
              model: None,
              effort: None,
              client_request_id: None,
            }),
          )
        catch {
          OwnedByOtherInstance(instance_id="stable", ..) =>
            saw_send_refused = true
          other => fail("unexpected error: \{@debug.to_string(other)}")
        } noraise {
          _ => fail("expected OwnedByOtherInstance refusal")
        }
        assert_true(saw_send_refused)

        // Owning instance `stable` cancels cleanly (and shutdown reaps child).
        let cancelled = stable_srv.call(@app.cancel_agent_session, {
          session_id: started.session_id,
        })
        assert_eq(cancelled.status, Cancelling)
        let tail : Array[@app.AgentSessionEvent] = []
        stable_srv.stream_agent_session(
          started.session_id,
          after=started.start_sequence - 1L,
          turn_id=Some(started.turn_id),
          ev => tail.push(ev),
        )
        assert_true(tail.iter().any(ev => ev.payload is TurnCancelled(..)))
      })
    })

    // Simulate crash recovery: write an orphaned Running turn owned by a dead
    // run of `stable`, then start a fresh `stable` instance and confirm it
    // reconciles the orphaned turn to TurnInterrupted and accepts a new turn!
    let sessions_dir = "\{place.folder}/home/agents/sessions"
    let clock = @eventing.Clock(() => {
      @eventing.Timestamp(1_764_720_000_000L) catch {
        _ => abort("ts")
      }
    })
    let raw_store = open_private_agent_store(sessions_dir, clock)
    let codec = @agents_core.session_event_codec()
    let orphan_sid = @agents_core.SessionId("as-orphan-crash-1")
    let orphan_tid = @agents_core.TurnId("turn-1")
    let dead_owner = @agents_core.TurnOwner(
      instance_id="stable",
      run_nonce="dead-crashed-run-nonce",
    )
    let e1 = codec.encode(
      SessionStarted(
        session_id=orphan_sid,
        provider_id=@agents_core.ProviderId::claude(),
        mutation_policy=ReadOnly,
        action_id=@agents_core.ActionId::general(),
        target=@agents_core.SubjectRef::Workspace(workspace_id=ws_dir),
        target_label=None,
        client_request_id=None,
        start_request_digest=None,
      ),
    )
    let e2 = codec.encode(
      TurnSubmitted(
        turn_id=orphan_tid,
        prompt=@agents_core.PromptText("Before crash"),
        owner=dead_owner,
        client_request_id=None,
      ),
    )
    ignore(
      raw_store
      .event_store()
      .append(
        @eventing.StreamId("agent-session/as-orphan-crash-1"),
        NoStream,
        [
          e1.to_proposed_event(event_id=@eventing.EventId("orphan-e1")),
          e2.to_proposed_event(event_id=@eventing.EventId("orphan-e2")),
        ],
        stream_type=Some(@eventing.StreamType("agent_session")),
      ),
    )
    raw_store.close() catch {
      _ => ()
    }

    // Replace claude script with fast completing script for follow-up turn.
    let done_marker = "\{place.folder}/done-immediately"
    @fs.write_file(done_marker, b"go", create_mode=CreateOrTruncate)
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_streaming_script(done_marker),
      ),
    )
    place.serve(stable_opts, (restarted, _) => {
      let detail = restarted.call(@app.read_agent_session, {
        session_id: "as-orphan-crash-1",
        after_sequence: None,
      })
      assert_eq(detail.summary.status, Ready)
      assert_eq(detail.turns.length(), 1)
      assert_true(detail.turns[0].status is Interrupted(..))
      // Submit follow-up turn after recovery!
      let follow_up = restarted.call(@app.send_agent_turn, {
        session_id: "as-orphan-crash-1",
        prompt: "Continue after recovery",
        model: None,
        effort: None,
        client_request_id: None,
      })
      let events : Array[@app.AgentSessionEvent] = []
      restarted.stream_agent_session(
        "as-orphan-crash-1",
        after=follow_up.start_sequence - 1L,
        turn_id=Some(follow_up.turn_id),
        ev => events.push(ev),
      )
      assert_true(events.iter().any(ev => ev.payload is TurnCompleted(..)))
    })
  })
}

///|
async test "trusted agents config errors fail closed on list_agent_providers and start_agent_session" {
  with_place(async fn(place) {
    let ws_dir = place.make("workspace")
    let user_cfg_dir = place.make("user-config")
    @fs.write_file(
      "\{user_cfg_dir}/mission-control.toml",
      @utf8.encode(
        "[agents]\nstorage_dir = \"relative/bad\"\n\n[agents.providers.claude]\nextra_args = [\"--yolo\"]\n",
      ),
      create_mode=CreateOrTruncate,
    )
    let user_cfg_fp = @core.FolderPath(user_cfg_dir, test_platform())
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(user_cfg_fp),
          env_vars: [("HOME", place.folder)],
        },
      },
    }
    let options = place.options()
    place.serve(options, (running, _) => {
      let providers = running.call(@app.list_agent_providers, {
        workspace_id: Some(ws_dir),
      })
      assert_eq(providers.length(), 2)
      for p in providers {
        assert_true(p.availability is Unusable(..))
        assert_true(p.effective_allowed_mutations.is_empty())
      }
      let mut refused = false
      try
        ignore(
          running.call(@app.start_agent_session, {
            view_context: None,
            provider_id: Some("claude"),
            workspace_id: ws_dir,
            prompt: "Should fail closed",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: None,
            target: None,
            effort: None,
            client_request_id: None,
          }),
        )
      catch {
        Refused(msg) => refused = msg.contains("trusted [agents] configuration")
        other => fail("unexpected error: \{@debug.to_string(other)}")
      } noraise {
        _ => fail("expected Refused on trusted config error")
      }
      assert_true(refused)
    })
  })
}

///|
async test "in-flight send_agent_turn retry with same client_request_id succeeds and concurrent start_agent_session deduplicates" {
  // Planted `/bin/sh` provider scripts are POSIX-only; Windows uses native `.exe` launch fixtures.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    let marker = "\{place.folder}/release-idem"
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_streaming_script(marker),
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
      },
    }
    let options = place.options()
    place.serve(options, (running, _) => {
      // Concurrent start_agent_session calls with identical client_request_id produce one session.
      let r1 : Ref[@app.StartAgentSessionReply?] = Ref(None)
      let r2 : Ref[@app.StartAgentSessionReply?] = Ref(None)
      @async.with_task_group(tg => {
        tg.spawn_bg(() => {
          r1.val = Some(
            running.call(@app.start_agent_session, {
              view_context: None,
              provider_id: Some("claude"),
              workspace_id: ws_dir,
              prompt: "Concurrent start",
              mutation_policy: Some(ReadOnly),
              model: None,
              action: None,
              target: None,
              effort: None,
              client_request_id: Some("idem-start-concurrent"),
            }),
          )
        })
        tg.spawn_bg(() => {
          r2.val = Some(
            running.call(@app.start_agent_session, {
              view_context: None,
              provider_id: Some("claude"),
              workspace_id: ws_dir,
              prompt: "Concurrent start",
              mutation_policy: Some(ReadOnly),
              model: None,
              action: None,
              target: None,
              effort: None,
              client_request_id: Some("idem-start-concurrent"),
            }),
          )
        })
      })
      guard (r1.val, r2.val) is (Some(s1), Some(s2)) else {
        fail("expected both concurrent start calls to succeed")
      }
      assert_eq(s1, s2)
      let sessions = running.call(@app.list_agent_sessions, {
        workspace_id: None,
      })
      assert_eq(sessions.length(), 1)

      // While turn-1 is STILL running, retrying send_agent_turn with turn-1's
      // client_request_id MUST return turn-1 idempotently instead of LiveLocal refusal.
      let in_flight_retry = running.call(@app.send_agent_turn, {
        session_id: s1.session_id,
        prompt: "Concurrent start",
        model: None,
        effort: None,
        client_request_id: Some("idem-start-concurrent"),
      })
      assert_eq(in_flight_retry.session_id, s1.session_id)
      assert_eq(in_flight_retry.turn_id, s1.turn_id)

      // Release child so server shuts down cleanly.
      @fs.write_file(marker, b"go", create_mode=CreateOrTruncate)
      running.stream_agent_session(
        s1.session_id,
        after=s1.start_sequence - 1L,
        turn_id=Some(s1.turn_id),
        _ => (),
      )
    })
  })
}

///|
async test "simultaneous start_agent_session across two instances with same client_request_id deduplicates to one session and one launch" {
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    let launch_log = "\{place.folder}/cross-instance-launches.log"
    let marker = "\{place.folder}/cross-instance-go"
    @fs.write_file(marker, b"go", create_mode=CreateOrTruncate)
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        "#!/bin/sh\n" +
        "if [ \"$1\" = \"--version\" ]; then echo 'claude 2.1.339'; exit 0; fi\n" +
        "if [ \"$1\" = \"--help\" ]; then echo 'claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --worktree --permission-mode'; exit 0; fi\n" +
        "echo launch >> \"\{launch_log}\"\n" +
        "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-xinst-1\",\"cwd\":\"/tmp\"}'\n" +
        "echo '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"session_id\":\"ext-xinst-1\",\"result\":\"done\",\"usage\":{\"input_tokens\":5,\"output_tokens\":2}}'\n",
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
      },
    }
    let base = place.options().folder.base()
    let inst_a : ServeOptions = {
      ..place.options(),
      folder: base.instance(@app.InstanceName("inst-a")),
    }
    let inst_b : ServeOptions = {
      ..place.options(),
      folder: base.instance(@app.InstanceName("inst-b")),
    }
    place.serve(inst_a, (srv_a, _) => {
      place.serve(inst_b, (srv_b, _) => {
        let r1 : Ref[@app.StartAgentSessionReply?] = Ref(None)
        let r2 : Ref[@app.StartAgentSessionReply?] = Ref(None)
        @async.with_task_group(tg => {
          tg.spawn_bg(() => {
            r1.val = Some(
              srv_a.call(@app.start_agent_session, {
                view_context: None,
                provider_id: Some("claude"),
                workspace_id: ws_dir,
                prompt: "Cross-instance idempotent start",
                mutation_policy: Some(ReadOnly),
                model: None,
                action: None,
                target: None,
                effort: None,
                client_request_id: Some("cross-inst-req-1"),
              }),
            )
          })
          tg.spawn_bg(() => {
            r2.val = Some(
              srv_b.call(@app.start_agent_session, {
                view_context: None,
                provider_id: Some("claude"),
                workspace_id: ws_dir,
                prompt: "Cross-instance idempotent start",
                mutation_policy: Some(ReadOnly),
                model: None,
                action: None,
                target: None,
                effort: None,
                client_request_id: Some("cross-inst-req-1"),
              }),
            )
          })
        })
        guard (r1.val, r2.val) is (Some(s1), Some(s2)) else {
          fail("expected both cross-instance starts to succeed")
        }
        assert_eq(s1, s2)
        srv_a.stream_agent_session(
          s1.session_id,
          after=s1.start_sequence - 1L,
          turn_id=Some(s1.turn_id),
          _ => (),
        )
        let launches = @fs.read_file(launch_log)
          .text()
          .trim()
          .split("\n")
          .filter(line => !line.trim().is_empty())
          .collect()
        assert_eq(launches.length(), 1)
      })
    })
  })
}

///|
async test "foreign instance B recovers orphaned turn from crashed-and-restarted instance A while A stays running" {
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    let done_marker = "\{place.folder}/done-immediately"
    @fs.write_file(done_marker, b"go", create_mode=CreateOrTruncate)
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_streaming_script(done_marker),
      ),
    )
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
      },
    }
    let base = place.options().folder.base()
    let inst_a : ServeOptions = {
      ..place.options(),
      folder: base.instance(@app.InstanceName("inst-a")),
    }
    let inst_b : ServeOptions = {
      ..place.options(),
      folder: base.instance(@app.InstanceName("inst-b")),
    }
    // Seed an orphaned Running session whose owner was a PRIOR crashed run of `inst-a`.
    let sessions_dir = "\{place.folder}/home/agents/sessions"
    let clock = @eventing.Clock(() => {
      @eventing.Timestamp(1_700_000_000_000L) catch {
        _ => abort("ts")
      }
    })
    let raw_store = open_private_agent_store(sessions_dir, clock)
    let codec = @agents_core.session_event_codec()
    let orphan_sid = @agents_core.SessionId("as-orphan-restarted-a")
    let orphan_tid = @agents_core.TurnId("turn-1")
    let old_a_owner = @agents_core.TurnOwner(
      instance_id="inst-a",
      run_nonce="prior-crashed-run-of-inst-a",
    )
    let e1 = codec.encode(
      SessionStarted(
        session_id=orphan_sid,
        provider_id=@agents_core.ProviderId::claude(),
        mutation_policy=ReadOnly,
        action_id=@agents_core.ActionId::general(),
        target=@agents_core.SubjectRef::Workspace(workspace_id=ws_dir),
        target_label=None,
        client_request_id=None,
        start_request_digest=None,
      ),
    )
    let e2 = codec.encode(
      TurnSubmitted(
        turn_id=orphan_tid,
        prompt=@agents_core.PromptText("Orphaned before restart"),
        owner=old_a_owner,
        client_request_id=None,
      ),
    )
    ignore(
      raw_store
      .event_store()
      .append(
        @eventing.StreamId("agent-session/as-orphan-restarted-a"),
        NoStream,
        [
          e1.to_proposed_event(event_id=@eventing.EventId("orphan-ra-e1")),
          e2.to_proposed_event(event_id=@eventing.EventId("orphan-ra-e2")),
        ],
        stream_type=Some(@eventing.StreamType("agent_session")),
      ),
    )
    raw_store.close() catch {
      _ => ()
    }
    // Now BOTH restarted `inst-a` (with a new run_nonce) AND `inst-b` are running!
    // `inst-b` MUST recover the orphaned session instead of returning OwnedByOtherInstance.
    place.serve(inst_a, (_, _) => {
      place.serve(inst_b, (srv_b, _) => {
        let detail = srv_b.call(@app.read_agent_session, {
          session_id: "as-orphan-restarted-a",
          after_sequence: None,
        })
        assert_eq(detail.summary.status, Ready)
        assert_eq(detail.turns.length(), 1)
        assert_true(detail.turns[0].status is Interrupted(..))
        let follow_up = srv_b.call(@app.send_agent_turn, {
          session_id: "as-orphan-restarted-a",
          prompt: "Recovered from inst-b while restarted inst-a runs",
          model: None,
          effort: None,
          client_request_id: None,
        })
        let events : Array[@app.AgentSessionEvent] = []
        srv_b.stream_agent_session(
          "as-orphan-restarted-a",
          after=follow_up.start_sequence - 1L,
          turn_id=Some(follow_up.turn_id),
          ev => events.push(ev),
        )
        assert_true(events.iter().any(ev => ev.payload is TurnCompleted(..)))
      })
    })
  })
}

///|
async test "F5: follow-up turn without external handle records latest model provenance and streams ProvenanceRecorded" {
  // Skip on Windows (owner: agents-runtime): `pkgs/agents/providers/common`
  // intentionally rejects `.cmd`/`.bat` and POSIX `#!/bin/sh` scripts on
  // Windows (`is_windows_spawnable_executable` requires `.exe`/`.com`), so
  // planted POSIX shell-script fixtures only execute on Linux/macOS.
  // Cross-platform provenance persistence and projection are verified on all
  // targets in `pkgs/agents/core` and `tests/agents-acceptance`.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    // Fake provider emits no session_id so `external_handle` remains `None` across turns.
    let claude_script =
      #|#!/bin/sh
      #|if [ "$1" = "--version" ]; then echo "claude 2.1.339-test"; exit 0; fi
      #|if [ "$1" = "--help" ]; then echo "Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages"; exit 0; fi
      #|cat >/dev/null
      #|echo '{"type":"assistant","message":{"content":[{"type":"text","text":"Reply ok"}]}}'
      #|echo '{"type":"result","subtype":"success","is_error":false,"result":"Reply ok"}'
    ignore(write_planted_agent_script(bin_dir, "claude", claude_script))
    let env_vars : ReadOnlyArray[(String, String)] = [
      ("PATH", "\{bin_dir}:/usr/bin:/bin"),
      ("HOME", place.folder),
    ]
    let place = {
      ..place,
      machine: {
        ..place.machine,
        host_env: {
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: None,
          env_vars,
        },
      },
    }
    place.serve(place.options(), (running, _) => {
      let start = running.call(@app.start_agent_session, {
        provider_id: Some("claude"),
        workspace_id: ws_dir,
        prompt: "First turn",
        mutation_policy: Some(ReadOnly),
        model: Some("claude-sonnet-4-6"),
        effort: None,
        client_request_id: None,
        action: None,
        view_context: None,
        target: None,
      })
      let evs1 : Array[@app.AgentSessionEvent] = []
      running.stream_agent_session(
        start.session_id,
        after=0L,
        turn_id=Some(start.turn_id),
        ev => evs1.push(ev),
      )
      assert_true(
        evs1
        .iter()
        .any(ev => {
          ev.payload is ProvenanceRecorded(provenance~) &&
          provenance.model_id == Some("claude-sonnet-4-6") &&
          provenance.context_preparation is FreshContext(..)
        }),
      )
      let detail1 = running.call(@app.read_agent_session, {
        session_id: start.session_id,
        after_sequence: None,
      })
      assert_eq(detail1.summary.external_handle, None)
      assert_eq(
        detail1.summary.provenance.bind(p => p.model_id),
        Some("claude-sonnet-4-6"),
      )

      // Follow-up switches to model B even though `external_handle` is still None.
      let follow = running.call(@app.send_agent_turn, {
        session_id: start.session_id,
        prompt: "Second turn with model B",
        model: Some("claude-opus-4-6"),
        effort: None,
        client_request_id: None,
      })
      let evs2 : Array[@app.AgentSessionEvent] = []
      running.stream_agent_session(
        start.session_id,
        after=detail1.last_committed_sequence,
        turn_id=Some(follow.turn_id),
        ev => evs2.push(ev),
      )
      assert_true(
        evs2
        .iter()
        .any(ev => {
          ev.payload is ProvenanceRecorded(provenance~) &&
          provenance.model_id == Some("claude-opus-4-6") &&
          provenance.context_preparation == UnknownContext
        }),
      )
      let listed = running.call(@app.list_agent_sessions, {
        workspace_id: Some(ws_dir),
      })
      guard listed.iter().find_first(s => s.session_id == start.session_id)
        is Some(row) else {
        fail("expected session in list")
      }
      assert_eq(row.provenance.bind(p => p.model_id), Some("claude-opus-4-6"))
      assert_eq(
        row.provenance.map(p => p.context_preparation),
        Some(@app.AgentContextPreparationDto::UnknownContext),
      )
    })
  })
}
