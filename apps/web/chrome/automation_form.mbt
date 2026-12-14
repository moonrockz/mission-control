///|
fn automation_button(
  emit : @cmd.Emit[Msg],
  label : String,
  action : @state.AutomationMsg,
  primary~ : Bool = false,
  disabled~ : Bool = false,
  id~ : String = "",
) -> @html.Html {
  @rui.button(
    variant=if primary { Default } else { Outline },
    disabled~,
    attrs=if id.is_empty() {
      @ui.enabled_attrs(!disabled)
    } else {
      @ui.enabled_attrs(!disabled).id(id)
    },
    on_click=if disabled { @cmd.none } else { emit(Automation(action)) },
    label,
  )
}

///|
fn automation_text(
  emit : @cmd.Emit[Msg],
  id : String,
  title : String,
  value : String,
  hint : String,
  change : (String) -> @state.AutomationMsg,
  multiline~ : Bool = false,
) -> @html.Html {
  @html.div(class="mc-automation-field", [
    @rui.field_label(for_=id, title),
    if multiline {
      @html.textarea(
        id~,
        class="mc-automation-input",
        rows=3,
        value~,
        placeholder=hint,
        on_input=v => emit(Automation(change(v))),
        @html.nothing,
      )
    } else {
      @rui.input(
        id~,
        value~,
        placeholder=hint,
        auto_complete="off",
        on_input=@cmd.Emit(v => emit(Automation(change(v)))),
      )
    },
  ])
}

///|
fn automation_form(form : @state.RuleForm, emit : @cmd.Emit[Msg]) -> @html.Html {
  fn input(
    key : @state.RuleField,
    id : String,
    title : String,
    hint : String,
  ) -> @html.Html {
    automation_text(
      emit,
      "automation-" + id,
      title,
      form.value(key),
      hint,
      v => Change(key, v),
      multiline=key is (Patterns | Exclusions | Template),
    )
  }
  fn choose(
    key : @state.RuleField,
    id : String,
    title : String,
    opts : Array[(String, String)],
  ) -> @html.Html {
    let field = "automation-" + id
    @html.div(class="mc-automation-field", [
      @rui.field_label(for_=field, title),
      @html.select(
        id=field,
        class="mc-automation-input",
        on_change=v => emit(Automation(Change(key, v))),
        [
          for (value, name) in opts => {
            @html.option(value~, selected=form.value(key) == value, name)
          }
        ],
      ),
    ])
  }
  let health = [
    ("OffPlan", "Off plan"),
    ("Stuck", "Stuck"),
    ("Drifting", "Drifting"),
    ("OnPlan", "On plan"),
    ("Idle", "Idle"),
  ]
  let checks = [
    ("pending", "Pending"),
    ("passed", "Passed"),
    ("failed", "Failed"),
    ("cancelled", "Cancelled"),
    ("skipped", "Skipped"),
  ]
  fn condition(i : Int32) -> @html.Html {
    let name = "condition-\{i}"
    let field = @state.RuleField::ConditionValue(i)
    let kind = form.value(ConditionKind(i))
    @html.div(class="mc-automation-group", [
      choose(
        ConditionKind(i),
        name,
        if i < 0 {
          "While this holds"
        } else {
          "Condition \{i + 1}"
        },
        [
          ("stage", "Stage"),
          ("step", "Step"),
          ("health", "Run health"),
          ("check-result", "Check result"),
          ("artifact", "Artifact status"),
        ],
      ),
      match kind {
        "health" =>
          choose(
            field,
            name + "-value",
            "Health",
            [("", "Choose health"), ..health],
          )
        "check-result" =>
          choose(
            field,
            name + "-value",
            "Result",
            [("", "Choose result"), ..checks],
          )
        "artifact" => input(field, name + "-value", "Artifact kind", "design")
        _ => input(field, name + "-value", "Identifier", "review")
      },
      if kind == "artifact" {
        choose(ConditionStatus(i), name + "-status", "Status", [
          ("present", "Present"),
          ("missing", "Missing"),
          ("stale", "Stale"),
          ("not-tracked", "Not tracked"),
        ])
      } else {
        @html.nothing
      },
      if i >= 0 {
        automation_button(emit, "Remove condition \{i + 1}", RemoveCondition(i))
      } else {
        @html.nothing
      },
    ])
  }
  let source = match form.value(Event) {
    "filesystem.changed" =>
      [
        input(Root, "root", "Approved root", "worktree"),
        input(
          Patterns,
          "patterns",
          "Include patterns · one per line",
          "reports/**/*.json",
        ),
        input(
          Exclusions,
          "exclude",
          "Exclude patterns · one per line",
          "reports/tmp/**",
        ),
        input(
          Changes,
          "changes",
          "Changes · comma separated",
          "added, modified, deleted, renamed",
        ),
        input(Debounce, "debounce", "Wait for writes to settle", "1s"),
      ]
    "run.stage_entered" => [input(Stage, "stage", "Stage ID", "Any stage")]
    "run.step_recorded" => [input(Step, "step", "Step ID", "Any step")]
    "run.budget_exceeded" =>
      [
        choose(Budget, "budget", "Budget", [
          ("", "Any budget"),
          ("lines", "Lines"),
          ("commits", "Commits"),
        ]),
      ]
    "run.health_changed" =>
      [
        choose(
          Health,
          "health",
          "New health",
          [("", "Choose health"), ..health],
        ),
      ]
    "pr.checks_changed" =>
      [
        choose(
          CheckResult,
          "result",
          "New result",
          [("", "Any result"), ..checks],
        ),
      ]
    "time.elapsed" =>
      [input(Duration, "duration", "Duration", "24h"), condition(-1)]
    "time.schedule" =>
      [
        input(Clock, "time", "Local time", "09:00"),
        input(Zone, "zone", "Time zone", "UTC"),
        input(
          Weekdays,
          "weekdays",
          "Weekdays · comma separated",
          "monday, wednesday, friday",
        ),
      ]
    _ => []
  }
  let effect = match form.value(Action) {
    "run_check" => [input(Check, "check", "Check name", "validate")]
    "enlist_agent" => [input(Role, "role", "Agent role", "delivery-manager")]
    "draft_improvement" =>
      [
        choose(PlanTarget, "plan-target", "Start a draft", [
          ("current", "Child of this run"),
          ("product", "Independent product"),
          ("work", "Independent work item"),
        ]),
        if form.value(PlanTarget) is ("work" | "product") {
          input(TargetRef, "plan-ref", "Target ID", "editor")
        } else {
          @html.nothing
        },
        input(
          LearningIds,
          "learnings",
          "Accepted learning IDs",
          "Separate revisions with commas",
        ),
        input(
          PlanChange,
          "plan-change",
          "Proposed change",
          "Raise the cooldown",
        ),
        input(Measure, "measure", "Measure", "Check requests per active hour"),
        @html.p("The owner must approve a trial separately."),
      ]
    "open_issue" =>
      [
        input(Repository, "repository", "Repository reference", "project"),
        input(Template, "template", "Issue template", "Review the report"),
      ]
    _ =>
      [input(Template, "template", "Action item template", "Review the report")]
  }
  @html.div(class="mc-automation-editor", [
    @html.h2(if form.create { "New rule" } else { "Edit rule" }),
    @html.div(class="mc-automation-grid", [
      input(File, "file", "Workflow file", "delivery.yaml"),
      input(WorkflowNameField, "workflow", "Workflow name", "delivery"),
      choose(Layer, "layer", "Layer", [
        ("workspace", "Workspace"),
        ("policy", "Policy"),
      ]),
      input(Identifier, "id", "Rule ID", "budget-review"),
    ]),
    @html.div(class="mc-automation-grid", [
      @html.div(
        class="mc-automation-group",
        [
          @html.h3("When"),
          choose(Event, "event", "Event", [
            ("run.started", "Run starts"),
            ("run.stage_entered", "Run enters a stage"),
            ("run.step_recorded", "Step recorded"),
            ("run.blocked", "Run blocked"),
            ("run.completed", "Run completes"),
            ("run.cancelled", "Run cancelled"),
            ("run.health_changed", "Run health changes"),
            ("run.budget_exceeded", "Budget exceeded"),
            ("pr.checks_changed", "Pull request checks change"),
            ("filesystem.changed", "File changes"),
            ("time.elapsed", "Time elapses"),
            ("time.schedule", "Weekly schedule"),
          ]),
          ..source,
          ..[
            for i in 0..<form.count => condition(i)
          ],
          automation_button(emit, "Add condition", AppendCondition),
        ],
      ),
      @html.div(
        class="mc-automation-group",
        [
          @html.h3("Then"),
          choose(Action, "action", "Action", [
            ("run_check", "Run a check"),
            ("enlist_agent", "Enlist an agent"),
            ("create_action_item", "Create an action item"),
            ("open_issue", "Open an issue"),
            ("draft_improvement", "Draft an improvement plan"),
          ]),
          ..effect,
          choose(PolicyField, "policy", "Required permission", [
            ("automatic", "Automatic"),
            ("notify", "Notify"),
            ("approval_required", "Ask for approval"),
            ("prohibited", "Prohibit"),
          ]),
          input(Cooldown, "cooldown", "Cooldown", "Optional, e.g. 15m"),
          choose(Enabled, "enabled", "Status", [
            ("true", "Enabled"),
            ("false", "Disabled"),
          ]),
          choose(Overridable, "override", "Allow overrides", [
            ("false", "No"),
            ("true", "Yes"),
          ]),
          @html.p(
            "Inherited restrictions still apply. Saving changes future runs only.",
          ),
        ],
      ),
    ]),
    @html.div(class="mc-automation-actions", [
      automation_button(emit, "Compare changes", Compare, primary=true),
      automation_button(emit, "Discard draft", Discard),
    ]),
  ])
}
