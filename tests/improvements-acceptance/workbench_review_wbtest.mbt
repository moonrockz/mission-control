///|
async test "the workbench requires an independent human decision before dispatching issue closure" {
  isolated(f => {
    let c = f.trial_case("issue")
    let t = c.start()
    let id = c.queue(t, 0, "effect")
    ignore(c.execution().dispatch(f.project, id))
    let workbench = @server.ImprovementWorkbench(
      c.trials(),
      @server.ImprovementPorts(issues=c),
    )
    let stopped = f.command(workbench, "stop", CancelTrial, [
      ("trial", t.id.to_string()),
    ])
    @expect.expect(stopped.rows.iter().any(r => r.kind == Effect && r.waiting)).to_equal(
      true,
    )
    let effect = c.report(t).results[0].effect.unwrap()
    c.grant(effects=[effect])
    let args = [("trial", t.id.to_string()), ("attempt", id.text)]
    let allowed = f.command(workbench, "decision", ApproveClosure, args)
    @expect.expect(
      allowed.rows
      .iter()
      .any(r => r.kind == Effect && r.state == Some("approved")),
    ).to_equal(true)
    @expect.expect(c.closed.length()).to_equal(0)
    let done = f.command(workbench, "dispatch", CloseIssue, args)
    @expect.expect(
      done.rows.iter().any(r => r.kind == Effect && r.state == Some("closed")),
    ).to_equal(true)
    ignore(f.command(workbench, "dispatch", CloseIssue, args))
    @expect.expect(c.closed.length()).to_equal(1)
  })
}

///|
async test "an owner who lost citation access can still stop an active trial without seeing the report" {
  isolated(f => {
    let c = f.trial_case("check")
    let trial = c.start()
    let svc = @server.ImprovementWorkbench(
      c.trials(),
      @server.ImprovementPorts(),
    )
    c.grant(hide_ci=true)
    let restricted = f.command(svc, "limited", Overview, [])
    let t = restricted.rows.iter().find_first(r => r.kind == Trial).unwrap()
    @expect.expect(t.id).to_equal(trial.id.to_string())
    @expect.expect(t.next).to_equal(Some("Cancel trial"))
    @expect.expect(
      restricted.rows.iter().any(r => r.kind is (Plan | Participant | Learning)),
    ).to_equal(false)
    ignore(f.command(svc, "stop", CancelTrial, [("trial", t.id)]))
    c.grant()
    let history = f.command(svc, "read", Overview, [])
    @expect.expect(
      history.rows
      .filter(r => r.kind == Participant && r.title.contains("restored"))
      .length(),
    ).to_equal(2)
  })
}

///|
async test "a scheduled trial cancelled before activation never shows scheduled participants" {
  isolated(f => {
    let c = f.trial_case("check")
    let trial = c.preview()
    c.approve(trial)
    let svc = @server.ImprovementWorkbench(
      c.trials(),
      @server.ImprovementPorts(),
    )
    let stopped = f.command(svc, "stop", CancelTrial, [
      ("trial", trial.id.to_string()),
    ])
    @expect.expect(
      stopped.rows
      .filter(r => r.kind == Participant && r.title.contains("never started"))
      .length(),
    ).to_equal(2)
  })
}

///|
async test "workbench detection survives restart and step feedback keeps its subject" {
  isolated(f => {
    let c = f.trial_case("check")
    let project = f.project
    let svc = @server.ImprovementWorkbench(
      c.trials(),
      @server.ImprovementPorts(),
    )
    let step_note = f.command(svc, "step", Feedback, [
      ("target", "step:first:deliver:verify"),
      ("text", "Slow feedback"),
    ])
    @expect.expect(
      step_note.rows
      .iter()
      .any(r => {
        r.title == "Slow feedback" && r.detail.contains("deliver / verify")
      }),
    ).to_equal(true)
    let work = @app.WorkItemRef("board:42")
    f.current = Some(
      policy(project, f.run, extra=[
        Plan(Work(work)),
        Source(Person(author()), Work(work)),
      ]),
    )
    let note = f.command(svc, "tracker", Feedback, [
      ("target", "work:board:42"),
      ("text", "Tracker report"),
    ])
    @expect.expect(
      note.rows
      .iter()
      .any(r => r.title == "Tracker report" && r.detail.contains("board:42")),
    ).to_equal(true)
    f.current = Some(f.policy)
    f.service().collect(project, [f.check("b")])
    let detected = f.command(svc, "pattern", Detect, [
      ("target", "run:first"),
      ("start", "999"),
      ("end", "3001"),
      ("minimum", "2"),
      ("claim", "Repeated failures"),
    ])
    let pending = detected.rows
      .iter()
      .find_first(r => {
        r.kind == Learning && r.title.contains("Repeated failures")
      })
      .unwrap()
    @expect.expect(pending.state).to_equal(Some("Pending"))
    let restarted = @server.ImprovementWorkbench(
      c.trials(),
      @server.ImprovementPorts(),
    )
    let changed = f.command(restarted, "edit", Refine, [
      ("learning", pending.id),
      ("claim", "Check repeated twice"),
    ])
    let reviewed = changed.rows
      .iter()
      .find_first(r => {
        r.kind == Learning && r.title.contains("Check repeated twice")
      })
      .unwrap()
    let stale = try {
      ignore(f.command(svc, "old", Accept, [("learning", pending.id)]))
      false
    } catch {
      _ => true
    }
    @expect.expect(stale).to_equal(true)
    ignore(f.command(restarted, "accept", Accept, [("learning", reviewed.id)]))
    f.current = Some(policy(project, f.run, hide_ci=true))
    let limited = f.command(svc, "filtered", Overview, [])
    @expect.expect(
      limited.rows
      .iter()
      .any(r => {
        r.kind == Learning ||
        r.kind == Plan ||
        r.title.contains("Tracker report")
      }),
    ).to_equal(false)
    @expect.expect(limited.rows.iter().any(r => r.title == "Slow feedback")).to_equal(
      true,
    )
  })
}

///|
async test "a reviewer with read grants can compare a trial without owner authority to cancel" {
  isolated(f => {
    let c = f.trial_case("check")
    let t = c.start()
    let svc = @server.ImprovementWorkbench(
      c.trials(),
      @server.ImprovementPorts(),
    )
    let current = f.current.unwrap()
    let other = {
      ..current.owner,
      subject: @auth.Subject::parse("other-owner"),
    }
    f.current = Some({ ..current, owner: other, })
    let report = f.command(svc, "view", Overview, [])
    @expect.expect(report.rows.filter(row => row.kind == Participant).length()).to_equal(
      2,
    )
    let denied = try {
      ignore(f.command(svc, "deny", CancelTrial, [("trial", t.id.to_string())]))
      false
    } catch {
      @server.ImprovementError::Denied => true
      err => raise err
    }
    @expect.expect(denied).to_equal(true)
  })
}
