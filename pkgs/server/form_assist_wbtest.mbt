// End-to-end white-box tests for `add-studio-form-assist` Group 3 (Tasks 3.1–3.7):
// - TURN-1 start validation, concurrent replay binding, mismatched request IDs,
//   partial-start recovery, unsafe store/temp/MCP paths, and zero transient/final writes
// - P1 answer channel & hosted modes (MCP-attached, Auto fallback, Required fail-closed,
//   Hosted Non-MCP strict 4-field bridge, batched reads, denied writes, malformed/dual-channel/oversized)
// - CHECK-1 candidate overlay & ProductProfile verification (workspace overrides, warnings,
//   blocking errors, MissingInput, mid-turn stale target, zero proposals, zero disk diffs)
// - Conditional `preview_product_draft` precondition & cache isolation
// - Published `assist-form` action, single-turn enforcement, Apply refusal, cancel race, replay

///|
fn fa_create_product_form(
  ws_ref : @app.WorkspaceRef,
  title~ : String = "Eventing Core",
  description~ : String? = None,
  charter~ : @app.CharterDraft? = Some(
    Inline(
      preamble="Core eventing runtime.",
      why_it_exists=Some("Deterministic event handling."),
      who_it_serves=None,
      what_it_does_not_do=None,
    ),
  ),
  bundle_preset~ : @app.ProductFormBundleChoice = Preset(PerResourceKb),
  bundle_dir~ : String = "kb/eventing-core",
  document_path~ : String = "/product.md",
  bootstrap_bundle~ : Bool = true,
  bundle_dir_touched~ : Bool = false,
  doc_path_touched~ : Bool = false,
  bootstrap_bundle_touched~ : Bool = false,
  revision~ : Int64 = 1L,
  requested_fields~ : ReadOnlyArray[@app.ProductFormFieldId] = [],
) -> @app.ProductFormTarget {
  let draft : @app.CreateProductDraft = {
    kind: Product,
    bundle_dir,
    document_path,
    bootstrap_bundle,
    title,
    description,
    component_kind: None,
    version: None,
    versioning_strategy: None,
    lifecycle: None,
    owner: None,
    suite: None,
    member_products: [],
    parent_product: None,
    repositories: [],
    tags: [],
    charter,
    requirements: [],
    connections: [],
    depends_on: [],
    attributes: [],
  }
  let placement : @app.ProductFormPlacementState = {
    bundle_preset,
    bundle_dir,
    document_path,
    bootstrap_bundle,
    bundle_dir_touched,
    doc_path_touched,
    bootstrap_bundle_touched,
    parent_doc_path: None,
  }
  let visible_charter : @app.ProductFormCharterState = match charter {
    Some(
      Inline(preamble~, why_it_exists~, who_it_serves~, what_it_does_not_do~),
    ) =>
      InlineCharter(
        preamble~,
        why_it_exists~,
        who_it_serves~,
        what_it_does_not_do~,
      )
    Some(Linked(path~, create_if_missing~)) =>
      LinkedCharter(path~, create_if_missing~)
    None => NoCharter
  }
  {
    version: @app.product_form_target_version,
    workspace: ws_ref,
    form_id: "studio-create-1",
    revision,
    mode: CreateForm(draft~, placement~),
    visible: {
      title,
      description,
      owner: None,
      version: None,
      versioning_strategy: None,
      lifecycle: None,
      component_kind: None,
      tags: [],
      repositories: [],
      charter: visible_charter,
      attributes: [],
      cleared_fields: [],
    },
    requested_fields,
  }
}

///|
async fn fa_init_git_repo(dir : String) -> Unit {
  ignore(@process.run("git", ["init", "-q"], cwd=dir))
  ignore(
    @process.run("git", ["config", "user.email", "test@example.com"], cwd=dir),
  )
  ignore(@process.run("git", ["config", "user.name", "Test User"], cwd=dir))
  ignore(@process.run("git", ["add", "."], cwd=dir))
  ignore(@process.run("git", ["commit", "-q", "-m", "init"], cwd=dir))
}

///|
async fn fa_add_project_and_ws(
  running : RunningServer,
  ws_dir : String,
) -> @app.WorkspaceRef {
  let added : @app.AddedProject = @json.from_json(
    control_call(running, "add_project", { "path": Json::string(ws_dir) }).json(),
  )
  let ws_id = match added.target {
    WorkspaceRoot(id) => id
    RepositoryOnly => fail("expected workspace root")
  }
  { project: added.project.id, workspace: ws_id, }
}

///|
fn fa_candidate_answer_json(
  suggestions : Array[@app.ProductFormModelSuggestion],
  note~ : String? = None,
) -> String {
  let answer : @app.ProductFormCandidateAnswer = {
    suggestions: ReadOnlyArray::from_array(suggestions),
    note,
  }
  answer.to_json().stringify()
}

///|
async test "AssistForm Task 3.1: start validation, concurrent idempotent replay, mismatch refusal, partial recovery, and minimal history" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let ws_dir = place.make("workspace")
    let unregistered_dir = place.make("unregistered")
    @fs.write_file(
      "\{ws_dir}/README.md",
      @utf8.encode(
        "# Eventing Core\n\nDeterministic eventing runtime for backend services.\n",
      ),
      create_mode=CreateOrTruncate,
    )
    write_trusted_mcp_mode_config(user_dir, "off")

    let launch_count = Ref(0)
    let fake_runner = async fn(
      req : @agents_core.TurnRequest,
      _sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.sleep(30)
      launch_count.val += 1
      let _ = req
      let ans = fa_candidate_answer_json([
        {
          field: Description,
          value: TextValue(
            "Deterministic eventing runtime for backend services.",
          ),
          rationale: "Grounded in workspace README.",
          source_ids: ["src-1"],
        },
      ])
      let env : @app.HostedBridgeEnvelope = {
        kind: Final,
        calls: [],
        final_answer: None,
        final_structured_json: Some(ans),
      }
      @agents_core.TurnOutcome(
        status=Completed,
        structured_output=Some(env.to_json()),
      )
    }
    let env_vars : ReadOnlyArray[(String, String)] = [("PATH", bin_dir)]
    let place_fa = {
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
    place_fa.serve(place_fa.options(), (running, _) => {
      let ws_ref = fa_add_project_and_ws(running, ws_dir)
      let form = fa_create_product_form(ws_ref)

      // 1. WorkspaceWrite refused before store creation or provider launch.
      let mut write_refused = false
      ignore(
        running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "Fill missing fields",
          mutation_policy: Some(WorkspaceWrite),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: Some("req-write-refused"),
        }),
      ) catch {
        _ => write_refused = true
      }
      assert_true(write_refused)
      assert_eq(launch_count.val, 0)

      // 2. Unregistered absolute workspace refused before provider launch.
      let mut unreg_refused = false
      ignore(
        running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: unregistered_dir,
          prompt: "Fill missing fields",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: Some("req-unreg-refused"),
        }),
      ) catch {
        _ => unreg_refused = true
      }
      assert_true(unreg_refused)
      assert_eq(launch_count.val, 0)

      // 3. Concurrent identical starts with same client_request_id -> 1 session, 1 provider launch.
      let start_req : @app.StartAgentSessionRequest = {
        view_context: Some("Products"),
        provider_id: Some("claude"),
        workspace_id: ws_ref.workspace.to_string(),
        prompt: "Fill missing fields",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("assist-form"),
        target: Some(ProductForm(form)),
        effort: None,
        client_request_id: Some("req-concurrent-1"),
      }
      let replies : Array[@app.StartAgentSessionReply] = []
      @async.with_task_group(tg => {
        let t1 = tg.spawn(() => {
          running.call(@app.start_agent_session, start_req)
        })
        let t2 = tg.spawn(() => {
          running.call(@app.start_agent_session, start_req)
        })
        replies.push(t1.wait())
        replies.push(t2.wait())
      })
      assert_eq(replies.length(), 2)
      assert_eq(replies[0].session_id, replies[1].session_id)
      assert_eq(replies[0].turn_id, replies[1].turn_id)
      assert_eq(replies[0].start_sequence, replies[1].start_sequence)

      let detail = wait_for_agent_session_settled(
        running,
        replies[0].session_id,
      )
      assert_eq(launch_count.val, 1)
      assert_eq(detail.turns[0].status, Completed)

      // 4. Mismatched request payload reusing same client_request_id -> refused!
      let changed_form = fa_create_product_form(ws_ref, revision=2L)
      let mut mismatch_refused = false
      ignore(
        running.call(@app.start_agent_session, {
          ..start_req,
          target: Some(ProductForm(changed_form)),
        }),
      ) catch {
        _ => mismatch_refused = true
      }
      assert_true(mismatch_refused)
      assert_eq(launch_count.val, 1)

      // 5. Cross-action reuse of same client_request_id -> refused!
      let mut cross_action_refused = false
      ignore(
        running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "General turn",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("general"),
          target: None,
          effort: None,
          client_request_id: Some("req-concurrent-1"),
        }),
      ) catch {
        _ => cross_action_refused = true
      }
      assert_true(cross_action_refused)

      // 6. Persisted JSONL stores only ordinary prompt + Workspace target (NOT full ProductFormTarget or evidence packet).
      assert_eq(detail.turns[0].prompt, "Fill missing fields")
      let store_dir = @core.resolve_agent_sessions_dir(
        load_agents_config_from_disk(None, place_fa.machine.host_env),
        place.options().folder,
      ).to_string()
      let streams_dir = "\{store_dir}/streams"
      assert_true(@fs.exists(streams_dir))
      let stream_entries = @fs.readdir(streams_dir)
      assert_true(!stream_entries.is_empty())
      for entry in stream_entries {
        if entry.has_suffix(".jsonl") {
          let raw_jsonl = @fs.read_file("\{streams_dir}/\{entry}").text()
          assert_false(raw_jsonl.contains("MISSION_CONTROL_FORM_ASSIST_PACKET"))
          assert_false(raw_jsonl.contains("bundle_preset"))
        }
      }

      // 7. Partial-start recovery: commit bare SessionStarted with client_request_id
      //    and digest (without TurnSubmitted), then retry start_agent_session -> completes
      //    without creating a second session!
      let partial_form = fa_create_product_form(ws_ref, revision=9L)
      let partial_digest = @core.canonical_form_assist_request_digest(
        workspace_id=ws_ref.workspace.to_string(),
        prompt="Recover partial start",
        provider_id=Some("claude"),
        model=None,
        effort=None,
        mutation_policy=Some(ReadOnly),
        form=partial_form,
      )
      let sessions_before = running.call(@app.list_agent_sessions, {
        workspace_id: Some(ws_ref.workspace.to_string()),
      })
      let pstore = open_private_agent_store(
        store_dir,
        @eventing.Clock(() => {
          @eventing.Timestamp(1_765_000_000_000L) catch {
            _ => panic()
          }
        }),
      )
      let codec = @agents_core.session_event_codec()
      let sid = @agents_core.SessionId("sess-partial-recover") catch {
        _ => panic()
      }
      let cid = @agents_core.ClientRequestId("req-partial-recover") catch {
        _ => panic()
      }
      let started_ev = @agents_core.SessionEvent::SessionStarted(
        session_id=sid,
        provider_id=@agents_core.ProviderId("claude") catch { _ => panic() },
        mutation_policy=ReadOnly,
        action_id=@agents_core.ActionId("assist-form") catch { _ => panic() },
        target=Workspace(workspace_id=ws_ref.workspace.to_string()),
        target_label=None,
        client_request_id=Some(cid),
        start_request_digest=Some(partial_digest),
      )
      let enc = codec.encode(started_ev)
      let stream_id = @eventing.StreamId("agent-session/sess-partial-recover") catch {
        _ => panic()
      }
      let stream_type = @eventing.StreamType("agent_session") catch {
        _ => panic()
      }
      let ev_id = @eventing.EventId("ev-partial-recover-1") catch {
        _ => panic()
      }
      ignore(
        pstore
        .event_store()
        .append(
          stream_id,
          @eventing.ExpectedVersion::NoStream,
          [enc.to_proposed_event(event_id=ev_id)],
          stream_type=Some(stream_type),
        ) catch {
          err => fail("append partial SessionStarted: \{@debug.to_string(err)}")
        },
      )
      let recovered = running.call(@app.start_agent_session, {
        view_context: Some("Products"),
        provider_id: Some("claude"),
        workspace_id: ws_ref.workspace.to_string(),
        prompt: "Recover partial start",
        mutation_policy: Some(ReadOnly),
        model: None,
        action: Some("assist-form"),
        target: Some(ProductForm(partial_form)),
        effort: None,
        client_request_id: Some("req-partial-recover"),
      })
      assert_eq(recovered.session_id, "sess-partial-recover")
      let rec_detail = wait_for_agent_session_settled(
        running,
        recovered.session_id,
      )
      assert_eq(rec_detail.turns.length(), 1)
      assert_eq(rec_detail.turns[0].status, Completed)
      let sessions_after = running.call(@app.list_agent_sessions, {
        workspace_id: Some(ws_ref.workspace.to_string()),
      })
      assert_eq(sessions_after.length(), sessions_before.length() + 1)
    })
  })
}

///|
async test "AssistForm Task 3.2 (P1): zero transient or final writes to checkout, .git, or mounts; unsafe store/temp/symlink rejected" {
  guard !(@async.platform is Windows) else { return }
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let ws_dir = place.make("repo")
    let mount_dir = place.make("mounted-kb")
    let symlink_alias = "\{place.folder}/alias-into-repo"
    @fs.write_file(
      "\{ws_dir}/README.md",
      @utf8.encode("# Zero Write Repo\n\nVerified read-only repository.\n"),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{mount_dir}/index.md",
      @utf8.encode(
        "---\ntitle: Shared KB\nokf_version: \"0.3\"\n---\n# Shared KB\n",
      ),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/mission-control.toml",
      @utf8.encode("[[mounts]]\nname = \"shared\"\npath = \"\{mount_dir}\"\n"),
      create_mode=CreateOrTruncate,
    )
    fa_init_git_repo(ws_dir)
    ignore(@process.run("ln", ["-s", ws_dir, symlink_alias]))
    write_trusted_mcp_mode_config(user_dir, "auto")

    let ws_before = snapshot_tree(ws_dir)
    let mount_before = snapshot_tree(mount_dir)

    // Part A: Unsafe store_dir via symlink alias into checkout -> refused BEFORE any write!
    let unsafe_user_dir = place.make("unsafe-user-cfg")
    @fs.write_file(
      "\{unsafe_user_dir}/mission-control.toml",
      @utf8.encode(
        "[agents]\nmcp_mode = \"off\"\nstorage_dir = \"\{symlink_alias}/.evil-sessions\"\n",
      ),
      create_mode=CreateOrTruncate,
    )
    let unsafe_launches = Ref(0)
    @async.with_task_group(group => {
      let real_machine = RealMachine::RealMachine(group) as &Machine
      let place_unsafe = {
        ..place,
        machine: {
          ..place.machine,
          machine: real_machine,
          host_env: {
            platform: test_platform(),
            system_config_dir: None,
            user_config_dir: Some(
              @core.FolderPath(unsafe_user_dir, test_platform()),
            ),
            env_vars: [("PATH", bin_dir)],
          },
          test_provider_runner: Some(async fn(_req, _sink, _cancel) {
            @async.pause()
            unsafe_launches.val += 1
            @agents_core.TurnOutcome(status=Failed("should never run"))
          }),
        },
      }
      place_unsafe.serve(place_unsafe.options(), (running, _) => {
        let ws_ref = fa_add_project_and_ws(running, ws_dir)
        let form = fa_create_product_form(ws_ref)
        let mut refused = false
        ignore(
          running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "Assist form",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(form)),
            effort: None,
            client_request_id: Some("req-unsafe-store"),
          }),
        ) catch {
          _ => refused = true
        }
        assert_true(refused)
        assert_eq(unsafe_launches.val, 0)
        assert_false(@fs.exists("\{ws_dir}/.evil-sessions"))
        assert_eq(snapshot_tree(ws_dir), ws_before)
        assert_eq(snapshot_tree(mount_dir), mount_before)
      })
    })

    // Part B: Unsafe TMPDIR/TEMP/TMP pointing inside checkout + MCP Auto fallback ->
    // scratch redirected outside protected roots; mid-turn AND post-turn snapshots identical!
    let mid_turn_ws_unchanged = Ref(false)
    let mid_turn_mount_unchanged = Ref(false)
    let observed_mcp_paths : Array[String?] = []
    let round = Ref(0)
    @async.with_task_group(group => {
      let real_machine = RealMachine::RealMachine(group) as &Machine
      let place_safe = {
        ..place,
        machine: {
          ..place.machine,
          machine: real_machine,
          mcp_starter: Some({
            program: "/abs/test/mission-control",
            args: ["mcp"],
          }),
          host_env: {
            platform: test_platform(),
            system_config_dir: None,
            user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
            env_vars: [
              ("PATH", bin_dir),
              ("TMPDIR", "\{ws_dir}/.git"),
              ("TEMP", mount_dir),
              ("TMP", symlink_alias),
            ],
          },
          test_provider_runner: Some(async fn(req, sink, _cancel) {
            @async.pause()
            round.val += 1
            observed_mcp_paths.push(
              req.mcp_config_path().map(p => p.as_string()),
            )
            // Snapshot checkout (including .git!) and mount DURING the active turn!
            mid_turn_ws_unchanged.val = snapshot_tree(ws_dir) == ws_before
            mid_turn_mount_unchanged.val = snapshot_tree(mount_dir) ==
              mount_before
            if round.val == 1 {
              // Simulate MCP auto probe not connecting -> triggers fallback to Hosted Non-MCP!
              sink(
                McpServerStatusObserved(servers=[("mission-control", "failed")]),
              )
              return @agents_core.TurnOutcome(status=Cancelled)
            }
            // Round 2: Hosted Non-MCP strict 4-field final answer.
            let ans = fa_candidate_answer_json([
              {
                field: Description,
                value: TextValue("Verified read-only repository."),
                rationale: "From README.md.",
                source_ids: ["src-1"],
              },
            ])
            let env : @app.HostedBridgeEnvelope = {
              kind: Final,
              calls: [],
              final_answer: None,
              final_structured_json: Some(ans),
            }
            @agents_core.TurnOutcome(
              status=Completed,
              structured_output=Some(env.to_json()),
            )
          }),
        },
      }
      place_safe.serve(place_safe.options(), (running, _) => {
        let ws_ref = fa_add_project_and_ws(running, ws_dir)
        let form = fa_create_product_form(ws_ref)
        let started = running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "Suggest description",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: Some("req-zero-writes-fallback"),
        })
        let detail = wait_for_agent_session_settled(running, started.session_id)
        assert_eq(detail.turns[0].status, Completed)
        assert_true(mid_turn_ws_unchanged.val)
        assert_true(mid_turn_mount_unchanged.val)
        // MCP config path during Auto probe must NOT lie inside ws_dir, .git, or mount_dir.
        assert_eq(observed_mcp_paths.length(), 2)
        match observed_mcp_paths[0] {
          Some(p) => {
            assert_false(p.has_prefix(ws_dir))
            assert_false(p.has_prefix(mount_dir))
            // Cleaned up after turn finishes!
            assert_false(@fs.exists(p))
          }
          None => fail("expected external MCP config path on Auto probe")
        }
        assert_eq(observed_mcp_paths[1], None)
        // Final snapshots identical byte-for-byte.
        assert_eq(snapshot_tree(ws_dir), ws_before)
        assert_eq(snapshot_tree(mount_dir), mount_before)
      })
    })
  })
}

///|
async test "AssistForm Tasks 3.3 & 3.4 (P1): stdin-only private input, Hosted Non-MCP batching + denied writes, strict channel rejections, and MCP Required" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let ws_dir = place.make("workspace")
    @fs.write_file(
      "\{ws_dir}/README.md",
      @utf8.encode("# SecretMarker-991\n\nCloud billing engine.\n"),
      create_mode=CreateOrTruncate,
    )
    write_trusted_mcp_mode_config(user_dir, "off")

    let observed_requests : Array[@agents_core.TurnRequest] = []
    let round_by_prompt : Map[String, Int32] = Map([])
    let fake_runner = async fn(
      req : @agents_core.TurnRequest,
      sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.pause()
      observed_requests.push(req)
      let prompt = req.context().prompt().as_string()
      // Assert P1 invariant: private form/evidence text NEVER leaks into system_context or output_schema!
      assert_true(req.stdin_prompt())
      assert_eq(
        req.context().system_context(),
        @core.assist_form_static_system_context,
      )
      assert_false(req.context().system_context().contains("SecretMarker-991"))
      if req.context().output_schema() is Some(schema) {
        assert_false(schema.stringify().contains("SecretMarker-991"))
      }

      if prompt.contains("CASE_BATCHED_BRIDGE") ||
        req.external_handle().map(h => h.as_string()) == Some("ext-fa-batch") {
        let r = round_by_prompt.get("batch").unwrap_or(0) + 1
        round_by_prompt["batch"] = r
        let handle = @agents_core.ExternalSessionHandle("ext-fa-batch") catch {
          _ => panic()
        }
        if r == 1 {
          let env : @app.HostedBridgeEnvelope = {
            kind: ToolCalls,
            calls: [
              { tool: "list_products", arguments_json: "{}", },
              {
                tool: "read_document_text",
                arguments_json: "{\"path\":\"README.md\"}",
              },
              {
                tool: "save_product_resource",
                arguments_json: "{\"mode\":{\"Create\":{\"kind\":\"Product\",\"bundle_dir\":\"kb/bad\",\"document_path\":\"/product.md\",\"bootstrap_bundle\":true,\"title\":\"Bad\"}}}",
              },
            ],
            final_answer: None,
            final_structured_json: None,
          }
          return @agents_core.TurnOutcome(
            status=Completed,
            structured_output=Some(env.to_json()),
            external_handle=Some(handle),
          )
        }
        // Round 2: verify denied write reported PolicyDenied and README read succeeded.
        assert_true(prompt.contains("Cloud billing engine."))
        assert_true(prompt.contains("PolicyDenied"))
        let ans = fa_candidate_answer_json([
          {
            field: Description,
            value: TextValue("Cloud billing engine."),
            rationale: "Grounded in README.md.",
            source_ids: ["src-1"],
          },
        ])
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: None,
          final_structured_json: Some(ans),
        }
        return @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
          external_handle=Some(handle),
        )
      }

      if prompt.contains("CASE_BARE_ANSWER") {
        // Direct candidate answer bypassing the strict 4-field bridge envelope MUST fail!
        let bare = @json.parse(
          fa_candidate_answer_json([
            {
              field: Description,
              value: TextValue("Should not pass bare."),
              rationale: "Bypass attempt",
              source_ids: ["src-1"],
            },
          ]),
        ) catch {
          _ => panic()
        }
        return @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(bare),
        )
      }

      if prompt.contains("CASE_DUAL_CHANNEL") {
        // Both final_answer and final_structured_json populated -> MUST fail closed!
        let ans = fa_candidate_answer_json([
          {
            field: Description,
            value: TextValue("Dual channel attempt."),
            rationale: "Dual",
            source_ids: ["src-1"],
          },
        ])
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: Some("prose shadow channel"),
          final_structured_json: Some(ans),
        }
        return @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
        )
      }

      if prompt.contains("CASE_OVERSIZED") {
        let huge = String::make(34_000, 'x')
        let ans = fa_candidate_answer_json([
          {
            field: Description,
            value: TextValue(huge),
            rationale: "Too large",
            source_ids: ["src-1"],
          },
        ])
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: None,
          final_structured_json: Some(ans),
        }
        return @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
        )
      }

      if prompt.contains("CASE_MCP_CONNECTED") {
        sink(
          McpServerStatusObserved(servers=[("mission-control", "connected")]),
        )
        let ans = @json.parse(
          fa_candidate_answer_json([
            {
              field: Description,
              value: TextValue("MCP-attached grounded description."),
              rationale: "Grounded via attached MCP.",
              source_ids: ["src-1"],
            },
          ]),
        ) catch {
          _ => panic()
        }
        return @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(ans),
        )
      }

      // CASE_MCP_DISCONNECTED
      sink(McpServerStatusObserved(servers=[("mission-control", "failed")]))
      @agents_core.TurnOutcome(status=Cancelled)
    }

    @async.with_task_group(group => {
      let real_machine = RealMachine::RealMachine(group) as &Machine
      let place_ch = {
        ..place,
        machine: {
          ..place.machine,
          machine: real_machine,
          mcp_starter: Some({
            program: "/abs/test/mission-control",
            args: ["mcp"],
          }),
          host_env: {
            platform: test_platform(),
            system_config_dir: None,
            user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
            env_vars: [("PATH", bin_dir)],
          },
          test_provider_runner: Some(fake_runner),
        },
      }
      place_ch.serve(place_ch.options(), (running, _) => {
        let ws_ref = fa_add_project_and_ws(running, ws_dir)
        let form = fa_create_product_form(ws_ref, title="SecretMarker-991")

        // 1. Hosted Non-MCP batched read + denied write + strict 4-field Final -> SuggestionsReady!
        let s1 = running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "CASE_BATCHED_BRIDGE",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: None,
        })
        let d1 = wait_for_agent_session_settled(running, s1.session_id)
        assert_eq(d1.turns[0].status, Completed)
        guard d1.turns[0].structured_output is Some(out_json1) else {
          fail("expected verified ProductFormAssistOutcome")
        }
        let out1 : @app.ProductFormAssistOutcome = @json.from_json(out_json1)
        guard out1.status is SuggestionsReady(suggestions~, ..) else {
          fail("expected SuggestionsReady")
        }
        assert_eq(suggestions.length(), 1)
        assert_eq(suggestions[0].field, Description)
        assert_true(
          d1.turns[0].tool_activities
          .iter()
          .any(a => a.name == "save_product_resource" && a.status == Failed),
        )

        // 2. Bare direct answer in Hosted Non-MCP -> Failed, zero suggestions!
        let s2 = running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "CASE_BARE_ANSWER",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: None,
        })
        let d2 = wait_for_agent_session_settled(running, s2.session_id)
        assert_true(d2.turns[0].status is Failed(_))
        assert_eq(d2.turns[0].structured_output, None)

        // 3. Dual-channel answer in Hosted Non-MCP -> Failed, zero suggestions!
        let s3 = running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "CASE_DUAL_CHANNEL",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: None,
        })
        let d3 = wait_for_agent_session_settled(running, s3.session_id)
        assert_true(d3.turns[0].status is Failed(_))
        assert_eq(d3.turns[0].structured_output, None)

        // 4. Oversized (>32 KiB) answer -> Failed, zero suggestions!
        let s4 = running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "CASE_OVERSIZED",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: None,
        })
        let d4 = wait_for_agent_session_settled(running, s4.session_id)
        assert_true(d4.turns[0].status is Failed(_))

        // 5. Switch to mcp_mode = required: connected succeeds, disconnected fails closed!
        write_trusted_mcp_mode_config(user_dir, "required")
        let s5 = running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "CASE_MCP_CONNECTED",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: None,
        })
        let d5 = wait_for_agent_session_settled(running, s5.session_id)
        assert_eq(d5.turns[0].status, Completed)
        guard d5.turns[0].structured_output is Some(out_json5) else {
          fail("expected attached outcome")
        }
        let out5 : @app.ProductFormAssistOutcome = @json.from_json(out_json5)
        assert_true(out5.status is SuggestionsReady(..))

        let s6 = running.call(@app.start_agent_session, {
          view_context: Some("Products"),
          provider_id: Some("claude"),
          workspace_id: ws_ref.workspace.to_string(),
          prompt: "CASE_MCP_DISCONNECTED",
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("assist-form"),
          target: Some(ProductForm(form)),
          effort: None,
          client_request_id: None,
        })
        let d6 = wait_for_agent_session_settled(running, s6.session_id)
        assert_true(d6.turns[0].status is Failed(_))
      })
    })
  })
}

///|
async test "AssistForm Tasks 3.5, 3.6 & 3.7: CHECK-1 verification, conditional previews, single-turn enforcement, Apply refusal, and cancel race" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    let ws_dir = place.make("workspace")
    @fs.write_file(
      "\{ws_dir}/README.md",
      @utf8.encode("# Billing Suite\n\nPayments and invoicing platform.\n"),
      create_mode=CreateOrTruncate,
    )
    @fs.mkdir("\{ws_dir}/kb/alpha", recursive=true, allow_exist=true)
    @fs.write_file(
      "\{ws_dir}/kb/alpha/index.md",
      @utf8.encode("---\ntitle: Alpha\nokf_version: \"0.3\"\n---\n# Alpha\n"),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/kb/alpha/product.md",
      @utf8.encode(
        "---\ntitle: Alpha Service\ntype: Product\n---\n# Alpha Service\n\n## Charter\n\nAlpha service charter.\n",
      ),
      create_mode=CreateOrTruncate,
    )
    write_trusted_mcp_mode_config(user_dir, "off")

    let cancel_gate = Ref(false)
    let mutate_mid_turn = Ref(false)
    let fake_runner = async fn(
      req : @agents_core.TurnRequest,
      _sink : (@agents_core.AgentStreamItem) -> Unit,
      cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      let prompt = req.context().prompt().as_string()
      if prompt.contains("CASE_CANCEL_RACE") {
        cancel_gate.val = true
        cancel()
        return @agents_core.TurnOutcome(status=Cancelled)
      }
      if prompt.contains("CASE_MID_TURN_MODIFY") {
        mutate_mid_turn.val = true
        @fs.write_file(
          "\{ws_dir}/kb/alpha/product.md",
          @utf8.encode(
            "---\ntitle: Alpha Service\ntype: Product\ndescription: Edited externally mid-turn\n---\n# Alpha Service\n\n## Charter\n\nAlpha service charter.\n",
          ),
          create_mode=CreateOrTruncate,
        )
        let ans = fa_candidate_answer_json([
          {
            field: Owner,
            value: TextValue("payments-team"),
            rationale: "From README.",
            source_ids: ["src-1"],
          },
        ])
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: None,
          final_structured_json: Some(ans),
        }
        return @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
        )
      }
      if prompt.contains("CASE_MISSING_TITLE") {
        let ans = fa_candidate_answer_json([
          {
            field: Description,
            value: TextValue("Payments and invoicing platform."),
            rationale: "From README.",
            source_ids: ["src-1"],
          },
        ])
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: None,
          final_structured_json: Some(ans),
        }
        return @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
        )
      }
      // Default: suggest Title changing placement to kb/beta + Description
      let ans = fa_candidate_answer_json([
        {
          field: Title,
          value: TextValue("Beta"),
          rationale: "Better product title.",
          source_ids: ["src-1"],
        },
        {
          field: Description,
          value: TextValue("Payments and invoicing platform."),
          rationale: "From README.",
          source_ids: ["src-1"],
        },
      ])
      let env : @app.HostedBridgeEnvelope = {
        kind: Final,
        calls: [],
        final_answer: None,
        final_structured_json: Some(ans),
      }
      @agents_core.TurnOutcome(
        status=Completed,
        structured_output=Some(env.to_json()),
      )
    }

    @async.with_task_group(group => {
      let real_machine = RealMachine::RealMachine(group) as &Machine
      let place_chk = {
        ..place,
        machine: {
          ..place.machine,
          machine: real_machine,
          host_env: {
            platform: test_platform(),
            system_config_dir: None,
            user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
            env_vars: [("PATH", bin_dir)],
          },
          test_provider_runner: Some(fake_runner),
        },
      }
      place_chk.serve(place_chk.options(), (running, _) => {
        let ws_ref = fa_add_project_and_ws(running, ws_dir)

        // Task 3.7: list_agent_actions advertises `assist-form` (`Assist form`, ReadOnly, [ProductFormKind]).
        let actions = running.call(@app.list_agent_actions, {
          workspace_id: Some(ws_ref.workspace.to_string()),
        })
        assert_true(
          actions
          .iter()
          .any(a => {
            a.id == "assist-form" &&
            a.display_name == "Assist form" &&
            a.default_mutation_policy == ReadOnly &&
            a.supported_targets == [ProductFormKind]
          }),
        )

        let ws_before = snapshot_tree(ws_dir)
        try {

          // Task 3.5: Blank required Title -> MissingInput
          let blank_title_form = fa_create_product_form(
            ws_ref,
            title="",
            bundle_dir="kb/untitled",
          )
          let s_missing = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "CASE_MISSING_TITLE",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(blank_title_form)),
            effort: None,
            client_request_id: None,
          })
          let d_missing = wait_for_agent_session_settled(
            running,
            s_missing.session_id,
          )
          guard d_missing.turns[0].structured_output is Some(out_m_json) else {
            fail("expected MissingInput outcome")
          }
          let out_m : @app.ProductFormAssistOutcome = @json.from_json(
            out_m_json,
          )
          assert_true(out_m.status is MissingInput(..))

          // Task 3.5: Blocking ProductProfile error (missing charter) -> Refused(code="blocking_findings")
          let no_charter_form = fa_create_product_form(
            ws_ref,
            title="Gamma",
            charter=None,
            bundle_dir="kb/gamma",
            requested_fields=[Title, Description],
          )
          let s_block = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "Suggest title and description without charter",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(no_charter_form)),
            effort: None,
            client_request_id: None,
          })
          let d_block = wait_for_agent_session_settled(
            running,
            s_block.session_id,
          )
          guard d_block.turns[0].structured_output is Some(out_b_json) else {
            fail("expected Refused(blocking_findings) outcome")
          }
          let out_b : @app.ProductFormAssistOutcome = @json.from_json(
            out_b_json,
          )
          guard out_b.status is Refused(code~, findings~, ..) else {
            fail("expected Refused(blocking_findings)")
          }
          assert_eq(code, "blocking_findings")
          assert_true(
            findings.iter().any(f => f.rule == "product-missing-charter"),
          )

          // Task 3.5 + 3.6: Create form with Title suggestion changing placement kb/gamma -> kb/beta
          let create_form = fa_create_product_form(
            ws_ref,
            title="Gamma",
            bundle_dir="kb/gamma",
            requested_fields=[Title, Description],
          )
          let s_ok = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "Suggest title and description",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(create_form)),
            effort: None,
            client_request_id: None,
          })
          let d_ok = wait_for_agent_session_settled(running, s_ok.session_id)
          assert_eq(d_ok.turns[0].status, Completed)
          assert_eq(d_ok.turns[0].proposals.length(), 0)
          assert_eq(d_ok.summary.target_label, Some("New Product"))
          assert_true(
            d_ok.summary.provenance
            is Some({ context_preparation: FreshContext(..), .. }),
          )
          let listed_after_create = running.call(@app.list_agent_sessions, {
            workspace_id: Some(ws_ref.workspace.to_string()),
          })
          guard listed_after_create
            .iter()
            .find_first(s => s.session_id == s_ok.session_id)
            is Some(listed_create_row) else {
            fail("expected create form session in list_agent_sessions")
          }
          assert_eq(listed_create_row.target_label, Some("New Product"))
          assert_eq(listed_create_row.provenance, d_ok.summary.provenance)
          assert_eq(snapshot_tree(ws_dir), ws_before)
          guard d_ok.turns[0].structured_output is Some(out_ok_json) else {
            fail("expected SuggestionsReady outcome")
          }
          let out_ok : @app.ProductFormAssistOutcome = @json.from_json(
            out_ok_json,
          )
          guard out_ok.status is SuggestionsReady(placement_impact=Some(pi), ..) else {
            fail(
              "expected SuggestionsReady with placement_impact, got \{@debug.to_string(out_ok.status)}",
            )
          }
          assert_true(pi.changes_destination)
          assert_eq(pi.original_bundle_dir, "kb/gamma")
          assert_eq(pi.proposed_bundle_dir, "kb/beta")

          // Task 3.6: Conditional preview succeeds for BOTH selected-title (kb/beta)
          // and deselected-title (kb/gamma), then fails when kb/beta becomes occupied!
          let beta_draft : @app.CreateProductDraft = {
            kind: Product,
            bundle_dir: "kb/beta",
            document_path: "/product.md",
            bootstrap_bundle: true,
            title: "Beta",
            description: Some("Payments and invoicing platform."),
            component_kind: None,
            version: None,
            versioning_strategy: None,
            lifecycle: None,
            owner: None,
            suite: None,
            member_products: [],
            parent_product: None,
            repositories: [],
            tags: [],
            charter: None,
            requirements: [],
            connections: [],
            depends_on: [],
            attributes: [],
          }
          let p_beta = running.call(@app.preview_product_draft, {
            workspace: ws_ref,
            mode: Create(beta_draft),
            precondition: Some({
              binding: out_ok.binding,
              destination: pi.proposed_precondition,
            }),
          })
          assert_true(p_beta is Available(..))

          let gamma_draft = {
            ..beta_draft,
            title: "Gamma",
            bundle_dir: "kb/gamma",
          }
          let p_gamma = running.call(@app.preview_product_draft, {
            workspace: ws_ref,
            mode: Create(gamma_draft),
            precondition: Some({
              binding: out_ok.binding,
              destination: pi.original_precondition,
            }),
          })
          assert_true(p_gamma is Available(..))

          // Normal preview without precondition still works.
          let p_plain = running.call(@app.preview_product_draft, {
            workspace: ws_ref,
            mode: Create(beta_draft),
            precondition: None,
          })
          assert_true(p_plain is Available(..))

          // Now occupy kb/beta on disk -> cached preview MUST NOT satisfy the stale precondition!
          @fs.mkdir("\{ws_dir}/kb/beta", recursive=true, allow_exist=true)
          @fs.write_file(
            "\{ws_dir}/kb/beta/index.md",
            @utf8.encode(
              "---\ntitle: Beta\nokf_version: \"0.3\"\n---\n# Beta\n",
            ),
            create_mode=CreateOrTruncate,
          )
          @fs.write_file(
            "\{ws_dir}/kb/beta/product.md",
            @utf8.encode(
              "---\ntitle: Beta\nkind: product\nokf_version: \"0.3\"\n---\n# Beta\n",
            ),
            create_mode=CreateOrTruncate,
          )
          let p_beta_stale = running.call(@app.preview_product_draft, {
            workspace: ws_ref,
            mode: Create(beta_draft),
            precondition: Some({
              binding: out_ok.binding,
              destination: pi.proposed_precondition,
            }),
          })
          assert_true(p_beta_stale is Unavailable(_))

          // Task 3.7: send_agent_turn refused on assist-form session (single-turn!)
          let mut followup_refused = false
          ignore(
            running.call(@app.send_agent_turn, {
              session_id: s_ok.session_id,
              prompt: "Follow up should fail",
              model: None,
              effort: None,
              client_request_id: None,
            }),
          ) catch {
            _ => followup_refused = true
          }
          assert_true(followup_refused)

          // Task 3.7: apply_agent_proposal refused on assist-form session!
          let apply_reply = running.call(@app.apply_agent_proposal, {
            session_id: s_ok.session_id,
            turn_id: s_ok.turn_id,
            proposal_id: "prop-none",
            expected_fingerprint: None,
          })
          guard apply_reply is OutOfScope(reason~, ..) else {
            fail("expected OutOfScope for apply_agent_proposal on assist-form")
          }
          assert_true(reason.contains("assist-form"))

          // Task 3.7: Cancel race during active assist-form turn -> Cancelled, zero proposals!
          let s_cancel = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "CASE_CANCEL_RACE",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(create_form)),
            effort: None,
            client_request_id: None,
          })
          for _ in 0..<50 {
            if cancel_gate.val {
              break
            }
            @async.sleep(10)
          }
          ignore(
            running.call(@app.cancel_agent_session, {
              session_id: s_cancel.session_id,
            }),
          )
          let d_cancel = wait_for_agent_session_settled(
            running,
            s_cancel.session_id,
          )
          assert_eq(d_cancel.turns[0].status, Cancelled)
          assert_eq(d_cancel.turns[0].proposals.length(), 0)

          // Task 3.5: Mid-turn external modification of edit target -> Refused(code="stale_target")!
          let listed = running.call(@app.list_products, ws_ref)
          guard listed is Available(report) else {
            fail("expected products report")
          }
          let mut alpha_fp = ""
          for r in report.products {
            if r.bundle_label == "kb/alpha" && r.document_path == "/product.md" {
              alpha_fp = r.document_fingerprint.unwrap_or("")
            }
          }
          assert_false(alpha_fp.is_empty())
          let edit_form : @app.ProductFormTarget = {
            version: @app.product_form_target_version,
            workspace: ws_ref,
            form_id: "studio-edit-alpha",
            revision: 1L,
            mode: UpdateForm(kind=Product, patch={
              bundle_label: "kb/alpha",
              document_path: "/product.md",
              expected_fingerprint: alpha_fp,
              title: Keep,
              description: Keep,
              owner: Keep,
              version: Keep,
              versioning_strategy: Keep,
              lifecycle: Keep,
              component_kind: Keep,
              suite: Keep,
              member_products: Keep,
              parent_product: Keep,
              tags: Keep,
              repositories: Keep,
              charter: Keep,
              requirements: Keep,
              connections: Keep,
              depends_on: Keep,
              attributes_upsert: [],
              attributes_remove: [],
            }),
            visible: {
              title: "Alpha Service",
              description: None,
              owner: None,
              version: None,
              versioning_strategy: None,
              lifecycle: None,
              component_kind: None,
              tags: [],
              repositories: [],
              charter: InlineCharter(
                preamble="Alpha service charter.",
                why_it_exists=None,
                who_it_serves=None,
                what_it_does_not_do=None,
              ),
              attributes: [],
              cleared_fields: [],
            },
            requested_fields: [Owner],
          }
          let s_stale = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "CASE_MID_TURN_MODIFY",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(edit_form)),
            effort: None,
            client_request_id: None,
          })
          let d_stale = wait_for_agent_session_settled(
            running,
            s_stale.session_id,
          )
          assert_eq(
            d_stale.summary.target_label,
            Some("Edit Product: kb/alpha"),
          )
          assert_true(
            d_stale.summary.provenance
            is Some({ context_preparation: FreshContext(..), .. }),
          )
          assert_true(mutate_mid_turn.val)
          guard d_stale.turns[0].structured_output is Some(out_st_json) else {
            fail("expected Refused outcome")
          }
          let out_st : @app.ProductFormAssistOutcome = @json.from_json(
            out_st_json,
          )
          guard out_st.status is Refused(code~, ..) else {
            fail("expected Refused(stale_target)")
          }
          assert_eq(code, "stale_target")

          // Task 3.6: Stale edit precondition rejected by preview_product_draft!
          let p_edit_stale = running.call(@app.preview_product_draft, {
            workspace: ws_ref,
            mode: Update({
              bundle_label: "kb/alpha",
              document_path: "/product.md",
              expected_fingerprint: alpha_fp,
              title: Keep,
              description: Keep,
              owner: Set("payments-team"),
              version: Keep,
              versioning_strategy: Keep,
              lifecycle: Keep,
              component_kind: Keep,
              suite: Keep,
              member_products: Keep,
              parent_product: Keep,
              tags: Keep,
              repositories: Keep,
              charter: Keep,
              requirements: Keep,
              connections: Keep,
              depends_on: Keep,
              attributes_upsert: [],
              attributes_remove: [],
            }),
            precondition: Some({
              binding: out_st.binding,
              destination: UpdateDestination(
                bundle_label="kb/alpha",
                document_path="/product.md",
                expected_fingerprint=alpha_fp,
              ),
            }),
          })
          assert_true(p_edit_stale is Unavailable(_))
        } catch {
          err => fail("unexpected error in Test 4: \{@debug.to_string(err)}")
        }
      })
    })
  })
}

///|
async test "Task 5.1: create & edit parity across MCP-off and connected MCP adapter with bounded reads on large fixture and zero writes before Save" {
  with_bridge_place(place => {
    let ws_dir = place.make("ws")
    let mount_dir = place.make("ext-mount")
    let store_dir = place.make("agent-store")
    let user_dir = place.make("user-cfg")
    let bin_dir = bridge_provider_folder(place.make("bin"))
    @fs.mkdir("\{ws_dir}/kb/alpha", permission=0o755, recursive=true)
    @fs.mkdir("\{ws_dir}/kb/notes", permission=0o755, recursive=true)
    @fs.write_file(
      "\{ws_dir}/README.md",
      @utf8.encode(
        "# Commerce Workspace\n\nCheckout handles deterministic order confirmation.\n",
      ),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/kb/alpha/index.md",
      @utf8.encode(
        "---\ntype: KnowledgeBundle\nokf_version: \"0.3\"\n---\n# Alpha KB\n",
      ),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/kb/alpha/product.md",
      @utf8.encode(
        "---\ntype: Product\ntitle: Alpha Service\ndescription: Core alpha service.\n---\n# Alpha Service\n\n## Charter\n\nAlpha charter.\n",
      ),
      create_mode=CreateOrTruncate,
    )
    // Large fixture: 145 extra markdown docs across workspace & external mount (> 128 candidates, > 512 KiB aggregate).
    @fs.write_file(
      "\{ws_dir}/kb/notes/index.md",
      @utf8.encode(
        "---\ntype: KnowledgeBundle\nokf_version: \"0.3\"\n---\n# Workspace Notes\n",
      ),
      create_mode=CreateOrTruncate,
    )
    let filler_buf = StringBuilder()
    for _ in 0..<250 {
      filler_buf.write_string(
        "Bounded context evidence filler line with stable UTF-8 text. ",
      )
    }
    let big_body = filler_buf.to_string()
    for i in 0..<110 {
      @fs.write_file(
        "\{ws_dir}/kb/notes/doc-\{i.to_string().pad_start(3, '0')}.md",
        @utf8.encode("# Workspace Note \{i}\n\n\{big_body}\n"),
        create_mode=CreateOrTruncate,
      )
    }
    @fs.write_file(
      "\{mount_dir}/index.md",
      @utf8.encode(
        "---\ntype: KnowledgeBundle\nokf_version: \"0.3\"\n---\n# Org Mount\n",
      ),
      create_mode=CreateOrTruncate,
    )
    for i in 0..<35 {
      @fs.write_file(
        "\{mount_dir}/std-\{i.to_string().pad_start(2, '0')}.md",
        @utf8.encode("# Standard \{i}\n\n\{big_body}\n"),
        create_mode=CreateOrTruncate,
      )
    }
    let mount_toml = mount_dir.replace_all(old="\\", new="/")
    let store_toml = store_dir.replace_all(old="\\", new="/")
    @fs.write_file(
      "\{ws_dir}/mission-control.toml",
      @utf8.encode(
        "[[sources]]\nname = \"org-mount\"\npath = \"\{mount_toml}\"\n\n[agents]\nstorage_dir = \"\{store_toml}\"\nmcp_mode = \"off\"\n",
      ),
      create_mode=CreateOrTruncate,
    )
    fa_init_git_repo(ws_dir)
    write_trusted_mcp_mode_config(user_dir, "off")

    // Deterministic provider runner that exercises BOTH Hosted Non-MCP (bridge)
    // and connected MCP-attached turns, verifying packet bounds and returning
    // identical domain suggestions across both modes.
    let observed_modes : Array[String] = []
    let max_prompt_bytes : Ref[Int32] = Ref(0)
    let fake_runner = async fn(
      request : @agents_core.TurnRequest,
      sink : (@agents_core.AgentStreamItem) -> Unit,
      _cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.pause()
      let prompt_text = request.context().prompt().as_string()
      let prompt_len = @utf8.encode(prompt_text).length()
      if prompt_len > max_prompt_bytes.val {
        max_prompt_bytes.val = prompt_len
      }
      let is_create = prompt_text.contains("Mode: create")
      let is_mcp_attached = request.mcp_config_path() is Some(_)
      observed_modes.push(if is_mcp_attached { "mcp" } else { "bridge" })
      if is_mcp_attached {
        sink(
          McpServerStatusObserved(servers=[("mission-control", "connected")]),
        )
      }
      let model_ans = if is_create {
        fa_candidate_answer_json([
          {
            field: Description,
            value: TextValue("Deterministic checkout service."),
            rationale: "Grounded in README.md.",
            source_ids: ["src-1"],
          },
          {
            field: CharterPreamble,
            value: TextValue("Owns checkout confirmation."),
            rationale: "Grounded in README.md.",
            source_ids: ["src-1"],
          },
        ])
      } else {
        fa_candidate_answer_json([
          {
            field: Owner,
            value: TextValue("commerce-team"),
            rationale: "Grounded in workspace evidence.",
            source_ids: ["src-1"],
          },
        ])
      }
      let structured = if is_mcp_attached {
        @json.parse(model_ans)
      } else {
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: None,
          final_structured_json: Some(model_ans),
        }
        env.to_json()
      }
      @agents_core.TurnOutcome(
        status=Completed,
        structured_output=Some(structured),
      )
    }

    @async.with_task_group(group => {
      let real_machine = RealMachine::RealMachine(group) as &Machine
      let place_51 = {
        ..place,
        machine: {
          ..place.machine,
          machine: real_machine,
          mcp_starter: Some({
            program: "/abs/test/mission-control",
            args: ["mcp"],
          }),
          host_env: {
            platform: test_platform(),
            system_config_dir: None,
            user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
            env_vars: [("PATH", bin_dir)],
          },
          test_provider_runner: Some(fake_runner),
        },
      }
      place_51.serve(place_51.options(), (running, _) => {
        try {
          let ws_ref = fa_add_project_and_ws(running, ws_dir)
          let create_form = fa_create_product_form(
            ws_ref,
            title="Checkout",
            bundle_dir="kb/checkout",
            document_path="/product.md",
            bootstrap_bundle=true,
            charter=None,
          )
          let create_form_inline : @app.ProductFormTarget = {
            ..create_form,
            visible: {
              ..create_form.visible,
              charter: InlineCharter(
                preamble="",
                why_it_exists=None,
                who_it_serves=None,
                what_it_does_not_do=None,
              ),
            },
          }
          let listed = running.call(@app.list_products, ws_ref)
          guard listed is Available(report) else {
            fail("expected products report")
          }
          let mut alpha_fp = ""
          for p in report.products {
            if p.title == "Alpha Service" {
              alpha_fp = p.document_fingerprint.unwrap_or("")
            }
          }
          assert_true(!alpha_fp.is_empty())
          let edit_form : @app.ProductFormTarget = {
            version: @app.product_form_target_version,
            workspace: ws_ref,
            form_id: "edit-alpha-51",
            revision: 1L,
            mode: UpdateForm(
              kind=Product,
              patch=@app.UpdateProductPatch::empty(
                bundle_label="kb/alpha",
                document_path="/product.md",
                expected_fingerprint=alpha_fp,
              ),
            ),
            visible: {
              title: "Alpha Service",
              description: Some("Core alpha service."),
              owner: None,
              version: None,
              versioning_strategy: None,
              lifecycle: None,
              component_kind: None,
              tags: [],
              repositories: [],
              charter: InlineCharter(
                preamble="Alpha charter.",
                why_it_exists=None,
                who_it_serves=None,
                what_it_does_not_do=None,
              ),
              attributes: [],
              cleared_fields: [],
            },
            requested_fields: [],
          }

          let snap_ws_before = snapshot_tree(ws_dir)
          let snap_mount_before = snapshot_tree(mount_dir)

          // 1. Run Create & Edit with mcp_mode = "off" (Hosted Non-MCP bridge).
          let c_off = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "Assist checkout create (mcp off)",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(create_form_inline)),
            effort: None,
            client_request_id: None,
          })
          let d_c_off = wait_for_agent_session_settled(
            running,
            c_off.session_id,
          )
          let e_off = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "Assist alpha edit (mcp off)",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(edit_form)),
            effort: None,
            client_request_id: None,
          })
          let d_e_off = wait_for_agent_session_settled(
            running,
            e_off.session_id,
          )

          // Verify ZERO checkout or mount changes before Save!
          assert_eq(snapshot_tree(ws_dir), snap_ws_before)
          assert_eq(snapshot_tree(mount_dir), snap_mount_before)

          // 2. Switch to mcp_mode = "required" (connected MCP adapter) and re-run Create & Edit.
          write_trusted_mcp_mode_config(user_dir, "required")
          @fs.write_file(
            "\{ws_dir}/mission-control.toml",
            @utf8.encode(
              "[[sources]]\nname = \"org-mount\"\npath = \"\{mount_toml}\"\n\n[agents]\nstorage_dir = \"\{store_toml}\"\nmcp_mode = \"required\"\n",
            ),
            create_mode=CreateOrTruncate,
          )
          let snap_ws_mcp_before = snapshot_tree(ws_dir)
          let c_mcp = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "Assist checkout create (mcp required)",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(create_form_inline)),
            effort: None,
            client_request_id: None,
          })
          let d_c_mcp = wait_for_agent_session_settled(
            running,
            c_mcp.session_id,
          )
          let e_mcp = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "Assist alpha edit (mcp required)",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(edit_form)),
            effort: None,
            client_request_id: None,
          })
          let d_e_mcp = wait_for_agent_session_settled(
            running,
            e_mcp.session_id,
          )

          // Verify ZERO checkout or mount changes before Save!
          assert_eq(snapshot_tree(ws_dir), snap_ws_mcp_before)
          assert_eq(snapshot_tree(mount_dir), snap_mount_before)

          // Verify both modes actually ran (2 bridge + 2 mcp) and prompt stayed bounded!
          assert_eq(observed_modes, ["bridge", "bridge", "mcp", "mcp"])
          assert_true(max_prompt_bytes.val <= 131_072)

          // Verify equivalent reviewed values across MCP-off and connected MCP adapter
          // AND verify large-fixture omissions were recorded!
          guard d_c_off.turns[0].structured_output is Some(jc_off) else {
            fail("missing create mcp-off outcome")
          }
          guard d_c_mcp.turns[0].structured_output is Some(jc_mcp) else {
            fail("missing create mcp-on outcome")
          }
          guard d_e_off.turns[0].structured_output is Some(je_off) else {
            fail("missing edit mcp-off outcome")
          }
          guard d_e_mcp.turns[0].structured_output is Some(je_mcp) else {
            fail("missing edit mcp-on outcome")
          }
          let oc_off : @app.ProductFormAssistOutcome = @json.from_json(jc_off)
          let oc_mcp : @app.ProductFormAssistOutcome = @json.from_json(jc_mcp)
          let oe_off : @app.ProductFormAssistOutcome = @json.from_json(je_off)
          let oe_mcp : @app.ProductFormAssistOutcome = @json.from_json(je_mcp)
          guard oc_off.status is SuggestionsReady(suggestions=sc_off, ..) else {
            fail("expected create off SuggestionsReady")
          }
          guard oc_mcp.status is SuggestionsReady(suggestions=sc_mcp, ..) else {
            fail("expected create mcp SuggestionsReady")
          }
          guard oe_off.status is SuggestionsReady(suggestions=se_off, ..) else {
            fail("expected edit off SuggestionsReady")
          }
          guard oe_mcp.status is SuggestionsReady(suggestions=se_mcp, ..) else {
            fail("expected edit mcp SuggestionsReady")
          }
          assert_eq(sc_off, sc_mcp)
          assert_eq(se_off, se_mcp)
          assert_true(!oc_off.sources.is_empty())
          assert_true(!oc_off.omissions.is_empty())
          assert_true(!oc_mcp.omissions.is_empty())

          // 3. Explicit Save persists Checkout & Alpha update cleanly; mount still untouched.
          let base_create_draft = match create_form_inline.mode {
            CreateForm(draft~, ..) => draft
            _ => fail("expected CreateForm")
          }
          let created = running.call(@app.save_product_resource, {
            workspace: ws_ref,
            mode: Create({
              ..base_create_draft,
              description: Some("Deterministic checkout service."),
              charter: Some(
                Inline(
                  preamble="Owns checkout confirmation.",
                  why_it_exists=None,
                  who_it_serves=None,
                  what_it_does_not_do=None,
                ),
              ),
            }),
          })
          assert_true(created is Applied(..))
          let updated = running.call(@app.save_product_resource, {
            workspace: ws_ref,
            mode: Update({
              ..@app.UpdateProductPatch::empty(
                bundle_label="kb/alpha",
                document_path="/product.md",
                expected_fingerprint=alpha_fp,
              ),
              owner: Set("commerce-team"),
            }),
          })
          assert_true(updated is Applied(..))
          assert_eq(snapshot_tree(mount_dir), snap_mount_before)
        } catch {
          err =>
            fail("unexpected error in Task 5.1 test: \{@debug.to_string(err)}")
        }
      })
    })
  })
}

///|
async test "Review regressions: protected server_folder nonce refusal, Windows mixed-case Temp/Tmp strip, preview mode/destination mismatch, and occupied blank-title fallback create" {
  with_bridge_place(place => {
    let ws_dir = place.make("ws")
    let store_dir = place.make("ext-store")
    let user_dir = place.make("user-cfg")
    let bin_dir = bridge_provider_folder(place.make("bin"))
    @fs.mkdir("\{ws_dir}/kb/products/product", permission=0o755, recursive=true)
    @fs.write_file(
      "\{ws_dir}/README.md",
      @utf8.encode("# Billing API\n\nHandles automated billing.\n"),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/kb/index.md",
      @utf8.encode(
        "---\ntype: KnowledgeBundle\nokf_version: \"0.3\"\n---\n# Workspace KB\n",
      ),
      create_mode=CreateOrTruncate,
    )
    // Occupy the blank-title fallback path `/products/product/product.md`!
    @fs.write_file(
      "\{ws_dir}/kb/products/product/product.md",
      @utf8.encode(
        "---\ntype: Product\ntitle: Fallback Product\n---\n# Fallback Product\n\n## Charter\n\nExisting fallback.\n",
      ),
      create_mode=CreateOrTruncate,
    )
    let store_toml = store_dir.replace_all(old="\\", new="/")
    @fs.write_file(
      "\{ws_dir}/mission-control.toml",
      @utf8.encode(
        "[agents]\nstorage_dir = \"\{store_toml}\"\nmcp_mode = \"off\"\n",
      ),
      create_mode=CreateOrTruncate,
    )
    fa_init_git_repo(ws_dir)
    write_trusted_mcp_mode_config(user_dir, "off")

    // 1. P0 regression: `server_folder` inside checkout while `store_dir` is
    //    external MUST refuse before `publish_run_nonce` creates `agent-run.nonce`!
    let protected_server_folder = @core.FolderPath(
      "\{ws_dir}/nested-server-folder",
      test_platform(),
    )
    let ws_before = snapshot_tree(ws_dir)
    @async.with_task_group(group => {
      let real_machine = RealMachine::RealMachine(group) as &Machine
      let roots = collect_protected_roots_for_workspace(
        real_machine,
        @app.WorkspaceId("urn:mc:ws:p0-check"),
        @core.FolderPath(ws_dir, test_platform()),
        place.machine.host_env,
      )
      let bad_folder_res = verify_assist_storage_and_scratch_on_machine(
        real_machine,
        store_dir,
        protected_server_folder,
        Map([]),
        roots,
      )
      assert_true(bad_folder_res is Err(_))
      assert_false(@fs.exists("\{ws_dir}/nested-server-folder"))
      assert_eq(snapshot_tree(ws_dir), ws_before)

      // 2. P1 regression: Windows mixed-case `Temp` / `Tmp` pointing into
      //    protected checkout MUST be stripped and replaced by `safe_tmp_dir`!
      let win_ws = @core.FolderPath("C:\\repo\\checkout", @core.Windows)
      let win_store = "C:\\Users\\alice\\mc-store"
      let win_folder = @core.FolderPath(
        "C:\\Users\\alice\\mc-srv",
        @core.Windows,
      )
      let win_env : Map[String, String] = Map([
        ("Temp", "C:\\repo\\checkout\\.git"),
        ("Tmp", "C:\\repo\\checkout\\sub"),
        ("tmpdir", "C:\\repo\\checkout"),
        ("PATH", "C:\\Windows\\System32"),
      ])
      let fake_machine = place.machine.machine
      let win_res = verify_assist_storage_and_scratch_on_machine(
        fake_machine,
        win_store,
        win_folder,
        win_env,
        [win_ws],
      )
      guard win_res is Ok(win_sc) else {
        fail("expected Ok for external Windows store/folder")
      }
      let env_entries = win_sc.safe_env()
      let expected_tmp = win_sc.safe_tmp_dir().to_string()
      for entry in env_entries {
        let up = entry.0.to_upper()
        if up == "TMPDIR" || up == "TEMP" || up == "TMP" {
          assert_eq(entry.0, up)
          assert_eq(entry.1, expected_tmp)
        }
      }
      assert_true(
        env_entries.iter().any(e => e.0 == "TEMP" && e.1 == expected_tmp),
      )
      assert_false(env_entries.iter().any(e => e.0 == "Temp"))
      assert_false(env_entries.iter().any(e => e.0 == "Tmp"))
      assert_false(env_entries.iter().any(e => e.0 == "tmpdir"))

      // 3 + 4. Occupied blank-title fallback create succeeds when model proposes
      //        a new title moving away to `/products/billing-api/product.md`,
      //        AND `preview_product_draft` rejects mismatched destination/mode!
      let fake_runner = async fn(
        _req : @agents_core.TurnRequest,
        _sink : (@agents_core.AgentStreamItem) -> Unit,
        _cancel : async () -> Unit,
      ) -> @agents_core.TurnOutcome {
        @async.pause()
        let ans = fa_candidate_answer_json([
          {
            field: Title,
            value: TextValue("Billing API"),
            rationale: "Grounded in README.md.",
            source_ids: ["src-1"],
          },
          {
            field: CharterPreamble,
            value: TextValue("Handles automated billing."),
            rationale: "Grounded in README.md.",
            source_ids: ["src-1"],
          },
        ])
        let env : @app.HostedBridgeEnvelope = {
          kind: Final,
          calls: [],
          final_answer: None,
          final_structured_json: Some(ans),
        }
        @agents_core.TurnOutcome(
          status=Completed,
          structured_output=Some(env.to_json()),
        )
      }
      let place_reg = {
        ..place,
        machine: {
          ..place.machine,
          machine: real_machine,
          host_env: {
            platform: test_platform(),
            system_config_dir: None,
            user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
            env_vars: [("PATH", bin_dir)],
          },
          test_provider_runner: Some(fake_runner),
        },
      }
      place_reg.serve(place_reg.options(), (running, _) => {
        try {
          let ws_ref = fa_add_project_and_ws(running, ws_dir)
          let blank_create = fa_create_product_form(
            ws_ref,
            title="",
            bundle_preset=Preset(WorkspaceKb),
            bundle_dir="kb",
            document_path="/products/product/product.md",
            bootstrap_bundle=false,
            charter=None,
          )
          let blank_inline : @app.ProductFormTarget = {
            ..blank_create,
            visible: {
              ..blank_create.visible,
              charter: InlineCharter(
                preamble="",
                why_it_exists=None,
                who_it_serves=None,
                what_it_does_not_do=None,
              ),
            },
          }
          let s_fb = running.call(@app.start_agent_session, {
            view_context: Some("Products"),
            provider_id: Some("claude"),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: "Suggest title and charter",
            mutation_policy: Some(ReadOnly),
            model: None,
            action: Some("assist-form"),
            target: Some(ProductForm(blank_inline)),
            effort: None,
            client_request_id: None,
          })
          let d_fb = wait_for_agent_session_settled(running, s_fb.session_id)
          guard d_fb.turns[0].structured_output is Some(out_json) else {
            fail("expected SuggestionsReady outcome on occupied fallback")
          }
          let outcome : @app.ProductFormAssistOutcome = @json.from_json(
            out_json,
          )
          guard outcome.status
            is SuggestionsReady(placement_impact=Some(pi), ..) else {
            fail("expected SuggestionsReady with placement_impact")
          }
          assert_true(pi.changes_destination)
          assert_eq(
            pi.proposed_document_path,
            "/products/billing-api/product.md",
          )

          // Mismatched destination in `preview_product_draft`: request targets
          // `/products/other/product.md` while precondition binds `/products/billing-api/product.md` -> Unavailable!
          let base_draft = match blank_inline.mode {
            CreateForm(draft~, ..) => draft
            _ => fail("expected CreateForm")
          }
          let mismatch_create = running.call(@app.preview_product_draft, {
            workspace: ws_ref,
            mode: Create({
              ..base_draft,
              title: "Other",
              document_path: "/products/other/product.md",
            }),
            precondition: Some({
              binding: outcome.binding,
              destination: pi.proposed_precondition,
            }),
          })
          assert_true(mismatch_create is Unavailable(_))

          // Cross-mode mismatch: Update request paired with CreateDestination -> Unavailable!
          let mismatch_cross = running.call(@app.preview_product_draft, {
            workspace: ws_ref,
            mode: Update(
              @app.UpdateProductPatch::empty(
                bundle_label="kb",
                document_path="/products/product/product.md",
                expected_fingerprint="fp-any",
              ),
            ),
            precondition: Some({
              binding: outcome.binding,
              destination: pi.proposed_precondition,
            }),
          })
          assert_true(mismatch_cross is Unavailable(_))
        } catch {
          err =>
            fail(
              "unexpected error in review regression test: \{@debug.to_string(err)}",
            )
        }
      })
    })
  })
}

///|
test "F2/F3: derive_assist_form_target_label covers all 6 kinds, disambiguates conventional filenames, and excludes draft sentinels" {
  let empty_visible : @app.ProductFormVisibleValues = {
    title: "SENTINEL_TITLE_PRIVATE",
    description: Some("SENTINEL_DESC"),
    owner: None,
    version: None,
    versioning_strategy: None,
    lifecycle: None,
    component_kind: None,
    tags: [],
    repositories: [],
    charter: NoCharter,
    attributes: [],
    cleared_fields: [],
  }
  ignore(empty_visible)
  fn make_create(kind : @app.ProductResourceKind) -> @app.ProductFormMode {
    CreateForm(
      draft={
        kind,
        bundle_dir: "kb/SENTINEL_PLACEMENT_DIR",
        document_path: "/products/SENTINEL_DOC/product.md",
        bootstrap_bundle: false,
        title: "SENTINEL_TITLE_PRIVATE",
        description: Some("SENTINEL_DESC"),
        component_kind: None,
        version: None,
        versioning_strategy: None,
        lifecycle: None,
        owner: None,
        suite: None,
        member_products: [],
        parent_product: None,
        repositories: [],
        tags: [],
        charter: None,
        requirements: [],
        connections: [],
        depends_on: [],
        attributes: [],
      },
      placement={
        bundle_preset: CustomBundlePath,
        bundle_dir: "kb/SENTINEL_PLACEMENT_DIR",
        document_path: "/products/SENTINEL_DOC/product.md",
        bootstrap_bundle: false,
        bundle_dir_touched: true,
        doc_path_touched: true,
        bootstrap_bundle_touched: false,
        parent_doc_path: None,
      },
    )
  }
  fn make_baseline(
    kind : @app.ProductResourceKind,
    bundle_label : String,
    document_path : String,
  ) -> @core.StoredProductFormBaseline {
    {
      kind,
      bundle_label,
      document_path,
      access: ReadWrite,
      fingerprint: "fp-1",
      title: "SENTINEL_STORED_TITLE",
      description: None,
      owner: None,
      version: None,
      versioning_strategy: None,
      lifecycle: None,
      component_kind: None,
      tags: [],
      repositories: [],
      charter: NoCharter,
      attributes: [],
    }
  }
  fn make_update(kind : @app.ProductResourceKind) -> @app.ProductFormMode {
    UpdateForm(
      kind~,
      patch=@app.UpdateProductPatch::empty(
        bundle_label="kb",
        document_path="/products/alpha/product.md",
        expected_fingerprint="fp-1",
      ),
    )
  }

  // All 3 create kinds use mode+kind alone; zero sentinels leak.
  let c_prod = derive_assist_form_target_label(make_create(Product), None)
  let c_suite = derive_assist_form_target_label(make_create(Suite), None)
  let c_comp = derive_assist_form_target_label(make_create(Component), None)
  assert_eq(c_prod.map(l => l.as_string()), Some("New Product"))
  assert_eq(c_suite.map(l => l.as_string()), Some("New Product Suite"))
  assert_eq(c_comp.map(l => l.as_string()), Some("New Component"))
  for lbl in [c_prod, c_suite, c_comp] {
    let s = lbl.map(l => l.as_string()).unwrap_or("")
    assert_false(s.contains("SENTINEL"))
  }

  // Two conventional product.md edits disambiguate via parent folder.
  let e_alpha = derive_assist_form_target_label(
    make_update(Product),
    Some(make_baseline(Product, "kb", "/products/alpha/product.md")),
  )
  let e_beta = derive_assist_form_target_label(
    make_update(Product),
    Some(make_baseline(Product, "kb", "/products/beta/product.md")),
  )
  let e_suite = derive_assist_form_target_label(
    make_update(Suite),
    Some(make_baseline(Suite, "core-suite", "/suites/suite.md")),
  )
  let e_comp = derive_assist_form_target_label(
    make_update(Component),
    Some(make_baseline(Component, "kb", "/components/ledger.md")),
  )
  let e_empty = derive_assist_form_target_label(
    make_update(Product),
    Some(make_baseline(Product, "", "")),
  )
  assert_eq(e_alpha.map(l => l.as_string()), Some("Edit Product: alpha"))
  assert_eq(e_beta.map(l => l.as_string()), Some("Edit Product: beta"))
  assert_eq(
    e_suite.map(l => l.as_string()),
    Some("Edit Product Suite: core-suite"),
  )
  assert_eq(e_comp.map(l => l.as_string()), Some("Edit Component: ledger"))
  assert_eq(e_empty.map(l => l.as_string()), Some("Edit Product"))

  // Control characters stripped and 79/80/81 non-BMP Unicode boundaries capped cleanly.
  let long_id = "🚀".repeat(80)
  let e_long = derive_assist_form_target_label(
    make_update(Component),
    Some(make_baseline(Component, "kb", "/components/\n\t" + long_id + ".md")),
  )
  guard e_long is Some(bounded) else { fail("expected bounded label") }
  let mut scalar_len = 0
  for ch in bounded.as_string() {
    assert_true(ch.to_int() >= 0x20 && ch.to_int() != 0x7F)
    scalar_len += 1
  }
  assert_eq(scalar_len, 80)
  assert_true(bounded.as_string().has_prefix("Edit Component: 🚀"))
}
