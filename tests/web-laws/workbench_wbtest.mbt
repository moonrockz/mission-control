///|
fn workbench_projects() -> (@state.Model, @app.ProjectId, @app.ProjectId) {
  let project = make_project_id(1U)
  let other = make_project_id(2U)
  let p : @app.Project = {
    id: project,
    title: try! @app.ProjectTitle("checks"),
    caption: None,
    name: "checks",
    demo: false,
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
    ProjectsListed([
      p,
      {
        ..p,
        id: other,
        title: try! @app.ProjectTitle("second"),
        name: "second",
        path: "/second",
      },
    ]),
  )

  (listed, project, other)
}

///|
test "law: a later project selection or refresh invalidates both plan links and approval" {
  @expect.for_all(
    (seed : PersonaSeqSeed) => {
      let (listed, project, other) = workbench_projects()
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

///|
test "law: a wave cannot absorb another outcome that travelled in the same packet" {
  @expect.for_all(
    (seed : PersonaSeqSeed) => {
      let name = "wave-" + seed.s.to_string()
      let wave : @app.FeedbackRow = {
        kind: Wave,
        id: "group",
        title: name,
        detail: "",
        state: "Grouped",
        action: None,
        fields: [
          { name: "wave", value: name, },
          { name: "evidence", value: "note", },
        ],
      }
      let note = { ..wave, kind: Observation, id: "note", fields: [], }
      let claim = {
        ..wave,
        kind: Claim,
        id: "revision",
        fields: [{ name: "evidence", value: "note", }],
      }
      let first = {
        ..wave,
        kind: IntentLink,
        id: "one",
        state: "Ready",
        fields: [
          { name: "learning", value: "revision", },
          { name: "handoff", value: "packet", },
        ],
      }
      let other = {
        ..first,
        id: "two",
        fields: [
          { name: "learning", value: "different", },
          { name: "handoff", value: "packet", },
        ],
      }
      let handoff = {
        ..wave,
        kind: Handoff,
        id: "packet",
        fields: [{ name: "outcomes", value: "one,two", }],
      }
      let check = {
        ..wave,
        kind: Attempt,
        id: "result",
        fields: [{ name: "outcome", value: "one", }],
      }
      let hidden = {
        ..check,
        id: "different-result",
        fields: [
          { name: "outcome", value: "two", },
          { name: "evidence", value: "note", },
        ],
      }
      let whole = {
        ..wave,
        kind: Delivery,
        id: "shared",
        fields: [{ name: "handoff", value: "packet", }],
      }
      let own = {
        ..whole,
        id: "for-one",
        fields: ReadOnlyArray::from_array(
          [..whole.fields, { name: "outcome", value: "one", }],
        ),
      }
      let sibling = {
        ..whole,
        id: "for-two",
        fields: ReadOnlyArray::from_array(
          [..whole.fields, { name: "outcome", value: "two", }],
        ),
      }
      let all = [
        wave, note, claim, first, other, handoff, check, hidden, whole, own, sibling,
      ]
      if seed.s % 2UL == 0UL {
        all[0] = hidden
        all[7] = wave
      }
      let rows = ReadOnlyArray::from_array(all)
      let selected = @state.feedback_in_wave(rows, name)
      @expect.expect(selected.length()).to_equal(8)
      @expect.expect(
        selected.contains(whole) &&
        selected.contains(own) &&
        !selected.contains(sibling),
      ).to_equal(true)
      @expect.expect(selected.contains(other) || selected.contains(hidden)).to_equal(
        false,
      )
      @expect.expect(@state.feedback_in_wave(rows, "")).to_equal(rows)
      @expect.expect(@state.feedback_in_wave(rows, "missing").length()).to_equal(
        0,
      )
    },
    count=32U,
    max_size=8U,
    seed=0x57415646UL,
  )
}

///|
test "law: a changed or abandoned preview cannot dispatch, including a late response" {
  @expect.for_all(
    (seed : PersonaSeqSeed) => {
      let (listed, project, _) = workbench_projects()
      let (opened, _) = @state.step(listed, Improvements(Open(project, None)))
      let read = opened.improvements.pending[0]
      let reply : @app.ImprovementReport = {
        project,
        operation: Overview,
        request: read.request,
        preview: None,
        rows: [],
        feedback: [],
      }
      let (loaded, _) = @state.step(
        opened,
        Improvements(Returned(read, Ok(reply))),
      )
      let (draft, _) = @state.step(
        loaded,
        Improvements(
          Fill(PreviewHandoff, [
            { name: "outcomes", value: "a", },
            { name: "destination", value: "desk", },
            { name: "steps", value: "open", },
          ]),
        ),
      )
      let (busy, _) = @state.step(draft, Improvements(Send))
      let request = busy.improvements.pending[0]
      let key = "a".repeat(64)
      let preview : @app.FeedbackRow = {
        kind: Preview,
        id: key,
        title: "desk",
        detail: "",
        state: "Manual",
        action: None,
        fields: [],
      }
      let report = {
        ..reply,
        operation: PreviewHandoff,
        request: request.request,
        preview: Some(try! @app.RevisionId(key)),
        feedback: [preview],
      }
      let (ready, _) = @state.step(
        busy,
        Improvements(Returned(request, Ok(report))),
      )
      @expect.expect(ready.improvements.approval()).to_equal(
        Some(AuthorizeHandoff),
      )
      let change : @state.WorkbenchMsg = match seed.s % 4UL {
        0UL => Browse(History, None)
        1UL => FilterWave("other")
        2UL => Edit("destination", "different")
        _ => Reload
      }
      let (stale, _) = @state.step(ready, Improvements(change))
      let (late, _) = @state.step(
        stale,
        Improvements(Returned(request, Ok(report))),
      )
      let (forged, _) = @state.step(
        late,
        Improvements(Fill(AuthorizeHandoff, [{ name: "preview", value: key, }])),
      )
      let (_, fx) = @state.step(forged, Improvements(Confirm))
      @expect.expect(forged.improvements.approval()).to_equal(None)
      @expect.expect(forged.improvements.verb == AuthorizeHandoff).to_equal(
        false,
      )
      @expect.expect(fx.iter().any(e => e is Call(ImprovementCall(_)))).to_equal(
        false,
      )
    },
    count=32U,
    max_size=8U,
    seed=0x57415647UL,
  )
}

///|
test "law: a report keeps the source separate and cannot be submitted twice or restored by a late reply" {
  @expect.for_all(
    (seed : PersonaSeqSeed) => {
      let (listed, project, other) = workbench_projects()
      let (opened, _) = @state.step(listed, Improvements(Open(project, None)))
      let (read, _) = @state.step(
        opened,
        Improvements(
          Returned(opened.improvements.pending[0], Err("unavailable")),
        ),
      )
      let (dialog, _) = @state.step(read, ActionChosen(CaptureFeedback))
      let (edited, _) = @state.step(
        dialog,
        Improvements(CaptureEdit("text", "Observed " + seed.s.to_string())),
      )
      let (moved, _) = @state.step(edited, Improvements(CaptureProject(other)))
      guard moved.dialog is FeedbackDialog(draft) else {
        fail("Expected an editable feedback draft")
      }
      @expect.expect(draft.value("context")).to_equal(
        "checks · Processes · Improvements",
      )
      let (back, _) = @state.step(moved, CloseDialog)
      @expect.expect(back.strip).to_equal(opened.strip)
      @expect.expect(back.improvements).to_equal(read.improvements)
      let (sent, _) = @state.step(moved, Improvements(CaptureSend))
      let (_, dup) = @state.step(sent, Improvements(CaptureSend))
      @expect.expect(dup.iter().any(e => e is Call(ImprovementCall(_)))).to_equal(
        false,
      )
      if sent.dialog is FeedbackDialog({ pending: Some(input), .. }) {
        @expect.expect(input.project).to_equal(other)
        let (lost, _) = @state.step(sent, ConnectionChanged(Reconnecting))
        let (late, _) = @state.step(
          lost,
          Improvements(
            Returned(
              input,
              Ok({
                project: other,
                operation: Feedback,
                request: input.request,
                preview: None,
                rows: [],
                feedback: [],
              }),
            ),
          ),
        )
        @expect.expect(late.improvements.report(other)).to_equal(None)
        @expect.expect(
          late.improvements.recovery.contains((other, input.request)),
        ).to_equal(true)
      } else {
        @expect.expect(false).to_equal(true)
      }
    },
    count=16U,
    max_size=6U,
    seed=0x57415648UL,
  )
}
