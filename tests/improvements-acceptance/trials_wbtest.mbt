///|
priv struct TrialWorld {
  cases : Array[Array[async (TrialCase, @server.TrialPreview) -> Unit]]
  mut steps : Array[async (TrialCase, @server.TrialPreview) -> Unit]
}

///|
impl @moonspec.World for TrialWorld with fn configure(self, setup) {
  setup.given0("an owner approved two issue triggers", () => {
    self.steps = []
    self.cases.push(self.steps)
  })
  setup.when0("the server restarts at the deadline with reserved work", () => {
    self.steps.push((c, p) => {
      let id = c.queue(p, 0, "reserved")
      c.f.now = c.request.window.end
      let restarted = c.execution()
      @expect.expect(restarted.dispatch(c.f.project, id)).to_equal(None)
      c.trials().recover(c.f.project)
    })
  })
  setup.then0("no issue opens and the original rules resume", () => {
    self.steps.push((c, p) => {
      @expect.expect(c.opens).to_equal(0)
      let report = c.report(p)
      @expect.expect(report.trial.stopped).to_equal(
        Some((Expired, c.request.window.end)),
      )
      @expect.expect(report.results[0].status).to_equal(Closed(Obsolete))
      c.f.now = c.request.window.start
      for pin in p.selection.pins {
        guard c.execution().current(c.f.project, pin.participant.run)
          is Some(current) else {
          fail("missing participant")
        }
        @expect.expect(current.rules.contains(pin.original)).to_equal(true)
        @expect.expect(current.adopted_at(pin.original.id)).to_equal(
          Some(c.request.window.end),
        )
      }
    })
  })
  setup.when0("the owner cancels with the second provider inside the call", () => {
    self.steps.push((c, p) => {
      let f = c.f
      let first = c.queue(p, 0, "a")
      ignore(c.execution().dispatch(f.project, first))
      let second = c.queue(p, 1, "b")
      c.pause = true
      @async.with_timeout(10000, () => {
        @async.with_task_group(group => {
          let task = group.spawn(() => c.execution().dispatch(f.project, second))
          c.entered.get()
          f.now = @app.UnixMillis(4000L)
          c.trials().cancel(f.project, f.policy.owner_access, p.id)
          c.release.put(())
          ignore(task.wait())
        })
      })
    })
  })
  setup.then0("the late issue remains and each closure needs its own grant", () => {
    self.steps.push((c, p) => {
      let f = c.f
      let svc = c.trials()
      let report = c.report(p)
      @expect.expect(c.opens).to_equal(2)
      @expect.expect(c.closed.length()).to_equal(0)
      @expect.expect(report.results.map(r => r.late)).to_equal([false, true])
      guard report.results[0].effect is Some(a) &&
        report.results[1].effect is Some(b) else {
        fail("missing issues")
      }
      c.grant(effects=[a, b])
      svc.decide_closure(f.project, f.policy.owner_access, a, approve=true)
      c.unsure = true
      @expect.expect(svc.dispatch_closure(f.project, a.attempt, c).status).to_equal(
        Unknown,
      )
      @expect.expect(
        c.trials().dispatch_closure(f.project, a.attempt, c).status,
      ).to_equal(Unknown)
      c.proof = Some(key("verified"))
      @expect.expect(svc.dispatch_closure(f.project, a.attempt, c).status).to_equal(
        Closed("verified"),
      )
      @expect.expect(svc.dispatch_closure(f.project, a.attempt, c).status).to_equal(
        Closed("verified"),
      )
      svc.decide_closure(f.project, f.policy.owner_access, b, approve=true)
      c.deferred = true
      @async.with_timeout(10000, () => {
        @async.with_task_group(group => {
          let task = group.spawn(() => {
            svc.dispatch_closure(f.project, b.attempt, c)
          })
          c.entered.get()
          c.grant(effects=[a])
          c.release.put(())
          @expect.expect(task.wait().status).to_equal(Revoked)
        })
      })
      @expect.expect(c.closed).to_equal([a.issue])
    })
  })
}

///|
async test "workflow trial cancellation, offline expiry and separately authorized remedies" {
  let cases = []
  @moonspec.run_or_fail(
    () => TrialWorld::{ cases, steps: [], },
    @moonspec.RunOptions([File("improvements-acceptance/trials.feature")]),
  )
  @expect.expect(cases.length()).to_equal(2)
  for steps in cases {
    @expect.expect(steps.length()).to_equal(2)
    isolated(f => {
      let c = f.trial_case("issue")
      let p = c.start()
      for step in steps {
        step(c, p)
      }
    })
  }
}
