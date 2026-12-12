// Property-based laws for durable live workflow runs (`pkgs/server/runs`,
// `pkgs/server/core` Git containment, Change 1 `EffectiveWorkflow` binding,
// Change 2 `PolicyLayer` narrowing, schema v1 JSON codec, collision-free keys,
// and read-only `overlay_live_runs`) across all four targets.

///|
fn lr_effective_workflow() -> @workflows.EffectiveWorkflow {
  let yaml =
    #|workflow: law-flow
    #|title: Law Flow
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|    steps:
    #|      - id: design
    #|        label: Design
    #|  - id: deliver
    #|    label: Deliver
    #|    workflows:
    #|      - standard-flow
    #|    steps:
    #|      - id: implement
    #|        label: Implement
    #|  - id: review
    #|    label: Review
    #|    steps:
    #|      - id: check
    #|        label: Check
    #|transitions:
    #|  - from: propose
    #|    to: deliver
    #|    gate: ready
    #|  - from: deliver
    #|    to: review
  let pack = @workflows.WorkflowPack::parse(yaml) catch { _ => panic() }
  match pack {
    Defines(def) => def.effective()
    Changes(_) => panic()
  }
}

///|
fn lr_id(dice : Dice) -> @app.LiveRunId {
  let alphabet : ReadOnlyArray[String] = [
    "a", "A", "b", "B", "z", "Z", "0", "9", "-", "_",
  ]
  let first_pool : ReadOnlyArray[String] = [
    "a", "A", "b", "B", "r", "R", "0", "7",
  ]
  let len = dice.roll(18) + 1
  let buf = StringBuilder()
  buf.write_string(dice.pick(first_pool))
  for _ in 0..<len {
    buf.write_string(dice.pick(alphabet))
  }
  @app.LiveRunId(buf.to_string()) catch {
    _ => panic()
  }
}

///|
fn lr_project_id(dice : Dice) -> @app.ProjectId {
  let slugs : ReadOnlyArray[String] = [
    "a", "a-b", "payments", "web-app", "mc-core",
  ]
  let hexes : ReadOnlyArray[String] = [
    "01234567", "89abcdef", "deadbeef", "cafebabe",
  ]
  let slug = dice.pick(slugs)
  let hex = dice.pick(hexes)
  @app.ProjectId("urn:mc:proj:\{slug}-\{hex}") catch {
    _ => panic()
  }
}

///|
fn lr_stage_id(name : String) -> @app.WireStageId {
  @app.WireStageId(name) catch {
    _ => panic()
  }
}

///|
fn lr_step_id(name : String) -> @app.WireStepId {
  @app.WireStepId(name) catch {
    _ => panic()
  }
}

///|
fn lr_gate_id(name : String) -> @app.WireGateId {
  @app.WireGateId(name) catch {
    _ => panic()
  }
}

///|
fn lr_wf_name(name : String) -> @app.WireWorkflowName {
  @app.WireWorkflowName(name) catch {
    _ => panic()
  }
}

///|
fn lr_matcher(
  provider? : String,
  family? : String,
  id? : String,
) -> @app.WireModelMatcher {
  @app.WireModelMatcher(provider?, family?, id?) catch {
    _ => panic()
  }
}

///|
fn lr_selector(provider : String, id : String) -> @app.WireExactModelSelector {
  @app.WireExactModelSelector(provider~, id~) catch {
    _ => panic()
  }
}

///|
fn lr_level_policy(
  default_model? : @app.WireExactModelSelector,
  allow~ : ReadOnlyArray[@app.WireModelMatcher] = [],
  exclude~ : ReadOnlyArray[@app.WireModelMatcher] = [],
) -> @model_policy.LevelPolicy {
  let wire : @app.WirePolicyLayer = {
    default_model,
    allow,
    exclude,
    different_family_from: [],
    different_model_from: [],
    rego_source: None,
  }
  @runs.level_policy_from_wire(wire) catch {
    _ => panic()
  }
}

///|
fn lr_available_all() -> ReadOnlyArray[@model_policy.ExactModelSelector] {
  let pairs = [
    ("claude", "claude-opus-4.6"),
    ("claude", "claude-sonnet-4.6"),
    ("claude", "claude-haiku-4.5"),
    ("codex", "gpt-5.4"),
    ("codex", "gpt-5.3-codex"),
    ("codex", "gpt-4o"),
    ("gemini", "gemini-2.5-pro"),
  ]
  ReadOnlyArray::from_array(
    pairs.map(p => {
      @runs.exact_selector_from_wire(lr_selector(p.0, p.1)) catch {
        _ => panic()
      }
    }),
  )
}

///|
fn lr_has_forbidden_discriminator(json : Json) -> Bool {
  match json {
    Object(map) => {
      if map.contains("kind") || map.contains("type") {
        return true
      }
      for _, v in map {
        if lr_has_forbidden_discriminator(v) {
          return true
        }
      }
      false
    }
    Array(items) => items.iter().any(lr_has_forbidden_discriminator)
    _ => false
  }
}

///|
test "law: key, stream, and composite run codecs are bijective and collision-free" {
  @expect.for_all(
    (seeds : Seeds) => {
      let d1 = Dice(seeds.a ^ 0x1111)
      let d2 = Dice(seeds.b ^ 0x2222)
      let p1 = lr_project_id(d1)
      let p2 = lr_project_id(d2)
      let r1 = lr_id(d1)
      let r2 = lr_id(d2)
      let enc1 = @runs.encode_run_key(r1)
      let enc2 = @runs.encode_run_key(r2)
      let stream1 = @runs.run_stream_name(r1)
      let stream2 = @runs.run_stream_name(r2)
      let comp1 = @runs.encode_composite_run_key(p1, r1)
      let comp2 = @runs.encode_composite_run_key(p2, r2)
      @expect.expect_all(s => {
        s
        .expect(@runs.decode_run_key(enc1), label="decode_run_key")
        .to_equal(Some(r1))
        s
        .expect(
          @runs.decode_run_stream_name(stream1),
          label="decode_run_stream_name",
        )
        .to_equal(Some(r1))
        s
        .expect(
          @runs.decode_composite_run_key(comp1),
          label="decode_composite_run_key",
        )
        .to_equal(Some((p1, r1)))
        if r1 != r2 {
          s
          .expect(enc1.to_lower() == enc2.to_lower(), label="case-safe key")
          .to_equal(false)
          s
          .expect(
            stream1.to_lower() == stream2.to_lower(),
            label="case-safe stream",
          )
          .to_equal(false)
        }
        if p1 != p2 || r1 != r2 {
          s
          .expect(comp1.to_lower() == comp2.to_lower(), label="composite key")
          .to_equal(false)
        }
      })
    },
    count=300,
    max_size=20,
    max_shrinks=100,
    seed=4101,
  )
}

///|
test "law: LiveRunEvent schema v1 envelope round-trips, rejects future versions, and forbids kind/type tags" {
  let wf = lr_effective_workflow()
  let digest = @runs.workflow_digest(wf)
  let catalog = @runs.default_model_catalog()
  let available = lr_available_all()
  let selected_audit = match
    @runs.evaluate_model_policy(
      catalog~,
      available=available[:],
      stack=@runs.compose_policy_stack(run_layers=[
        @runs.make_policy_layer(
          "run",
          lr_level_policy(
            default_model=lr_selector("claude", "claude-sonnet-4.6"),
          ),
        ) catch {
          _ => panic()
        },
      ]),
    ) {
    Selected(sel) => sel.audit()
    Blocked(_) => panic()
  }
  let blocked_item = match
    @runs.evaluate_model_policy(
      catalog~,
      available=[],
      stack=@runs.compose_policy_stack(run_layers=[
        @runs.make_policy_layer(
          "run",
          lr_level_policy(default_model=lr_selector("codex", "gpt-5.4")),
        ) catch {
          _ => panic()
        },
      ]),
    ) {
    Blocked(item) => item
    Selected(_) => panic()
  }
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj = lr_project_id(dice)
      let rid = lr_id(dice)
      let seq = (dice.roll(500) + 1).to_int64()
      let ms = 1_700_000_000_000L +
        dice.roll(86_400_000).to_int64() * 100L +
        dice.roll(1000).to_int64()
      let recorded_at = millis(ms)
      let binding = @app.LiveRunBinding(
        level=Change,
        branch=@app.LineName("feat/live-runs") catch { _ => panic() },
      ) catch {
        _ => panic()
      }
      let event : @runs.LiveRunEvent = match dice.roll(8) {
        0 =>
          RunStarted(
            project=proj,
            run_id=rid,
            binding~,
            workflow=lr_wf_name("law-flow"),
            workflow_digest=digest,
            initial_triggers=if dice.roll(2) == 0 {
              []
            } else {
              let id = dice.roll(1000)
              let text =
                $|id: budget-\{id}
                $|on:
                $|  event: run.health_changed
                $|  to: OffPlan
                $|action:
                $|  kind: enlist_agent
                $|  role: delivery-manager
                $|policy: automatic
              [@workflows.Trigger::parse(text) catch { _ => panic() }]
            },
            stage=lr_stage_id("propose"),
            step=Some(lr_step_id("design")),
            policy=Some(lr_level_policy(exclude=[lr_matcher(id="*-preview*")])),
            started_at=recorded_at,
          )
        1 =>
          StageAdvanced(
            from_stage=lr_stage_id("propose"),
            to_stage=lr_stage_id("deliver"),
            step=Some(lr_step_id("implement")),
            gate_satisfied=Some(lr_gate_id("ready")),
            advanced_at=recorded_at,
          )
        2 =>
          PolicyNarrowed(
            policy=lr_level_policy(
              allow=[lr_matcher(provider="claude")],
              default_model=lr_selector("claude", "claude-sonnet-4.6"),
            ),
            narrowed_at=recorded_at,
          )
        3 =>
          StepExecutionRecorded(
            stage=lr_stage_id("propose"),
            step=lr_step_id("design"),
            actor=Some(@app.ActorRef("role:architect") catch { _ => panic() }),
            outcome=Succeeded,
            detail=Some("line1\nline2 — café"),
            audit=selected_audit,
            recorded_at~,
          )
        4 =>
          StepBlocked(
            action_item_id=@app.ActionItemId("blk-1") catch { _ => panic() },
            stage=lr_stage_id("review"),
            step=lr_step_id("check"),
            actor=None,
            blocked_item~,
            blocked_at=recorded_at,
          )
        5 =>
          BlockedActionResolved(
            action_item_id=@app.ActionItemId("blk-1") catch { _ => panic() },
            resolution="Resolved with\nmultiline note",
            resolved_at=recorded_at,
          )
        6 => RunCompleted(completed_at=recorded_at)
        _ => RunCancelled(reason=Some("Superseded"), cancelled_at=recorded_at)
      }
      let stored : @runs.StoredLiveRunEvent = {
        sequence: seq,
        recorded_at,
        event,
      }
      let encoded_json = @runs.encode_live_run_envelope_json(stored)
      let encoded_str = @runs.encode_live_run_envelope_string(stored)
      let decoded = @runs.decode_live_run_envelope_string(encoded_str) catch {
        err =>
          return @expect.expect(Some(err.message()), label="decode").to_equal(
            None,
          )
      }
      let future_ok = match encoded_json {
        Object(m) => {
          let mutated : Map[String, Json] = Map([])
          for k, v in m {
            mutated[k] = v
          }
          let future_ver = dice.roll(50) + 2
          mutated["schema_version"] = Json::number(future_ver.to_double())
          try {
            ignore(@runs.decode_live_run_envelope_json(Json::object(mutated)))
            false
          } catch {
            UnsupportedEventSchemaVersion(found~, ..) => found == future_ver
            _ => false
          }
        }
        _ => false
      }
      @expect.expect_all(s => {
        s.expect(decoded, label="round-trip").to_equal(stored)
        s
        .expect(
          lr_has_forbidden_discriminator(
            @runs.encode_live_run_event_json(event),
          ),
          label="no kind/type discriminator",
        )
        .to_equal(false)
        s.expect(future_ok, label="future version fails closed").to_equal(true)
        s
        .expect(
          @runs.iso8601_to_unix_millis(
            @runs.unix_millis_to_iso8601(recorded_at),
          ),
          label="timestamp round-trip",
        )
        .to_equal(Some(recorded_at))
      })
    },
    count=300,
    max_size=20,
    max_shrinks=100,
    seed=4102,
  )
}

///|
test "law: decider is deterministic and incremental replay equals full replay" {
  let wf = lr_effective_workflow()
  let catalog = @runs.default_model_catalog()
  let empty_stack = @runs.compose_policy_stack()
  let block_stack = @runs.compose_policy_stack(run_layers=[
    @runs.make_policy_layer(
      "run",
      lr_level_policy(default_model=lr_selector("codex", "gpt-5.4")),
    ) catch {
      _ => panic()
    },
  ])
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj = lr_project_id(dice)
      let rid = lr_id(dice)
      let binding = @app.LiveRunBinding(
        level=Change,
        branch=@app.LineName("feat/law") catch { _ => panic() },
      ) catch {
        _ => panic()
      }
      let events : Array[@runs.LiveRunEvent] = []
      let mut state = @runs.LiveRunState::initial()
      let mut seq = 0L
      let t0 = millis(1_700_000_000_000L)
      let start_cmd : @runs.LiveRunCommand = StartRun(
        project=proj,
        run_id=rid,
        binding~,
        workflow_name=lr_wf_name("law-flow"),
        effective_workflow=wf,
        stage=lr_stage_id("propose"),
        step=Some(lr_step_id("design")),
        policy=Some(lr_level_policy(exclude=[lr_matcher(id="*-preview*")])),
        catalog~,
        upper_stack=empty_stack,
        hierarchy=@runs.HierarchyContext::empty(),
        now=t0,
      )
      let r1 = @runs.live_run_decide(start_cmd, state)
      let r2 = @runs.live_run_decide(start_cmd, state)
      let start_events = match r1 {
        Ok(evs) => evs
        Err(_) => []
      }
      for ev in start_events {
        seq += 1L
        events.push(ev)
        state = @runs.live_run_evolve(state, ev)
      }
      // Record k fail-closed blocked steps (empty available list with required default)
      let block_count = dice.roll(4) + 1
      let mut stayed_blocked_while_open = true
      for i in 0..<block_count {
        let aid = @app.ActionItemId("blk-\{i + 1}") catch { _ => panic() }
        let bcmd : @runs.LiveRunCommand = RecordStep(
          effective_workflow=wf,
          stage=lr_stage_id("propose"),
          step=lr_step_id("design"),
          actor=None,
          outcome=Succeeded,
          detail=None,
          catalog~,
          available=[],
          full_stack=block_stack,
          next_action_item_id=aid,
          now=millis(1_700_000_000_000L + (seq + 1L) * 1000L),
        )
        if @runs.live_run_decide(bcmd, state) is Ok(evs) {
          for ev in evs {
            seq += 1L
            events.push(ev)
            state = @runs.live_run_evolve(state, ev)
          }
        }
      }
      for i in 0..<block_count {
        let aid = @app.ActionItemId("blk-\{i + 1}") catch { _ => panic() }
        let rcmd : @runs.LiveRunCommand = ResolveBlockedAction(
          action_item_id=aid,
          resolution="Fixed \{i}",
          now=millis(1_700_000_000_000L + (seq + 1L) * 1000L),
        )
        if @runs.live_run_decide(rcmd, state) is Ok(evs) {
          for ev in evs {
            seq += 1L
            events.push(ev)
            state = @runs.live_run_evolve(state, ev)
          }
        }
        let remaining = block_count - i - 1
        if remaining > 0 && state.status() != Blocked {
          stayed_blocked_while_open = false
        } else if remaining == 0 && state.status() != Active {
          stayed_blocked_while_open = false
        }
      }
      let split = if events.length() > 1 {
        dice.roll(events.length() - 1) + 1
      } else {
        0
      }
      let prefix : Array[@runs.LiveRunEvent] = []
      let suffix : Array[@runs.LiveRunEvent] = []
      for idx, ev in events {
        if idx < split {
          prefix.push(ev)
        } else {
          suffix.push(ev)
        }
      }
      let full = @runs.fold_live_run_events(events)
      let incremental = @runs.fold_live_run_events_from(
        @runs.fold_live_run_events(prefix),
        suffix,
      )
      @expect.expect_all(s => {
        s.expect(r1 == r2, label="deterministic decide").to_equal(true)
        s.expect(full, label="state equals full fold").to_equal(state)
        s
        .expect(incremental, label="incremental fold == full fold")
        .to_equal(full)
        s
        .expect(
          stayed_blocked_while_open,
          label="blocked until every open action item is resolved",
        )
        .to_equal(true)
      })
    },
    count=150,
    max_size=20,
    max_shrinks=50,
    seed=4103,
  )
}

///|
test "law: LiveRunBinding enforces campaign target and sub-workflow parent+stage invariants" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let branch = @app.LineName("feat/x") catch { _ => panic() }
      let parent = lr_id(dice)
      let pstage = lr_stage_id("deliver")
      let camp_no_target = try {
        ignore(@app.LiveRunBinding(level=Campaign))
        false
      } catch {
        InvalidLiveRunBinding(..) => true
        _ => false
      }
      let camp_with_parent = try {
        ignore(
          @app.LiveRunBinding(level=Campaign, branch~, parent_run_id=parent),
        )
        false
      } catch {
        InvalidLiveRunBinding(..) => true
        _ => false
      }
      let sub_no_stage = try {
        ignore(@app.LiveRunBinding(level=SubWorkflow, parent_run_id=parent))
        false
      } catch {
        InvalidLiveRunBinding(..) => true
        _ => false
      }
      let sub_valid = try {
        ignore(
          @app.LiveRunBinding(
            level=SubWorkflow,
            parent_run_id=parent,
            parent_stage_id=pstage,
          ),
        )
        true
      } catch {
        _ => false
      }
      let change_parent_only = try {
        ignore(@app.LiveRunBinding(level=Change, parent_run_id=parent))
        true
      } catch {
        _ => false
      }
      @expect.expect_all(s => {
        s.expect(camp_no_target, label="campaign needs target").to_equal(true)
        s
        .expect(camp_with_parent, label="campaign forbids parent")
        .to_equal(true)
        s.expect(sub_no_stage, label="subworkflow needs stage").to_equal(true)
        s.expect(sub_valid, label="subworkflow valid").to_equal(true)
        s
        .expect(change_parent_only, label="parent-only change valid")
        .to_equal(true)
      })
    },
    count=100,
    max_size=20,
    max_shrinks=50,
    seed=4104,
  )
}

///|
test "law: policy narrowing rejects widening and dynamic parent narrowing propagates to child" {
  let wf = lr_effective_workflow()
  let catalog = @runs.default_model_catalog()
  let available = lr_available_all()
  let parent_policy = lr_level_policy(allow=[lr_matcher(provider="claude")], exclude=[
    lr_matcher(id="*-preview*"),
  ])
  let parent_layer = @runs.make_policy_layer("parent", parent_policy) catch {
    _ => panic()
  }
  let upper_stack = @runs.compose_policy_stack(parent_run_chain=[parent_layer])
  let widening = lr_level_policy(allow=[lr_matcher(provider="codex")])
  let narrowing = lr_level_policy(allow=[
    lr_matcher(provider="claude", id="claude-sonnet-*"),
  ])
  let binding = @app.LiveRunBinding(
    level=Change,
    branch=@app.LineName("feat/policy") catch { _ => panic() },
  ) catch {
    _ => panic()
  }
  let proj = @app.ProjectId("urn:mc:proj:p-01234567") catch { _ => panic() }
  let rid = @app.LiveRunId("lr-child") catch { _ => panic() }
  let now = millis(1_700_000_000_000L)
  let widen_res = @runs.live_run_decide(
    StartRun(
      project=proj,
      run_id=rid,
      binding~,
      workflow_name=lr_wf_name("law-flow"),
      effective_workflow=wf,
      stage=lr_stage_id("propose"),
      step=None,
      policy=Some(widening),
      catalog~,
      upper_stack~,
      hierarchy=@runs.HierarchyContext::empty(),
      now~,
    ),
    @runs.LiveRunState::initial(),
  )
  let narrow_res = @runs.live_run_decide(
    StartRun(
      project=proj,
      run_id=rid,
      binding~,
      workflow_name=lr_wf_name("law-flow"),
      effective_workflow=wf,
      stage=lr_stage_id("propose"),
      step=None,
      policy=Some(narrowing),
      catalog~,
      upper_stack~,
      hierarchy=@runs.HierarchyContext::empty(),
      now~,
    ),
    @runs.LiveRunState::initial(),
  )
  assert_true(widen_res is Err(ModelPolicyWidening(..)))
  assert_true(narrow_res is Ok(_))

  let tightened_parent = @runs.make_policy_layer(
    "parent",
    lr_level_policy(allow=[lr_matcher(provider="claude")], exclude=[
      lr_matcher(id="claude-sonnet-4.6"),
    ]),
  ) catch {
    _ => panic()
  }
  let child_layer = @runs.make_policy_layer(
    "run",
    lr_level_policy(default_model=lr_selector("claude", "claude-sonnet-4.6")),
  ) catch {
    _ => panic()
  }
  let stack = @runs.compose_policy_stack(parent_run_chain=[tightened_parent], run_layers=[
    child_layer,
  ])
  let eval_ctx = @runs.build_resolution_context(
    workflow=lr_wf_name("law-flow"),
    stage=lr_stage_id("propose"),
    step=lr_step_id("design"),
    run_id=rid,
  )
  let outcome = @runs.evaluate_model_policy(
    catalog~,
    available=available[:],
    stack~,
    context=eval_ctx,
  )
  assert_true(outcome is Blocked(_))
}

///|
test "law: overlay_live_runs preserves derived Git runs and ordering untouched" {
  let wf = lr_effective_workflow()
  let digest = @runs.workflow_digest(wf)
  let base = @app.LineName("origin/main") catch { _ => panic() }
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let (subject, facts) = run_input_of(dice)
      let derived = subject.run(facts, now=millis(now_value))
      let report = @app.RunsReport::RunsReport(
        base~,
        base_updated_at=millis(now_value),
        base_time_source=Reflog,
        pull_requests=Known(GhCli),
        open_pull_requests=[],
        recent_merges=[],
        runs=[derived],
        parked=[],
      )
      let live_list : Array[@app.LiveRunSummary] = []
      if derived.branch is Some(br) {
        let binding = @app.LiveRunBinding(level=Change, branch=br) catch {
          _ => panic()
        }
        live_list.push({
          project: lr_project_id(dice),
          run_id: lr_id(dice),
          binding,
          workflow: lr_wf_name("law-flow"),
          workflow_digest: digest,
          stage: lr_stage_id("propose"),
          step: None,
          status: Active,
          version: 1L,
          open_blocked_count: 0,
          audit_count: 1,
          last_model_audit: None,
          created_at: millis(now_value),
          updated_at: millis(now_value),
        })
      }
      let overlaid = @runs.overlay_live_runs(
        report,
        Known(ReadOnlyArray::from_array(live_list)),
      )
      @expect.expect_all(s => {
        s.expect(overlaid.runs.length(), label="same length").to_equal(1)
        let r = overlaid.runs[0]
        s.expect(r.name, label="name").to_equal(derived.name)
        s.expect(r.kind, label="kind").to_equal(derived.kind)
        s.expect(r.branch, label="branch").to_equal(derived.branch)
        s.expect(r.changes, label="changes").to_equal(derived.changes)
        s.expect(r.size, label="size").to_equal(derived.size)
        s
        .expect(r.last_commit_at, label="last_commit_at")
        .to_equal(derived.last_commit_at)
        s
        .expect(r.pull_request, label="pull_request")
        .to_equal(derived.pull_request)
        s.expect(r.health, label="health").to_equal(derived.health)
        s
        .expect(r.live is Some(_), label="matched branch")
        .to_equal(derived.branch is Some(_))
      })
    },
    count=200,
    max_size=20,
    max_shrinks=100,
    seed=4105,
  )
}

///|
test "law: check_store_outside_git rejects stores inside repos across Linux, macOS, and Windows paths" {
  let linux_repo = @core.FolderPath("/work/acme/payments", Linux) catch {
    _ => panic()
  }
  let linux_inside = @core.FolderPath(
    "/work/acme/payments/.mission-control/runs",
    Linux,
  ) catch {
    _ => panic()
  }
  let linux_outside = @core.FolderPath(
    "/home/user/.local/share/mission-control/runs",
    Linux,
  ) catch {
    _ => panic()
  }
  assert_eq(
    @core.check_store_outside_git(linux_inside, [linux_repo], [linux_repo]),
    Err(linux_repo),
  )
  assert_true(
    @core.check_store_outside_git(linux_outside, [linux_repo], [linux_repo])
    is Ok(_),
  )

  let mac_repo = @core.FolderPath("/Users/dev/Code/payments", MacOs) catch {
    _ => panic()
  }
  let mac_inside = @core.FolderPath(
    "/Users/dev/Code/payments/nested/runs",
    MacOs,
  ) catch {
    _ => panic()
  }
  assert_eq(
    @core.check_store_outside_git(mac_inside, [], [mac_repo]),
    Err(mac_repo),
  )

  let win_repo = @core.FolderPath("C:\\Work\\Acme\\Payments", Windows) catch {
    _ => panic()
  }
  let win_inside = @core.FolderPath(
    "c:\\work\\acme\\payments\\sub\\runs",
    Windows,
  ) catch {
    _ => panic()
  }
  let win_outside = @core.FolderPath(
    "C:\\Users\\dev\\AppData\\Local\\mission-control\\runs",
    Windows,
  ) catch {
    _ => panic()
  }
  assert_eq(
    @core.check_store_outside_git(win_inside, [], [win_repo]),
    Err(win_repo),
  )
  assert_true(
    @core.check_store_outside_git(win_outside, [], [win_repo]) is Ok(_),
  )
}
