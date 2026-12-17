///|
async test "approved draft actions use the same two starts and reconcile a lost receipt after restart" {
  for (child, revoke) in [(true, false), (false, false), (true, true)] {
    with_case(c => {
      let ws = install_host_workflow(c.folder)
      let project = c.add(ws.to_string()).project.id
      let run = @app.LiveRunId("parent")
      let checks = ControlledChecks()
      checks.configure(
        project,
        run,
        improvements=true,
        audit_worker=true,
        workflow="product-lifecycle",
      )
      guard checks.owner is Some(owner) else { fail("missing owner") }
      let host = { ..checks.host(ws), evidence_available: (_, _) => true, }
      let runtime = TriggerRuntime(c.app, host)
      let svc = runtime.improvements
      let ref_ = @evidence.Reference("first")
      let key : @evidence.Key = {
        project,
        source: Ci(@evidence.Reference("pull-request")),
        subject: Run(run),
        occurrence: ref_,
      }
      svc.collect(project, [
        {
          key,
          at: (c.app.now)(),
          evidence: ref_,
          fact: ChecksChanged(Failed),
          trial: None,
        },
      ])
      let id = svc.suggest(
        project,
        owner,
        ref_,
        [key],
        claim=@evidence.Reference("Repeated checks"),
      )
      ignore(svc.decide_learning(project, owner, id, Accept))
      let mode = if child {
        "mode: child, target: current"
      } else {
        "mode: independent, target: {product: editor}"
      }
      let yaml =
        $|workflow: product-lifecycle
        $|initial: improve
        $|stages:
        $|  - id: improve
        $|    workflows: [improvement-v1]
        $|triggers:
        $|  - id: start
        $|    on: {event: run.started}
        $|    action: {kind: draft_improvement, \{mode}, learnings: [\{id.text}], change: raise, measure: retries}
        $|    policy: automatic
      @fs.write_file(
        ws
        .child(".mission-control")
        .child("workflows")
        .child("host-flow.yaml")
        .to_string(),
        yaml,
        create_mode=CreateOrTruncate,
      )
      ignore(
        c.call(@app.start_live_run, {
          ..host_start(project, run),
          workflow: @app.WireWorkflowName("product-lifecycle"),
          stage: @app.WireStageId("improve"),
        }),
      )
      let observer = TriggerObserver(
        runtime.ports(),
        c.app.live_runs.store.val,
        @core.FolderPath(c.app.folder.path(), test_platform()),
        c.app.machine,
        roots=() => [ws],
      )
      observer.poll((c.app.now)())
      let service = runtime.service
      guard service.reserve_next(project) is Some(attempt) else {
        fail("missing request")
      }
      let req = attempt.request
      let scope = req.scope()
      ignore(
        service.transact(project, _ => Some(Controlled(scope, true, req.id))),
      )
      assert_true(service.dispatch(project, req.id) is None)
      ignore(
        service.transact(project, _ => Some(Controlled(scope, false, req.id))),
      )
      let session = runtime.session(View("trusted"))
      let person = { ..service, access: Some(session.access), }
      let grant = if revoke {
        Some(
          person.grant_trigger(
            project,
            run,
            req.rule.id,
            req.rule.revision,
            @app.RevisionId("3".repeat(64)),
            @app.UnixMillis(2999999998000L),
          ),
        )
      } else {
        ignore(service.dispatch(project, req.id))
        let tx = service.transact(project, _ => None)
        guard tx.view.consent(req.id) is Some(prior) else {
          fail("draft needs approval")
        }
        person.answer_trigger(project, req.id, prior.review.payload, Approve)
        None
      }
      guard service.drafts is Some(adapter) else { fail("missing adapter") }
      let original = checks.policy
      checks.policy = None
      assert_true(service.dispatch(project, req.id) is None)
      assert_eq(
        c.app.live_runs.store.val.list_project_runs(project).length(),
        1,
      )
      checks.policy = original
      let authorized = service.transact(project, _ => None).view
      let draft = if child {
        let started = service.live_transaction(project, run, (ledger, _) => {
          guard runtime.access.dispatch_for(
              project,
              run,
              req.rule,
              Some(req),
              (c.app.now)(),
            )
            is Some(dispatch) else {
            fail("missing dispatch")
          }
          dispatch.event(req, ledger.consent(req.id), ledger~)
        })
        guard started.view.attempt(req.id)
          is Some({ status: Started, generation, .. }) else {
          fail("missing start")
        }
        if grant is Some(id) {
          person.revoke_trigger(project, id)
          let denied = try {
            ignore(adapter.invoke(project, req, authorized, generation))
            false
          } catch {
            Refusal(msg) => msg.contains("current draft request")
            err => raise err
          }
          assert_true(denied)
          assert_eq(
            c.app.live_runs.store.val.list_project_runs(project).length(),
            1,
          )
          return
        }
        let result = adapter.invoke(project, req, authorized, generation)
        let restarted = TriggerRuntime(c.app, host)
        guard restarted.service.recover(project, req.id)
          is Some({ status: Closed(Draft(recovered)), .. }) else {
          fail("no receipt")
        }
        assert_eq(result.summary.run_id, recovered)
        recovered
      } else {
        guard service.dispatch(project, req.id)
          is Some({ status: Closed(Draft(created)), .. }) else {
          fail("no draft")
        }
        created
      }
      let plan = svc.plan(c.app.live_runs, project, owner, draft)
      guard TriggerRuntime(c.app, host).service.drafts is Some(restored) else {
        fail("missing host")
      }
      @expect.expect(restored.cause(project, draft)).to_equal(
        FromAttempt(req.id),
      )
      @expect.expect(plan.origin).to_equal(Trigger(run))
      @expect.expect(plan.request.text).to_equal(req.id.text)
      let (summary, _) = c.app.live_runs.trigger_run(project, draft)
      @expect.expect(summary.binding.parent_run_id()).to_equal(
        if child {
          Some(run)
        } else {
          None
        },
      )
      @expect.expect(summary.stage.to_string()).to_equal("draft")
      let allowed = Ref(true)
      let live = c.app.live_runs
      live.before_lock_hook.val = Some(_ => allowed.val = false)
      let refused = try {
        ignore(
          live.advance_checked(
            {
              project,
              run_id: draft,
              expected_version: Some(summary.version),
              action: AdvanceStage(
                stage=@app.WireStageId("trial-decision"),
                step=None,
                gate_satisfied=None,
              ),
            },
            ws,
            () => allowed.val,
          ),
        )
        false
      } catch {
        Refusal(message) => message.contains("Draft access")
        err => raise err
      }
      live.before_lock_hook.val = None
      assert_true(refused && !allowed.val)
      let (unchanged, _) = live.trigger_run(project, draft)
      assert_eq(unchanged.version, summary.version)
      assert_true(service.dispatch(project, req.id) is None)
      assert_eq(
        c.app.live_runs.store.val.list_project_runs(project).length(),
        2,
      )
      let recipient : @execution.Recipient = {
        run: draft,
        rule: req.rule.id,
        revision: req.rule.revision,
        source: req.rule.source,
        conditions: Match,
      }
      let history = @execution.replay([
        BoundLive(draft, @execution.Reference("improvement-v1"), 1L, [req.rule]),
        Received(req.observation, [recipient]),
        Evaluated(@execution.Reference("trigger-2-0"), (c.app.now)()),
      ])
      guard history.lookup(recipient, req.observation.occurrence)
        is Some(recursive_id) &&
        history.attempt(recursive_id) is Some(nested) else {
        fail("missing recursive request")
      }
      let recursive = try {
        ignore(adapter.invoke(project, nested.request, history, 1L))
        false
      } catch {
        ImprovementError::Denied => true
        err => raise err
      }
      assert_true(recursive)
    })
  }
}
