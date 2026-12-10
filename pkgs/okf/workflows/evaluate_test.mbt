///|
/// The number of artifacts and the detail of one entry of an evaluation.
fn status_of(
  evaluation : @workflows.ContractEvaluation,
  list : @workflows.ContractList,
  kind_text : String,
) -> @workflows.EntryStatus {
  guard evaluation is Evaluated(found) else {
    abort("the stage is not in the workflow")
  }
  match found.entries(list).iter().find_first(s => s.kind == kind(kind_text)) {
    Some(status) => status
    None => abort("the contract has no entry \{kind_text}")
  }
}

///|
test "a fact of a file has its values" {
  let made = @workflows.ArtifactFact(
    artifact=iri(
      "https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md",
    ),
    kind=kind("proposal"),
    work_item=iri(add_status),
    origin=BuiltIn,
    observed=instant("2026-02-01T00:00:00Z"),
  )
  assert_eq(made.kind, kind("proposal"))
  assert_eq(made.work_item, iri(add_status))
  assert_eq(made.origin, BuiltIn)
  assert_eq(made.producer, None)
  assert_eq(made.valid_until, None)
  assert_eq(made.is_valid_at(instant("2030-01-01T00:00:00Z")), true)
}

///|
test "a fact does not stop being valid before its observation" {
  let observed = instant("2026-03-02T00:00:00Z")
  let valid_until = instant("2026-03-01T00:00:00Z")
  let refused : @workflows.ArtifactFactError? = try
    @workflows.ArtifactFact(
      artifact=iri("https://mission-control.local/files/workspace/a.md"),
      kind=kind("proposal"),
      work_item=iri(add_status),
      origin=BuiltIn,
      observed~,
      valid_until~,
    )
  catch {
    error => Some(error)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(EndsBeforeObservation(observed~, valid_until~)))
}

///|
test "a contract gives present and missing kinds" {
  let workflow = effective_of(team_delivery)
  let evaluation = evaluate(workflow, "propose", [fact("proposal")], tracked=[
    "proposal", "design", "task-list",
  ])
  assert_eq(statuses(evaluation, Requires), ["proposal=present"])
  assert_eq(statuses(evaluation, Produces), [
    "design=missing", "task-list=missing",
  ])
  assert_eq(status_of(evaluation, Requires, "proposal").artifacts.length(), 1)
  assert_eq(status_of(evaluation, Requires, "proposal").detail, None)
  assert_eq(status_of(evaluation, Produces, "design").artifacts.length(), 0)
  assert_eq(status_of(evaluation, Produces, "design").detail, None)
  // The entry of `task-list` has a producer, so its detail names it.
  assert_eq(
    status_of(evaluation, Produces, "task-list").detail,
    Some(ProducerExpected(producer("team:delivery"))),
  )
}

///|
test "a fact that is not valid at the time gives the status stale" {
  let workflow = effective_of(team_delivery)
  let facts = [fact("proposal", until="2026-03-01T00:00:00Z")]
  let later = evaluate(workflow, "propose", facts, at="2026-03-02T00:00:00Z")
  assert_eq(statuses(later, Requires), ["proposal=stale"])
  assert_eq(status_of(later, Requires, "proposal").artifacts.length(), 1)
  let at_end = evaluate(workflow, "propose", facts, at="2026-03-01T00:00:00Z")
  assert_eq(statuses(at_end, Requires), ["proposal=stale"])
  let before = evaluate(workflow, "propose", facts, at="2026-02-28T23:59:59Z")
  assert_eq(statuses(before, Requires), ["proposal=present"])
}

///|
test "one valid fact is sufficient for the status present" {
  let workflow = effective_of(team_delivery)
  let evaluation = evaluate(workflow, "propose", [
    fact("proposal", until="2026-03-01T00:00:00Z", number=1),
    fact("proposal", number=2),
  ])
  assert_eq(statuses(evaluation, Requires), ["proposal=present"])
  assert_eq(status_of(evaluation, Requires, "proposal").artifacts.length(), 2)
}

///|
test "a kind that no source states is not tracked" {
  let workflow = @workflows.merge()
  let evaluation = evaluate(workflow, "implement", [], tracked=["task-list"])
  assert_eq(statuses(evaluation, Produces), [
    "code=not-tracked", "test=not-tracked",
  ])
  assert_eq(statuses(evaluation, Requires), [
    "requirements-specification=not-tracked", "task-list=missing",
  ])
}

///|
test "a fact of a different work item does not count" {
  let workflow = effective_of(team_delivery)
  let evaluation = evaluate(
    workflow,
    "propose",
    [fact("proposal", item="urn:mc:intent:add-export-5e6f7a8b")],
    tracked=["proposal"],
  )
  assert_eq(statuses(evaluation, Requires), ["proposal=missing"])
  assert_eq(status_of(evaluation, Requires, "proposal").artifacts.length(), 0)
}

///|
test "a kind with a different IRI does not count" {
  let text =
    #|workflow: gate
    #|initial: sign
    #|stages:
    #|  - id: sign
    #|    requires:
    #|      - kind: approval
    #|
  let evaluation = evaluate(
    effective_of(text),
    "sign",
    [fact("owner-approval")],
    tracked=["approval", "owner-approval"],
  )
  assert_eq(statuses(evaluation, Requires), ["approval=missing"])
}

///|
test "an entry with a producer counts only the facts of that producer" {
  let workflow = merged(select="regulated-bpmn-v1")
  let expected : @workflows.StatusDetail? = Some(
    ProducerExpected(producer("team:security")),
  )
  let right = evaluate(workflow, "security", [
    fact("security-sign-off", by="team:security"),
  ])
  let other = evaluate(workflow, "security", [
    fact("security-sign-off", by="human:alex"),
  ])
  let none = evaluate(workflow, "security", [fact("security-sign-off")])
  let no_fact = evaluate(workflow, "security", [])
  let tracked = evaluate(workflow, "security", [], tracked=["security-sign-off"])
  let entry_of = (evaluation : @workflows.ContractEvaluation) => {
    let found = status_of(evaluation, Produces, "security-sign-off")
    (found.status, found.artifacts.length(), found.detail)
  }
  @expect.expect_all(s => {
    s
    .expect(entry_of(right), label="expected producer")
    .to_equal((Present, 1, None))
    s
    .expect(entry_of(other), label="different producer")
    .to_equal((Missing, 0, expected))
    s
    .expect(entry_of(none), label="no producer")
    .to_equal((Missing, 0, expected))
    s.expect(entry_of(no_fact), label="no fact").to_equal((NotTracked, 0, None))
    s
    .expect(entry_of(tracked), label="tracked and no fact")
    .to_equal((Missing, 0, expected))
  })
}

///|
test "a producer with a different version does not count" {
  let text =
    #|workflow: gate
    #|initial: review
    #|stages:
    #|  - id: review
    #|    produces:
    #|      - kind: review-verdict
    #|        by: review-agent/2
    #|
  let evaluation = evaluate(effective_of(text), "review", [
    fact("review-verdict", by="review-agent/1"),
  ])
  let found = status_of(evaluation, Produces, "review-verdict")
  assert_eq(found.status, Missing)
  assert_eq(found.detail, Some(ProducerExpected(producer("review-agent/2"))))
  assert_eq(found.producer, Some(producer("review-agent/2")))
}

///|
test "a stale fact of the expected producer gives the status stale" {
  let workflow = merged(select="regulated-bpmn-v1")
  let evaluation = evaluate(workflow, "security", [
    fact("security-sign-off", by="team:security", until="2026-03-01T00:00:00Z"),
    fact("security-sign-off", by="human:alex", number=2),
  ])
  let found = status_of(evaluation, Produces, "security-sign-off")
  assert_eq(found.status, Stale)
  assert_eq(found.artifacts.length(), 1)
  assert_eq(found.detail, None)
}

///|
test "a stage that the workflow does not have, or that is off, has no status" {
  assert_eq(
    evaluate(merged(select="lid-v1"), "implement", []),
    StageNotInWorkflow,
  )
  assert_eq(evaluate(@workflows.merge(), "security", []), StageNotInWorkflow)
}

///|
test "a test of a pack passes or reports the difference" {
  let passes = team_delivery +
    "tests:\n  - name: ready\n    stage: propose\n    facts:\n      - kind: proposal\n    expect:\n      requires:\n        proposal: present\n      produces:\n        task-list: missing\n"
  guard pack(passes) is Defines(definition) else { fail("a definition") }
  assert_eq(definition.tests.length(), 1)
  assert_eq(definition.run_tests(), [])
  let fails = team_delivery +
    "tests:\n  - name: ready\n    stage: propose\n    facts:\n      - kind: proposal\n    expect:\n      produces:\n        task-list: present\n        code: missing\n"
  guard pack(fails) is Defines(definition) else { fail("a definition") }
  let failures = definition.run_tests()
  assert_eq(failures, [
    StatusDiffers(
      test_name="ready",
      list=Produces,
      kind=kind("task-list"),
      expected=Present,
      actual=Missing,
    ),
    KindNotInContract(test_name="ready", list=Produces, kind=kind("code")),
  ])
  assert_true(failures[0].message().contains("`ready`"))
  assert_true(failures[0].message().contains("task-list"))
  assert_true(failures[0].message().contains("present"))
  assert_true(failures[0].message().contains("missing"))
}

///|
test "a test fact with a producer counts for an entry with that producer" {
  let text =
    #|workflow: gate
    #|initial: security
    #|stages:
    #|  - id: security
    #|    produces:
    #|      - kind: security-sign-off
    #|        by: team:security
    #|tests:
    #|  - name: signed
    #|    stage: security
    #|    facts:
    #|      - kind: security-sign-off
    #|        by: team:security
    #|    expect:
    #|      produces:
    #|        security-sign-off: present
    #|  - name: signed by a different party
    #|    stage: security
    #|    facts:
    #|      - kind: security-sign-off
    #|        by: human:alex
    #|    expect:
    #|      produces:
    #|        security-sign-off: missing
    #|  - name: old
    #|    stage: security
    #|    facts:
    #|      - kind: security-sign-off
    #|        by: team:security
    #|        stale: true
    #|    expect:
    #|      produces:
    #|        security-sign-off: stale
    #|  - name: no source
    #|    stage: security
    #|    not-tracked: [security-sign-off]
    #|    expect:
    #|      produces:
    #|        security-sign-off: not-tracked
    #|
  guard pack(text) is Defines(definition) else { fail("a definition") }
  assert_eq(definition.tests.length(), 4)
  assert_eq(definition.run_tests().map(f => f.message()), [])
}

///|
test "the tests of a change pack run in its effective workflow" {
  let text = change(
    "team-strict", "team-delivery", "stages:\n  - id: propose\n    requires:\n      - kind: owner-approval\ntests:\n  - name: approval\n    stage: propose\n    expect:\n      requires:\n        owner-approval: missing\n  - name: no stage\n    stage: audit\n",
  )
  let team = sourced("team.yaml", text)
  let workflow = merged(select="team-strict", packs=[
    sourced("flow.yaml", team_delivery),
    team,
  ])
  assert_eq(@workflows.run_tests(workflow, team.pack.tests()), [
    TestStageNotInWorkflow(test_name="no stage", stage=stage("audit")),
  ])
}
