///|
fn target(id : String, event : String, first~ : Int64 = 1L) -> Target raise {
  let text =
    $|id: \{id}
    $|on: {\{event}}
    $|action: {kind: run_check, check: lint}
    $|policy: automatic
  let rule = @workflows.Trigger::parse(text)
  let name = @execution.Reference(id)
  let stored = @execution.Rule(
    id=name,
    revision=@execution.Reference(rule.revision().to_string()),
    source=name,
    action=RunCheck(@execution.Reference("lint")),
    cooldown_ms=0L,
    policy=Automatic,
    canonical=rule.canonical(),
  )
  Target(stored, first, @app.UnixMillis(1000L))
}

///|
test "one file sample reaches both rules for a modification and skips adds" {
  let prefix = "event: filesystem.changed, root: reports, patterns: ['**/*.md'], exclude: ['draft/**'], changes: "
  let a = target("a", prefix + "[modified]")
  let b = target("b", prefix + "[added, modified]")
  let c = target("c", prefix + "[added]")
  let plan = Plan(
    @app.ProjectId("urn:mc:proj:docs"),
    @app.LiveRunId("notes"),
    None,
    [c, b, a],
  )
  @expect.expect(plan.subscriptions.length()).to_equal(1)
  let sub = plan.subscriptions[0]
  let returned = Plan(sub.project, sub.run, None, [
      { ..c, generation: 3L, },
      { ..b, generation: 3L, },
      { ..a, generation: 3L, },
    ]).subscriptions[0]
  @expect.expect(returned.generation).to_equal(3L)
  @expect.expect(returned.bound_at).to_equal(sub.bound_at)
  @expect.expect(returned.key == sub.key).to_equal(false)
  guard sub.source is Files(filter) else { fail("expected file subscription") }
  @expect.expect(filter.root).to_equal(External("reports"))
  let start = @sources.Snapshot(filter, { "a.md": "original" })
  let changed = @sources.Snapshot(filter, {
    "a.md": "edited",
    "draft/x.md": "omit",
  })
  let initial = @sources.Checkpoint(sub).advance(
    sub,
    Complete(start),
    @app.UnixMillis(1000L),
  )
  @expect.expect(initial.pending()).to_equal(None)
  let after = initial.advance(sub, Complete(changed), @app.UnixMillis(2000L))
  guard after.pending() is Some(handoff) else { fail("expected modification") }
  @expect.expect(handoff.recipients).to_equal([a.recipient, b.recipient])
  @expect.expect(handoff.observation.event).to_equal(
    FileChanged(External("reports"), Modified("a.md")),
  )
  let surviving = Plan(sub.project, sub.run, None, [
      { ..a, active: false, },
      b,
      c,
    ]).subscriptions[0]
  @expect.expect(surviving.key).to_equal(sub.key)
  @expect.expect(surviving.recipients).to_equal([b.recipient, c.recipient])
  let saved = after.encode()
  let replay = @sources.Checkpoint::restore(surviving, saved)
  guard replay.pending() is Some(remaining) else {
    fail("lost active recipient")
  }
  @expect.expect(remaining.recipients).to_equal([b.recipient])
  @expect.expect(remaining.observation).to_equal(handoff.observation)
  @expect.expect(replay.encode()).to_equal(saved)
  // Losing authority over a rule must not relax integrity checks on disk.
  try
    @sources.Checkpoint::restore(
      surviving,
      saved.replace(old=a.recipient.revision, new="corrupt"),
    )
  catch {
    @sources.SourceError::InvalidCheckpoint => ()
    err => raise err
  } noraise {
    _ => fail("accepted a corrupt retired revision")
  }
  let adds = Plan(sub.project, sub.run, None, [
      { ..a, active: false, },
      { ..b, active: false, },
      c,
    ]).subscriptions[0]
  @expect.expect(@sources.Checkpoint::restore(adds, replay.encode()).pending()).to_equal(
    None,
  )
  @expect.expect(
    initial.advance(adds, Complete(changed), @app.UnixMillis(2000L)).pending(),
  ).to_equal(None)
}

///|
test "missing branch and unknown zone leave unaffected sources operational" {
  let initial = target("first", "event: run.started")
  let changed = target("changed", "event: run.started", first=2L)
  let delivery = target("health", "event: run.health_changed, to: OffPlan")
  let clock = "event: time.schedule, time: '09:30', weekdays: [monday], zone: "
  let recurring = target("utc", clock + "UTC")
  let regional = target("regional", clock + "America/Chicago")
  let unknown = target("unknown", clock + "No/Such")
  let plan = Plan(
    @app.ProjectId("urn:mc:proj:docs"),
    @app.LiveRunId("notes"),
    None,
    [initial, changed, delivery, recurring, regional, unknown],
  )
  @expect.expect(plan.unavailable.map(pair => pair.0)).to_equal([
    delivery.recipient,
    unknown.recipient,
  ])
  @expect.expect(plan.subscriptions.length()).to_equal(4)
  @expect.expect(@sources.Checkpoint(plan.subscriptions[0]).next_sequence()).to_equal(
    Some(1L),
  )
  @expect.expect(@sources.Checkpoint(plan.subscriptions[1]).next_sequence()).to_equal(
    Some(2L),
  )
  @expect.expect(plan.subscriptions[2].source is Calendar(_)).to_equal(true)
}

///|
test "conditions require known evidence and distinguish missing artifacts" {
  let text =
    #|id: blocked
    #|on: {event: time.elapsed, duration: 24h, condition: {stage: work}}
    #|conditions: [{step: verify}, {health: OffPlan}, {check-result: failed}, {artifact: {kind: design, status: missing}}]
    #|action: {kind: run_check, check: lint}
    #|policy: automatic
  let rule = @workflows.Trigger::parse(text)
  let base : Facts = {
    stage: @app.WireStageId("work"),
    step: Some(@app.WireStepId("verify")),
    health: Some(OffPlan),
    checks: Some(Failed),
    artifacts: [],
  }
  @expect.expect(base.conditions(rule)).to_equal(Unknown)
  let wrong = { ..base, stage: @app.WireStageId("done"), }
  @expect.expect(wrong.conditions(rule)).to_equal(Cleared)
  guard rule.conditions.iter().find_first(c => c is ArtifactStatus(_, _))
    is Some(ArtifactStatus(kind, _)) else {
    fail("expected artifact")
  }
  let known = { ..base, artifacts: [(kind, Missing)], }
  @expect.expect(known.conditions(rule)).to_equal(Match)
  let no_checks = { ..known, checks: None, }
  @expect.expect(no_checks.conditions(rule)).to_equal(Unknown)
}
