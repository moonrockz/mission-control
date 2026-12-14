///|
test "a shared child has a distinct trigger identity per project and parent stage" {
  let parent =
    #|workflow: parent
    #|initial: one
    #|stages:
    #|  - {id: one, workflows: [child]}
    #|  - {id: two, workflows: [child]}
    #|transitions: [{from: one, to: two}]
  let child =
    #|workflow: child
    #|initial: review
    #|stages: [{id: review}]
    #|triggers:
    #|  - id: verify
    #|    on: {event: run.started}
    #|    action: {kind: run_check, check: lint}
    #|    policy: automatic
  let root = merged(select="parent", packs=[
    sourced("parent.yaml", parent),
    sourced("child.yaml", child),
  ])
  guard root.child(name("child")) is Some(wf) else { fail("missing child") }
  let project = @rdf.Iri("urn:project/a")
  let first = wf.qualified_triggers(project, parents=[(root.name, stage("one"))])[0]
  let second = wf.qualified_triggers(project, parents=[
      (root.name, stage("two")),
    ])[0]
  let other = wf.qualified_triggers(@rdf.Iri("urn:project/b"), parents=[
      (root.name, stage("one")),
    ])[0]
  @expect.expect_all(s => {
    s.expect(root.qualified_triggers(project).length()).to_equal(0)
    s.expect(first.identity == second.identity).to_equal(false)
    s.expect(first.identity == other.identity).to_equal(false)
    s.expect(first.effective.revision).to_equal(second.effective.revision)
    s
    .expect(first.identity.to_string())
    .to_equal("13:urn:project/a/parent/one/child/verify")
  })
}

///|
test "a workspace cannot bypass an earlier restriction by supplying a full rule" {
  let base =
    #|workflow: base
    #|initial: work
    #|stages: [{id: work}]
    #|triggers:
    #|  - id: review
    #|    on: {event: run.started}
    #|    action: {kind: run_check, check: lint}
    #|    conditions: [{stage: work}]
    #|    policy: approval_required
    #|    cooldown: 1m
    #|    overridable: true
  let full = "id: review, on: {event: run.started}, action: {kind: run_check, check: lint}, conditions: [{stage: work}], policy: approval_required, cooldown: 1m, overridable: true"
  let rows : Array[(String, @workflows.TriggerRefusal)] = [
    (full.replace(old="lint", new="other"), ChangesTarget),
    (full.replace(old="true", new="false"), ChangesPermit),
    (full.replace(old="[{stage: work}]", new="[]"), RemovesCondition),
    ("id: review, policy: automatic", ExpandsPolicy),
    ("id: review, cooldown: 59s", ShortensCooldown),
  ]
  let original = effective_of(base).triggers[0]
  for (body, reason) in rows {
    let update = change("team", "base", "triggers: [{\{body}}]")
    let wf = merged(select="team", packs=[
      sourced("base.yaml", base),
      sourced("team.yaml", update),
    ])
    guard wf.triggers is [current] && current.steps is [_, last] else {
      fail("missing trace")
    }
    @expect.expect_all(s => {
      s.expect(current.rule).to_equal(original.rule)
      s.expect(last.result).to_equal(Err(reason))
      s.expect(wf.problems.length()).to_equal(1)
      s.expect(wf.problems[0].sources).to_equal([last.source, current.source])
    })
  }
  let disable = change(
    "team", "base", "triggers: [{id: review, enabled: false}]",
  )
  let enable = change("again", "team", "triggers: [{\{full}}]")
  let wf = merged(select="again", packs=[
    sourced("base.yaml", base),
    sourced("team.yaml", disable),
    sourced("again.yaml", enable),
  ])
  @expect.expect(wf.triggers[0].steps[2].result).to_equal(Err(EnablesRule))
  @expect.expect(wf.triggers[0].rule.enabled).to_equal(false)
}

///|
fn complete_rule(
  source : String,
  action~ : String = "kind: run_check, check: lint",
) -> String {
  "id: review\non: { \{source} }\naction: { \{action} }\npolicy: automatic"
}

///|
test "every source, action and condition round trips through the pinned representation" {
  let actions = [
    "kind: run_check, check: build", "kind: enlist_agent, role: delivery-manager",
    "kind: create_action_item, template: 'Review: \"report\"'", "kind: open_issue, repository: tools, template: 'Test #1'",
  ]
  for
    i, source in [
      "event: run.started", "event: run.stage_entered, stage: work", "event: run.step_recorded, step: verify",
      "event: run.blocked", "event: run.completed", "event: run.cancelled", "event: run.health_changed, to: OffPlan",
      "event: run.budget_exceeded, budget: commits", "event: pr.checks_changed, result: failed",
      "event: filesystem.changed, root: reports, patterns: ['docs/**/a*'], exclude: ['docs/old/*'], changes: [modified, added], debounce: 50ms",
      "event: time.elapsed, duration: 24h, condition: {health: Stuck}", "event: time.schedule, time: '23:59', weekdays: [friday, monday], zone: America/Chicago",
      "event: run.stage_entered", "event: run.step_recorded", "event: run.budget_exceeded",
      "event: pr.checks_changed", "event: filesystem.changed, root: worktree, patterns: ['**']",
      "event: time.schedule, time: '00:00', weekdays: [sunday], zone: UTC",
    ] {
    let rule = @workflows.Trigger::parse(
      complete_rule(source, action=actions[i % 4]) +
      "\nconditions: [{stage: work}, {step: verify}, {health: Idle}, {check-result: passed}, {artifact: {kind: design, status: stale}}]\ncooldown: 2d",
    )
    let copy = @workflows.Trigger::parse(rule.canonical())
    @expect.expect_all(s => {
      s.expect(copy, label=source).to_equal(rule)
      s.expect(copy.revision(), label="revision").to_equal(rule.revision())
      s.expect(copy.conditions.length(), label="conditions").to_equal(5)
      s
      .expect(copy.cooldown.map(d => d.millis()), label="cooldown")
      .to_equal(Some(172800000L))
    })
  }
}

///|
test "bad fields name the offending line and yield no partial definition" {
  let good = complete_rule("event: run.started")
  let head = "workflow: demo\ninitial: work\nstages: [{id: work}]\ntriggers:\n  - "
  let prefix = "event: filesystem.changed, root: reports, patterns: ['**']"
  let schedule = "event: time.schedule, weekdays: [monday], zone: UTC, time: "
  let rows : Array[(String, Int32, String)] = [
    (good.replace(old="review", new="A"), 5, "id"),
    (good.replace(old="review", new="a".repeat(65)), 5, "id"),
    (good + "\nid: repeat", 9, "id"),
    (good + "\ncooldown: -1s", 9, "cooldown"),
    (good + "\ncooldown: 0ms", 9, "cooldown"),
    (good + "\ncooldown: 1.5h", 9, "cooldown"),
    (good + "\ncooldown: 9223372036854775808ms", 9, "cooldown"),
    (good + "\ncooldown: 106751991168d", 9, "cooldown"),
    (good + "\nconditions: [{unrecognized: yes}]", 9, "unrecognized"),
    (good + "\nconditions: [{stage: review, step: start}]", 9, "condition"),
    (
      good + "\nconditions: [{artifact: {kind: design, status: unknown}}]",
      9,
      "unknown",
    ),
    (good.replace(old="automatic", new="maybe"), 8, "policy"),
    (complete_rule(prefix + ", debounce: 1s") + "\ndebounce: 1s", 9, "debounce"),
    (complete_rule(prefix + ", debounce: 0s"), 6, "debounce"),
    (complete_rule(prefix + ", changes: []"), 6, "changes"),
    (complete_rule(prefix + ", changes: [added, added]"), 6, "changes"),
    (
      complete_rule("event: filesystem.changed, root: reports, patterns: []"),
      6,
      "patterns",
    ),
    (
      complete_rule(
        "event: filesystem.changed, root: reports, patterns: ['../x']",
      ),
      6,
      "patterns",
    ),
    (
      complete_rule(
        "event: filesystem.changed, root: reports, patterns: ['/x']",
      ),
      6,
      "patterns",
    ),
    (
      complete_rule(
        "event: filesystem.changed, root: reports, patterns: ['C:/x']",
      ),
      6,
      "patterns",
    ),
    (complete_rule("event: run.started, debounce: 5s"), 6, "debounce"),
    (complete_rule("event: run.started, event: run.completed"), 6, "event"),
    (complete_rule("event: run.future"), 6, "event"),
    (complete_rule("event: run.health_changed, to: late"), 6, "to"),
    (complete_rule("event: time.elapsed, duration: 3h"), 6, "condition"),
    (complete_rule(schedule + "'24:00'"), 6, "time"),
    (complete_rule(schedule + "'12:60'"), 6, "time"),
    (
      complete_rule(
        "event: time.schedule, time: '12:00', weekdays: [], zone: UTC",
      ),
      6,
      "weekdays",
    ),
    (
      complete_rule(
        "event: time.schedule, time: '12:00', weekdays: [monday], zone: '../UTC'",
      ),
      6,
      "zone",
    ),
    (complete_rule("event: run.started", action="kind: execute"), 7, "kind"),
    (
      complete_rule(
        "event: run.started",
        action="kind: run_check, check: 'echo hello'",
      ),
      7,
      "check",
    ),
    (
      complete_rule(
        "event: run.started",
        action="kind: run_check, command: lint",
      ),
      7,
      "command",
    ),
    (
      complete_rule("event: run.started", action="kind: enlist_agent, role: ''"),
      7,
      "role",
    ),
    (
      complete_rule(
        "event: run.started",
        action="kind: create_action_item, template: null",
      ),
      7,
      "template",
    ),
    (
      complete_rule(
        "event: run.started",
        action="kind: open_issue, repository: ' ', template: text",
      ),
      7,
      "repository",
    ),
    (
      complete_rule(
        "event: run.started",
        action="kind: open_issue, repository: tools",
      ),
      7,
      "template",
    ),
  ]
  for row in rows {
    let input = head + row.0.replace_all(old="\n", new="\n    ")
    guard refusal(input) is Some((line, problem)) else {
      fail("accepted \{input}")
    }
    @expect.expect_all(s => {
      s.expect(line, label=input).to_equal(row.1)
      s
      .expect(problem.message().contains(row.2), label=problem.message())
      .to_equal(true)
    })
  }
  let item = good.replace_all(old="\n", new="\n    ")
  guard refusal(head + item + "\n  - " + item)
    is Some((9, DuplicateTrigger("review"))) else {
    fail("expected duplicate trigger at line 9")
  }
}

///|
test "trigger IDs and positive durations include their endpoints" {
  for
    (id, duration, ms) in [
      ("a", "1ms", 1L),
      ("a".repeat(64), "9223372036854775807ms", 9223372036854775807L),
    ] {
    let rule = @workflows.Trigger::parse(
      complete_rule("event: run.started").replace(old="review", new=id) +
      "\ncooldown: " +
      duration,
    )
    @expect.expect(rule.cooldown.map(d => d.millis())).to_equal(Some(ms))
  }
}

///|
test "rule selectors distinguish untagged text from null and tagged values" {
  let rule = complete_rule("event: run.started")
  for
    (bad, expected) in [
      (rule + "\nconditions: [{stage: null}]", 5),
      (rule + "\nconditions: [{step: !!bool false}]", 5),
      (rule + "\nconditions: [{artifact: {kind: null, status: present}}]", 5),
      (complete_rule("event: run.stage_entered, stage: null"), 2),
      (complete_rule("event: run.step_recorded, step: !!int work"), 2),
      (
        complete_rule(
          "event: time.elapsed, duration: 1h, condition: {stage: null}",
        ),
        2,
      ),
      (rule + "\n---\npolicy: prohibited", 5),
      (rule + "\n---\n[", 5),
    ] {
    let line = try @workflows.Trigger::parse(bad) catch {
      @workflows.WorkflowPackError(line~, ..) => line
    } noraise {
      _ => 0
    }
    @expect.expect(line, label=bad).to_equal(expected)
  }
  let quoted = @workflows.Trigger::parse(
    rule + "\nconditions: [{stage: 'null'}]",
  )
  @expect.expect(quoted.conditions).to_equal([Stage(stage("null"))])
  let pack = "workflow: demo\ninitial: work\nstages: [{id: work}]\n---\ntriggers: []"
  guard refusal(pack) is Some((line, InvalidYaml(_))) else {
    fail("accepted second document")
  }
  @expect.expect(line).to_equal(4)
}

///|
test "conjunction order and duplicate tests do not change the revision" {
  let base = complete_rule("event: run.started") + "\nconditions: "
  let original = @workflows.Trigger::parse(
    base + "[{stage: work}, {health: Idle}]",
  )
  let same = @workflows.Trigger::parse(
    base + "[{health: Idle}, {stage: work}, {stage: work}]",
  )
  let other = @workflows.Trigger::parse(
    base + "[{health: Stuck}, {stage: work}]",
  )
  @expect.expect(same.revision()).to_equal(original.revision())
  @expect.expect(same.canonical()).to_equal(original.canonical())
  @expect.expect(other.revision() == original.revision()).to_equal(false)
}

///|
test "a duplicate points to the repeated entry in the original list" {
  for
    (source, values) in [
      (
        "event: filesystem.changed\n  root: worktree\n  patterns:",
        ["a", "b", "a"],
      ),
      (
        "event: filesystem.changed\n  root: worktree\n  patterns: [a]\n  changes:",
        ["deleted", "added", "added"],
      ),
      (
        "event: time.schedule\n  time: '11:00'\n  zone: UTC\n  weekdays:",
        ["monday", "tuesday", "monday"],
      ),
    ] {
    let body = "id: review\non:\n  " +
      source +
      "\n    - " +
      values.join("\n    - ")
    let line = try
      @workflows.Trigger::parse(
        body + "\naction: {kind: run_check, check: lint}\npolicy: automatic",
      )
    catch {
      @workflows.WorkflowPackError(line~, problem=WrongShape(..)) => line
      _ => 0
    } noraise {
      _ => 0
    }
    @expect.expect(line, label=source).to_equal(body.split("\n").count())
  }
}
