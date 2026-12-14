///|
let trigger_law_pack : String =
  #|workflow: demo
  #|initial: work
  #|stages: [{id: work, steps: [{id: review}]}]
  #|

///|
fn trigger_law_workflow(source : String) -> @workflows.EffectiveWorkflow raise {
  guard @workflows.WorkflowPack::parse(source) is Defines(d) else {
    fail("expected definition")
  }
  d.effective()
}

///|
test "law: trigger mappings, defaults and equivalent units preserve revisions while filter edits change them" {
  @expect.for_all(
    (case : WorkflowCase) => {
      let n = case.pick(0, 500) + 1
      let id = "r\{case.pick(1,10000)}"
      let filters = "event: filesystem.changed, root: reports, patterns: ['\{id}/*.md']"
      let a = "id: \{id}\non: {\{filters}}\naction: {kind: run_check, check: lint}\npolicy: notify\ncooldown: \{n}m"
      let b = "policy: notify # owner\ncooldown: \{60*n}s\naction: {check: lint, kind: run_check}\non: {patterns: ['\{id}/*.md'], root: reports, event: filesystem.changed}\nid: \{id}\nenabled: true\noverridable: false\nconditions: []"
      let x = @workflows.Trigger::parse(a)
      let y = @workflows.Trigger::parse(b)
      let z = @workflows.Trigger::parse(a.replace(old="*.md", new="*.txt"))
      let left = @workflows.Trigger::parse(
        a + "\nconditions: [{stage: \{id}}, {health: Idle}]",
      )
      let right = @workflows.Trigger::parse(
        a + "\nconditions: [{health: Idle}, {stage: \{id}}, {stage: \{id}}]",
      )
      @expect.expect(left.revision()).to_equal(right.revision())
      let pinned = @workflows.Trigger::parse(x.canonical())
      @expect.expect_all(s => {
        s.expect(x.canonical(), label="mapping order").to_equal(y.canonical())
        s.expect(x.revision(), label="equivalent units").to_equal(y.revision())
        s
        .expect(x.revision() == z.revision(), label="pattern edit")
        .to_equal(false)
        s.expect(pinned, label="pin").to_equal(x)
      })
    },
    seed=11801,
    count=60,
    max_size=16,
    max_shrinks=40,
  )
}

///|
test "law: trigger edits preserve the legacy stage and step digest" {
  let legacy = trigger_law_workflow(trigger_law_pack)
  let golden = "sha256:51dec5e4b8564dda3ba5b9e13a923ef48d96d439e3c1fae7c892af69bac4bdd0"
  @expect.expect(@runs.workflow_digest(legacy).to_string()).to_equal(golden)
  @expect.for_all(
    (case : WorkflowCase) => {
      let rule = "triggers:\n  - id: r\{case.pick(0,9999)}\n    on: {event: run.started}\n    action: {kind: run_check, check: check-\{case.pick(1,500)}}\n    policy: approval_required"
      let current = trigger_law_workflow(trigger_law_pack + rule)
      let edited = trigger_law_workflow(
        trigger_law_pack.replace(old="review", new="verify-\{case.pick(2,500)}") +
        rule,
      )
      @expect.expect_all(s => {
        s
        .expect(
          @runs.workflow_digest(current).to_string(),
          label="trigger only",
        )
        .to_equal(golden)
        s
        .expect(
          @runs.workflow_digest(edited).to_string() == golden,
          label="step edit",
        )
        .to_equal(false)
        s
        .expect(edited.triggers[0].revision, label="independent revision")
        .to_equal(current.triggers[0].revision)
      })
    },
    seed=11802,
    count=40,
    max_size=16,
    max_shrinks=40,
  )
}

///|
test "law: workspace policy and cooldown only tighten, and refusals are atomic" {
  @expect.for_all(
    (case : WorkflowCase) => {
      let policies = ["automatic", "notify", "approval_required", "prohibited"]
      let before = case.pick(0, 4)
      let after = case.pick(1, 4)
      let t = 1 + case.pick(2, 50)
      let u = 1 + case.pick(3, 50)
      let base = @workflows.WorkflowPack::parse(
        trigger_law_pack +
        "triggers:\n  - id: check\n    on: {event: run.started}\n    action: {kind: run_check, check: test}\n    policy: \{policies[before]}\n    cooldown: \{t}s",
      )
      let change = @workflows.WorkflowPack::parse(
        "workflow: local\nextends: demo\ntriggers:\n  - id: check\n    policy: \{policies[after]}\n    cooldown: \{u}s\n    conditions: [{stage: work}]",
      )
      let result = @workflows.merge(
        workspace=@workflows.WorkspaceLayer(preset=wf_name("local"), packs=[
          @workflows.SourcedPack(base, wf_path("base.yaml")),
          @workflows.SourcedPack(change, wf_path("local.yaml")),
        ]),
      )
      guard result.triggers is [effective] && effective.steps is [first, last] else {
        fail("expected both decisions")
      }
      let accepted = after >= before && u >= t
      @expect.expect_all(s => {
        s
        .expect(last.result is Ok(_), label="monotone change")
        .to_equal(accepted)
        s
        .expect(effective.rule.conditions.length(), label="atomic")
        .to_equal(if accepted { 1 } else { 0 })
        s
        .expect(result.problems.length(), label="refusal")
        .to_equal(if accepted { 0 } else { 1 })
        s
        .expect(
          first.result == Ok(effective.revision),
          label="preserved on refusal",
        )
        .to_equal(!accepted)
      })
    },
    seed=11803,
    count=100,
    max_size=20,
    max_shrinks=50,
  )
}
