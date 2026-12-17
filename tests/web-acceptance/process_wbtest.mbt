///|
priv struct ProcessWorld {
  mut model : @state.Model
  mut effects : ReadOnlyArray[@state.Effect]
}

///|
fn ProcessWorld::send(self : ProcessWorld, msg : @state.Msg) -> Unit {
  let (model, effects) = @state.step(self.model, msg)
  self.model = model
  self.effects = effects
}

///|
impl @moonspec.World for ProcessWorld with fn configure(self, setup) {
  setup.given0("I have filtered Intents and selected a change", () => {
    let project : @app.Project = {
      id: @app.ProjectId("urn:mc:proj:library-00000001"),
      path: "/library",
      name: "library",
      demo: false,
      registration: None,
      parent: None,
      title: @app.ProjectTitle("Library"),
      caption: None,
      backend: @app.BackendId::folder(),
      folder: Present,
      added: @app.UnixMillis(1L),
      opened: None,
    }
    self.send(ConnectionChanged(Connected))
    self.send(ProjectsListed([project]))
    self.send(HashChanged(ProjectRoute(project.id)))
    self.send(PlanViewChosen(Intents))
    self.send(PlanIntentsQueryTyped("guide"))
    self.send(LiveIntentSelected("share-guide"))
  })
  setup.when0("I start feedback while the workflow is loading", () => {
    self.send(WorkflowOpened(Some(@app.WireStageId("review"))))
    self.send(ActionChosen(CaptureFeedback))
  })
  setup.then0("the suggestion names the view without guessing a stage", () => {
    guard self.model.dialog is FeedbackDialog(draft) else {
      fail("Expected the feedback dialog")
    }
    @expect.expect(draft.value("context")).to_equal(
      "Library · Processes · Workflow",
    )
  })
  setup.when0("I inspect Review in both diagrams and then Publish", () => {
    self.send(WorkflowOpened(None))
    self.send(PlanStageChosen(@app.WireStageId("review")))
    self.send(WorkflowDiagramChosen(Bpmn))
    @expect.expect(self.model.strip).to_equal(Process)
    @expect.expect(self.model.stage_inspection).to_equal(
      Inspect(@app.WireStageId("review")),
    )
    self.send(PlanStageChosen(@app.WireStageId("publish")))
    self.send(WorkflowDiagramChosen(StateMachine))
    @expect.expect(self.model.selected_live_intent).to_equal(
      Some("share-guide"),
    )
  })
  setup.then0("Back returns to my change, filter and workflow control", () => {
    self.send(ActionChosen(NavigateBack))
    @expect.expect_all(s => {
      s.expect(self.model.strip).to_equal(Intent)
      s.expect(self.model.plan_view).to_equal(Intents)
      s.expect(self.model.plan_intents_query).to_equal("guide")
      s.expect(self.model.selected_live_intent).to_equal(Some("share-guide"))
      s
      .expect(self.effects.contains(FocusElementId(@state.workflow_trigger_id)))
      .to_equal(true)
    })
  })
}

///|
test "acceptance: one trip from Plan to Workflow" {
  let feature =
    #|Feature: Inspect the workflow from Plan
    #|  Scenario: Keep the work in progress
    #|    Given I have filtered Intents and selected a change
    #|    When I inspect Review in both diagrams and then Publish
    #|    Then Back returns to my change, filter and workflow control
    #|  Scenario: Capture before the workflow arrives
    #|    Given I have filtered Intents and selected a change
    #|    When I start feedback while the workflow is loading
    #|    Then the suggestion names the view without guessing a stage
  @moonspec.run_or_fail_sync(
    () => ProcessWorld::{
      model: @state.Model(
        surface=Browser,
        instance=@app.InstanceName::of_channel(Stable),
        primary_sidebar=Shown,
        window=Wide,
      ),
      effects: [],
    },
    @moonspec.RunOptions([
      @moonspec.FeatureSource::Text("process.feature", feature),
    ]),
  )
}
