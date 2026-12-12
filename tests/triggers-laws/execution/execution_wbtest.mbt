///|
fn token(text : String) -> @execution.Reference {
  try! @execution.Reference(text)
}

///|
fn rule(id : String, delay : Int64) -> @execution.Rule {
  try! @execution.Rule(
    id=token(id),
    source=token(id),
    revision=token("sha256:abcd"),
    action=RunCheck(token("lint")),
    cooldown_ms=delay,
    policy=Automatic,
    canonical="{}",
  )
}

///|
fn recipient(r : @execution.Rule) -> @execution.Recipient {
  {
    run: try! @app.LiveRunId("branch"),
    rule: r.id,
    revision: r.revision,
    source: r.source,
    conditions: Match,
  }
}

///|
fn occurrence(
  index : Int32,
  cause : @execution.Cause,
) -> @execution.Observation {
  {
    observed: @app.UnixMillis::zero(),
    occurrence: token("transition-\{index}"),
    inputs: [token("branch%2Ffeature")],
    event: Active,
    cause,
  }
}

///|
fn add(
  events : Array[@execution.Event],
  event : @execution.Event,
) -> @execution.Ledger raise {
  let decoded = @execution.decode(
    @json.parse(@execution.encode(event).stringify()),
  )
  @expect.expect(decoded).to_equal(event)
  events.push(decoded)
  @execution.replay(events[:])
}

///|
test "replay any prefix, redeliver and resume each recipient independently" {
  // QuickCheck shrinks the unsigned seed. Every smaller seed still generates a
  // valid sequence with the same crossing identity for the two observers.
  @expect.for_all(
    (seed : UInt32) => {
      let delay = (seed % 1000U).reinterpret_as_int().to_int64() + 1L
      let a = rule("a", delay)
      let b = rule("b", 0L)
      let ra = recipient(a)
      let rb = recipient(b)
      let events : Array[@execution.Event] = []
      let mut view = add(events, Bound(ra.run, token("flow"), 1L, [a, b]))
      let mut last = 0L
      for i in 0..<6 {
        let at = i.to_int64() * (delay / 2L + 1L)
        let obs = {
          ..occurrence(i, Independent),
          observed: @app.UnixMillis(at),
        }
        guard view.handoff(obs, [ra, rb, ra]) is Some(event) else {
          fail("missing handoff")
        }
        view = add(events, event)
        for r in [ra, rb] {
          guard view.next() is Some(request) else { fail("missing recipient") }
          @expect.expect(view.lookup(r, obs.occurrence)).to_equal(
            Some(request.id),
          )
          view = add(events, Evaluated(request.id, @app.UnixMillis(at)))
          guard view.attempt(request.id) is Some(result) else {
            fail("missing reservation")
          }
          if r == ra && i > 0 && at < last + delay {
            @expect.expect(result.status).to_equal(
              Suppressed(Cooldown(@app.UnixMillis(last + delay))),
            )
          } else {
            @expect.expect(result.status).to_equal(Reserved)
            if r == ra {
              last = at
            }
          }
          @expect.expect(view.handoff(obs, [rb, ra])).to_equal(None)
        }
        @expect.expect(view.next()).to_equal(None)
      }
      @expect.expect(view.history().length()).to_equal(12)
      @expect.expect(@execution.replay(events[:]).history()).to_equal(
        view.history(),
      )
    },
    seed=11801,
    count=80,
    max_size=20,
    max_shrinks=60,
  )
}

///|
test "a declared write points to its ancestor and a long chain stops" {
  @expect.for_all(
    (seed : UInt32) => {
      let rules : ReadOnlyArray[@execution.Rule] = ReadOnlyArray::from_array(
        Array::makei(9, i => rule("rule-\{seed}-\{i}", 0L)),
      )
      let events : Array[@execution.Event] = []
      let run = recipient(rules[0]).run
      let mut view = add(events, Bound(run, token("flow"), 1L, rules))
      let artifact = token("output")
      let fingerprint = token("hash-\{seed}")
      let mut cause : @execution.Cause = Independent
      for i in 0..<9 {
        let obs = occurrence(i, cause)
        view = add(events, Received(obs, [recipient(rules[i])]))
        guard view.next() is Some(request) else { fail("no request") }
        view = add(events, Evaluated(request.id, @app.UnixMillis::zero()))
        if i == 8 {
          @expect.expect(view.history()[i].status).to_equal(
            Suppressed(DepthLimit),
          )
        } else {
          @expect.expect(view.history()[i].status).to_equal(Reserved)
          view = add(events, Decided(request.id, Allow(token("permit"))))
          view = add(
            events,
            Finished(request.id, Check(true, token("result")), [
              { artifact, fingerprint, },
            ]),
          )
          cause = FromAttempt(request.id)
        }
      }
      view = add(
        events,
        Received(occurrence(12, Write(artifact, fingerprint)), [
          recipient(rules[0]),
        ]),
      )
      guard view.next() is Some(request) else { fail("no write") }
      view = add(events, Evaluated(request.id, @app.UnixMillis::zero()))
      @expect.expect(view.history()[9].status).to_equal(Suppressed(Loop))
    },
    seed=11802,
    count=32,
    max_size=16,
    max_shrinks=40,
  )
}

///|
test "unknown file writers stop at the limit and remain suspended" {
  let r = recipient(rule("file", 0L))
  let events : Array[@execution.Event] = []
  let mut view = add(
    events,
    Bound(r.run, token("flow"), 1L, [rule("file", 0L)]),
  )
  for i in 0..<5 {
    view = add(
      events,
      Received(occurrence(i, Write(token("file"), token("h\{i}"))), [r]),
    )
    guard view.next() is Some(request) else { fail("no request") }
    view = add(
      events,
      Evaluated(request.id, @app.UnixMillis(if i == 4 { 60001L } else { 1L })),
    )
    @expect.expect(view.history()[i].status).to_equal(
      if i < 3 {
        Reserved
      } else {
        Suppressed(Suspended)
      },
    )
  }
}

///|
test "parse limits, strict verdict shape, duplicate rules and missing snapshots" {
  for bad in ["", "a b", "a\n", "a\u007f"] {
    let rejected = try {
      ignore(@execution.Reference(bad))
      false
    } catch {
      InvalidReference => true
      _ => false
    }
    @expect.expect(rejected).to_equal(true)
  }
  let accepted = rule("a", 0L)
  let bad_delay = try {
    ignore(
      @execution.Rule(
        id=accepted.id,
        source=accepted.source,
        revision=accepted.revision,
        action=accepted.action,
        cooldown_ms=-1L,
        policy=Automatic,
      ),
    )
    false
  } catch {
    NegativeCooldown => true
    _ => false
  }
  @expect.expect(bad_delay).to_equal(true)
  let invalid : Array[Json] = [
    { "verdict": "wrong", "reason": "x" },
    { "verdict": "continue", "reason": " " },
    { "verdict": "cut_scope", "reason": "x", "question": "Which?" },
    { "verdict": "ask_owner", "reason": "x" },
    { "verdict": "ask_owner", "reason": "x", "question": "Why? When?" },
    { "verdict": "ask_owner", "reason": "x", "question": "?" },
  ]
  for response in invalid {
    let bad = try {
      ignore(@execution.verdict(response))
      false
    } catch {
      InvalidVerdict => true
      _ => false
    }
    @expect.expect(bad).to_equal(true)
  }
  let run = recipient(accepted).run
  let ledger = @execution.replay([])
  let missing = try {
    ignore(ledger.bind(run, token("flow"), 1L, Missing))
    false
  } catch {
    MissingSnapshot(_) => true
    _ => false
  }
  let repeated = try {
    ignore(ledger.bind(run, token("flow"), 1L, Confirmed([accepted, accepted])))
    false
  } catch {
    DuplicateRule(_) => true
    _ => false
  }
  let malformed = try {
    ignore(@execution.decode({ "Lost": "id", "other": true }))
    false
  } catch {
    MalformedRecord => true
    _ => false
  }
  @expect.expect_all(s => {
    s.expect(missing).to_equal(true)
    s.expect(repeated).to_equal(true)
    s.expect(malformed).to_equal(true)
    s.expect(ledger.current(run)).to_equal(None)
  })
}

///|
test "replacing and restoring a rule never revives unreserved or uncertain work" {
  let a = rule("a", 0L)
  let b = rule("b", 0L)
  let ra = recipient(a)
  let now = @app.UnixMillis::zero()
  let events : Array[@execution.Event] = []
  let mut view = add(events, Bound(ra.run, token("flow"), 1L, [a]))
  view = add(events, Received(occurrence(1, Independent), [ra]))
  guard view.next() is Some(started) else { fail("not received") }
  view = add(events, Evaluated(started.id, now))
  view = add(events, Decided(started.id, Allow(token("permit"))))
  view = add(events, Lost(started.id))
  view = add(events, Received(occurrence(2, Independent), [ra]))
  guard view.next() is Some(waiting) else { fail("missing queued work") }
  for candidate in [b, a] {
    view = add(
      events,
      Changed(ra.run, Adopted, [candidate], token("owner"), now),
    )
  }
  view = add(events, RetrySafe(started.id, token("absent")))
  view = add(events, Evaluated(waiting.id, now))
  @expect.expect(view.history().map(a => a.status)).to_equal([
    Closed(Obsolete),
    Suppressed(Replaced),
  ])
}

///|
test "a delayed reservation uses the observed instant for cooldown" {
  let initial = rule("a", 60000L)
  let r = recipient(initial)
  let events : Array[@execution.Event] = []
  let mut view = add(events, Bound(r.run, token("flow"), 1L, [initial]))
  for i, at in [0L, 10000L, 60000L] {
    let obs = { ..occurrence(i, Independent), observed: @app.UnixMillis(at), }
    view = add(events, Received(obs, [r]))
    guard view.next() is Some(req) else { fail("missing queued work") }
    view = add(events, Evaluated(req.id, @app.UnixMillis(90000L)))
  }
  @expect.expect(view.history().map(a => a.status)).to_equal([
    Reserved,
    Suppressed(Cooldown(@app.UnixMillis(60000L))),
    Reserved,
  ])
}

///|
test "a late provider receipt attributes a reserved write before start" {
  let initial = rule("file", 0L)
  let r = recipient(initial)
  let now = @app.UnixMillis::zero()
  let events : Array[@execution.Event] = []
  let mut view = add(events, Bound(r.run, token("flow"), 1L, [initial]))
  view = add(events, Received(occurrence(0, Independent), [r]))
  guard view.next() is Some(writer) else { fail("writer") }
  view = add(events, Evaluated(writer.id, now))
  view = add(events, Decided(writer.id, Allow(token("allow"))))
  let artifact = token("file")
  let fingerprint = token("known")
  for i in 1..<4 {
    view = add(
      events,
      Received(occurrence(i, Write(artifact, fingerprint)), [r]),
    )
    guard view.next() is Some(pending) else { fail("pending write") }
    @expect.expect(view.awaiting_writer(pending)).to_equal(true)
    view = add(events, Evaluated(pending.id, now))
  }
  view = add(
    events,
    Finished(writer.id, Check(true, token("result")), [
      { artifact, fingerprint, },
    ]),
  )
  for i in 1..<4 {
    @expect.expect(view.history()[i].status).to_equal(Suppressed(Loop))
  }
  view = add(
    events,
    Received(occurrence(4, Write(artifact, token("unknown"))), [r]),
  )
  guard view.next() is Some(next) else { fail("new write") }
  view = add(events, Evaluated(next.id, now))
  @expect.expect(view.history()[4].status).to_equal(Reserved)
}
