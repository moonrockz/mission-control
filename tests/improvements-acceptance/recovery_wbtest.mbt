///|
async test "unavailable stream reports its missing range without consuming a position" {
  isolated(f => {
    let empty = @server.InMemoryLiveRunStore(now=() => f.now)
    let missing = try {
      f.service().catch_up(empty, f.project, f.run)
      false
    } catch {
      @evidence.MissingRange(1L, 1L) => true
      err => raise err
    }
    @expect.expect(missing).to_equal(true)
    let store = f.completed()
    f.service().catch_up(store, f.project, f.run)
    @expect.expect(f.review().observations.length()).to_equal(2)
  })
}

///|
async test "a health change and a simultaneous budget crossing are separate facts on replay" {
  isolated(f => {
    let size = fn(n : Int32) raise {
      @app.RunSize(
        commits=n + 1,
        requirement_lines=0,
        delivery_lines=1,
        commits_after_delivery=n,
        requirement_lines_after_delivery=0,
      )
    }
    let sub = @sources.Subscription(
      f.project,
      f.run,
      Delivery(@app.LineName("feat/test")),
      [@sources.Recipient("rule", "v1")],
      f.now,
    )
    let before = @sources.Checkpoint(sub).advance(
      sub,
      Metrics(@sources.Branch(OnPlan, size(5))),
      f.now,
    )
    let after = before.advance(
      sub,
      Metrics(@sources.Branch(OffPlan, size(6))),
      f.now,
    )
    guard after.pending() is Some(health) else { fail("missing transition") }
    guard after.ack(health).pending() is Some(budget) else {
      fail("missing crossing")
    }
    for item in [health, budget, health] {
      f.service().sample(item.observation)
    }
    let evidence = f.review().observations
    @expect.expect(evidence.length()).to_equal(2)
    @expect.expect(evidence[0].record.fact).to_equal(Health(OffPlan))
    @expect.expect(evidence[1].record.fact).to_equal(Budget(Commits))
  })
}

///|
async test "a torn tail preserves facts on recovery" {
  isolated(f => {
    let service = f.service()
    let report = f.check("one")
    service.collect(f.project, [report])
    let path = f.folder
      .child("projects")
      .child(@runs.project_store_dir_name(f.project))
      .child("events.jsonl")
      .to_string()
    let bytes = @fs.read_file(path).binary()
    @fs.write_file(path, "{", append=true, create_mode=OpenOrCreate)
    @expect.expect(f.review().observations[0].record).to_equal(report)
    @expect.expect(@fs.read_file(path).binary()).to_equal(bytes)
  })
}
