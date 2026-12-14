// MoonSpec's synchronous steps collect an ordered program for each world.
// Execute each program with new services sharing only its private folder.

///|
priv struct World {
  cases : Array[Array[async (Fixture) -> Unit]]
  mut steps : Array[async (Fixture) -> Unit]
  mut ids : ReadOnlyArray[@execution.Reference]
}

///|
impl @moonspec.World for World with fn configure(self, setup) {
  setup.given0("a private project journal", () => {
    self.steps = []
    self.cases.push(self.steps)
  })
  setup.when0(
    "two workers report the same crossing and stop after one reservation",
    () => {
      self.steps.push(f => {
        let rules : ReadOnlyArray[@execution.Rule] = [
          rule("check", RunCheck(token("lint"))),
          rule("task", CreateActionItem("Review scope")),
        ]
        let a = f.service()
        let b = f.service()
        a.bind(project(), run_id(), token("flow"), 1L, Confirmed(rules))
        let recipients = rules.map(r => recipient(r))
        let receipts = []
        @async.with_task_group(group => {
          for worker in [a, b] {
            group.spawn_bg(() => {
              receipts.push(worker.handoff(project(), crossing(), recipients))
            })
          }
        })
        @expect.expect(receipts.length()).to_equal(2)
        @expect.expect(receipts[0]).to_equal(receipts[1])
        self.ids = receipts[0]
        ignore(b.reserve_next(project()))
        @expect.expect(f.statuses()).to_equal([Reserved])
      })
    },
  )
  setup.then0("a new worker completes both rules once", () => {
    self.steps.push(f => {
      let worker = f.service()
      ignore(worker.reserve_next(project()))
      @expect.expect(worker.reserve_next(project())).to_equal(None)
      for id in self.ids {
        @async.with_task_group(group => {
          for _ in 0..<2 {
            group.spawn_bg(() => ignore(f.service().dispatch(project(), id)))
          }
        })
      }
      @expect.expect(f.statuses()).to_equal([
        Closed(Check(true, token("report"))),
        Closed(Item(self.ids[1])),
      ])
      @expect.expect(worker.history(project())[1].attention()).to_equal(
        Some(ActionItem("Review scope")),
      )
      worker.resolve(project(), self.ids[1], token("resolved"))
      let history = f.service().history(project())
      @expect.expect_all(s => {
        s.expect(f.calls).to_equal(1)
        s.expect(history[0].writes.length()).to_equal(1)
        s.expect(history[1].resolution).to_equal(Some(token("resolved")))
        s.expect(history[1].attention()).to_equal(None)
      })
    })
  })
  setup.when0("an issue provider loses its reply", () => {
    self.steps.push(f => {
      self.ids = f.queue([
        rule("issue", OpenIssue(token("project"), "Review"), policy=Approval),
      ])
      @expect.expect(f.statuses()).to_equal([Pending])
      f.decision = Wait(token("ask"))
      ignore(f.service().dispatch(project(), self.ids[0]))
      @expect.expect(f.calls).to_equal(0)
      f.decision = Allow(token("approved"))
      ignore(f.service().dispatch(project(), self.ids[0]))
      @expect.expect(f.statuses()).to_equal([Uncertain])
    })
  })
  setup.then0(
    "recovery waits for evidence and rechecks permission before a retry",
    () => {
      self.steps.push(f => {
        let id = self.ids[0]
        ignore(f.service().recover(project(), id))
        ignore(f.service().dispatch(project(), id))
        @expect.expect(f.calls).to_equal(1)
        @expect.expect(f.statuses()).to_equal([Uncertain])
        f.evidence = SafeToRetry(token("verified-no-effect"))
        ignore(f.service().recover(project(), id))
        f.decision = Unavailable
        ignore(f.service().dispatch(project(), id))
        @expect.expect(f.statuses()).to_equal([Reserved])
        @expect.expect(f.calls).to_equal(1)
        f.decision = Allow(token("new-authority"))
        ignore(f.service().dispatch(project(), id))
        ignore(f.service().recover(project(), id))
        @expect.expect(f.statuses()).to_equal([
          Closed(Issue(token("issue-2"), token("receipt"))),
        ])
        @expect.expect(f.calls).to_equal(2)
      })
    },
  )
  setup.when0("an owner pauses during the first check", () => {
    self.steps.push(f => {
      let rules : ReadOnlyArray[@execution.Rule] = [
        rule("check", RunCheck(token("lint")), policy=Approval),
      ]
      let first = f.queue(rules)
      self.ids = f.queue(rules, index=2)
      f.on_call = () => {
        let in_flight = f
          .service()
          .control(
            project(),
            { workflow: token("flow"), rule: token("check"), },
            pause=true,
          )
        @expect.expect(in_flight.length()).to_equal(1)
        @expect.expect(in_flight[0].status).to_equal(Started)
      }
      ignore(f.service().dispatch(project(), first[0]))
    })
  })
  setup.then0(
    "the running check finishes and the stale queue closes on resume",
    () => {
      self.steps.push(f => {
        let scope : @execution.Scope = {
          workflow: token("flow"),
          rule: token("check"),
        }
        @expect.expect(f.service().paused(project(), scope)).to_equal(true)
        ignore(f.service().dispatch(project(), self.ids[0]))
        @expect.expect(f.statuses()).to_equal([
          Closed(Check(true, token("report"))),
          Pending,
        ])
        f.condition = Cleared
        ignore(f.service().control(project(), scope, pause=false))
        ignore(f.service().dispatch(project(), self.ids[0]))
        @expect.expect(f.statuses()).to_equal([
          Closed(Check(true, token("report"))),
          Closed(Obsolete),
        ])
        @expect.expect(f.calls).to_equal(1)
      })
    },
  )
  setup.when0("the delivery manager reviews four crossings", () => {
    self.steps.push(f => {
      let replies : Array[Json] = [
        { "verdict": "continue", "reason": "Ready" },
        { "verdict": "cut_scope", "reason": "Split" },
        {
          "verdict": "ask_owner",
          "reason": "Choice",
          "question": "Keep the guide?",
        },
        { "verdict": "ask_owner", "reason": "Choice" },
      ]
      let text =
        #|id: review
        #|on: {event: run.budget_exceeded, budget: commits}
        #|action: {kind: enlist_agent, role: delivery-manager}
        #|policy: automatic
      let declared = @workflows.Trigger::parse(text)
      let identity = @workflows.TriggerIdentity(
        @rdf.Iri(project().to_string()),
        @workflows.WorkflowName("budget"),
        declared.id,
      )
      let pinned = @server.project_trigger(identity, declared)
      for i, reply in replies {
        f.response = reply
        f.resuming = i > 0
        let ids = f.queue([pinned], index=i)
        ignore(f.service().dispatch(project(), ids[0]))
      }
    })
  })
  setup.then0("the run has three verdicts and an invalid response", () => {
    self.steps.push(f => {
      let history = f.service().history(project())
      @expect.expect(history.length()).to_equal(4)
      @expect.expect_all(s => {
        s
        .expect(history[0].status is Closed(Role(_, Continue("Ready"))))
        .to_equal(true)
        s
        .expect(history[1].status is Closed(Role(_, CutScope("Split"))))
        .to_equal(true)
        s
        .expect(
          history[2].status
          is Closed(Role(_, AskOwner("Choice", "Keep the guide?"))),
        )
        .to_equal(true)
        s
        .expect(history[2].attention())
        .to_equal(Some(Answer("Keep the guide?")))
        s.expect(history[3].status).to_equal(Closed(InvalidResponse))
        s
        .expect(history[2].request.observation.inputs)
        .to_equal(crossing().inputs)
        s.expect(f.calls).to_equal(4)
      })
      @expect.expect(history[0].attention()).to_equal(None)
      @expect.expect(history[1].attention()).to_equal(
        Some(ActionItem("Review the scope of this run.")),
      )
      f
      .service()
      .resolve(project(), history[1].request.id, token("scope-reviewed"))
      @expect.expect(f.service().history(project())[1].attention()).to_equal(
        None,
      )
      f.service().resolve(project(), history[2].request.id, token("answer"))
      @expect.expect(f.service().history(project())[2].attention()).to_equal(
        None,
      )
    })
  })
  setup.when0("the second selected run changes after the preview", () => {
    self.steps.push(f => {
      let rules : ReadOnlyArray[@execution.Rule] = [
        rule("check", RunCheck(token("lint"))),
        rule("item", CreateActionItem("Stay")),
      ]
      let changed : ReadOnlyArray[@execution.Rule] = [
        rule("check", RunCheck(token("lint")), rev="B"),
        rules[1],
      ]
      self.ids = f.queue(rules)
      let service = f.service()
      let second = run_id(name="second")
      service.bind(project(), second, token("flow"), 1L, Confirmed(rules))
      service.advance(project(), run_id(), 4L, Active)
      guard service.current(project(), run_id()) is Some(one) &&
        service.current(project(), second) is Some(two) else {
        fail("missing snapshot")
      }
      service.advance(project(), second, 2L, Active)
      ignore(
        service.control(
          project(),
          { workflow: token("flow"), rule: token("check"), },
          pause=true,
        ),
      )
      let results = service.adopt(
        project(),
        [{ before: one, after: changed, }, { before: two, after: changed, }],
        _ => changed,
      )
      @expect.expect(results).to_equal([Adopted, Stale])
      service.bind(project(), run_id(), token("flow"), 1L, Confirmed(rules))
      service.bind(
        project(),
        run_id(name="third"),
        token("flow"),
        1L,
        Confirmed(changed),
      )
    })
  })
  setup.then0("only the first run adopts and its old queue closes", () => {
    self.steps.push(f => {
      let service = f.service()
      guard service.current(project(), run_id()) is Some(one) &&
        service.current(project(), run_id(name="second")) is Some(two) &&
        service.current(project(), run_id(name="third")) is Some(three) else {
        fail("missing snapshot")
      }
      @expect.expect_all(s => {
        s.expect(one.rules).to_equal(three.rules)
        s.expect(one.rules[0].canonical).to_equal(Some("pinned-check-B"))
        s.expect(two.rules[0].revision).to_equal(token("A"))
        s.expect(one.baseline(token("check"))).to_equal(Some(5L))
        s.expect(one.baseline(token("item"))).to_equal(Some(1L))
      })
      @expect.expect(f.statuses()).to_equal([Closed(Obsolete), Reserved])
      let ids = service.handoff(project(), crossing(index=2), [
        recipient(one.rules[0]),
        recipient(two.rules[0], run=two.run),
      ])
      for id in ids {
        ignore(service.reserve_next(project()))
        ignore(service.dispatch(project(), id))
      }
      @expect.expect(f.calls).to_equal(0)
    })
  })
}

///|
async test "trigger execution with real private storage" {
  let cases = []
  @moonspec.run_or_fail(
    () => World::{ cases, steps: [], ids: [], },
    @moonspec.RunOptions([
      File("triggers-acceptance/execution/execution.feature"),
    ]),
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
