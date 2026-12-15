///|
test "law: a later project selection or refresh invalidates both plan links and approval" {
  @expect.for_all(
    (seed : PersonaSeqSeed) => {
      let project = make_project_id(1U)
      let other = make_project_id(2U)
      let p : @app.Project = {
        id: project,
        title: try! @app.ProjectTitle("checks"),
        caption: None,
        name: "checks",
        registration: None,
        parent: None,
        backend: @app.BackendId::git(),
        path: "/checks",
        folder: Present,
        added: @app.UnixMillis::zero(),
        opened: None,
      }
      let initial = @state.Model(
        surface=Browser,
        instance=try! @app.InstanceName("review"),
        primary_sidebar=Shown,
        window=Wide,
      )
      let (connected, _) = @state.step(initial, ConnectionChanged(Connected))
      let (listed, _) = @state.step(
        connected,
        ProjectsListed([p, { ..p, id: other, name: "second", path: "/second", }]),
      )
      let (opened, _) = @state.step(
        listed,
        Improvements(Open(project, Some("plan"))),
      )
      let request = opened.improvements.pending[0]
      let plan : @app.ImprovementItem = {
        kind: Plan,
        id: "plan",
        title: "Child",
        detail: "Accepted evidence",
        run: Some(try! @app.LiveRunId("plan")),
        next: Some("Submit"),
        waiting: false,
        trial: None,
        parent: Some(try! @app.LiveRunId("alpha")),
        state: Some("draft"),
        version: Some("1"),
      }
      let independent = {
        ..plan,
        id: "independent",
        title: "Work item",
        run: Some(try! @app.LiveRunId("independent")),
        parent: None,
        waiting: true,
        next: Some("Owner"),
      }
      let reply : @app.ImprovementReport = {
        project,
        operation: Overview,
        request: request.request,
        preview: None,
        rows: [plan, independent],
        feedback: [],
      }
      let (seen, _) = @state.step(
        opened,
        Improvements(Returned(request, Ok(reply))),
      )
      @expect.expect(seen.improvements.selected).to_equal(Some("plan"))
      @expect.expect(
        seen.improvements.report(project).unwrap().rows.map(r => {
          (r.waiting, r.parent)
        }),
      ).to_equal([(false, plan.parent), (true, None)])
      let (pending, _) = @state.step(seen, Improvements(Reload))
      let req = pending.improvements.pending[0]
      let (cleared, _) = @state.step(
        pending,
        Improvements(Returned(req, Err("Access unavailable"))),
      )
      let (late, _) = @state.step(
        cleared,
        Improvements(Returned(request, Ok(reply))),
      )
      @expect.expect(late.improvements.reports.length()).to_equal(0)
      let (form, _) = @state.step(
        late,
        Improvements(
          Fill(PreviewPromotion, [{ name: "trial", value: "a".repeat(64), }]),
        ),
      )
      let (busy, _) = @state.step(form, Improvements(Send))
      let input = busy.improvements.pending[0]
      let impact = {
        ..reply,
        request: input.request,
        operation: PreviewPromotion,
        preview: Some(try! @app.RevisionId("b".repeat(64))),
      }
      let (ready, _) = @state.step(
        busy,
        Improvements(Returned(input, Ok(impact))),
      )
      @expect.expect(ready.improvements.approval()).to_equal(
        Some(ApprovePromotion),
      )
      let action : @state.WorkbenchMsg = match seed.s % 3UL {
        0UL => Open(other, None)
        1UL => Edit("trial", seed.s.to_string())
        _ => Leave
      }
      let (sent, _) = @state.step(ready, Improvements(Confirm))
      let id = sent.improvements.pending[0].request
      let (lost, _) = @state.step(sent, ConnectionChanged(Reconnecting))
      @expect.expect(lost.improvements.pending.length()).to_equal(0)
      @expect.expect(lost.improvements.reports.length()).to_equal(0)
      let (back, _) = @state.step(lost, ConnectionChanged(Connected))
      @expect.expect(back.improvements.recovery.contains((project, id))).to_equal(
        true,
      )
      let (changed, _) = @state.step(ready, Improvements(action))
      let (stale, _) = @state.step(
        changed,
        Improvements(Returned(input, Ok(impact))),
      )
      let (_, effects) = @state.step(stale, Improvements(Confirm))
      @expect.expect(stale.improvements.approval()).to_equal(None)
      @expect.expect(effects.iter().any(e => e is Call(ImprovementCall(_)))).to_equal(
        false,
      )
    },
    count=30U,
    max_size=8U,
    seed=0x57415645UL,
  )
}
