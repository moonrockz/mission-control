///|
fn trial_rule(
  name : String,
  revision : String,
  cooldown : Int64,
) -> @execution.Rule raise {
  let id = @execution.Reference(name)
  @execution.Rule(
    id~,
    revision=@execution.Reference(revision),
    source=id,
    action=RunCheck(id),
    policy=Automatic,
    cooldown_ms=cooldown,
    canonical=revision,
  )
}

///|
test "trial replay isolates participants, keeps unaffected cursors and fences reservations and retries" {
  @expect.for_all(
    (seed : UInt32) => {
      let project = @app.ProjectId("urn:mc:proj:trials")
      let a = @app.LiveRunId("a")
      let b = @app.LiveRunId("b")
      let c = @app.LiveRunId("c")
      let flow = @execution.Reference("flow")
      let old = trial_rule("check", "base", 0L)
      let next = trial_rule("check", "trial", seed.to_int64() + 1L)
      let sibling = trial_rule("second", "same", 0L)
      let pins : ReadOnlyArray[@execution.Rule] = [old, sibling]
      let events : Array[@execution.Event] = [
        BoundLive(a, flow, 3L, pins),
        BoundLive(b, flow, 5L, pins),
        BoundLive(c, flow, 7L, pins),
      ]
      let initial = @execution.replay(events[:])
      let start = @app.UnixMillis(1000L)
      let end = @app.UnixMillis(3000L)
      let now = @app.UnixMillis(2000L)
      let id = @app.RevisionId("1".repeat(64))
      let owner : @evidence.Author = {
        issuer: @evidence.Reference("local"),
        subject: @evidence.Reference("owner"),
      }
      let selection : @execution.TrialSelection = {
        terms: {
          project,
          plan: @app.LiveRunId("plan"),
          version: 2L,
          content: id,
          owner,
          window: @execution.TrialWindow(start~, end~, duration_ms=2000L),
          sampled: start,
          replaces: None,
        },
        pins: ReadOnlyArray::from_array(
          [a, b].map(run => {
            guard initial.current(run) is Some(s) else {
              fail("unbound participant")
            }
            @execution.TrialPin::{
              participant: {
                run,
                version: s.version,
                generation: s.generation,
                workflow: @app.WorkflowDigest("sha256:" + "2".repeat(64)),
                layer: Workspace,
                source: "trial.yaml",
                since: start,
                active_ms: 0L,
              },
              original: old,
              temporary: next,
              requests: [],
              completed: [],
            }
          }),
        ),
      }
      events.push(Trial(Approve(id, selection, start)))
      let active = @execution.replay(events[:])
      guard active.current(b) is Some(overlay) else { fail("no trial") }
      @expect.expect(overlay.rules).to_equal([next, sibling])
      let occurrence = @execution.Reference("request-\{seed}")
      let recipient : @execution.Recipient = {
        run: b,
        rule: next.id,
        revision: next.revision,
        source: next.source,
        conditions: Match,
      }
      events.push(
        Received(
          {
            observed: start,
            occurrence,
            event: Active,
            cause: Independent,
            inputs: [],
          },
          [recipient],
        ),
      )
      guard @execution.replay(events[:]).next() is Some(request) else {
        fail("no work")
      }
      events.push(Evaluated(request.id, start))
      let order = seed % 3U
      if order != 0U {
        events.push(Decided(request.id, Allow(flow)))
      }
      if order == 2U {
        events.push(Lost(request.id))
      }
      let promoted = seed % 2U == 0U
      if promoted {
        events.push(Trial(Promote({ trial: id, participant: a, }, next, now)))
      } else {
        events.push(Recorded(now, Advanced(a, 4L, Completed)))
      }
      if seed / 2U % 2U == 0U {
        events.push(Trial(Stop(id, Cancelled(owner), now)))
      } else {
        guard @execution.replay(events[:]).expiry(end) is Some(stop) else {
          fail("missed expiry")
        }
        events.push(stop)
      }
      if order == 1U {
        events.push(Finished(request.id, Check(true, flow), []))
      }
      if order == 2U {
        events.push(RetrySafe(request.id, flow))
      }
      let saved = events.map(event => {
        @execution.decode(@execution.encode(event))
      })
      @expect.expect(saved).to_equal(events)
      let result = @execution.replay(saved[:])
      guard result.current(a) is Some(left) &&
        result.current(b) is Some(restored) &&
        initial.current(b) is Some(original) &&
        result.attempt(request.id) is Some(attempt) else {
        fail("missing replay state")
      }
      @expect.expect(left.rules[0]).to_equal(if promoted { next } else { old })
      @expect.expect(restored.rules).to_equal(pins)
      @expect.expect(restored.origin(sibling.id)).to_equal(
        original.origin(sibling.id),
      )
      @expect.expect(result.current(c)).to_equal(initial.current(c))
      @expect.expect(original.rules[0]).to_equal(old)
      @expect.expect(result.relevant(request)).to_equal(false)
      @expect.expect(attempt.status).to_equal(
        if order == 1U {
          Closed(Check(true, flow))
        } else {
          Closed(Obsolete)
        },
      )
      @expect.expect(result.late(request.id)).to_equal(order == 1U)
    },
    seed=11903,
    count=100,
    max_size=32,
    max_shrinks=48,
  )
}

///|
test "trial constructor names are stable on disk" {
  let id = @app.RevisionId("a".repeat(64))
  let at = @app.UnixMillis(2000L)
  let expected : Json = {
    "Trial": { "Activate": [ToJson::to_json(id), ToJson::to_json(at)] },
  }
  @expect.expect(@execution.encode(Trial(Activate(id, at)))).to_equal(expected)
  @expect.expect(@execution.decode(expected)).to_equal(Trial(Activate(id, at)))
}
