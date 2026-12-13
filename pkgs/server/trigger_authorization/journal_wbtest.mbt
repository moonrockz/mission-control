///|
fn dispatch_host(f : Fixture) -> Dispatch raise {
  {
    context: f.context(f.worker),
    limits: f.limits,
    inputs: f.inputs,
    expires: @app.UnixMillis(50000L),
  }
}

///|
fn round_trip(events : Array[@execution.Event]) -> @execution.Ledger raise {
  @execution.replay(events.map(e => @execution.decode(@execution.encode(e)))[:])
}

///|
test "journal consumes the reviewed request in the same transition that starts it" {
  let f = fixture()
  let host = dispatch_host(f)
  let owner = f.context(f.owner)
  let r = f.request
  let events : Array[@execution.Event] = [
    Bound(r.run, r.workflow, 1L, [r.rule]),
    Received(r.observation, [
      {
        run: r.run,
        rule: r.rule.id,
        revision: r.rule.revision,
        source: r.rule.source,
        conditions: Match,
      },
    ]),
  ]
  guard round_trip(events).next() is Some(req) else { fail("missing request") }
  events.push(Evaluated(req.id, host.context.now))
  guard host.event(req, None) is Some(pending) else {
    fail("missing pending transition")
  }
  events.push(pending)
  let view = round_trip(events)
  guard view.consent(req.id) is Some(review) else { fail("missing review") }
  @expect.expect(view.consent_history().length()).to_equal(1)
  @expect.expect(host.event(req, Some(review))).to_equal(None)
  let yes = host.answer(owner, req, review, review.review.payload, Approve)
  let no = host.answer(owner, req, review, review.review.payload, Reject)
  events.push(yes)
  let accepted = round_trip(events)
  guard accepted.consent(req.id) is Some(answered) else {
    fail("missing answer")
  }
  let bypass = @execution.Event::Decided(req.id, Allow(req.id))
  for bad in [no, yes, bypass] {
    try round_trip([..events, bad]) catch {
      @execution.ExecutionError::InvalidTransition => ()
      err => raise err
    } noraise {
      _ => fail("accepted conflicting decision")
    }
  }
  @expect.expect(accepted.attempt(req.id).map(a => a.attention() is None)).to_equal(
    Some(true),
  )
  for
    offline in [
      { ..host, context: { ..host.context, owner_access: Unavailable, }, },
      { ..host, context: { ..host.context, caller: Unavailable, }, },
      { ..host, context: { ..host.context, authority: Unavailable, }, },
      { ..host, limits: { ..host.limits, capability: Unavailable, }, },
    ] {
    guard offline.event(req, Some(answered)) is Some(Assessed(evidence)) else {
      fail("missing outage")
    }
    @expect.expect(evidence.outcome).to_equal(Indeterminate)
    events.push(Assessed(evidence))
    @expect.expect(round_trip(events).consent(req.id)).to_equal(Some(answered))
  }
  for
    denied in [
      { ..host.context, caller: Missing, },
      { ..host.context, caller: Rejected, },
      { ..host.context, authority: MissingPolicy, },
    ] {
    let refused = { ..host, context: denied, }
    guard refused.event(req, Some(answered)) is Some(Assessed(evidence)) else {
      fail("missing refusal")
    }
    @expect.expect(evidence.outcome).to_equal(Denied)
    @expect.expect(evidence.resource).to_equal(Some(review.review.resource))
    @expect.expect(evidence.operation).to_equal(review.review.operation)
  }
  let changed = { ..host, inputs: f.limits.arguments, }
  @expect.expect(
    changed.event(req, Some(answered))
    is Some(
      Assessed(
        {
          outcome: Denied,
          policy: Some(_),
          resource: Some(_),
          grant: Some(_),
          ..
        },
      ),
    ),
  ).to_equal(true)
  let revoked = { ..host, context: f.context(f.worker, worker_rights=false), }
  @expect.expect(
    revoked.event(req, Some(answered))
    is Some(Assessed({ outcome: Denied, .. })),
  ).to_equal(true)
  guard host.event(req, Some(answered)) is Some(start) else {
    fail("missing start")
  }
  events.push(start)
  let started = round_trip(events)
  @expect.expect(started.consent_history().map(c => c.state)).to_equal([
    Requested,
    Approved,
    Consumed,
  ])
  @expect.expect(started.attempt(req.id).map(a => a.status)).to_equal(
    Some(Started),
  )
  try round_trip([..events, start]) catch {
    @execution.ExecutionError::InvalidTransition => ()
    err => raise err
  } noraise {
    _ => fail("consumed the same approval twice")
  }
  events.push(Lost(req.id))
  events.push(RetrySafe(req.id, req.id))
  let retry = round_trip(events)
  @expect.expect(retry.consent(req.id)).to_equal(None)
  guard host.event(req, None, ledger=retry) is Some(fresh) else {
    fail("retry missing")
  }
  events.push(fresh)
  guard round_trip(events).consent(req.id) is Some(second) else {
    fail("no new approval")
  }
  @expect.expect(second.review.payload != review.review.payload).to_equal(true)
  try host.answer(owner, req, second, review.review.payload, Approve) catch {
    StaleApproval => ()
    e => raise e
  } noraise {
    _ => fail("accepted old payload")
  }
  events.push(host.answer(owner, req, second, second.review.payload, Approve))
  let approved = round_trip(events)
  guard host.event(req, approved.consent(req.id), ledger=approved)
    is Some(restart) else {
    fail("no restart")
  }
  events.push(restart)
  @expect.expect(round_trip(events).consent_history().map(c => c.state)).to_equal([
      Requested,
      Approved,
      Consumed,
      Requested,
      Approved,
      Consumed,
    ],
  )
  let record = @execution.encode(start).stringify()
  for secret in ["Notify the owner", "worker", "reports", f.inputs.to_string()] {
    @expect.expect(record.contains(secret)).to_equal(false)
  }
}
