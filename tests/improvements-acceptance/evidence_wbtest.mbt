///|
priv struct World {
  cases : Array[Array[async (Fixture) -> Unit]]
  mut steps : Array[async (Fixture) -> Unit]
}

///|
impl @moonspec.World for World with fn configure(self, setup) {
  setup.given0("a private project journal", () => {
    self.steps = []
    self.cases.push(self.steps)
  })
  setup.when0("a committed run is collected twice after restart", () => {
    self.steps.push(f => {
      let store = f.completed()
      for _ in 0..<2 {
        f.service().catch_up(store, f.project, f.run)
      }
      let verdict : @evidence.Record = {
        key: {
          project: f.project,
          source: Delivery(ref_("manager")),
          subject: Run(f.run),
          occurrence: ref_("report"),
        },
        at: f.now,
        evidence: ref_("decision"),
        fact: Verdict(Continue),
        trial: None,
      }
      f.service().collect(f.project, [verdict])
      @expect.expect(
        @server.LiveRunStore::stream_version(store, f.project, f.run),
      ).to_equal(Some(2L))
    })
  })
  setup.then0("the two run events and a late verdict survive once", () => {
    self.steps.push(f => {
      let view = f.review()
      @expect.expect(view.observations.length()).to_equal(3)
      @expect.expect(view.observations[1].record.fact).to_equal(Completed)
      @expect.expect(view.observations[2].record.fact).to_equal(
        Verdict(Continue),
      )
    })
  })
  setup.when0(
    "CI and automation report one failed attempt and CI reports a retry",
    () => {
      self.steps.push(f => {
        let one = f.check("attempt-1")
        let linked = f.check("attempt-1", source=Automation(ref_("retry")))
        let retry = { ..f.check("attempt-2"), evidence: ref_("missing"), }
        f.service().collect(f.project, [one, linked, retry])
        f.service().collect(f.project, [one])
      })
    },
  )
  setup.then0("the reviewer sees two failures until CI access is revoked", () => {
    self.steps.push(f => {
      let view = f.review()
      @expect.expect(view.observations.length()).to_equal(3)
      @expect.expect(view.failed_checks).to_equal(2)
      @expect.expect(view.unavailable.length()).to_equal(1)
      f.current = Some(policy(f.project, f.run, hide_ci=true))
      let filtered = f.review()
      @expect.expect(filtered.observations.length()).to_equal(1)
      @expect.expect(filtered.failed_checks).to_equal(1)
      @expect.expect(filtered.unavailable.length()).to_equal(0)
    })
  })
  setup.when0(
    "a reviewer submits feedback for a product, work item and step twice",
    () => {
      self.steps.push(f => {
        let feedback = @evidence.Feedback("Retry less often", supporting=[
          ref_("review-7"),
        ])
        for
          subject in [
            @evidence.Subject::Product(@app.RunProductRef("editor")),
            Work(@app.WorkItemRef("task-1")),
            step(f.run),
          ] {
          for _ in 0..<2 {
            f
            .service()
            .feedback(
              f.project,
              f.policy.owner_access,
              subject,
              ref_("request"),
              feedback,
            )
            f.now = @app.UnixMillis(2000L)
          }
        }
      })
    },
  )
  setup.then0(
    "the original author, time and supporting references survive and changes conflict",
    () => {
      self.steps.push(f => {
        let conflict = try {
          f
          .service()
          .feedback(
            f.project,
            f.policy.owner_access,
            step(f.run),
            ref_("request"),
            @evidence.Feedback("edited"),
          )
          false
        } catch {
          @evidence.Conflict => true
          err => raise err
        }
        @expect.expect(conflict).to_equal(true)
        let view = f.review()
        @expect.expect(view.observations.length()).to_equal(3)
        let first = view.observations[0].record
        @expect.expect(first.key.source).to_equal(Person(author()))
        @expect.expect(first.at).to_equal(@app.UnixMillis(1000L))
        @expect.expect(first.fact).to_equal(
          Reported(
            @evidence.Feedback("Retry less often", supporting=[ref_("review-7")]),
          ),
        )
      })
    },
  )
  setup.when0("a provider records a result after rollback", () => {
    self.steps.push(f => {
      let record = {
        ..f.check("late"),
        trial: Some({
          trial: ref_("trial"),
          participant: f.run,
          phase: ref_("after-rollback"),
          action: ref_("check"),
        }),
      }
      f.service().collect(f.project, [record])
    })
  })
  setup.then0(
    "the result retains trial attribution and another project cannot see it",
    () => {
      self.steps.push(f => {
        let late = f.review().observations[0].record
        @expect.expect(late.trial.unwrap().action).to_equal(ref_("check"))
        let other = @app.ProjectId("urn:mc:proj:second")
        let service = f.service()
        let refused = try {
          ignore(service.review(other, f.policy.owner_access))
          false
        } catch {
          @server.ImprovementError::Denied => true
          err => raise err
        }
        @expect.expect(refused).to_equal(true)
        f.current = Some(policy(other, f.run))
        @expect.expect(
          service.review(other, f.policy.owner_access).observations.length(),
        ).to_equal(0)
        service.collect(other, [
          { ..late, key: { ..late.key, project: other, }, },
        ])
        @expect.expect(
          service.review(other, f.policy.owner_access).observations.length(),
        ).to_equal(1)
      })
    },
  )
  setup.when0(
    "a worker tries to contribute and a person cites a restricted source",
    () => {
      self.steps.push(f => {
        let worker = try {
          f
          .service()
          .feedback(
            f.project,
            f.policy.worker,
            step(f.run),
            ref_("fake"),
            @evidence.Feedback("claim"),
          )
          false
        } catch {
          @server.ImprovementError::Denied => true
          err => raise err
        }
        @expect.expect(worker).to_equal(true)
        let denied = try {
          f
          .service()
          .feedback(
            f.project,
            f.policy.owner_access,
            step(f.run),
            ref_("fake"),
            @evidence.Feedback("claim", supporting=[ref_("secret")]),
          )
          false
        } catch {
          @server.ImprovementError::Denied => true
          err => raise err
        }
        @expect.expect(denied).to_equal(true)
      })
    },
  )
  setup.then0("both requests fail and revoked authority hides the project", () => {
    self.steps.push(f => {
      @expect.expect(f.review().observations.length()).to_equal(0)
      f.current = None
      let denied = try {
        ignore(f.review())
        false
      } catch {
        @server.ImprovementError::Denied => true
        err => raise err
      }
      @expect.expect(denied).to_equal(true)
    })
  })
}

///|
async test "improvement evidence with private storage and live permission checks" {
  let cases = []
  @moonspec.run_or_fail(
    () => World::{ cases, steps: [], },
    @moonspec.RunOptions([File("improvements-acceptance/evidence.feature")]),
  )
  @expect.expect(cases.length()).to_equal(5)
  for steps in cases {
    @expect.expect(steps.length()).to_equal(2)
    isolated(f => {
      for step in steps {
        step(f)
      }
    })
  }
}
