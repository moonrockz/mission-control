///|
async test "an alias cannot bypass drafting, but a pre-upgrade namesake keeps its own stages" {
  let folder = live_run_temp_folder("mc-alias-")
  defer remove_tree(folder)
  let packs = folder.child(".mission-control").child("workflows")
  @fs.mkdir(packs.to_string(), recursive=true, allow_exist=true)
  let path = packs.child("alias.yaml").to_string()
  @fs.write_file(
    path,
    "workflow: team-plan\nextends: improvement-v1\n",
    create_mode=CreateOrTruncate,
  )
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let store : &LiveRunStore = InMemoryLiveRunStore(now=clock)
  let service = LiveRunService(store~, now=clock, publish=(_, _) => ())
  let project = @app.ProjectId("urn:mc:proj:alias")
  let binding = @app.LiveRunBinding(
    level=Change,
    product=@app.RunProductRef("editor"),
  )
  let refused = try {
    ignore(
      service.start_live_run(
        {
          project,
          run_id: None,
          binding,
          workflow: @app.WireWorkflowName("team-plan"),
          stage: @app.WireStageId("draft"),
          step: None,
          policy: None,
        },
        folder,
      ),
    )
    false
  } catch {
    Refusal(msg) => msg.contains("accepted learning")
    err => raise err
  }
  assert_true(refused)
  let old =
    #|workflow: improvement-v1
    #|initial: draft
    #|stages:
    #|  - id: draft
    #|  - id: release
    #|transitions:
    #|  - from: draft
    #|    to: release
  @fs.write_file(path, old, create_mode=CreateOrTruncate)
  guard @workflows.WorkflowPack::parse(old) is Defines(def) else {
    fail("missing legacy definition")
  }
  let run = @app.LiveRunId("legacy")
  ignore(
    store.append(project, run, NoStream, [
      RunStarted(
        project~,
        run_id=run,
        binding~,
        workflow=@app.WireWorkflowName("improvement-v1"),
        workflow_digest=@runs.workflow_digest(def.effective()),
        initial_triggers=[],
        stage=@app.WireStageId("draft"),
        step=None,
        policy=None,
        started_at=clock(),
      ),
    ]),
  )
  let detail = service.advance_live_run(
    {
      project,
      run_id: run,
      action: AdvanceStage(
        stage=@app.WireStageId("release"),
        step=None,
        gate_satisfied=None,
      ),
      expected_version: Some(1L),
    },
    folder,
  )
  @expect.expect(detail.summary.stage.to_string()).to_equal("release")
}

///|
async test "a draft can retry a stranded pin without changing its definition" {
  let folder = live_run_temp_folder("mc-stranded-")
  defer remove_tree(folder)
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let store : &LiveRunStore = InMemoryLiveRunStore(now=clock)
  let service = LiveRunService(store~, now=clock, publish=(_, _) => ())
  let project = @app.ProjectId("urn:mc:proj:retry")
  let start : PlanStart = Product(@app.RunProductRef("editor"))
  let run = @app.LiveRunId("draft-id")
  let request : @app.StartLiveRunRequest = {
    project,
    run_id: Some(run),
    binding: start.binding(),
    workflow: @app.WireWorkflowName("improvement-v1"),
    stage: @app.WireStageId("draft"),
    step: None,
    policy: None,
  }
  let mut checks = 0
  let interrupted = try {
    ignore(
      service.start_bound(
        request,
        folder,
        Some({
          start,
          trigger: None,
          allowed: () => {
            checks += 1
            checks == 1
          },
        }),
      ),
    )
    false
  } catch {
    Refusal(msg) => msg.contains("access")
  }
  assert_true(interrupted)
  assert_true(store.stream_version(project, run) is None)
  let settings = folder.child(".mission-control")
  @fs.mkdir(settings.to_string(), recursive=true, allow_exist=true)
  @fs.write_file(
    settings.child("workflow.toml").to_string(),
    "# same workflow\n",
    create_mode=CreateOrTruncate,
  )
  let detail = service.start_bound(
    request,
    folder,
    Some({ start, trigger: None, allowed: () => true, }),
  )
  @expect.expect(detail.summary.version).to_equal(1L)
  let advance = async fn(stage : String) {
    service.advance_live_run(
      {
        project,
        run_id: run,
        action: AdvanceStage(
          stage=@app.WireStageId(stage),
          step=None,
          gate_satisfied=if stage == "trial-evaluation" {
            Some(@app.WireGateId("trial-approved"))
          } else {
            None
          },
        ),
        expected_version: None,
      },
      folder,
    )
  }
  ignore(advance("trial-decision"))
  let blocked = try {
    ignore(advance("trial-evaluation"))
    false
  } catch {
    Refusal(msg) => msg.contains("separate human decision")
    err => raise err
  }
  assert_true(blocked)
}
