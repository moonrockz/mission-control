///|
fn automation_sample(
  form : @state.SimulationInput,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  fn input(
    key : @state.ExampleField,
    id : String,
    label : String,
    hint : String,
  ) -> @html.Html {
    automation_text(
      emit,
      "automation-example-" + id,
      label,
      form.value(key),
      hint,
      v => Example(key, v),
    )
  }
  fn choice(
    key : @state.ExampleField,
    id : String,
    label : String,
    choices : Array[(String, String)],
  ) -> @html.Html {
    let field = "automation-example-" + id
    @html.div(class="mc-automation-field", [
      @rui.field_label(for_=field, label),
      @html.select(
        id=field,
        class="mc-automation-input",
        on_change=v => emit(Automation(Example(key, v))),
        [
          for (value, text) in choices => {
            @html.option(value~, selected=form.value(key) == value, text)
          }
        ],
      ),
    ])
  }
  let health = [
    ("OnPlan", "On plan"),
    ("OffPlan", "Off plan"),
    ("Stuck", "Stuck"),
    ("Drifting", "Drifting"),
    ("Idle", "Idle"),
  ]
  let kind = form.value(EventKind)
  let fields = [
    choice(EventKind, "event", "Sample event", [
      ("CommitBudget", "Commit budget exceeded"),
      ("LineBudget", "Line budget exceeded"),
      ("Added", "File added"),
      ("Modified", "File modified"),
      ("Deleted", "File deleted"),
      ("Renamed", "File renamed"),
      ("Started", "Run started"),
      ("Blocked", "Run blocked"),
      ("Completed", "Run completed"),
      ("Cancelled", "Run cancelled"),
      ("Stage", "Stage entered"),
      ("Step", "Step recorded"),
      ("Health", "Run health changed"),
    ]),
    input(CurrentStage, "stage", "Current stage", "review"),
    input(CurrentStep, "step", "Current step", "Optional"),
    choice(
      CurrentHealth,
      "health",
      "Current health",
      [("", "Unknown"), ..health],
    ),
  ]
  if kind == "Health" {
    fields.push(choice(BeforeHealth, "before", "Previous health", health))
  }
  if kind is ("Added" | "Modified" | "Deleted" | "Renamed") {
    fields.push(input(RootAlias, "root", "Approved root", "worktree"))
    fields.push(
      input(RelativePath, "path", "Relative path", "reports/result.json"),
    )
    if kind == "Renamed" {
      fields.push(
        input(PreviousPath, "old", "Previous path", "reports/old.json"),
      )
    }
  }
  @html.div(class="mc-automation-group", [
    @html.h3("Test a sample"),
    @html.div(class="mc-automation-grid", fields),
    automation_button(emit, "Simulate sample", SimulateSample),
  ])
}
