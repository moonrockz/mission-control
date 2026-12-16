///|
async fn Fixture::command(
  self : Fixture,
  svc : @server.ImprovementWorkbench,
  key : String,
  verb : @app.ImprovementVerb,
  values : Array[(String, String)],
  caller? : &@auth.AccessProvider,
) -> @app.ImprovementReport {
  let fields : ReadOnlyArray[@app.ImprovementField] = ReadOnlyArray::from_array(
    values.map(pair => { name: pair.0, value: pair.1, }),
  )
  guard @app.improvement_request(self.project, key, verb, fields) is Some(input) else {
    fail("invalid test input")
  }
  let req : @app.ImprovementRequest = @json.from_json(ToJson::to_json(input))
  let report = svc.call(
    req,
    self.folder,
    caller.unwrap_or(self.policy.owner_access),
  )
  let decoded : @app.ImprovementReport = @json.from_json(
    ToJson::to_json(report),
  )
  @expect.expect(decoded).to_equal(report)
  decoded
}

///|
async test "the workbench requires a fresh trial preview and reports per-run outcomes after verified review" {
  isolated(f => {
    let c = f.trial_case("check")
    let repo = c.repo()
    let ports = @server.ImprovementPorts(repository=repo, issues=c)
    let svc = @server.ImprovementWorkbench(c.trials(), ports)
    let input = [
      ("plan", c.request.plan.to_string()),
      ("runs", "first,second"),
      ("rule", c.request.change.canonical()),
      ("start", "3000"),
      ("end", "23000"),
    ]
    let p = f.command(svc, "inspect", PreviewTrial, input)
    let trial = p.preview.unwrap().to_string()
    @expect.expect(p.rows.filter(r => r.kind == Impact).length()).to_equal(3)
    let restarted = @server.ImprovementWorkbench(c.trials(), ports)
    let rejected = try {
      ignore(f.command(restarted, "old", ApproveTrial, [("preview", trial)]))
      false
    } catch {
      _ => true
    }
    @expect.expect(rejected).to_equal(true)
    let prior = f.command(restarted, "receipt", History, [("lookup", "old")])
    @expect.expect(prior.rows[0].title.contains("refused")).to_equal(true)
    ignore(f.command(svc, "approval", ApproveTrial, [("preview", trial)]))
    f.now = c.request.window.start
    c.trials().recover(f.project)
    let history = f.command(restarted, "read", History, [("lookup", "approval")])
    @expect.expect(history.rows.filter(r => r.kind == Participant).length()).to_equal(
      2,
    )
    @expect.expect(history.rows[0].title).to_equal("approve-trial confirmed")
    @expect.expect(
      history.rows
      .iter()
      .any(r => r.kind == Plan && r.state == Some("trial-evaluation")),
    ).to_equal(true)
    let preview = f.command(svc, "preview", PreviewPromotion, [("trial", trial)])
    @expect.expect(
      preview.rows
      .filter(row => row.kind == Impact && row.title.contains("comparison at"))
      .length(),
    ).to_equal(2)
    let promotion = preview.preview.unwrap().to_string()
    ignore(
      f.command(svc, "promote", ApprovePromotion, [("preview", promotion)]),
    )
    ignore(f.command(svc, "prepare", Prepare, [("promotion", promotion)]))
    ignore(repo.merged())
    repo.open_after = Some(1)
    let interrupted = try {
      ignore(f.command(svc, "partial", Reconcile, [("decision", promotion)]))
      false
    } catch {
      @server.PromotionError::PendingReview => true
      err => raise err
    }
    @expect.expect(interrupted).to_equal(true)
    let progress = f.command(restarted, "status", History, [
      ("lookup", "partial"),
    ])
    @expect.expect(progress.rows[0].title.contains("matching result recorded")).to_equal(
      true,
    )
    @expect.expect(
      progress.rows
      .filter(r => r.kind == Outcome && r.title.contains("Applied"))
      .length(),
    ).to_equal(1)
    let results = f.command(svc, "reconcile", Reconcile, [
      ("decision", promotion),
    ])
    @expect.expect(
      results.rows
      .filter(r => r.kind == Outcome && r.title.contains("Applied"))
      .length(),
    ).to_equal(2)
    let next = f.command(svc, "adoption", PreviewAdoption, [
      ("promotion", promotion),
      ("runs", "third"),
    ])
    c.advance(@app.LiveRunId("third"), deliver())
    let adopted = f.command(svc, "select", Adopt, [
      ("preview", next.preview.unwrap().to_string()),
    ])
    @expect.expect(
      adopted.rows
      .iter()
      .any(r => {
        r.kind == Outcome &&
        r.title.contains("third") &&
        r.title.contains("preview again")
      }),
    ).to_equal(true)
    let latest = f.command(restarted, "other-client", Overview, [])
    @expect.expect(latest.rows).to_equal(adopted.rows)
    @expect.expect(
      latest.rows
      .iter()
      .any(r => {
        r.kind == Plan &&
        r.state == Some("promotion-decision") &&
        r.next is None
      }),
    ).to_equal(true)
    c.trials().recover(f.project)
    c.trials().recover(f.project)
    let history = @server.LiveRunStore::read_stream_from(
      c.store,
      f.project,
      c.request.plan,
      1L,
    )
    let stages = []
    for item in history {
      if item.event is StageAdvanced(to_stage~, ..) {
        stages.push(to_stage.to_string())
      }
    }
    @expect.expect(stages).to_equal([
      "trial-decision", "trial-evaluation", "promotion-decision",
    ])
  })
}

///|
async test "the workbench filters lost permissions and never repeats a request with changed content" {
  isolated(f => {
    let c = f.trial_case("check")
    let svc = @server.ImprovementWorkbench(
      c.trials(),
      @server.ImprovementPorts(),
    )
    let input = [("target", "work:task-1"), ("text", "Unexpected retry")]
    let first = f.command(svc, "manual", Feedback, input)
    let retry = f.command(svc, "manual", Feedback, input)
    @expect.expect(first).to_equal(retry)
    let rejected = try {
      ignore(
        f.command(svc, "manual", Feedback, [
          ("target", "work:task-1"),
          ("text", "Other"),
        ]),
      )
      false
    } catch {
      _ => true
    }
    @expect.expect(rejected).to_equal(true)
    @expect.expect(first.rows.iter().any(r => r.title == "Unexpected retry")).to_equal(
      true,
    )
    f.current = None
    let denied = try {
      ignore(f.command(svc, "read", History, [("lookup", "manual")]))
      false
    } catch {
      @server.ImprovementError::Denied => true
      err => raise err
    }
    @expect.expect(denied).to_equal(true)
  })
}
