///|
test "trigger drafts preserve both start modes and never include a trial decision" {
  let workspace : @app.WorkspaceRef = { project: id(1), workspace: ws_id(1), }
  let workflow = @app.WireWorkflowName("delivery")
  for target in ["work", "product", "current"] {
    let form = RuleForm::new(workspace)
      .change(WorkflowNameField, "delivery")
      .change(File, "delivery.yaml")
      .change(Identifier, "follow-up")
      .change(Action, "draft_improvement")
      .change(PlanTarget, target)
      .change(TargetRef, "editor")
      .change(LearningIds, "learn-1, learn-2")
      .change(PlanChange, "Extend cooldown")
      .change(Measure, "Requests per hour")
    let definition = form.definition()
    let edited = RuleForm::edit(workspace, workflow, definition).unwrap()
    assert_eq(edited.value(PlanTarget), target)
    assert_eq(edited.definition(), definition)
    assert_false(definition.contains("approve_trial"))
    assert_false(definition.contains("preview"))
    assert_true(edited.change(File, "delivery.yaml").draft() is Ok(_))
  }
}
