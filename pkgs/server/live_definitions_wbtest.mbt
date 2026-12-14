///|
async test "recover old lifecycle pins across restart, including CRLF workspace definitions" {
  for name in ["product-lifecycle-v1", "product-lifecycle"] {
    let root = live_run_temp_folder("mc-legacy-")
    defer remove_tree(root)
    let folder = root.child("repo")
    let packs = folder.child(".mission-control").child("workflows")
    @fs.mkdir(packs.to_string(), recursive=true, allow_exist=true)
    let text = @workflows.product_lifecycle_v1_text.replace(
      old="workflow: product-lifecycle-v1",
      new="workflow: " + name,
    )
    if name == "product-lifecycle" {
      @fs.write_file(
        packs.child("lifecycle.yaml").to_string(),
        text.replace_all(old="\n", new="\r\n"),
        create_mode=CreateOrTruncate,
      )
    }
    let old = text.replace(old="    workflows: [improvement-v1]\n", new="")
    guard @workflows.WorkflowPack::parse(old) is Defines(def) else {
      fail("legacy definition")
    }
    let project = @app.ProjectId("urn:mc:proj:old")
    let run = @app.LiveRunId("old")
    let workflow = @app.WireWorkflowName(name)
    let clock = wb_fixed_clock(1_700_000_000_000L)
    let open = () => {
      JsonlLiveRunStore(
        runs_dir=root.child("runs"),
        workspace_roots=() => [folder],
        now=clock,
      )
    }
    let store : &LiveRunStore = open()
    let digest = @runs.workflow_digest(def.effective())
    ignore(
      store.append(project, run, NoStream, [
        RunStarted(
          project~,
          run_id=run,
          binding=@app.LiveRunBinding(
            level=Change,
            product=@app.RunProductRef("editor"),
          ),
          workflow~,
          workflow_digest=digest,
          initial_triggers=[],
          stage=@app.WireStageId("release"),
          step=None,
          policy=None,
          started_at=clock(),
        ),
      ]),
    )
    store.close()
    let service = LiveRunService(store=open(), now=clock, publish=(_, _) => ())
    defer @async.protect_from_cancel(() => service.close())
    let detail = service.advance_live_run(
      {
        project,
        run_id: run,
        action: AdvanceStage(
          stage=@app.WireStageId("improve"),
          step=None,
          gate_satisfied=None,
        ),
        expected_version: Some(1L),
      },
      folder,
    )
    @expect.expect(detail.summary.workflow_digest).to_equal(digest)
    assert_true(
      service.store.val.definition(project, run, digest, None) is Some(_),
    )
    let start : PlanStart = Child(run, detail.summary.version)
    let refused = try {
      ignore(
        service.start_bound(
          {
            project,
            run_id: None,
            binding: start.binding(),
            workflow: @app.WireWorkflowName("improvement-v1"),
            stage: @app.WireStageId("draft"),
            step: None,
            policy: None,
          },
          folder,
          Some({ start, allowed: () => true, trigger: None, }),
        ),
      )
      false
    } catch {
      Refusal(msg) => msg.contains("UndeclaredSubWorkflow")
      err => raise err
    }
    assert_true(refused)
  }
}

///|
async test "a similarly named stage cannot turn a different workflow into a lifecycle" {
  let folder = live_run_temp_folder("mc-unrelated-")
  defer remove_tree(folder)
  let packs = folder.child(".mission-control").child("workflows")
  @fs.mkdir(packs.to_string(), recursive=true, allow_exist=true)
  let text =
    #|workflow: unrelated
    #|initial: improve
    #|stages:
    #|  - id: improve
    #|    workflows: [improvement-v1]
  @fs.write_file(
    packs.child("unrelated.yaml").to_string(),
    text,
    create_mode=CreateOrTruncate,
  )
  let clock = wb_fixed_clock(1_700_000_000_000L)
  let service = LiveRunService(
    store=InMemoryLiveRunStore(now=clock),
    now=clock,
    publish=(_, _) => (),
  )
  let project = @app.ProjectId("urn:mc:proj:other")
  let parent = service.start_live_run(
    {
      project,
      run_id: None,
      binding: @app.LiveRunBinding(
        level=Change,
        product=@app.RunProductRef("editor"),
      ),
      workflow: @app.WireWorkflowName("unrelated"),
      stage: @app.WireStageId("improve"),
      step: None,
      policy: None,
    },
    folder,
  )
  let start : PlanStart = Child(parent.summary.run_id, parent.summary.version)
  let refused = try {
    ignore(
      service.start_bound(
        {
          project,
          run_id: None,
          binding: start.binding(),
          workflow: @app.WireWorkflowName("improvement-v1"),
          stage: @app.WireStageId("draft"),
          step: None,
          policy: None,
        },
        folder,
        Some({ start, allowed: () => true, trigger: None, }),
      ),
    )
    false
  } catch {
    Refusal(msg) => msg.contains("product lifecycle parent")
    err => raise err
  }
  assert_true(refused)
}
