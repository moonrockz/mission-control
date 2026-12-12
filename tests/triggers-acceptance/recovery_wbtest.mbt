///|
test "the sixth commit can change health and independently cross a budget" {
  let now = @app.UnixMillis::zero()
  let size = fn(n : Int32) raise {
    @app.RunSize(
      commits=n + 1,
      requirement_lines=0,
      delivery_lines=1,
      commits_after_delivery=n,
      requirement_lines_after_delivery=0,
    )
  }
  let sub = subscription(Delivery(@app.LineName("feat/a")))
  let five = @sources.Branch(OnPlan, size(5))
  let six = @sources.Branch(OffPlan, size(6))
  let baseline = @sources.Checkpoint(sub).advance(sub, Metrics(five), now)
  let first = baseline.advance(sub, Metrics(six), now)
  guard first.pending() is Some(health) else { fail("missing health") }
  let second = first.ack(health)
  guard second.pending() is Some(budget) else { fail("missing budget") }
  let mut state = second.ack(budget)
  for _ in 0..<3 {
    state = state.advance(sub, Metrics(six), now)
  }
  @expect.expect_all(s => {
    s.expect(health.observation.event).to_equal(HealthChanged(OnPlan, OffPlan))
    s.expect(budget.observation.event).to_equal(BudgetExceeded(Commits))
    s
    .expect(health.observation.occurrence == budget.observation.occurrence)
    .to_equal(false)
    s.expect(state.pending()).to_equal(None)
  })
}

///|
test "a schedule collapses missed slots and a restart keeps its exact recipient set" {
  let source = @sources.Source::Calendar(
    @sources.Schedule(9, 0, [1, 2, 3, 4, 5], "UTC"),
  )
  let initial = subscription(source)
  let sub = @sources.Subscription(
    initial.project,
    initial.run,
    source,
    initial.recipients,
    @app.UnixMillis::zero(),
    select=(recipient, event) => {
      recipient.rule == "wf/b" && event is Scheduled(_, _, _)
    },
  )
  // The epoch is a Thursday. Friday and Monday follow.
  let now = @app.UnixMillis(4L * 86400000L + 10L * 3600000L)
  let latest = @sources.Checkpoint(sub).advance(sub, Tick, now)
  let restored = @sources.Checkpoint::restore(sub, latest.encode())
  guard restored.pending() is Some(item) else { fail("missing due time") }
  let repeated = restored.ack(item).advance(sub, Tick, now)
  @expect.expect_all(s => {
    s
    .expect(item.observation.event)
    .to_equal(Scheduled("UTC", "1970-01-05T09:00", 2))
    s.expect(item.recipients).to_equal([@sources.Recipient("wf/b", "rev-2")])
    s.expect(repeated.pending()).to_equal(None)
  })
}

///|
async test "a stale elapsed handoff is cancelled after an unproven gap" {
  let folder = temp_folder()
  defer @server.remove_tree(folder)
  let worktree = folder.child("work")
  let state = folder.child("state")
  let sub = subscription(After(@sources.Delay(2000)))
  let seen = []
  let store = @server.InMemoryLiveRunStore(now=() => @app.UnixMillis::zero())
  let open_observer = fn(fresh : Bool) {
    let binding : @server.TriggerBinding = {
      subscription: sub,
      worktree,
      fresh,
    }
    let ports = @server.TriggerSourcePorts(
      bindings=() => [binding],
      evidence=_ => Holding,
      accept=item => {
        seen.push(item.observation.event)
        !fresh
      },
    )
    @server.TriggerObserver(ports, store, state, @server.FakeMachine(), roots=() => {
      [worktree]
    })
  }
  let original = open_observer(true)
  original.poll(@app.UnixMillis::zero())
  original.poll(@app.UnixMillis(2000))
  let resumed = open_observer(false)
  resumed.poll(@app.UnixMillis(10000))
  @expect.expect(seen).to_equal([Elapsed(0)])
  resumed.poll(@app.UnixMillis(12000))
  @expect.expect(seen).to_equal([Elapsed(0), Elapsed(10000)])
}

///|
test "a long outage caps retries and a good sample resets them" {
  let sub = subscription(PullRequest(@app.LineName("feat/a")))
  let mut state = @sources.Checkpoint(sub)
  for _ in 0..<15 {
    state = state.advance(sub, Unavailable, @app.UnixMillis(5))
  }
  let head = @app.RevisionId("0123456789abcdef0123456789abcdef01234567")
  let recovered = state.advance(
    sub,
    Results(head, Passed, head),
    @app.UnixMillis(400000),
  )
  @expect.expect_all(s => {
    s.expect(state.retry_at_ms).to_equal(320005L)
    s.expect(recovered.failures).to_equal(0)
    s.expect(recovered.pending()).to_equal(None)
  })
}

///|
async test "confirmed continuity survives three rejected receipts" {
  let folder = temp_folder()
  defer @server.remove_tree(folder)
  let worktree = folder.child("work")
  let binding : @server.TriggerBinding = {
    subscription: subscription(After(@sources.Delay(2000))),
    worktree,
    fresh: true,
  }
  let attempts = []
  let ports = @server.TriggerSourcePorts(
    bindings=() => [binding],
    evidence=_ => Holding,
    accept=item => {
      attempts.push(item.observation.occurrence)
      attempts.length() == 4
    },
  )
  let store = @server.InMemoryLiveRunStore(now=() => @app.UnixMillis::zero())
  let observer = @server.TriggerObserver(
    ports,
    store,
    folder.child("state"),
    @server.FakeMachine(),
    roots=() => [worktree],
  )
  for n in 0..<6 {
    observer.poll(@app.UnixMillis(n.to_int64() * 2000L))
  }
  @expect.expect(attempts.length()).to_equal(4)
  @expect.expect(attempts.iter().all(id => id == attempts[0])).to_equal(true)
}

///|
fn refuses_checkpoint(sub : @sources.Subscription, text : String) -> Bool {
  try @sources.Checkpoint::restore(sub, text) catch {
    InvalidCheckpoint => true
    _ => false
  } noraise {
    _ => false
  }
}

///|
test "recovery requires the exact source, cursor, event and selected recipients" {
  let now = @app.UnixMillis::zero()
  let sub = subscription(Delivery(@app.LineName("feat/a")))
  let other = subscription(Delivery(@app.LineName("feat/b")))
  let stream = subscription(Stream(1))
  let size = fn(n : Int32) raise {
    @app.RunSize(
      commits=n + 1,
      requirement_lines=0,
      delivery_lines=1,
      commits_after_delivery=n,
      requirement_lines_after_delivery=0,
    )
  }
  let first = @sources.Checkpoint(sub).advance(
    sub,
    Metrics(@sources.Branch(Drifting, size(5))),
    now,
  )
  let outage = first.advance(
    sub,
    Metrics(@sources.Branch(OnPlan, size(5), pull_requests_known=false)),
    now,
  )
  @expect.expect(outage.pending()).to_equal(None)
  let recovered = @sources.Checkpoint::restore(sub, outage.encode()).advance(
    sub,
    Metrics(@sources.Branch(Drifting, size(5))),
    now,
  )
  @expect.expect(recovered.pending()).to_equal(None)
  let budget = recovered.advance(
    sub,
    Metrics(@sources.Branch(OnPlan, size(6), pull_requests_known=false)),
    now,
  )
  guard budget.pending() is Some(item) else {
    fail("missing independent budget crossing")
  }
  @expect.expect(item.observation.event).to_equal(BudgetExceeded(Commits))
  let encoded = budget.encode()
  @expect.expect(encoded.contains("{\"BudgetExceeded\":\"Commits\"}")).to_equal(
    true,
  )
  @expect.expect(refuses_checkpoint(other, encoded)).to_equal(true)
  @expect.expect(refuses_checkpoint(stream, encoded)).to_equal(true)
  @expect.expect(@sources.Checkpoint::restore(sub, encoded)).to_equal(budget)
  for
    edit in [
      encoded.replace(old=",[\"wf/b\",\"rev-2\"]", new=""),
      encoded.replace(old="[\"wf/b\",\"rev-2\"]", new="[\"wf/a\",\"rev-1\"]"),
      encoded.replace(old="\"Metrics\"", new="\"Sequence\""),
      encoded.replace(
        old="{\"BudgetExceeded\":\"Commits\"}",
        new="\"Completed\"",
      ),
    ] {
    @expect.expect(edit == encoded).to_equal(false)
    @expect.expect(refuses_checkpoint(sub, edit)).to_equal(true)
  }
}

///|
test "adoption starts a new elapsed interval even with proof of older activity" {
  let original = subscription(After(@sources.Delay(2000)))
  let bound = @app.UnixMillis(10000)
  let sub = @sources.Subscription(
    original.project,
    original.run,
    original.source,
    original.recipients,
    bound,
  )
  let proof = @sources.Evidence::ContinuousSince(@app.UnixMillis::zero())
  let start = @sources.Checkpoint(sub).advance(sub, Condition(proof), bound)
  @expect.expect(start.pending()).to_equal(None)
  let due = @sources.Checkpoint::restore(sub, start.encode()).advance(
    sub,
    Condition(proof),
    @app.UnixMillis(12000),
    gap=true,
  )
  guard due.pending() is Some(item) else { fail("missing adopted deadline") }
  @expect.expect(item.observation.event).to_equal(Elapsed(10000))
  @expect.expect(due.deadline_current(sub.bound_evidence(proof), gap=true)).to_equal(
    true,
  )
}
