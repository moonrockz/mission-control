///|
test "a definition with two stages parses" {
  guard pack(team_delivery) is Defines(definition) else { fail("a definition") }
  @expect.expect_all(s => {
    s.expect(definition.name, label="name").to_equal(name("team-delivery"))
    s.expect(definition.title, label="title").to_equal("team-delivery")
    s.expect(definition.initial, label="initial").to_equal(stage("propose"))
    s
    .expect(definition.stages.iter().map(st => st.id).collect(), label="stages")
    .to_equal([stage("propose"), stage("done")])
    s
    .expect(
      definition.transitions.iter().map(t => "\{t.from}>\{t.to}").collect(),
      label="transitions",
    )
    .to_equal(["propose>done"])
    s
    .expect(definition.score_floor.value.to_int(), label="score floor")
    .to_equal(85)
    s
    .expect(definition.score_floor.overridable, label="floor mark")
    .to_equal(false)
  })
  guard definition.stage(stage("propose")) is Some(propose) else {
    fail("the stage propose")
  }
  @expect.expect_all(s => {
    s.expect(propose.label, label="label").to_equal("Propose")
    s.expect(propose.requires.length(), label="requires").to_equal(1)
    s.expect(propose.produces.length(), label="produces").to_equal(2)
    s
    .expect(propose.produces[1].producer, label="producer")
    .to_equal(Some(producer("team:delivery")))
    s
    .expect(propose.requires[0].kind.to_string(), label="kind IRI")
    .to_equal("https://mission-control.local/ns/artifact-kind#proposal")
  })
}

///|
test "a text that is not YAML gives a line and a problem" {
  guard refusal("workflow: [unclosed") is Some((line, InvalidYaml(_))) else {
    fail("an InvalidYaml problem")
  }
  assert_true(line >= 1)
}

///|
test "a key that the format does not have is an error with its line" {
  let text =
    #|workflow: team-delivery
    #|initial: done
    #|stagez: []
    #|
  assert_eq(refusal(text), Some((3, UnknownKey("stagez"))))
}

///|
test "a key two times in one mapping is an error with the line of its second place" {
  // The top level of the pack.
  let top =
    #|workflow: team-delivery
    #|initial: done
    #|stages:
    #|  - id: done
    #|initial: done
    #|
  assert_eq(refusal(top), Some((5, DuplicateKey("initial"))))
  // The mark of the score floor: a reader of YAML uses the first or the last
  // value, and the two values give different permits.
  let floor =
    #|workflow: org-policy
    #|extends: openspec-sdlc-v1
    #|score-floor:
    #|  value: 90
    #|  overridable: false
    #|  overridable: true
    #|
  assert_eq(refusal(floor), Some((6, DuplicateKey("overridable"))))
  // An entry of a contract, as a flow mapping.
  let entry =
    #|workflow: org-policy
    #|extends: openspec-sdlc-v1
    #|stages:
    #|  - id: propose
    #|    requires:
    #|      - { kind: proposal, waive: false, waive: true }
    #|
  assert_eq(refusal(entry), Some((6, DuplicateKey("waive"))))
  // A key that the format does not have, two times.
  let unknown =
    #|workflow: team-delivery
    #|stagez: []
    #|stagez: []
    #|
  assert_eq(refusal(unknown), Some((3, DuplicateKey("stagez"))))
  // The same key in two mappings is not a key two times.
  let two_stages =
    #|workflow: team-delivery
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|  - id: done
    #|    label: Done
    #|transitions:
    #|  - { from: propose, to: done }
    #|
  assert_eq(refusal(two_stages), None)
  assert_eq(
    @workflows.PackProblem::DuplicateKey("initial").message(),
    "the mapping has the key `initial` two times",
  )
}

///|
test "a pack without a name is an error" {
  assert_eq(problem("initial: done\n"), Some(MissingKey("workflow")))
}

///|
test "a pack and a stage without a title and a label use the name" {
  let text =
    #|workflow: team-delivery
    #|initial: done
    #|stages:
    #|  - id: done
    #|
  guard pack(text) is Defines(definition) else { fail("a definition") }
  assert_eq(definition.title, "team-delivery")
  assert_eq(definition.stages[0].label, "done")
  assert_eq(definition.stages.length(), 1)
  let titled = pack(
    "workflow: lid-v1\ntitle: Linked-Intent Development v1\ninitial: done\nstages:\n  - id: done\n",
  )
  assert_eq(titled.title(), "Linked-Intent Development v1")
}

///|
test "names have 1 through 64 characters of a-z, digits and hyphens" {
  let ok = "a".repeat(64)
  let long = "a".repeat(65)
  @expect.expect_all(s => {
    for text in ["a", "team-delivery", "v2-flow", ok] {
      let made : Bool = try @workflows.WorkflowName(text) catch {
        _ => false
      } noraise {
        _ => true
      }
      s.expect(made, label="accepts \{text}").to_equal(true)
    }
    for text in ["", "Team", "2fast", "-a", "a b", "a_b", long] {
      let made : Bool = try @workflows.StageId(text) catch {
        _ => false
      } noraise {
        _ => true
      }
      s.expect(made, label="refuses \{text}").to_equal(false)
    }
  })
}

///|
test "a stage identifier with a space is an error" {
  let text =
    #|workflow: team-delivery
    #|initial: done
    #|stages:
    #|  - id: Propose Stage
    #|
  assert_eq(refusal(text), Some((4, InvalidStage("Propose Stage"))))
}

///|
test "two stages with one identifier are an error" {
  let text =
    #|workflow: team-delivery
    #|initial: implement
    #|stages:
    #|  - id: implement
    #|  - id: implement
    #|
  assert_eq(refusal(text), Some((5, DuplicateStage("implement"))))
}

///|
test "a transition names only stages of the pack" {
  let text =
    #|workflow: team-delivery
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|transitions:
    #|  - { from: propose, to: review }
    #|
  assert_eq(refusal(text), Some((6, UnknownStage("review"))))
}

///|
test "a stage that cannot be reached is an error" {
  let text =
    #|workflow: team-delivery
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|  - id: done
    #|  - id: audit
    #|transitions:
    #|  - { from: propose, to: done }
    #|
  assert_eq(refusal(text), Some((6, UnreachableStage("audit"))))
}

///|
test "a definition refuses equal ends, a second transition and an unknown initial stage" {
  let head = "workflow: w\nstages:\n  - id: a\n  - id: b\n"
  @expect.expect_all(s => {
    s
    .expect(
      problem(head + "initial: a\ntransitions:\n  - { from: a, to: a }\n"),
      label="equal ends",
    )
    .to_equal(Some(SelfTransition("a")))
    s
    .expect(
      problem(
        head +
        "initial: a\ntransitions:\n  - { from: a, to: b }\n  - { from: a, to: b }\n",
      ),
      label="two times",
    )
    .to_equal(Some(DuplicateTransition(from="a", to="b")))
    s
    .expect(
      problem(head + "initial: c\ntransitions:\n  - { from: a, to: b }\n"),
      label="initial",
    )
    .to_equal(Some(UnknownStage("c")))
    s
    .expect(problem("workflow: w\ninitial: a\nstages: []\n"), label="no stage")
    .to_equal(Some(NoStages))
  })
}

///|
test "one list of a stage has a kind one time, and the two lists can share a kind" {
  let twice =
    #|workflow: w
    #|initial: a
    #|stages:
    #|  - id: a
    #|    requires:
    #|      - kind: proposal
    #|      - kind: proposal
    #|
  assert_eq(
    problem(twice),
    Some(DuplicateEntry(stage="a", list=Requires, kind="proposal")),
  )
  let both =
    #|workflow: w
    #|initial: a
    #|stages:
    #|  - id: a
    #|    requires:
    #|      - kind: design
    #|    produces:
    #|      - kind: design
    #|
  assert_eq(problem(both), None)
  let no_kind =
    #|workflow: w
    #|initial: a
    #|stages:
    #|  - id: a
    #|    produces:
    #|      - by: team:security
    #|
  assert_eq(problem(no_kind), Some(EntryWithoutKind(stage="a", list=Produces)))
}

///|
fn entry_with_by(by : String) -> String {
  "workflow: w\ninitial: a\nstages:\n  - id: a\n    produces:\n      - kind: security-sign-off\n        by: \{by}\n"
}

///|
test "the producer of an entry is a valid OKF actor" {
  guard pack(entry_with_by("team:security")) is Defines(team) else {
    fail("a definition")
  }
  assert_eq(
    team.stages[0].produces[0].producer,
    Some(producer("team:security")),
  )
  guard pack(entry_with_by("review-agent/2")) is Defines(agent) else {
    fail("a definition")
  }
  guard agent.stages[0].produces[0].producer is Some(found) else {
    fail("a producer")
  }
  assert_eq(found.actor(), @okf.Actor::parse("review-agent/2").unwrap())
  assert_eq(found.to_string(), "review-agent/2")
  @expect.expect_all(s => {
    s
    .expect(problem(entry_with_by("\"\"")), label="empty")
    .to_equal(
      Some(InvalidProducerOf(stage="a", kind="security-sign-off", text="")),
    )
    s
    .expect(problem(entry_with_by("\"security team\"")), label="free text")
    .to_equal(
      Some(
        InvalidProducerOf(
          stage="a",
          kind="security-sign-off",
          text="security team",
        ),
      ),
    )
    s
    .expect(problem(entry_with_by("security")), label="no scheme")
    .to_equal(
      Some(
        InvalidProducerOf(stage="a", kind="security-sign-off", text="security"),
      ),
    )
  })
}

///|
test "a kind is a local name or an absolute IRI" {
  @expect.expect_all(s => {
    s
    .expect(kind("proposal").to_string(), label="local name")
    .to_equal("https://mission-control.local/ns/artifact-kind#proposal")
    s
    .expect(
      kind("https://example.org/kinds#risk-register").to_string(),
      label="IRI",
    )
    .to_equal("https://example.org/kinds#risk-register")
    s
    .expect(kind("task-list").pack_text(), label="pack text")
    .to_equal("task-list")
    s
    .expect(kind("task-list").default_label(), label="label")
    .to_equal("Task list")
    s
    .expect(
      kind("https://example.org/kinds#risk-register").default_label(),
      label="label of an IRI",
    )
    .to_equal("Risk register")
  })
  let text =
    #|workflow: w
    #|initial: a
    #|stages:
    #|  - id: a
    #|    requires:
    #|      - kind: Task List
    #|
  assert_eq(refusal(text), Some((6, InvalidKind("Task List"))))
}

///|
test "the score floor is a whole number from 0 through 100" {
  let with_floor = (floor : String) => {
    "workflow: w\nscore-floor: \{floor}\ninitial: a\nstages:\n  - id: a\n"
  }
  guard pack(with_floor("{ value: 90, overridable: true }"))
    is Defines(definition) else {
    fail("a definition")
  }
  assert_eq(definition.score_floor.value.to_int(), 90)
  assert_eq(definition.score_floor.overridable, true)
  @expect.expect_all(s => {
    s
    .expect(problem(with_floor("{ value: 150 }")), label="150")
    .to_equal(Some(InvalidFloor("150")))
    s
    .expect(problem(with_floor("{ value: -1 }")), label="-1")
    .to_equal(Some(InvalidFloor("-1")))
    s
    .expect(problem(with_floor("{ value: 8.5 }")), label="8.5")
    .to_equal(Some(InvalidFloor("8.5")))
    s.expect(problem(with_floor("{ value: 100 }")), label="100").to_equal(None)
    s.expect(problem(with_floor("{ value: 0 }")), label="0").to_equal(None)
    s
    .expect(problem(with_floor("{ overridable: true }")), label="no value")
    .to_equal(Some(FloorWithoutValue))
  })
}

///|
test "the initial stage of a definition cannot be off" {
  let text =
    #|workflow: w
    #|initial: a
    #|stages:
    #|  - id: a
    #|    enabled: false
    #|
  assert_eq(refusal(text), Some((4, InitialStageOff("a"))))
}

///|
test "a change pack adds a requirement" {
  let text =
    #|workflow: team-strict
    #|extends: team-delivery
    #|stages:
    #|  - id: propose
    #|    requires:
    #|      - kind: owner-approval
    #|
  guard pack(text) is Changes(change) else { fail("a change pack") }
  assert_eq(change.base, name("team-delivery"))
  assert_eq(change.stages.length(), 1)
  assert_eq(change.stages[0].requires[0].kind, kind("owner-approval"))
  assert_eq(change.stages[0].requires[0].waive, false)
}

///|
test "a change pack has no transitions, no initial stage and no label" {
  let head = "workflow: team-strict\nextends: team-delivery\n"
  @expect.expect_all(s => {
    s
    .expect(problem(head + "transitions: []\n"), label="transitions")
    .to_equal(Some(NotInChangePack("transitions")))
    s
    .expect(problem(head + "initial: propose\n"), label="initial")
    .to_equal(Some(NotInChangePack("initial")))
    s
    .expect(
      problem(head + "stages:\n  - id: propose\n    label: Propose\n"),
      label="label",
    )
    .to_equal(Some(NotInChangePack("label")))
    s
    .expect(
      problem(head + "score-floor: { overridable: false }\n"),
      label="mark of the floor",
    )
    .to_equal(None)
  })
}

///|
test "only a change pack can waive an entry" {
  let text =
    #|workflow: w
    #|initial: a
    #|stages:
    #|  - id: a
    #|    requires:
    #|      - kind: proposal
    #|        waive: true
    #|
  assert_eq(
    refusal(text),
    Some((6, WaiveInDefinition(stage="a", kind="proposal"))),
  )
}

///|
test "a test of a pack names a stage of the pack and valid producers" {
  let unknown_stage = team_delivery +
    "tests:\n  - name: audit\n    stage: audit\n"
  assert_eq(
    problem(unknown_stage),
    Some(TestUnknownStage(test_name="audit", stage="audit")),
  )
  let free_text = team_delivery +
    "tests:\n  - name: sign-off\n    stage: propose\n    facts:\n      - kind: design\n        by: \"security team\"\n"
  assert_eq(
    problem(free_text),
    Some(TestInvalidProducer(test_name="sign-off", text="security team")),
  )
  let status = team_delivery +
    "tests:\n  - name: t\n    stage: propose\n    expect:\n      requires:\n        proposal: fresh\n"
  assert_eq(problem(status), Some(InvalidStatus("fresh")))
}

///|
test "P2-1: duplicate-key check scales linearly on a 25,000-key mapping" {
  let sb = StringBuilder()
  sb.write_string("workflow: large-pack\n")
  for i in 0..<25000 {
    sb.write_string("k-\{i}: 1\n")
  }
  let unknown_only = sb.to_string()
  assert_eq(refusal(unknown_only), Some((2, UnknownKey("k-0"))))
  sb.write_string("k-0: 2\n")
  let with_late_dup = sb.to_string()
  assert_eq(refusal(with_late_dup), Some((25002, DuplicateKey("k-0"))))
}

///|
test "CR-4: direct smart constructors reject blank label, title, and description" {
  let st = stage("propose")
  let wf = name("team-delivery")
  let base = name("openspec-sdlc-v1")
  let ok_stage = @workflows.DefinedStage(st)
  let stage_blank : @workflows.PackProblem? = try {
    let _ = @workflows.DefinedStage(st, label="  \t ")
    None
  } catch {
    err => Some(err)
  }
  assert_eq(stage_blank, Some(BlankText("label")))
  let def_title_blank : @workflows.PackProblem? = try {
    let _ = @workflows.Definition(wf, title="   ", initial=st, stages=[ok_stage])
    None
  } catch {
    err => Some(err)
  }
  assert_eq(def_title_blank, Some(BlankText("title")))
  let def_desc_blank : @workflows.PackProblem? = try {
    let _ = @workflows.Definition(wf, description="\t ", initial=st, stages=[
      ok_stage,
    ])
    None
  } catch {
    err => Some(err)
  }
  assert_eq(def_desc_blank, Some(BlankText("description")))
  let change_title_blank : @workflows.PackProblem? = try {
    let _ = @workflows.ChangePack(wf, base~, title=" ")
    None
  } catch {
    err => Some(err)
  }
  assert_eq(change_title_blank, Some(BlankText("title")))
  let change_desc_blank : @workflows.PackProblem? = try {
    let _ = @workflows.ChangePack(wf, base~, description="\t")
    None
  } catch {
    err => Some(err)
  }
  assert_eq(change_desc_blank, Some(BlankText("description")))
}

///|
test "parses transition gates, nested workflows, steps, roles, and model policy hooks" {
  let yaml =
    #|workflow: lifecycle-sample
    #|title: Lifecycle Sample
    #|model:
    #|  default: claude/claude-sonnet-4
    #|  allow:
    #|    - claude/*
    #|  exclude:
    #|    - "*-preview*"
    #|initial: refine
    #|stages:
    #|  - id: refine
    #|    label: Refine
    #|    roles:
    #|      - product-owner
    #|      - https://example.org/roles#compliance-officer
    #|    model:
    #|      different-family-from: explore
    #|    steps:
    #|      - id: draft-proposal
    #|        label: Draft proposal
    #|        description: Write the initial proposal
    #|        roles: [product-owner]
    #|      - id: adversarial-review
    #|        roles: [security-reviewer]
    #|        model:
    #|          different-model-from: draft-proposal
    #|          rego: |
    #|            package mc.model
    #|            allow := true
    #|  - id: deliver
    #|    label: Deliver
    #|    workflows: [openspec-sdlc-v1, lid-v1]
    #|transitions:
    #|  - { from: refine, to: deliver, gate: ready }
    #|
  guard pack(yaml) is Defines(definition) else { fail("expected definition") }
  guard definition.stage(stage("refine")) is Some(refine) else {
    fail("expected refine")
  }
  guard definition.stage(stage("deliver")) is Some(deliver) else {
    fail("expected deliver")
  }
  @expect.expect_all(s => {
    s
    .expect(definition.model_policy_yaml is Some(_), label="pack model hook")
    .to_equal(true)
    s
    .expect(refine.model_policy_yaml is Some(_), label="stage model hook")
    .to_equal(true)
    s
    .expect(refine.roles.map(r => r.to_string()), label="stage roles")
    .to_equal([
      "https://mission-control.local/ns/role#product-owner", "https://example.org/roles#compliance-officer",
    ])
    s
    .expect(refine.stage_steps.map(st => st.id.to_string()), label="step ids")
    .to_equal(["draft-proposal", "adversarial-review"])
    s
    .expect(refine.stage_steps[0].label, label="step 0 label")
    .to_equal("Draft proposal")
    s
    .expect(refine.stage_steps[0].description, label="step 0 desc")
    .to_equal(Some("Write the initial proposal"))
    s
    .expect(refine.stage_steps[1].label, label="step 1 default label")
    .to_equal("adversarial-review")
    s
    .expect(
      refine.stage_steps[1].model_policy_yaml is Some(_),
      label="step 1 model hook",
    )
    .to_equal(true)
    s
    .expect(
      deliver.nested_workflows.map(w => w.to_string()),
      label="nested workflows",
    )
    .to_equal(["openspec-sdlc-v1", "lid-v1"])
    s
    .expect(
      definition.transitions[0].gate.map(g => g.to_string()),
      label="gate",
    )
    .to_equal(Some("ready"))
  })
}

///|
test "rejects invalid gate, self-nesting, duplicates, invalid roles, and invalid model hooks" {
  let bad_gate =
    #|workflow: bad-gate
    #|initial: a
    #|stages:
    #|  - id: a
    #|  - id: b
    #|transitions:
    #|  - { from: a, to: b, gate: "Ready Gate" }
    #|
  assert_eq(problem(bad_gate), Some(InvalidGate("Ready Gate")))
  let self_nest =
    #|workflow: product-a
    #|initial: deliver
    #|stages:
    #|  - id: deliver
    #|    workflows: [product-a]
    #|
  assert_eq(
    problem(self_nest),
    Some(SelfNestedWorkflow(stage="deliver", workflow="product-a")),
  )
  let dup_nest =
    #|workflow: dup-nest
    #|initial: deliver
    #|stages:
    #|  - id: deliver
    #|    workflows: [standard-flow, standard-flow]
    #|
  assert_eq(
    problem(dup_nest),
    Some(DuplicateNestedWorkflow(stage="deliver", workflow="standard-flow")),
  )
  let dup_step =
    #|workflow: dup-step
    #|initial: refine
    #|stages:
    #|  - id: refine
    #|    steps:
    #|      - id: review
    #|      - id: review
    #|
  assert_eq(
    problem(dup_step),
    Some(DuplicateStep(stage="refine", step="review")),
  )
  let bad_role =
    #|workflow: bad-role
    #|initial: refine
    #|stages:
    #|  - id: refine
    #|    roles: ["Product Owner"]
    #|
  assert_eq(problem(bad_role), Some(InvalidRole("Product Owner")))
  let dup_role =
    #|workflow: dup-role
    #|initial: refine
    #|stages:
    #|  - id: refine
    #|    roles: [architect, architect]
    #|
  assert_eq(
    problem(dup_role),
    Some(DuplicateRole(stage="refine", role="architect")),
  )
  let bad_model_key =
    #|workflow: bad-model
    #|initial: refine
    #|stages:
    #|  - id: refine
    #|    model:
    #|      provider-fallback: true
    #|
  assert_eq(refusal(bad_model_key), Some((6, UnknownKey("provider-fallback"))))
  let bad_model_shape =
    #|workflow: bad-model-shape
    #|initial: refine
    #|stages:
    #|  - id: refine
    #|    model: claude
    #|
  assert_eq(
    refusal(bad_model_shape),
    Some((5, WrongShape(key="model", expected="a mapping"))),
  )
}

///|
test "change pack parses roles, remove-roles, workflows, remove-workflows, steps, and model hook" {
  let yaml =
    #|workflow: team-lifecycle
    #|extends: product-lifecycle-v1
    #|model:
    #|  default: claude/claude-sonnet-4
    #|stages:
    #|  - id: deliver
    #|    roles: [security-reviewer]
    #|    remove-roles: [developer]
    #|    workflows: [standard-flow]
    #|    remove-workflows: [lid-v1]
    #|    steps:
    #|      - id: threat-model
    #|        label: Threat model
    #|        roles: [security-reviewer]
    #|
  guard pack(yaml) is Changes(cp) else { fail("expected change pack") }
  assert_eq(cp.base.to_string(), "product-lifecycle-v1")
  assert_true(cp.model_policy_yaml is Some(_))
  assert_eq(cp.stages.length(), 1)
  assert_eq(cp.stages[0].roles.map(r => r.pack_text()), ["security-reviewer"])
  assert_eq(cp.stages[0].remove_roles.map(r => r.pack_text()), ["developer"])
  assert_eq(cp.stages[0].nested_workflows.map(w => w.to_string()), [
    "standard-flow",
  ])
  assert_eq(cp.stages[0].remove_workflows.map(w => w.to_string()), ["lid-v1"])
  assert_eq(cp.stages[0].stage_steps.map(st => st.id.to_string()), [
    "threat-model",
  ])
}

///|
test "model hook serialization preserves YAML null, quoted empty string, and multiline scalars" {
  let yaml_null_empty =
    #|workflow: model-null-empty
    #|initial: work
    #|model:
    #|  default:
    #|stages:
    #|  - id: work
    #|
  guard pack(yaml_null_empty) is Defines(def_empty) &&
    def_empty.model_policy_yaml is Some(empty_text) else {
    fail("expected model_policy_yaml for empty plain scalar")
  }
  assert_eq(empty_text, "default: null")
  let parsed_empty = @yaml.Yaml::load_from_string(empty_text)
  assert_eq(parsed_empty, [@yaml.Yaml::Map({ "default": @yaml.Yaml::Null })])

  let yaml_null_explicit =
    #|workflow: model-null-explicit
    #|initial: work
    #|model:
    #|  default: null
    #|  exclude: ~
    #|stages:
    #|  - id: work
    #|
  guard pack(yaml_null_explicit) is Defines(def_null) &&
    def_null.model_policy_yaml is Some(null_text) else {
    fail("expected model_policy_yaml for explicit null")
  }
  let parsed_null = @yaml.Yaml::load_from_string(null_text)
  assert_eq(parsed_null, [
    @yaml.Yaml::Map({ "default": @yaml.Yaml::Null, "exclude": @yaml.Yaml::Null }),
  ])

  let yaml_quoted_empty =
    #|workflow: model-quoted-empty
    #|initial: work
    #|model:
    #|  default: ""
    #|stages:
    #|  - id: work
    #|
  guard pack(yaml_quoted_empty) is Defines(def_quoted) &&
    def_quoted.model_policy_yaml is Some(quoted_text) else {
    fail("expected model_policy_yaml for quoted empty string")
  }
  assert_eq(quoted_text, "default: \"\"")
  let parsed_quoted = @yaml.Yaml::load_from_string(quoted_text)
  assert_eq(parsed_quoted, [
    @yaml.Yaml::Map({ "default": @yaml.Yaml::String("") }),
  ])

  let yaml_multiline =
    #|workflow: model-multiline
    #|initial: work
    #|model:
    #|  rego: |
    #|    package model.policy
    #|    allow if {
    #|      input.provider == "anthropic"
    #|    }
    #|stages:
    #|  - id: work
    #|
  guard pack(yaml_multiline) is Defines(def_multi) &&
    def_multi.model_policy_yaml is Some(multi_text) else {
    fail("expected model_policy_yaml for multiline rego scalar")
  }
  let parsed_multi = @yaml.Yaml::load_from_string(multi_text)
  let expected_rego =
    #|package model.policy
    #|allow if {
    #|  input.provider == "anthropic"
    #|}
    #|
  assert_eq(parsed_multi, [
    @yaml.Yaml::Map({ "rego": @yaml.Yaml::String(expected_rego) }),
  ])

  let yaml_tagged =
    #|workflow: tagged-model-hook
    #|initial: work
    #|model:
    #|  default: !!str null
    #|  rego: !!null ""
    #|stages:
    #|  - id: work
    #|
  guard pack(yaml_tagged) is Defines(def_tagged) &&
    def_tagged.model_policy_yaml is Some(tagged_text) else {
    fail("expected model_policy_yaml for explicitly tagged scalars")
  }
  let parsed_tagged = @yaml.Yaml::load_from_string(tagged_text)
  assert_eq(parsed_tagged, [
    @yaml.Yaml::Map({
      "default": @yaml.Yaml::String("null"),
      "rego": @yaml.Yaml::Null,
    }),
  ])
}
