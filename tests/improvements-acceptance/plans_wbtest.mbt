///|
priv struct Plans {
  cases : Array[Array[async (Fixture) -> Unit]]
  mut steps : Array[async (Fixture) -> Unit]
}

///|
fn pattern(f : Fixture) -> @improvements.Pattern raise {
  {
    revision: ref_("retries-v1"),
    subject: Run(f.run),
    start: @app.UnixMillis(999L),
    end: @app.UnixMillis(1001L),
    minimum: 2,
    claim: ref_("Cooldown may be too short"),
  }
}

///|
async fn Fixture::accept(self : Fixture) -> @evidence.Reference {
  let svc = self.service()
  let row = self.check("a")
  svc.collect(self.project, [row])
  let id = svc.suggest(
    self.project,
    self.policy.owner_access,
    ref_("one"),
    [row.key],
    claim=ref_("Short cooldown"),
  )
  svc.decide_learning(self.project, self.policy.owner_access, id, Accept)
}

///|
async fn Fixture::parent(
  self : Fixture,
  runs : @server.LiveRunService,
) -> @app.LiveRunDetail {
  runs.start_live_run(
    {
      project: self.project,
      run_id: Some(self.run),
      binding: @app.LiveRunBinding(
        level=Change,
        product=@app.RunProductRef("editor"),
      ),
      workflow: @app.WireWorkflowName("product-lifecycle-v1"),
      stage: @app.WireStageId("improve"),
      step: None,
      policy: None,
    },
    self.folder,
  )
}

///|
fn content() -> @server.DraftContent {
  {
    change: ref_("Use a five minute cooldown"),
    measure: ref_("Retries per active hour"),
  }
}

///|
impl @moonspec.World for Plans with fn configure(self, setup) {
  setup.given0("a private project journal", () => {
    self.steps = []
    self.cases.push(self.steps)
  })
  let completed : Ref[@server.InMemoryLiveRunStore?] = Ref(None)
  setup.when0("a person cites two completed runs", () => {
    self.steps.push(f => {
      let store = f.completed()
      completed.val = Some(store)
      let other = @app.LiveRunId("second")
      let start = @runs.LiveRunEvent::RunStarted(
        project=f.project,
        run_id=other,
        binding=@app.LiveRunBinding(
          level=Change,
          product=@app.RunProductRef("editor"),
        ),
        workflow=@app.WireWorkflowName("delivery"),
        workflow_digest=@app.WorkflowDigest("sha256:" + "2".repeat(64)),
        initial_triggers=[],
        stage=@app.WireStageId("deliver"),
        step=None,
        policy=None,
        started_at=f.now,
      )
      ignore(
        @server.LiveRunStore::append(store, f.project, other, NoStream, [
          start,
          RunCompleted(completed_at=f.now),
        ]),
      )
      let svc = f.service()
      for run in [f.run, other] {
        svc.catch_up(store, f.project, run)
      }
      let keys = f.review().observations
        .filter(o => o.record.fact is Completed)
        .map(o => o.record.key)
      @expect.expect(keys.length()).to_equal(2)
      let id = svc.suggest(
        f.project,
        f.policy.owner_access,
        ref_("history"),
        keys,
        claim=ref_("Compare prior releases"),
      )
      ignore(svc.decide_learning(f.project, f.policy.owner_access, id, Accept))
    })
  })
  setup.then0("the independent draft leaves both runs closed", () => {
    self.steps.push(f => {
      guard completed.val is Some(store) else { fail("missing source runs") }
      let runs = @server.LiveRunService(store~, now=() => f.now, publish=(_, _) => {
        ()
      })
      let who = f.policy.owner_access
      let id = f.service().learnings(f.project, who)[0].learning.id
      let result = f
        .service()
        .draft(
          runs,
          f.project,
          f.folder,
          who,
          ref_("history-plan"),
          Work(@app.WorkItemRef("task-1")),
          [id],
          content=content(),
        )
      @expect.expect(result.summary.binding.parent_run_id()).to_equal(None)
      for run in [f.run, @app.LiveRunId("second")] {
        let source = runs.show_live_run(
          { project: f.project, run_id: run, },
          f.folder,
        )
        @expect.expect(source.summary.status).to_equal(Completed)
        @expect.expect(source.summary.version).to_equal(2L)
      }
    })
  })
  setup.when0(
    "two distinct attempts fail and a reviewer dismisses the pattern",
    () => {
      self.steps.push(f => {
        let svc = f.service()
        svc.collect(f.project, [
          f.check("one"),
          f.check("one", source=Automation(ref_("retry"))),
        ])
        @expect.expect(svc.detect(f.project, pattern(f))).to_equal(None)
        svc.collect(f.project, [f.check("two")])
        guard svc.detect(f.project, pattern(f)) is Some(id) else {
          fail("missing proposal")
        }
        ignore(
          svc.decide_learning(f.project, f.policy.owner_access, id, Dismiss),
        )
      })
    },
  )
  setup.then0("replay retains the dismissal and a worker cannot accept it", () => {
    self.steps.push(f => {
      let svc = f.service()
      guard svc.detect(f.project, pattern(f)) is Some(id) else {
        fail("missing proposal")
      }
      let claims = svc.learnings(f.project, f.policy.owner_access)
      @expect.expect(claims.length()).to_equal(1)
      @expect.expect(claims[0].learning.status).to_equal(Dismissed)
      @expect.expect(claims[0].evidence.length()).to_equal(2)
      let denied = try {
        ignore(svc.decide_learning(f.project, f.policy.worker, id, Accept))
        false
      } catch {
        @server.ImprovementError::Denied => true
        err => raise err
      }
      @expect.expect(denied).to_equal(true)
    })
  })
  setup.when0("the reviewer merges a personal and an assisted claim", () => {
    self.steps.push(f => {
      let svc = f.service()
      let who = f.policy.owner_access
      let a = f.check("one")
      let b = f.check("two")
      svc.collect(f.project, [a, b])
      let first = svc.suggest(
        f.project,
        who,
        ref_("one"),
        [a.key],
        claim=ref_("First claim"),
      )
      let second = svc.suggest(f.project, who, ref_("two"), [b.key], agent=rows => {
        @expect.expect(rows.length()).to_equal(1)
        { claim: ref_("Second claim"), citations: [rows[0].record.key], }
      })
      let merged = svc.decide_learning(
        f.project,
        who,
        first,
        Merge(second, ref_("Merged claim")),
      )
      let approved = svc.decide_learning(f.project, who, merged, Accept)
      let successor = svc.decide_learning(
        f.project,
        who,
        approved,
        Refine(ref_("Amended")),
      )
      let history = f.service().learnings(f.project, who)
      @expect.expect(history.length()).to_equal(4)
      @expect.expect(history[2].learning.status).to_equal(Accepted)
      @expect.expect(history[2].evidence.length()).to_equal(2)
      @expect.expect(history[3].learning.id).to_equal(successor)
      @expect.expect(history[3].learning.status).to_equal(Pending)
    })
  })
  setup.then0("an agent cannot add a hidden citation or see revoked evidence", () => {
    self.steps.push(f => {
      let who = f.policy.owner_access
      let mut calls = 0
      for hide in [false, true] {
        f.current = Some(policy(f.project, f.run, hide_ci=hide))
        let denied = try {
          ignore(
            f
            .service()
            .suggest(f.project, who, ref_("extra"), [f.check("one").key], agent=_ => {
              calls += 1
              { claim: ref_("Invented"), citations: [f.check("missing").key], }
            }),
          )
          false
        } catch {
          @server.ImprovementError::Denied => true
          err => raise err
        }
        @expect.expect(denied).to_equal(true)
      }
      @expect.expect(calls).to_equal(1)
      @expect.expect(f.service().learnings(f.project, who).length()).to_equal(0)
    })
  })
  setup.when0("a person drafts directly and with assistance in both contexts", () => {
    self.steps.push(f => {
      let store = @server.InMemoryLiveRunStore(now=() => f.now)
      let runs = @server.LiveRunService(store~, now=() => f.now, publish=(_, _) => {
        ()
      })
      let parent = f.parent(runs)
      let accepted = f.accept()
      let who = f.policy.owner_access
      let mut calls = 0
      for
        i, start in [
          @server.PlanStart::Child(f.run, parent.summary.version),
          Product(@app.RunProductRef("editor")),
        ] {
        for assisted in [false, true] {
          for _ in 0..<2 {
            let request = ref_("draft-\{i}-\{assisted}")
            let result = if assisted {
              f
              .service()
              .draft(
                runs,
                f.project,
                f.folder,
                who,
                request,
                start,
                [accepted],
                agent=claims => {
                  calls += 1
                  @expect.expect(claims[0].learning.id).to_equal(accepted)
                  { content: content(), revisions: [accepted], }
                },
              )
            } else {
              f
              .service()
              .draft(
                runs,
                f.project,
                f.folder,
                who,
                request,
                start,
                [accepted],
                content=content(),
              )
            }
            let plan = f
              .service()
              .plan(runs, f.project, who, result.summary.run_id)
            @expect.expect(plan.start).to_equal(start)
            @expect.expect(plan.content).to_equal(content())
            @expect.expect(result.summary.stage.to_string()).to_equal("draft")
            @expect.expect(result.summary.version).to_equal(1L)
            @expect.expect(result.summary.binding.parent_run_id()).to_equal(
              if i == 0 {
                Some(f.run)
              } else {
                None
              },
            )
          }
        }
      }
      @expect.expect(calls).to_equal(2)
      @expect.expect(
        @server.LiveRunStore::list_project_runs(store, f.project).length(),
      ).to_equal(5)
    })
  })
  setup.then0("stale parents and revoked requests cannot add a run", () => {
    self.steps.push(f => {
      let store = @server.InMemoryLiveRunStore(now=() => f.now)
      let runs = @server.LiveRunService(store~, now=() => f.now, publish=(_, _) => {
        ()
      })
      let parent = f.parent(runs)
      let who = f.policy.owner_access
      let id = f.service().learnings(f.project, who)[0].learning.id
      let stale = try {
        ignore(
          f
          .service()
          .draft(
            runs,
            f.project,
            f.folder,
            who,
            ref_("stale"),
            Child(f.run, parent.summary.version + 1L),
            [id],
            content=content(),
          ),
        )
        false
      } catch {
        @server.Refusal(msg) => msg.contains("Refresh the parent")
        err => raise err
      }
      @expect.expect(stale).to_equal(true)
      f.offline = true
      let missing = try {
        ignore(
          f
          .service()
          .draft(
            runs,
            f.project,
            f.folder,
            who,
            ref_("missing"),
            Work(@app.WorkItemRef("task-1")),
            [id],
            agent=_ => fail("An agent received unavailable evidence"),
          ),
        )
        false
      } catch {
        @server.ImprovementError::Denied => true
        err => raise err
      }
      @expect.expect(missing).to_equal(true)
      f.offline = false
      let denied = try {
        ignore(
          f
          .service()
          .draft(
            runs,
            f.project,
            f.folder,
            who,
            ref_("revoked"),
            Work(@app.WorkItemRef("task-1")),
            [id],
            agent=_ => {
              f.current = None
              { content: content(), revisions: [id], }
            },
          ),
        )
        false
      } catch {
        @server.ImprovementError::Denied => true
        err => raise err
      }
      @expect.expect(denied).to_equal(true)
      @expect.expect(
        @server.LiveRunStore::list_project_runs(store, f.project).length(),
      ).to_equal(1)
    })
  })
}

///|
async test "reviewed plans retain citations, decisions and one run per request" {
  let cases = []
  @moonspec.run_or_fail(
    () => Plans::{ cases, steps: [], },
    @moonspec.RunOptions([File("improvements-acceptance/plans.feature")]),
  )
  @expect.expect(cases.length()).to_equal(4)
  for steps in cases {
    @expect.expect(steps.length()).to_equal(2)
    isolated(f => {
      for step in steps {
        step(f)
      }
    })
  }
}
