// Laws of the diagram of an effective workflow in Process (UI-1):
// the nodes of the `State Machine` and `BPMN 2.0` views are the stages of the
// reply that are on.

///|
/// An effective workflow with one stage for each flag: the stage `s<n>` with
/// the label `Stage <n>`, which is on when its flag is `true`.
fn law_workflow(flags : ReadOnlyArray[Bool]) -> @app.WireEffectiveWorkflow {
  let step : @app.WireWorkflowStep = {
    layer: Preset,
    source: BuiltIn(try! @app.WireWorkflowName("law-flow")),
    change: Defined,
    result: Applied,
  }
  let stages : Array[@app.WireWorkflowStage] = []
  for index, enabled in flags {
    stages.push({
      id: try! @app.WireStageId("s\{index}"),
      label: "Stage \{index}",
      enabled,
      overridable: true,
      steps: [step],
      requires: [],
      produces: [],
      stage_steps: [],
      roles: [],
      nested_workflows: [],
    })
  }
  try! @app.WireEffectiveWorkflow(
    name=try! @app.WireWorkflowName("law-flow"),
    title="Law flow",
    score_floor={
      value: try! @app.WireScoreFloor(85),
      overridable: true,
      steps: [step],
    },
    stages=ReadOnlyArray::from_array(stages),
    transitions=[],
    gates=[],
    problems=[],
  )
}

///|
test "law: the diagram has one node for each stage that is on, in the order of the reply" {
  @expect.for_all(
    (raw : (ReadOnlyArray[Bool], UInt32, UInt32)) => {
      let (flags, active_code, count_code) = raw
      let workflow = law_workflow(flags)
      // The number of items in a stage is a function of its identifier.
      let count_in = (stage : @app.WireStageId) => {
        ((count_code % 7U).reinterpret_as_int() + stage.to_string().length()) %
        5
      }
      // The active stage is a stage of the workflow, or no stage.
      let active : @app.WireStageId? = if flags.is_empty() ||
        active_code % 4U == 0U {
        None
      } else {
        let index = (active_code % flags.length().reinterpret_as_uint()).reinterpret_as_int()
        Some(workflow.stages[index].id)
      }
      let nodes = @ui.workflow_diagram_nodes(workflow, count_in~, active?)
      let on : Array[@app.WireWorkflowStage] = workflow.stages
        .iter()
        .filter(stage => stage.enabled)
        .collect()
      let active_on = on
        .iter()
        .filter(stage => Some(stage.id) == active)
        .count()
      @expect.expect_all(s => {
        s
        .expect(nodes.iter().map(node => node.title).collect(), label="titles")
        .to_equal(on.map(stage => stage.label))
        s
        .expect(
          nodes.iter().map(node => node.count_in).collect(),
          label="item counts",
        )
        .to_equal(on.map(stage => count_in(stage.id)))
        s
        .expect(
          nodes.iter().filter(node => node.active).count(),
          label="active nodes",
        )
        .to_equal(active_on)
        s
        .expect(
          nodes.iter().map(node => node.active).collect(),
          label="the active node",
        )
        .to_equal(on.map(stage => Some(stage.id) == active))
      })
    },
    count=400,
    max_size=10,
    max_shrinks=200,
    seed=4201,
  )
}

///|
test "law: a stage control cannot make a stage that is off a node of the diagram" {
  @expect.for_all(
    (flags : ReadOnlyArray[Bool]) => {
      let workflow = law_workflow(flags)
      @expect.expect_all(s => {
        for stage in workflow.stages {
          let nodes = @ui.workflow_diagram_nodes(
            workflow,
            count_in=_ => 0,
            active=stage.id,
          )
          s
          .expect(
            nodes.iter().any(node => node.active),
            label="active node for \{stage.id}",
          )
          .to_equal(stage.enabled)
          s
          .expect(
            nodes.iter().any(node => node.title == stage.label),
            label="node of \{stage.id}",
          )
          .to_equal(stage.enabled)
        }
      })
    },
    count=300,
    max_size=10,
    max_shrinks=200,
    seed=4202,
  )
}

///|
test "law: the nodes of the diagram do not overlap, and each node is in the drawing" {
  // A node is 108 units wide, with its centre at `centre`.
  let half_node = 54
  @expect.for_all(
    (raw : UInt32) => {
      let count = (raw % 80U).reinterpret_as_int()
      let layout = @ui.WorkflowDiagramLayout::of_count(count)
      @expect.expect_all(s => {
        s
        .expect(layout.step_x >= 2 * half_node + 8, label="space between nodes")
        .to_equal(true)
        s.expect(layout.width >= 960, label="least width").to_equal(true)
        s
        .expect(layout.is_wide(), label="wide drawing")
        .to_equal(layout.width > 960)
        for index in 0..<count {
          let centre = layout.centre(index)
          s
          .expect(
            centre - half_node >= 12 && centre + half_node <= layout.width - 12,
            label="node \{index} of \{count} in the drawing",
          )
          .to_equal(true)
          if index > 0 {
            s
            .expect(
              centre - layout.centre(index - 1),
              label="distance of node \{index}",
            )
            .to_equal(layout.step_x)
          }
        }
      })
    },
    count=300,
    max_shrinks=100,
    seed=4203,
  )
}

///|
test "law: inspecting stages and changing diagrams never selects different work or consumes Back" {
  @expect.for_all(
    (choices : ReadOnlyArray[Bool]) => {
      let initial = @state.Model(
        surface=Browser,
        instance=@app.InstanceName::of_channel(Stable),
        primary_sidebar=Shown,
        window=Wide,
      )
      let plan = @state.step(initial, LiveIntentSelected("original")).0
      let mut current = @state.step(plan, WorkflowOpened(None)).0
      for index, bpmn in choices {
        let id = try! @app.WireStageId("s\{index}")
        current = @state.step(current, PlanStageChosen(id)).0
        current = @state.step(
            current,
            WorkflowDiagramChosen(if bpmn { Bpmn } else { StateMachine }),
          ).0
        @expect.expect_all(s => {
          s.expect(current.process_view).to_equal(Workflow)
          s.expect(current.stage_inspection).to_equal(Inspect(id))
          s
          .expect(current.selected_live_intent)
          .to_equal(plan.selected_live_intent)
          s.expect(current.is_live_inspector_open()).to_equal(false)
        })
      }
      let back = @state.step(current, ActionChosen(NavigateBack)).0
      @expect.expect(back.history.current()).to_equal(plan.history.current())
    },
    count=150,
    max_size=15,
    max_shrinks=100,
    seed=4204,
  )
}
