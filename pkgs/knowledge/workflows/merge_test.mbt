///|
/// A change pack with a body of stage changes.
fn change(pack_name : String, base : String, body : String) -> String {
  "workflow: \{pack_name}\nextends: \{base}\n\{body}"
}

///|
/// A change pack that sets the score floor.
fn floor_pack(pack_name : String, base : String, value : Int32) -> String {
  change(pack_name, base, "score-floor: { value: \{value} }\n")
}

///|
/// The change `waive` of the entry `proposal` of `requires` of `propose`.
let waive_proposal : String =
  #|stages:
  #|  - id: propose
  #|    requires:
  #|      - kind: proposal
  #|        waive: true
  #|

///|
fn setting_floor(value : Int32) -> @workflows.Setting {
  @workflows.Setting(
    FloorOf(floor(value)),
    file=".mission-control/workflow.toml",
    key="min_scorecard",
  )
}

///|
fn setting_stage(stage_id : String, enabled : Bool) -> @workflows.Setting {
  @workflows.Setting(
    StageState(stage(stage_id), enabled),
    file=".mission-control/workflow.toml",
    key="require_security_gate",
  )
}

///|
/// The merge with these packs, with a workflow that the workspace selects.
fn merged(
  select? : String,
  pin? : String,
  policy~ : Array[@workflows.SourcedPack] = [],
  packs~ : Array[@workflows.SourcedPack] = [],
  settings~ : Array[@workflows.Setting] = [],
) -> @workflows.EffectiveWorkflow {
  merged_with(
    @workflows.PolicyPreset::of_name(pin.map(name)),
    select?,
    policy~,
    packs~,
    settings~,
  )
}

///|
/// The merge with these packs, for each form of the preset of the policy
/// root.
fn merged_with(
  preset : @workflows.PolicyPreset,
  select? : String,
  policy~ : Array[@workflows.SourcedPack] = [],
  packs~ : Array[@workflows.SourcedPack] = [],
  settings~ : Array[@workflows.Setting] = [],
) -> @workflows.EffectiveWorkflow {
  @workflows.merge(
    policy=@workflows.PolicyLayer(preset~, packs=policy),
    workspace=@workflows.WorkspaceLayer(
      preset?=select.map(name),
      packs~,
      settings~,
    ),
  )
}

///|
/// The packs that the merge applied, as `layer source name`.
fn applied(workflow : @workflows.EffectiveWorkflow) -> Array[String] {
  workflow.applied
  .iter()
  .map(a => {
    let layer = match a.layer {
      Preset => "preset"
      PolicyRoot => "policy"
      Workspace => "workspace"
    }
    "\{layer} \{a.name}"
  })
  .collect()
}

///|
/// The messages of the problems with one code.
fn messages(
  workflow : @workflows.EffectiveWorkflow,
  code : @workflows.ProblemCode,
) -> Array[String] {
  workflow.problems
  .iter()
  .filter(p => p.code == code)
  .map(p => p.message)
  .collect()
}

///|
test "a merge with no change pack gives the definition, and each step has the preset layer" {
  let workflow = effective_of(team_delivery)
  @expect.expect_all(s => {
    s.expect(workflow.name, label="name").to_equal(name("team-delivery"))
    s
    .expect(workflow.definition, label="definition")
    .to_equal(name("team-delivery"))
    s.expect(workflow.title, label="title").to_equal("team-delivery")
    s
    .expect(workflow.stages.iter().map(st => st.id).collect(), label="stages")
    .to_equal([stage("propose"), stage("done")])
    s
    .expect(transitions(workflow), label="transitions")
    .to_equal(["propose>done"])
    s.expect(codes(workflow), label="problems").to_equal([])
    s.expect(workflow.score_floor.value.to_int(), label="floor").to_equal(85)
    s
    .expect(applied(workflow), label="applied")
    .to_equal(["preset team-delivery"])
  })
  guard workflow.stage(stage("propose")) is Some(propose) else {
    fail("the stage propose")
  }
  assert_eq(kinds(propose.requires), ["proposal"])
  assert_eq(kinds(propose.produces), ["design", "task-list"])
  let steps : Array[@workflows.MergeStep] = [
    ..workflow.score_floor.steps.iter().collect(),
  ]
  for st in workflow.stages {
    steps.append(st.steps.iter().collect())
    for e in st.requires {
      steps.append(e.steps.iter().collect())
    }
    for e in st.produces {
      steps.append(e.steps.iter().collect())
    }
  }
  assert_eq(steps.length(), 6)
  for step in steps {
    assert_eq(step.layer, Preset)
    assert_eq(step.source, PackFile(path("flow.yaml")))
    assert_eq(step.change, Defined)
    assert_eq(step.result, Applied)
  }
}

///|
test "the effective workflow of a definition is the merge of that definition" {
  guard pack(team_delivery) is Defines(definition) else { fail("a definition") }
  let source : @workflows.StepSource = PackFile(path("flow.yaml"))
  assert_eq(definition.effective(source~), effective_of(team_delivery))
  let builtin = definition.effective()
  assert_eq(builtin.score_floor.steps[0].source, BuiltIn(name("team-delivery")))
}

///|
test "a merge with no layer gives the default workflow" {
  let workflow = @workflows.merge()
  assert_eq(workflow.name, @workflows.default_workflow_name())
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(workflow.title, "OpenSpec SDLC v1")
  assert_eq(codes(workflow), [])
}

///|
test "a policy pack that is also in the chain is applied one time, before the workspace pack" {
  let workflow = merged(
    select="team-strict",
    policy=[
      sourced(
        "policies/org.yaml",
        change("org-policy", "openspec-sdlc-v1", waive_proposal),
      ),
    ],
    packs=[
      sourced(
        "team.yaml",
        change(
          "team-strict", "org-policy", "stages:\n  - id: propose\n    requires:\n      - kind: design\n",
        ),
      ),
    ],
  )
  @expect.expect_all(s => {
    s.expect(workflow.name, label="name").to_equal(name("team-strict"))
    s
    .expect(workflow.definition, label="definition")
    .to_equal(name("openspec-sdlc-v1"))
    s
    .expect(applied(workflow), label="applied")
    .to_equal([
      "preset openspec-sdlc-v1", "policy org-policy", "workspace team-strict",
    ])
    s.expect(codes(workflow), label="problems").to_equal([])
    s
    .expect(
      entry(workflow, "propose", Requires, "proposal").waived,
      label="waiver",
    )
    .to_equal(true)
    s
    .expect(
      entry(workflow, "propose", Requires, "design").steps[0].layer,
      label="layer of the added entry",
    )
    .to_equal(Workspace)
  })
}

///|
test "two policy packs are applied in the order of the caller" {
  let workflow = merged(policy=[
    sourced("a.yaml", floor_pack("floor-90", "openspec-sdlc-v1", 90)),
    sourced("b.yaml", floor_pack("floor-95", "openspec-sdlc-v1", 95)),
  ])
  assert_eq(workflow.score_floor.value.to_int(), 95)
  assert_eq(workflow.score_floor.steps.iter().map(st => st.source).collect(), [
    BuiltIn(name("openspec-sdlc-v1")),
    PackFile(path("a.yaml")),
    PackFile(path("b.yaml")),
  ])
  assert_eq(codes(workflow), [])
}

///|
test "the policy root waives an entry without the mark" {
  let workflow = merged(pin="team-delivery", policy=[
    sourced("flow.yaml", team_delivery),
    sourced("org.yaml", change("org-policy", "team-delivery", waive_proposal)),
  ])
  let waived = entry(workflow, "propose", Requires, "proposal")
  assert_eq(waived.waived, true)
  assert_eq(waived.steps.length(), 2)
  assert_eq(
    step(waived.steps[1]),
    (@workflows.Layer::PolicyRoot, PackFile(path("org.yaml")), Waived, Applied),
  )
  assert_eq(codes(workflow), [])
}

///|
test "a workspace pack has the permits of the workspace layer when a policy pack extends it" {
  let workflow = merged(
    select="team-strict",
    policy=[sourced("org.yaml", floor_pack("org-policy", "team-strict", 90))],
    packs=[
      sourced(
        "team.yaml",
        change("team-strict", "openspec-sdlc-v1", waive_proposal),
      ),
    ],
  )
  @expect.expect_all(s => {
    s
    .expect(applied(workflow), label="applied")
    .to_equal([
      "preset openspec-sdlc-v1", "policy org-policy", "workspace team-strict",
    ])
    s
    .expect(
      entry(workflow, "propose", Requires, "proposal").waived,
      label="waiver",
    )
    .to_equal(false)
    s
    .expect(codes(workflow), label="problems")
    .to_equal(["workflow-override-refused"])
    s.expect(workflow.score_floor.value.to_int(), label="floor").to_equal(90)
  })
}

///|
test "a change to a stage that the definition does not have makes no change" {
  let workflow = merged(select="team-strict", packs=[
    sourced("flow.yaml", team_delivery),
    sourced(
      "team.yaml",
      change(
        "team-strict", "team-delivery", "stages:\n  - id: audit\n    requires:\n      - kind: design\n",
      ),
    ),
  ])
  assert_eq(workflow.stage(stage("audit")), None)
  let found = messages(workflow, ChangeNotApplied)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`audit`"))
  assert_true(found[0].contains("`team.yaml`"))
  let by_setting = merged(select="lid-v1", settings=[
    setting_stage("security", true),
  ])
  let found = messages(by_setting, ChangeNotApplied)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`security`"))
  assert_true(found[0].contains("`require_security_gate`"))
}

///|
test "the workspace layer makes a workflow stricter without a mark" {
  let workflow = merged(
    select="team-strict",
    packs=[
      sourced("flow.yaml", team_delivery),
      sourced(
        "team.yaml",
        change(
          "team-strict", "team-delivery", "stages:\n  - id: propose\n    requires:\n      - kind: design\n    produces:\n      - kind: design\n        by: team:architecture\n",
        ),
      ),
    ],
    settings=[setting_floor(95)],
  )
  @expect.expect_all(s => {
    s.expect(codes(workflow), label="problems").to_equal([])
    s.expect(workflow.score_floor.value.to_int(), label="floor").to_equal(95)
    s
    .expect(
      steps(entry(workflow, "propose", Requires, "design").steps),
      label="added entry",
    )
    .to_equal([
      (
        @workflows.Layer::Workspace,
        PackFile(path("team.yaml")),
        EntryAdded,
        Applied,
      ),
    ])
    s
    .expect(
      entry(workflow, "propose", Produces, "design").producer,
      label="producer",
    )
    .to_equal(Some(producer("team:architecture")))
  })
  let on = merged(settings=[setting_stage("security", true)])
  assert_eq(codes(on), [])
  assert_eq(on.stage(stage("security")).map(st => st.enabled), Some(true))
}

///|
test "the workspace layer does not waive an entry without the mark" {
  let workflow = merged(select="team-strict", packs=[
    sourced("flow.yaml", team_delivery),
    sourced("team.yaml", change("team-strict", "team-delivery", waive_proposal)),
  ])
  assert_eq(kinds(workflow.stage(stage("propose")).unwrap().requires), [
    "proposal",
  ])
  let found = messages(workflow, OverrideRefused)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`propose`"))
  assert_true(found[0].contains("`proposal`"))
  assert_true(found[0].contains("`team.yaml`"))
}

///|
test "the workspace layer waives an entry with the mark" {
  let marked =
    #|workflow: team-delivery
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    requires:
    #|      - kind: proposal
    #|        overridable: true
    #|
  let workflow = merged(select="team-loose", packs=[
    sourced("flow.yaml", marked),
    sourced("team.yaml", change("team-loose", "team-delivery", waive_proposal)),
  ])
  assert_eq(entry(workflow, "propose", Requires, "proposal").waived, true)
  assert_eq(kinds(workflow.stage(stage("propose")).unwrap().requires), [])
  assert_eq(codes(workflow), [])
}

///|
test "a setting does not lower a score floor without the mark" {
  let workflow = merged(
    select="team-delivery",
    packs=[sourced("flow.yaml", team_delivery)],
    settings=[setting_floor(60)],
  )
  assert_eq(workflow.score_floor.value.to_int(), 85)
  let found = messages(workflow, OverrideRefused)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`min_scorecard`"))
  assert_eq(workflow.problems[0].sources.iter().collect(), [
    Setting(file=".mission-control/workflow.toml", key="min_scorecard"),
  ])
}

///|
test "a setting lowers the score floor of a preset, which has the mark" {
  let workflow = merged(settings=[setting_floor(60)])
  assert_eq(workflow.score_floor.value.to_int(), 60)
  assert_eq(codes(workflow), [])
}

///|
test "the workspace layer does not change a producer without the mark" {
  let workflow = merged(select="team-loose", packs=[
    sourced(
      "team.yaml",
      change(
        "team-loose", "regulated-bpmn-v1", "stages:\n  - id: security\n    produces:\n      - kind: security-sign-off\n        by: human:alex\n",
      ),
    ),
  ])
  assert_eq(
    entry(workflow, "security", Produces, "security-sign-off").producer,
    Some(producer("team:security")),
  )
  assert_eq(codes(workflow), ["workflow-override-refused"])
}

///|
test "the policy root removes the mark of a stage, and a setting does not turn the stage off" {
  let workflow = merged(
    select="regulated-bpmn-v1",
    policy=[
      sourced(
        "org.yaml",
        change(
          "org-policy", "regulated-bpmn-v1", "stages:\n  - id: security\n    overridable: false\n",
        ),
      ),
    ],
    settings=[setting_stage("security", false)],
  )
  guard workflow.stage(stage("security")) is Some(security) else {
    fail("the stage security")
  }
  assert_eq(security.enabled, true)
  assert_eq(security.overridable, false)
  assert_eq(codes(workflow), ["workflow-override-refused"])
  // With the mark of the definition, the setting turns the stage off.
  let off = merged(select="regulated-bpmn-v1", settings=[
    setting_stage("security", false),
  ])
  assert_eq(off.stage(stage("security")).map(st => st.enabled), Some(false))
  assert_eq(codes(off), [])
}

///|
test "a mark that the workspace layer states is refused" {
  let body =
    #|stages:
    #|  - id: propose
    #|    requires:
    #|      - kind: proposal
    #|        overridable: true
    #|        waive: true
    #|
  let workflow = merged(select="team-loose", packs=[
    sourced("flow.yaml", team_delivery),
    sourced("team.yaml", change("team-loose", "team-delivery", body)),
  ])
  let found = entry(workflow, "propose", Requires, "proposal")
  assert_eq(found.waived, false)
  assert_eq(found.overridable, false)
  assert_eq(codes(workflow), [
    "workflow-override-refused", "workflow-override-refused",
  ])
  assert_eq(found.steps.iter().map(st => (st.change, st.result)).collect(), [
    (Defined, Applied),
    (MarkSet(true), Refused(MarkNotPermitted)),
    (Waived, Refused(NotOverridable)),
  ])
}

///|
test "the policy root removes the mark of the score floor" {
  let workflow = merged(
    policy=[
      sourced(
        "org.yaml",
        change(
          "org-policy", "openspec-sdlc-v1", "score-floor: { overridable: false }\n",
        ),
      ),
    ],
    settings=[setting_floor(60)],
  )
  assert_eq(workflow.score_floor.overridable, false)
  assert_eq(workflow.score_floor.value.to_int(), 85)
  assert_eq(codes(workflow), ["workflow-override-refused"])
}

///|
test "no layer turns off the initial stage" {
  let workflow = merged(policy=[
    sourced(
      "org.yaml",
      change(
        "org-policy", "openspec-sdlc-v1", "stages:\n  - id: explore\n    enabled: false\n",
      ),
    ),
  ])
  assert_eq(workflow.stage(stage("explore")).map(st => st.enabled), Some(true))
  let found = messages(workflow, ChangeRefused)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`explore`"))
  assert_eq(codes(workflow), ["workflow-change-refused"])
}

///|
test "a workspace pack does not take the name of a built-in pack" {
  let own =
    #|workflow: openspec-sdlc-v1
    #|initial: only
    #|stages:
    #|  - id: only
    #|
  let workflow = merged(select="openspec-sdlc-v1", packs=[
    sourced("mine.yaml", own),
  ])
  assert_eq(
    without_problems(workflow),
    without_problems(merged(select="openspec-sdlc-v1")),
  )
  let found = messages(workflow, NameConflict)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`mine.yaml`"))
  assert_eq(codes(workflow), ["workflow-name-conflict"])
}

///|
test "a workspace pack does not take the name of a policy pack" {
  let workflow = merged(
    select="openspec-sdlc-v1",
    policy=[
      sourced("org.yaml", floor_pack("org-policy", "openspec-sdlc-v1", 90)),
    ],
    packs=[sourced("mine.yaml", change("org-policy", "openspec-sdlc-v1", ""))],
  )
  assert_eq(workflow.score_floor.value.to_int(), 90)
  assert_eq(applied(workflow), ["preset openspec-sdlc-v1", "policy org-policy"])
  let found = messages(workflow, NameConflict)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`mine.yaml`"))
  assert_true(found[0].contains("`org.yaml`"))
  assert_eq(codes(workflow), ["workflow-name-conflict"])
}

///|
test "a policy pack does not take the name of a built-in pack" {
  let own =
    #|workflow: lid-v1
    #|initial: only
    #|stages:
    #|  - id: only
    #|
  let workflow = merged(select="lid-v1", policy=[sourced("org.yaml", own)])
  assert_eq(workflow.stages.length(), 7)
  let found = messages(workflow, NameConflict)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`org.yaml`"))
}

///|
test "two workspace packs with one name are not used" {
  let workflow = merged(select="team-delivery", packs=[
    sourced("a.yaml", team_delivery),
    sourced("b.yaml", team_delivery),
  ])
  let found = messages(workflow, NameConflict)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`a.yaml`"))
  assert_true(found[0].contains("`b.yaml`"))
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(codes(workflow), ["workflow-name-conflict", "workflow-not-usable"])
}

///|
test "two policy packs with one name also take the name from a workspace pack" {
  let workflow = merged(
    policy=[
      sourced("p1.yaml", floor_pack("org-policy", "openspec-sdlc-v1", 90)),
      sourced("p2.yaml", floor_pack("org-policy", "openspec-sdlc-v1", 95)),
    ],
    packs=[
      sourced("mine.yaml", floor_pack("org-policy", "openspec-sdlc-v1", 100)),
    ],
  )
  assert_eq(workflow.score_floor.value.to_int(), 85)
  assert_eq(applied(workflow), ["preset openspec-sdlc-v1"])
  assert_eq(codes(workflow), [
    "workflow-name-conflict", "workflow-name-conflict",
  ])
}

///|
test "a workspace pack does not take the name of the workflow that the policy root selects" {
  let own =
    #|workflow: regulated-bpmn-v1
    #|initial: only
    #|stages:
    #|  - id: only
    #|
  let workflow = merged(pin="regulated-bpmn-v1", packs=[
    sourced("mine.yaml", own),
  ])
  assert_eq(workflow.name.to_string(), "regulated-bpmn-v1")
  assert_eq(workflow.stage(stage("security")).map(st => st.enabled), Some(true))
  assert_eq(codes(workflow), ["workflow-name-conflict"])
}

///|
test "the policy root does not select a name that only the workspace defines" {
  let own =
    #|workflow: org-flow
    #|initial: only
    #|stages:
    #|  - id: only
    #|
  let workflow = merged(pin="org-flow", packs=[sourced("mine.yaml", own)])
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(codes(workflow), ["workflow-name-conflict", "workflow-not-usable"])
  assert_true(messages(workflow, NotUsable)[0].contains("`org-flow`"))
}

///|
/// A definition of the workspace with two stages and the name `corp-base`,
/// which a pack of the policy root extends.
let workspace_corp_base : String =
  #|workflow: corp-base
  #|initial: start
  #|stages:
  #|  - id: start
  #|  - id: done
  #|transitions:
  #|  - { from: start, to: done }
  #|

///|
test "a workspace pack is not the base of the workflow that the policy root selects" {
  let policy = [
    sourced("policies/org.yaml", floor_pack("org-flow", "corp-base", 90)),
  ]
  let packs = [sourced("w.yaml", workspace_corp_base)]
  let workflow = merged(pin="org-flow", policy~, packs~)
  @expect.expect_all(s => {
    s.expect(workflow.name, label="name").to_equal(name("openspec-sdlc-v1"))
    s
    .expect(workflow.definition, label="definition")
    .to_equal(name("openspec-sdlc-v1"))
    s.expect(workflow.stages.length(), label="stages").to_equal(6)
    s
    .expect(applied(workflow), label="applied")
    .to_equal(["preset openspec-sdlc-v1"])
    s
    .expect(codes(workflow), label="problems")
    .to_equal(["workflow-not-usable", "workflow-policy-not-applied"])
    s
    .expect(
      without_problems(workflow),
      label="the workflow without the workspace pack",
    )
    .to_equal(without_problems(merged(pin="org-flow", policy~)))
  })
  let found = messages(workflow, NotUsable)
  assert_eq(found.length(), 1)
  for text in ["`org-flow`", "`policies/org.yaml`", "`corp-base`", "`w.yaml`"] {
    assert_true(found[0].contains(text))
  }
  guard workflow.problems.iter().find_first(p => p.code == NotUsable)
    is Some(problem) else {
    fail("the problem")
  }
  assert_eq(problem.sources.iter().collect(), [
    PackFile(path("policies/org.yaml")),
    PackFile(path("w.yaml")),
  ])
  // The same result when the workspace also selects the workflow.
  assert_eq(
    without_problems(merged(pin="org-flow", select="org-flow", policy~, packs~)),
    without_problems(workflow),
  )
  // With no workflow of the policy root, the workspace selects its own base.
  let free = merged(select="org-flow", policy~, packs~)
  assert_eq(free.definition.to_string(), "corp-base")
  assert_eq(free.score_floor.value.to_int(), 90)
  assert_eq(codes(free), [])
}

///|
test "the workspace does not select a pack of the policy root that extends a workspace pack, when the policy root selects a workflow" {
  let workflow = merged(
    pin="regulated-bpmn-v1",
    select="team-top",
    policy=[
      sourced(
        "policies/org.yaml",
        change("org-mid", "team-base", waive_proposal),
      ),
    ],
    packs=[
      sourced("base.yaml", change("team-base", "regulated-bpmn-v1", "")),
      sourced("top.yaml", change("team-top", "org-mid", "")),
    ],
  )
  @expect.expect_all(s => {
    s.expect(workflow.name, label="name").to_equal(name("regulated-bpmn-v1"))
    s
    .expect(applied(workflow), label="applied")
    .to_equal(["preset regulated-bpmn-v1"])
    s
    .expect(
      entry(workflow, "propose", Requires, "proposal").waived,
      label="waiver",
    )
    .to_equal(false)
    s
    .expect(codes(workflow), label="problems")
    .to_equal(["workflow-override-refused", "workflow-policy-not-applied"])
  })
  let found = messages(workflow, OverrideRefused)
  for
    text in ["`team-top`", "`policies/org.yaml`", "`team-base`", "`base.yaml`"] {
    assert_true(found[0].contains(text))
  }
}

///|
test "a workspace pack does not make a policy pack eligible when the policy root selects a workflow" {
  let policy = [
    sourced(
      "policies/org.yaml",
      change("org-exempt", "team-flow", waive_proposal),
    ),
  ]
  let packs = [
    sourced("team.yaml", change("team-flow", "regulated-bpmn-v1", "")),
  ]
  let workflow = merged(
    pin="regulated-bpmn-v1",
    select="team-flow",
    policy~,
    packs~,
  )
  @expect.expect_all(s => {
    s.expect(workflow.name, label="name").to_equal(name("team-flow"))
    s
    .expect(applied(workflow), label="applied")
    .to_equal(["preset regulated-bpmn-v1", "workspace team-flow"])
    s
    .expect(
      entry(workflow, "propose", Requires, "proposal").waived,
      label="waiver",
    )
    .to_equal(false)
    s
    .expect(codes(workflow), label="problems")
    .to_equal(["workflow-policy-not-applied"])
  })
  let found = messages(workflow, PolicyNotApplied)
  for text in ["`policies/org.yaml`", "`team-flow`", "`team.yaml`"] {
    assert_true(found[0].contains(text))
  }
  // With no workflow of the policy root, a policy pack can change the pack
  // that the workspace selects.
  let free = merged(select="team-flow", policy~, packs~)
  assert_eq(applied(free), [
    "preset regulated-bpmn-v1", "policy org-exempt", "workspace team-flow",
  ])
  assert_eq(entry(free, "propose", Requires, "proposal").waived, true)
  assert_eq(codes(free), [])
}

///|
test "a workspace pack that is not in the chain does not make a policy pack eligible" {
  let policy = [
    sourced(
      "policies/org.yaml",
      change("org-exempt", "team-flow", waive_proposal),
    ),
  ]
  let packs = [
    sourced("team.yaml", change("team-flow", "regulated-bpmn-v1", "")),
  ]
  for pin in [None, Some("regulated-bpmn-v1")] {
    let workflow = merged(pin?, select="regulated-bpmn-v1", policy~, packs~)
    assert_eq(applied(workflow), ["preset regulated-bpmn-v1"])
    assert_eq(entry(workflow, "propose", Requires, "proposal").waived, false)
    assert_eq(codes(workflow), ["workflow-policy-not-applied"])
    assert_eq(
      without_problems(workflow),
      without_problems(merged(pin?, select="regulated-bpmn-v1", policy~)),
    )
  }
}

///|
test "a workspace pack extends a built-in pack" {
  let workflow = merged(select="team-strict", packs=[
    sourced(
      "team.yaml", "workflow: team-strict\ntitle: Team strict\nextends: openspec-sdlc-v1\nscore-floor: { value: 90 }\n",
    ),
  ])
  @expect.expect_all(s => {
    s.expect(workflow.name, label="name").to_equal(name("team-strict"))
    s.expect(workflow.title, label="title").to_equal("Team strict")
    s
    .expect(workflow.definition, label="definition")
    .to_equal(name("openspec-sdlc-v1"))
    s.expect(workflow.stages.length(), label="stages").to_equal(6)
    s.expect(workflow.score_floor.value.to_int(), label="floor").to_equal(90)
    s.expect(codes(workflow), label="problems").to_equal([])
  })
}

///|
test "a name that no pack has gives the default workflow" {
  let workflow = merged(select="no-such-flow")
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(codes(workflow), ["workflow-not-usable"])
  assert_true(workflow.problems[0].message.contains("`no-such-flow`"))
}

///|
test "a chain with a cycle gives the default workflow" {
  let workflow = merged(select="a", packs=[
    sourced("a.yaml", change("a", "b", "")),
    sourced("b.yaml", change("b", "a", "")),
  ])
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_eq(codes(workflow), ["workflow-not-usable"])
  assert_true(workflow.problems[0].message.contains("cycle"))
  assert_true(
    workflow.problems[0].message.contains("`a` extends `b` extends `a`"),
  )
}

///|
test "a chain has at most 8 packs" {
  // p1 extends the definition, and each next pack extends the pack before it.
  let chain = (length : Int32) => {
    let packs : Array[@workflows.SourcedPack] = []
    for i in 1..<length {
      let base = if i == 1 { "openspec-sdlc-v1" } else { "p\{i - 1}" }
      packs.push(sourced("p\{i}.yaml", change("p\{i}", base, "")))
    }
    merged(select="p\{length - 1}", packs~)
  }
  let eight = chain(8)
  assert_eq(eight.name.to_string(), "p7")
  assert_eq(eight.applied.length(), 8)
  assert_eq(codes(eight), [])
  let nine = chain(9)
  assert_eq(nine.name.to_string(), "openspec-sdlc-v1")
  assert_eq(codes(nine), ["workflow-not-usable"])
  assert_true(nine.problems[0].message.contains("more than 8"))
}

///|
test "a pack that extends a name that no pack has cannot be used" {
  let workflow = merged(select="team", packs=[
    sourced("team.yaml", change("team", "no-such-base", "")),
  ])
  assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
  assert_true(workflow.problems[0].message.contains("`no-such-base`"))
}

///|
test "the workflow of the policy root wins over a different preset of the workspace" {
  let workflow = merged(pin="regulated-bpmn-v1", select="lightweight-rfc-v1")
  assert_eq(workflow.name.to_string(), "regulated-bpmn-v1")
  let found = messages(workflow, OverrideRefused)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`regulated-bpmn-v1`"))
  assert_true(found[0].contains("`lightweight-rfc-v1`"))
  let same = merged(pin="regulated-bpmn-v1", select="regulated-bpmn-v1")
  assert_eq(codes(same), [])
  let none = merged(pin="regulated-bpmn-v1")
  assert_eq(none.name.to_string(), "regulated-bpmn-v1")
  assert_eq(codes(none), [])
}

///|
test "the workspace selects a pack that extends the workflow of the policy root" {
  let workflow = merged(pin="regulated-bpmn-v1", select="team-strict", packs=[
    sourced("team.yaml", floor_pack("team-strict", "regulated-bpmn-v1", 95)),
  ])
  assert_eq(workflow.name.to_string(), "team-strict")
  assert_eq(workflow.definition.to_string(), "regulated-bpmn-v1")
  assert_eq(codes(workflow), [])
}

///|
test "the workspace selects a workflow when the policy root names none" {
  let workflow = merged(select="lightweight-rfc-v1")
  assert_eq(workflow.name.to_string(), "lightweight-rfc-v1")
  assert_eq(workflow.title, "Lightweight RFC v1")
  assert_eq(codes(workflow), [])
}

///|
test "a policy pack for a workflow that is not selected is not applied" {
  let workflow = merged(select="lid-v1", policy=[
    sourced("org.yaml", floor_pack("org-policy", "regulated-bpmn-v1", 95)),
  ])
  assert_eq(workflow.name.to_string(), "lid-v1")
  assert_eq(workflow.score_floor.value.to_int(), 85)
  assert_eq(applied(workflow), ["preset lid-v1"])
  let found = messages(workflow, PolicyNotApplied)
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("`org.yaml`"))
  assert_true(found[0].contains("`lid-v1`"))
}

///|
test "a policy pack that extends a policy pack is eligible" {
  let workflow = merged(select="openspec-sdlc-v1", policy=[
    sourced("base.yaml", floor_pack("org-base", "openspec-sdlc-v1", 90)),
    sourced("security.yaml", floor_pack("org-security", "org-base", 95)),
  ])
  assert_eq(applied(workflow), [
    "preset openspec-sdlc-v1", "policy org-base", "policy org-security",
  ])
  assert_eq(workflow.score_floor.value.to_int(), 95)
  assert_eq(codes(workflow), [])
}

///|
test "policy packs that extend each other are not applied" {
  let workflow = merged(select="openspec-sdlc-v1", policy=[
    sourced("a.yaml", floor_pack("a", "b", 90)),
    sourced("b.yaml", floor_pack("b", "a", 95)),
  ])
  assert_eq(applied(workflow), ["preset openspec-sdlc-v1"])
  assert_eq(codes(workflow), [
    "workflow-policy-not-applied", "workflow-policy-not-applied",
  ])
  assert_eq(
    without_problems(workflow),
    without_problems(merged(select="openspec-sdlc-v1")),
  )
}

///|
test "an entry of the policy root has one step" {
  let workflow = merged(policy=[
    sourced(
      "policies/delivery.yaml",
      change(
        "org-policy", "openspec-sdlc-v1", "stages:\n  - id: implement\n    requires:\n      - kind: owner-approval\n",
      ),
    ),
  ])
  assert_eq(
    steps(entry(workflow, "implement", Requires, "owner-approval").steps),
    [
      (
        @workflows.Layer::PolicyRoot,
        PackFile(path("policies/delivery.yaml")),
        EntryAdded,
        Applied,
      ),
    ],
  )
}

///|
test "a refused waiver is a step of the entry" {
  let file = ".mission-control/workflows/team.yaml"
  let workflow = merged(select="team", packs=[
    sourced(file, change("team", "openspec-sdlc-v1", waive_proposal)),
  ])
  assert_eq(steps(entry(workflow, "propose", Requires, "proposal").steps), [
    (
      @workflows.Layer::Preset,
      BuiltIn(name("openspec-sdlc-v1")),
      Defined,
      Applied,
    ),
    (
      @workflows.Layer::Workspace,
      PackFile(path(file)),
      Waived,
      Refused(NotOverridable),
    ),
  ])
}

///|
test "a setting that changes nothing is a step with the reason" {
  let workflow = merged(settings=[setting_floor(85)])
  assert_eq(workflow.score_floor.steps.length(), 2)
  assert_eq(
    step(workflow.score_floor.steps[1]),
    (
      @workflows.Layer::Workspace,
      Setting(file=".mission-control/workflow.toml", key="min_scorecard"),
      ScoreFloorSet(floor(85)),
      NotApplied(SameValue),
    ),
  )
  assert_eq(codes(workflow), [])
}

///|
test "a waived entry has no status, and the workflow keeps it with its step" {
  let body =
    #|stages:
    #|  - id: implement
    #|    requires:
    #|      - kind: task-list
    #|        waive: true
    #|
  let workflow = merged(policy=[
    sourced("org.yaml", change("org-policy", "openspec-sdlc-v1", body)),
  ])
  let waived = entry(workflow, "implement", Requires, "task-list")
  assert_eq(waived.waived, true)
  assert_eq(waived.steps[1].layer, PolicyRoot)
  assert_eq(waived.steps[1].change, Waived)
  assert_eq(
    statuses(
      evaluate(workflow, "implement", [], tracked=["task-list"]),
      Requires,
    ),
    ["requirements-specification=not-tracked"],
  )
  // A later pack that lists the entry adds it again.
  let again = merged(
    select="team",
    policy=[sourced("org.yaml", change("org-policy", "openspec-sdlc-v1", body))],
    packs=[
      sourced(
        "team.yaml",
        change(
          "team", "openspec-sdlc-v1", "stages:\n  - id: implement\n    requires:\n      - kind: task-list\n",
        ),
      ),
    ],
  )
  assert_eq(entry(again, "implement", Requires, "task-list").waived, false)
  assert_eq(codes(again), [])
}

///|
test "the same input gives the same effective workflow" {
  let make = () => {
    merged(
      select="team-strict",
      policy=[
        sourced("org.yaml", floor_pack("org-policy", "openspec-sdlc-v1", 90)),
      ],
      packs=[
        sourced(
          "team.yaml",
          change("team-strict", "org-policy", waive_proposal),
        ),
      ],
      settings=[setting_stage("security", true), setting_floor(60)],
    )
  }
  assert_eq(make(), make())
  assert_eq(transitions(make()), [
    "explore>propose", "propose>security", "security>implement", "implement>verify",
    "verify>archived",
  ])
}

///|
test "the workspace selects no workflow when the workflow of the policy root cannot be used" {
  // The policy root names `org-flow`, which no pack has. The workspace pack
  // `team-loose` extends the default workflow and gives the score floor 0.
  let packs = [
    sourced("loose.yaml", floor_pack("team-loose", "openspec-sdlc-v1", 0)),
  ]
  let workflow = merged(pin="org-flow", select="team-loose", packs~)
  @expect.expect_all(s => {
    s.expect(workflow.name, label="name").to_equal(name("openspec-sdlc-v1"))
    s.expect(workflow.score_floor.value.to_int(), label="floor").to_equal(85)
    s
    .expect(applied(workflow), label="applied")
    .to_equal(["preset openspec-sdlc-v1"])
    s
    .expect(codes(workflow), label="problems")
    .to_equal(["workflow-not-usable", "workflow-override-refused"])
    s
    .expect(
      without_problems(workflow),
      label="the workflow without the workspace layer",
    )
    .to_equal(without_problems(merged(pin="org-flow")))
  })
  let refused = messages(workflow, OverrideRefused)
  assert_eq(refused.length(), 1)
  for text in ["`org-flow`", "`team-loose`", "`openspec-sdlc-v1`"] {
    assert_true(refused[0].contains(text))
  }
  // The name of the default workflow is not the workflow of the policy root.
  let default_name = merged(pin="org-flow", select="openspec-sdlc-v1", packs~)
  assert_eq(codes(default_name), [
    "workflow-not-usable", "workflow-override-refused",
  ])
  assert_eq(without_problems(default_name), without_problems(workflow))
  // The workspace layer that names the workflow of the policy root, or no
  // workflow, gives no second problem.
  for select in [Some("org-flow"), None] {
    let same = merged(pin="org-flow", select?, packs~)
    assert_eq(codes(same), ["workflow-not-usable"])
    assert_eq(without_problems(same), without_problems(workflow))
  }
  // A setting of the workspace layer keeps its permits for the default
  // workflow: the score floor of that workflow has the mark.
  let with_setting = merged(pin="org-flow", select="team-loose", packs~, settings=[
    setting_floor(60),
  ])
  assert_eq(with_setting.score_floor.value.to_int(), 60)
  assert_eq(applied(with_setting), ["preset openspec-sdlc-v1"])
}

///|
test "a preset of the policy root that gives no workflow name gives the default workflow, and the workspace selects no workflow" {
  let packs = [
    sourced("loose.yaml", floor_pack("team-loose", "openspec-sdlc-v1", 0)),
  ]
  // A value that is not the name of a workflow, a value that is not a text,
  // and a policy that the caller cannot read.
  let values : Array[@workflows.InvalidPreset] = [
    NotAName("Regulated-BPMN-v1"),
    NotAName(" regulated-bpmn-v1"),
    NotAName(""),
    NotAText,
    PolicyNotReadable,
  ]
  for value in values {
    let workflow = merged_with(Invalid(value), select="team-loose", packs~)
    @expect.expect_all(s => {
      s.expect(workflow.name, label="name").to_equal(name("openspec-sdlc-v1"))
      s.expect(workflow.score_floor.value.to_int(), label="floor").to_equal(85)
      s
      .expect(applied(workflow), label="applied")
      .to_equal(["preset openspec-sdlc-v1"])
      s
      .expect(codes(workflow), label="problems")
      .to_equal(["workflow-not-usable", "workflow-override-refused"])
      // The workspace layer that selects no workflow gives one problem.
      s
      .expect(codes(merged_with(Invalid(value), packs~)), label="no selection")
      .to_equal(["workflow-not-usable"])
      // No name is the workflow of the policy root.
      s
      .expect(
        codes(merged_with(Invalid(value), select="openspec-sdlc-v1")),
        label="selection of the default workflow",
      )
      .to_equal(["workflow-not-usable", "workflow-override-refused"])
    })
    assert_true(messages(workflow, OverrideRefused)[0].contains("`team-loose`"))
    let not_usable = messages(workflow, NotUsable)[0]
    let refused = messages(workflow, OverrideRefused)[0]
    let words = match value {
      NotAName(text) => "`\{text}`, which is not the name of a workflow"
      NotAText => "a value that is not a text"
      PolicyNotReadable =>
        "the workflow policy of the policy root cannot be read"
    }
    assert_true(not_usable.contains(words))
    assert_true(refused.contains(words))
  }
  // With no preset of the policy root, the workspace selects its pack.
  let free = merged_with(NoPreset, select="team-loose", packs~)
  assert_eq(free.name, name("team-loose"))
  assert_eq(free.score_floor.value.to_int(), 0)
}

///|
test "a workspace pack does not make a policy pack eligible when the preset of the policy root is not a workflow name" {
  let policy = [
    sourced(
      "policies/exempt.yaml",
      change("org-exempt", "team-flow", waive_proposal),
    ),
  ]
  let packs = [
    sourced("flow.yaml", change("team-flow", "openspec-sdlc-v1", "")),
  ]
  let workflow = merged_with(
    Invalid(NotAName("Org-Flow")),
    select="team-flow",
    policy~,
    packs~,
  )
  @expect.expect_all(s => {
    s.expect(workflow.name, label="name").to_equal(name("openspec-sdlc-v1"))
    s
    .expect(applied(workflow), label="applied")
    .to_equal(["preset openspec-sdlc-v1"])
    s
    .expect(
      entry(workflow, "propose", Requires, "proposal").waived,
      label="waiver",
    )
    .to_equal(false)
    s
    .expect(codes(workflow), label="problems")
    .to_equal([
      "workflow-not-usable", "workflow-override-refused", "workflow-policy-not-applied",
    ])
  })
  // With no preset of the policy root, the policy pack changes the pack that
  // the workspace selects.
  let free = merged_with(NoPreset, select="team-flow", policy~, packs~)
  assert_eq(free.name, name("team-flow"))
  assert_eq(entry(free, "propose", Requires, "proposal").waived, true)
  assert_eq(codes(free), [])
}

///|
fn simple_nested_def(wf_name : String, nested : Array[String]) -> String {
  let out = StringBuilder()
  out.write_string(
    "workflow: \{wf_name}\ninitial: work\nstages:\n  - id: work\n",
  )
  if !nested.is_empty() {
    let list = nested.join(", ")
    out.write_string("    workflows: [\{list}]\n")
  }
  out.to_string()
}

///|
test "product-lifecycle-v1 has six stages, ready exit gate, and four resolved built-in delivery children" {
  let workflow = merged(select="product-lifecycle-v1")
  @expect.expect_all(s => {
    s.expect(codes(workflow), label="problems").to_equal([])
    s
    .expect(workflow.stages.map(st => st.id.to_string()), label="stages")
    .to_equal(["intake", "explore", "refine", "deliver", "release", "improve"])
    s
    .expect(
      workflow.children.map(entry => entry.0.to_string()),
      label="children",
    )
    .to_equal([
      "openspec-sdlc-v1", "regulated-bpmn-v1", "lightweight-rfc-v1", "lid-v1", "improvement-v1",
    ])
  })
  guard workflow.stage(stage("improve")) is Some(improve) else {
    fail("missing improve")
  }
  assert_eq(improve.nested_workflows.map(w => w.to_string()), ["improvement-v1"])
  assert_eq(improve.requires.map(e => e.kind.pack_text()), ["release"])
  assert_eq(improve.produces.map(e => e.kind.pack_text()), ["issue"])
  let refine_to_deliver = workflow.transitions
    .iter()
    .find_first(t => t.from == stage("refine") && t.to == stage("deliver"))
  assert_eq(
    refine_to_deliver.bind(t => t.gate).map(g => g.to_string()),
    Some("ready"),
  )
  for entry in workflow.children {
    assert_eq(entry.1.children.length(), 0)
  }
}

///|
test "wide 8-level acyclic diamond DAG resolves each distinct child once in deterministic pre-order" {
  let packs : Array[@workflows.SourcedPack] = []
  packs.push(sourced("w0.yaml", simple_nested_def("w0", ["w1a", "w1b"])))
  for level in 1..<8 {
    let next_a = "w\{level + 1}a"
    let next_b = "w\{level + 1}b"
    packs.push(
      sourced(
        "w\{level}a.yaml",
        simple_nested_def("w\{level}a", [next_a, next_b]),
      ),
    )
    packs.push(
      sourced(
        "w\{level}b.yaml",
        simple_nested_def("w\{level}b", [next_a, next_b]),
      ),
    )
  }
  packs.push(sourced("w8a.yaml", simple_nested_def("w8a", [])))
  packs.push(sourced("w8b.yaml", simple_nested_def("w8b", [])))
  let workflow = merged(select="w0", packs~)
  @expect.expect_all(s => {
    s.expect(codes(workflow), label="problems").to_equal([])
    s
    .expect(workflow.children.length(), label="16 distinct children")
    .to_equal(16)
  })
  // Deterministic pre-order: w1a -> w2a -> ... -> w8a -> w8b -> w7b -> ... -> w1b
  assert_eq(workflow.children.map(c => c.0.to_string()), [
    "w1a", "w2a", "w3a", "w4a", "w5a", "w6a", "w7a", "w8a", "w8b", "w7b", "w6b",
    "w5b", "w4b", "w3b", "w2b", "w1b",
  ])
  for entry in workflow.children {
    assert_eq(entry.1.children.length(), 0)
  }
}

///|
test "nesting depth > 8 and > 64 distinct workflows emit NestedWorkflowLimitExceeded" {
  // Depth 9 chain: d0 -> d1 -> ... -> d9
  let depth_packs : Array[@workflows.SourcedPack] = []
  for i in 0..<=9 {
    let nested = if i < 9 { ["d\{i + 1}"] } else { [] }
    depth_packs.push(sourced("d\{i}.yaml", simple_nested_def("d\{i}", nested)))
  }
  let deep = merged(select="d0", packs=depth_packs)
  assert_eq(codes(deep), ["workflow-nested-limit-exceeded"])
  assert_eq(deep.children.length(), 8)
  // 65 children (66 total distinct workflows including root)
  let wide_packs : Array[@workflows.SourcedPack] = []
  let child_names : Array[String] = []
  for i in 1..<=65 {
    let cname = "c\{i}"
    child_names.push(cname)
    wide_packs.push(sourced("\{cname}.yaml", simple_nested_def(cname, [])))
  }
  wide_packs.push(sourced("root.yaml", simple_nested_def("root", child_names)))
  let wide = merged(select="root", packs=wide_packs)
  assert_eq(wide.children.length(), 63)
  assert_true(codes(wide).contains("workflow-nested-limit-exceeded"))
}

///|
test "indirect nesting cycle and unknown nested workflow report typed problems" {
  let cycle_packs = [
    sourced("a.yaml", simple_nested_def("flow-a", ["flow-b"])),
    sourced("b.yaml", simple_nested_def("flow-b", ["flow-a"])),
  ]
  let cyclic = merged(select="flow-a", packs=cycle_packs)
  assert_eq(codes(cyclic), ["workflow-nested-cycle"])
  assert_true(cyclic.problems[0].message.contains("`flow-a`"))
  assert_true(cyclic.problems[0].message.contains("`flow-b`"))
  let missing = merged(select="has-missing", packs=[
    sourced("m.yaml", simple_nested_def("has-missing", ["missing-flow"])),
  ])
  assert_eq(codes(missing), ["workflow-nested-unknown"])
  assert_true(missing.problems[0].message.contains("`missing-flow`"))
  assert_eq(missing.children.length(), 0)
}

///|
test "pinned parent resolves built-in child with eligible policy-root change pack, workspace child, and unusable policy child" {
  // 1. Pinned product-lifecycle-v1 with policy-root change pack for openspec-sdlc-v1
  let policy_openspec = sourced(
    "policies/openspec.yaml",
    floor_pack("org-openspec-strict", "openspec-sdlc-v1", 92),
  )
  let pinned = merged(pin="product-lifecycle-v1", policy=[policy_openspec])
  assert_eq(codes(pinned), [])
  guard pinned.child(name("openspec-sdlc-v1")) is Some(child_openspec) else {
    fail("expected resolved openspec-sdlc-v1 child")
  }
  assert_eq(child_openspec.score_floor.value.to_int(), 92)
  // 2. Workspace extends pinned product-lifecycle-v1 and adds workspace child team-flow
  let team_flow = sourced("team-flow.yaml", simple_nested_def("team-flow", []))
  let team_lifecycle = sourced(
    "team-lifecycle.yaml",
    change(
      "team-lifecycle", "product-lifecycle-v1", "stages:\n  - id: deliver\n    workflows: [team-flow]\n",
    ),
  )
  let extended = merged(pin="product-lifecycle-v1", select="team-lifecycle", packs=[
    team_flow, team_lifecycle,
  ])
  assert_eq(codes(extended), [])
  assert_true(extended.child(name("team-flow")) is Some(_))
  // 3. Unusable policy child (policy pack extending workspace pack under policy pin)
  let team_base = sourced("team-base.yaml", simple_nested_def("team-base", []))
  let org_bad_child = sourced(
    "policies/bad-child.yaml",
    floor_pack("org-bad-child", "team-base", 90),
  )
  let team_with_bad = sourced(
    "team-bad.yaml",
    change(
      "team-bad", "product-lifecycle-v1", "stages:\n  - id: deliver\n    workflows: [org-bad-child]\n",
    ),
  )
  let bad_merged = merged(
    pin="product-lifecycle-v1",
    select="team-bad",
    policy=[org_bad_child],
    packs=[team_base, team_with_bad],
  )
  assert_true(bad_merged.child(name("org-bad-child")) is None)
  let unknown_msgs = messages(bad_merged, NestedWorkflowUnknown)
  assert_eq(unknown_msgs.length(), 1)
  assert_true(unknown_msgs[0].contains("`deliver`"))
  assert_true(unknown_msgs[0].contains("`org-bad-child`"))
  assert_true(unknown_msgs[0].contains("`policies/bad-child.yaml`"))
  assert_true(unknown_msgs[0].contains("`team-base.yaml`"))
}

///|
test "layer monotonicity rules govern stage steps, roles, and nested workflows" {
  let ws_changes =
    #|stages:
    #|  - id: refine
    #|    roles: [security-reviewer]
    #|    remove-roles: [product-owner]
    #|    steps:
    #|      - id: adversarial-review
    #|        enabled: false
    #|      - id: threat-model
    #|        label: Threat model
    #|        roles: [security-reviewer]
    #|  - id: deliver
    #|    remove-workflows: [openspec-sdlc-v1]
    #|
  let workflow = merged(select="team-ws", packs=[
    sourced(
      "team-ws.yaml",
      change("team-ws", "product-lifecycle-v1", ws_changes),
    ),
  ])
  // Three refused overrides: remove-roles product-owner, disable adversarial-review, remove-workflows openspec-sdlc-v1
  assert_eq(codes(workflow), [
    "workflow-override-refused", "workflow-override-refused", "workflow-override-refused",
  ])
  guard workflow.stage(stage("refine")) is Some(refine) else {
    fail("expected refine")
  }
  assert_true(refine.roles.iter().any(r => r.pack_text() == "product-owner"))
  assert_true(
    refine.roles.iter().any(r => r.pack_text() == "security-reviewer"),
  )
  assert_eq(refine.stage_steps.map(st => st.id.to_string()), [
    "draft-proposal", "adversarial-review", "threat-model",
  ])
  assert_eq(refine.stage_steps[1].enabled, true)
  guard workflow.stage(stage("deliver")) is Some(deliver) else {
    fail("expected deliver")
  }
  assert_true(
    deliver.nested_workflows
    .iter()
    .any(w => w.to_string() == "openspec-sdlc-v1"),
  )
}

///|
test "Definition::effective and merge enforce 512-stage and 2048-step limits with and without children" {
  // Build a definition with `stage_count` stages, optionally nesting openspec-sdlc-v1 on stage 0.
  fn make_stage_def(
    wf_name : String,
    stage_count : Int32,
    with_child : Bool,
  ) -> @workflows.Definition raise {
    let stages : Array[@workflows.DefinedStage] = []
    let trans : Array[@workflows.StageTransition] = []
    for i in 0..<stage_count {
      stages.push(
        @workflows.DefinedStage(
          stage("s\{i}"),
          nested_workflows=if i == 0 && with_child {
            [name("openspec-sdlc-v1")]
          } else {
            []
          },
        ),
      )
      if i > 0 {
        trans.push(
          @workflows.StageTransition(from=stage("s\{i - 1}"), to=stage("s\{i}")),
        )
      }
    }
    @workflows.Definition(
      name(wf_name),
      initial=stage("s0"),
      stages~,
      transitions=trans,
    )
  }
  // 512 stages without children: OK; 513 stages without children: NestedWorkflowLimitExceeded.
  let ok_512 = make_stage_def("ok-512", 512, false)
  assert_eq(codes(ok_512.effective()), [])
  let over_513 = make_stage_def("over-513", 513, false)
  assert_eq(codes(over_513.effective()), ["workflow-nested-limit-exceeded"])
  // 513 stages with children: NestedWorkflowLimitExceeded and children stay empty.
  let over_513_child = make_stage_def("over-513-child", 513, true)
  let eff_over_513_child = over_513_child.effective()
  assert_eq(codes(eff_over_513_child), ["workflow-nested-limit-exceeded"])
  assert_eq(eff_over_513_child.children.length(), 0)
  // 506 stages + openspec-sdlc-v1 (6 stages) = 512 stages: OK; 507 + 6 = 513: exceeded.
  let ok_512_child = make_stage_def("ok-512-child", 506, true)
  let eff_ok_512_child = ok_512_child.effective()
  assert_eq(codes(eff_ok_512_child), [])
  assert_eq(eff_ok_512_child.children.length(), 1)
  let over_512_child = make_stage_def("over-512-child", 507, true)
  let eff_over_512_child = over_512_child.effective()
  assert_eq(codes(eff_over_512_child), ["workflow-nested-limit-exceeded"])
  assert_eq(eff_over_512_child.children.length(), 0)
  // Step limits: 2048 steps OK, 2049 steps exceeded (with and without children).
  fn make_step_def(
    wf_name : String,
    step_count : Int32,
    with_child : Bool,
  ) -> @workflows.Definition raise {
    let step_list : Array[@workflows.DefinedStep] = []
    for i in 0..<step_count {
      step_list.push(@workflows.DefinedStep(@workflows.StepId("t\{i}")))
    }
    let st = @workflows.DefinedStage(
      stage("s0"),
      stage_steps=step_list,
      nested_workflows=if with_child { [name("openspec-sdlc-v1")] } else { [] },
    )
    @workflows.Definition(name(wf_name), initial=stage("s0"), stages=[st])
  }
  assert_eq(codes(make_step_def("steps-2048", 2048, false).effective()), [])
  assert_eq(codes(make_step_def("steps-2049", 2049, false).effective()), [
    "workflow-nested-limit-exceeded",
  ])
  let steps_2048_child = make_step_def("steps-2048-child", 2048, true).effective()
  assert_eq(codes(steps_2048_child), [])
  assert_eq(steps_2048_child.children.length(), 1)
  let steps_2049_child = make_step_def("steps-2049-child", 2049, true).effective()
  assert_eq(codes(steps_2049_child), ["workflow-nested-limit-exceeded"])
  assert_eq(steps_2049_child.children.length(), 0)
}
