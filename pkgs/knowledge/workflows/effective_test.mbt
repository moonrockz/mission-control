///|
/// A definition with these stages and transitions. A stage with the suffix
/// `!` is off. The first stage is the initial stage.
fn flow(stages : Array[String], arrows : Array[(String, String)]) -> String {
  let out = StringBuilder()
  out.write_string("workflow: flow\n")
  out.write_string("initial: \{stages[0].replace(old="!", new="")}\n")
  out.write_string("stages:\n")
  for text in stages {
    out.write_string("  - id: \{text.replace(old="!", new="")}\n")
    if text.has_suffix("!") {
      out.write_string("    enabled: false\n")
    }
  }
  if !arrows.is_empty() {
    out.write_string("transitions:\n")
    for arrow in arrows {
      out.write_string("  - { from: \{arrow.0}, to: \{arrow.1} }\n")
    }
  }
  out.to_string()
}

///|
fn next(workflow : @workflows.EffectiveWorkflow, from : String) -> String? {
  workflow.next_stage(stage(from)).map(s => s.to_string())
}

///|
test "a stage that is off is bypassed" {
  let off = effective_of(
    flow(["propose", "security!", "implement"], [
      ("propose", "security"),
      ("security", "implement"),
    ]),
  )
  assert_eq(transitions(off), ["propose>implement"])
  assert_eq(off.stage(stage("security")).map(s => s.enabled), Some(false))
  assert_eq(off.enabled_stages().map(s => s.id.to_string()), [
    "propose", "implement",
  ])
  let on = effective_of(
    flow(["propose", "security", "implement"], [
      ("propose", "security"),
      ("security", "implement"),
    ]),
  )
  assert_eq(transitions(on), ["propose>security", "security>implement"])
}

///|
test "two stages in sequence that are off give one transition" {
  let workflow = effective_of(
    flow(["a", "b!", "c!", "d"], [("a", "b"), ("b", "c"), ("c", "d")]),
  )
  assert_eq(transitions(workflow), ["a>d"])
}

///|
test "a bypass gives no transition with two equal ends" {
  let workflow = effective_of(
    flow(["review", "rework!", "done"], [
      ("review", "rework"),
      ("rework", "review"),
      ("review", "done"),
    ]),
  )
  assert_eq(transitions(workflow), ["review>done"])
}

///|
test "a bypass gives each transition one time" {
  let workflow = effective_of(
    flow(["a", "b!", "c"], [("a", "b"), ("a", "c"), ("b", "c")]),
  )
  assert_eq(transitions(workflow), ["a>c"])
}

///|
test "the bypass transitions of one stage are in the order of the stages of their ends" {
  let workflow = effective_of(
    flow(["a", "gate!", "b", "c"], [("a", "gate"), ("gate", "c"), ("gate", "b")]),
  )
  assert_eq(transitions(workflow), ["a>b", "a>c"])
  assert_eq(next(workflow, "a"), Some("b"))
}

///|
test "a bypass transition has the place of the transition into the stage that is off" {
  let workflow = effective_of(
    flow(["propose", "review", "security!", "implement"], [
      ("propose", "review"),
      ("review", "security"),
      ("review", "propose"),
      ("security", "implement"),
    ]),
  )
  assert_eq(transitions(workflow), [
    "propose>review", "review>implement", "review>propose",
  ])
  assert_eq(next(workflow, "review"), Some("implement"))
}

///|
test "the transitions are in the order of the stages of their starts" {
  let workflow = effective_of(
    flow(["a", "b", "c"], [("b", "c"), ("a", "c"), ("a", "b")]),
  )
  assert_eq(transitions(workflow), ["a>c", "a>b", "b>c"])
}

///|
test "a cycle of stages that are off ends" {
  let workflow = effective_of(
    flow(["a", "b!", "c!", "d"], [
      ("a", "b"),
      ("b", "c"),
      ("c", "b"),
      ("c", "d"),
      ("d", "a"),
    ]),
  )
  assert_eq(transitions(workflow), ["a>d", "d>a"])
}

///|
test "the next stage is the end of the first transition" {
  let workflow = effective_of(
    flow(["propose", "review", "implement"], [
      ("propose", "review"),
      ("review", "implement"),
      ("review", "propose"),
    ]),
  )
  assert_eq(next(workflow, "review"), Some("implement"))
  assert_eq(next(workflow, "implement"), None)
  let preset = @workflows.merge()
  assert_eq(next(preset, "release"), None)
  assert_eq(next(preset, "security"), None)
}

///|
test "the presets of the earlier releases have the same stages and next stages" {
  let stages = [
    "explore", "propose", "security", "implement", "verify", "archived",
  ]
  for preset in ["openspec-sdlc-v1", "regulated-bpmn-v1", "lightweight-rfc-v1"] {
    let workflow = merged(select=preset)
    let with_security = preset == "regulated-bpmn-v1"
    @expect.expect_all(s => {
      s.expect(codes(workflow), label="\{preset} problems").to_equal([])
      s
      .expect(
        workflow.stages.iter().map(st => st.id.to_string()).collect(),
        label="\{preset} stages",
      )
      .to_equal(stages)
      s
      .expect(workflow.score_floor.value.to_int(), label="\{preset} floor")
      .to_equal(85)
      s
      .expect(workflow.score_floor.overridable, label="\{preset} floor mark")
      .to_equal(true)
      guard workflow.stage(stage("security")) is Some(security) else {
        abort("the stage security")
      }
      s
      .expect(security.enabled, label="\{preset} security")
      .to_equal(with_security)
      s
      .expect(security.overridable, label="\{preset} security mark")
      .to_equal(true)
      s
      .expect(next(workflow, "explore"), label="\{preset} explore")
      .to_equal(Some("propose"))
      s
      .expect(next(workflow, "propose"), label="\{preset} propose")
      .to_equal(Some(if with_security { "security" } else { "implement" }))
      s
      .expect(next(workflow, "security"), label="\{preset} security next")
      .to_equal(if with_security { Some("implement") } else { None })
      s
      .expect(next(workflow, "implement"), label="\{preset} implement")
      .to_equal(Some("verify"))
      s
      .expect(next(workflow, "verify"), label="\{preset} verify")
      .to_equal(Some("archived"))
      s
      .expect(next(workflow, "archived"), label="\{preset} archived")
      .to_equal(None)
    })
  }
}

///|
test "the stage propose of openspec-sdlc-v1 has its contract" {
  let workflow = @workflows.merge()
  guard workflow.stage(stage("propose")) is Some(propose) else {
    fail("the stage propose")
  }
  assert_eq(propose.label, "Propose")
  assert_eq(kinds(propose.requires), ["proposal"])
  assert_eq(kinds(propose.produces), [
    "design", "requirements-specification", "task-list",
  ])
}

///|
/// The local names of the concepts of the scheme of artifact kinds in the
/// project data dictionary (`.mission-control/dictionary/artifact-kinds.ttl`).
let dictionary_kinds : Array[String] = [
  "requirements-specification", "proposal", "design", "task-list", "wave-plan", "code",
  "test", "documentation", "pull-request", "check-result", "review-verdict", "approval",
  "owner-approval", "security-sign-off", "issue", "release",
]

///|
test "each built-in pack parses, merges with no problem and passes its tests" {
  let names = [
    "openspec-sdlc-v1", "regulated-bpmn-v1", "lightweight-rfc-v1", "lid-v1", "product-lifecycle-v1",
    "improvement-v1",
  ]
  assert_eq(@workflows.builtin_pack_texts().length(), 6)
  assert_eq(
    @workflows.builtin_definitions()
    .iter()
    .map(d => d.name.to_string())
    .collect(),
    names,
  )
  for text in @workflows.builtin_pack_texts() {
    guard pack(text) is Defines(definition) else { fail("a definition") }
    assert_eq(@workflows.builtin_definition(definition.name), Some(definition))
    assert_true(definition.tests.length() >= 1)
    assert_eq(definition.run_tests().map(f => f.message()), [])
    let workflow = merged(select=definition.name.to_string())
    assert_eq(codes(workflow), [])
    assert_eq(workflow, definition.effective())
    for st in definition.stages {
      for e in [..st.requires.iter().collect(), ..st.produces.iter().collect()] {
        assert_true(
          e.kind.to_string().has_prefix(@workflows.artifact_kind_namespace),
        )
        assert_true(dictionary_kinds.contains(e.kind.pack_text()))
      }
    }
  }
}

///|
test "lid-v1 has the phases of Linked-Intent Development, each with a review stop" {
  let workflow = merged(select="lid-v1")
  let ids = workflow.stages.iter().map(st => st.id.to_string()).collect()
  assert_eq(workflow.title, "Linked-Intent Development v1")
  assert_eq(ids, [
    "high-level-design", "low-level-design", "ears-specs", "edge-audit", "tests-first",
    "code", "done",
  ])
  assert_eq(transitions(workflow), [
    "high-level-design>low-level-design", "low-level-design>ears-specs", "ears-specs>edge-audit",
    "edge-audit>tests-first", "tests-first>code", "code>done",
  ])
  let used : Array[String] = []
  for st in workflow.stages {
    for e in [..st.requires.iter().collect(), ..st.produces.iter().collect()] {
      if !used.contains(e.kind.pack_text()) {
        used.push(e.kind.pack_text())
      }
    }
    if st.id != stage("done") {
      assert_true(kinds(st.produces).contains("review-verdict"))
    }
  }
  assert_eq(used.length(), 5)
  for
    text in [
      "code", "design", "requirements-specification", "review-verdict", "test",
    ] {
    assert_true(used.contains(text))
  }
  let contract = (id : String) => {
    guard workflow.stage(stage(id)) is Some(found) else {
      abort("the stage \{id}")
    }
    (kinds(found.requires), kinds(found.produces))
  }
  @expect.expect_all(s => {
    s
    .expect(contract("high-level-design"), label="HLD")
    .to_equal(([], ["design", "review-verdict"]))
    s
    .expect(contract("low-level-design"), label="LLD")
    .to_equal((["design"], ["design", "review-verdict"]))
    s
    .expect(contract("ears-specs"), label="EARS")
    .to_equal((["design"], ["requirements-specification", "review-verdict"]))
    s
    .expect(contract("edge-audit"), label="edge audit")
    .to_equal((["requirements-specification"], ["review-verdict"]))
    s.expect(contract("done"), label="done").to_equal(([], []))
    s
    .expect(next(workflow, "code"), label="next of code")
    .to_equal(Some("done"))
  })
}

///|
test "the register of a preset has the stages that are on and their transitions" {
  let workflow = @workflows.merge()
  let register = workflow.register(
    @okf.ConceptType("Change"),
    @okf.FieldKey("stage"),
  )
  assert_eq(register.name().to_string(), "openspec-sdlc-v1")
  assert_eq(register.states().map(s => s.to_string()), [
    "explore", "propose", "implement", "verify", "archived",
  ])
  let allows = (from : String, to : String) => {
    register
    .transitions()
    .iter()
    .any(t => {
      t.to().to_string() == to &&
      t.from().iter().any(s => s.to_string() == from)
    })
  }
  assert_eq(allows("propose", "implement"), true)
  assert_eq(allows("explore", "verify"), false)
  assert_eq(allows("propose", "security"), false)
  for t in register.transitions() {
    assert_eq(t.obligations().length(), 0)
  }
  let profile = workflow.profile(
    @okf.ConceptType("Change"),
    @okf.FieldKey("stage"),
  )
  assert_eq(@knowledge.Profile::name(profile), "openspec-sdlc-v1")
  assert_eq(@knowledge.Profile::registers(profile).length(), 1)
}
