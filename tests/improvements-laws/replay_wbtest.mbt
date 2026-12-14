///|
test "reordering and replay retain facts but count distinct verified check attempts" {
  @expect.for_all(
    (seed : UInt32) => {
      let project = @app.ProjectId("urn:mc:proj:a-\{seed}")
      let run = @app.LiveRunId("first")
      let id = @evidence.Reference("provider")
      let size = (seed % 17U).reinterpret_as_int() + 1
      let reports = []
      for i in 0..<size {
        let key = @evidence.Reference("id-\{i}")
        let attempt : @evidence.Attempt = {
          provider: id,
          repository: id,
          check: id,
          attempt: key,
        }
        let record : @evidence.Record = {
          key: { project, source: Ci(id), subject: Run(run), occurrence: key, },
          at: @app.UnixMillis::zero(),
          fact: Check({ attempt: Some(attempt), passed: false, }),
          evidence: key,
          trial: None,
        }
        let other = {
          ..record,
          key: { ..record.key, source: Automation(id), },
        }
        for value in [record, other, record] {
          let parsed : @evidence.Record = @json.from_json(
            ToJson::to_json(value),
          )
          @expect.expect(parsed).to_equal(value)
          reports.push(@improvements.Observation(parsed))
        }
      }
      let forward = @improvements.additions(
        project,
        [],
        ReadOnlyArray::from_array(reports),
      )
      let reports = reports.rev_iter().collect()
      let reverse = @improvements.additions(
        project,
        [],
        ReadOnlyArray::from_array(reports),
      )
      @expect.expect(forward.length()).to_equal(2 * size)
      @expect.expect(
        @improvements.additions(project, forward, reverse).length(),
      ).to_equal(0)
      @expect.expect(@improvements.failed_checks(reverse)).to_equal(size)
      @expect.expect(@improvements.failed_checks(forward)).to_equal(size)
    },
    seed=11901,
    count=100,
    max_size=32,
    max_shrinks=48,
  )
}

///|
test "unverified signals and contradictory replay cannot create an extra failure" {
  let project = @app.ProjectId("urn:mc:proj:a-test")
  let id = @evidence.Reference("check")
  let r : @evidence.Record = {
    key: {
      project,
      source: Ci(id),
      subject: Work(@app.WorkItemRef("item")),
      occurrence: id,
    },
    at: @app.UnixMillis::zero(),
    fact: Check({ attempt: None, passed: false, }),
    evidence: id,
    trial: None,
  }
  let original = @improvements.Observation(r)
  @expect.expect(@improvements.failed_checks([original])).to_equal(0)
  let changed = @improvements.Observation({
    ..r,
    evidence: @evidence.Reference("other"),
  })
  let conflict = try {
    ignore(@improvements.additions(project, [original], [changed]))
    false
  } catch {
    @evidence.Conflict => true
    err => raise err
  }
  @expect.expect(conflict).to_equal(true)
  for
    invalid in [
      { ..r, fact: Blocked, },
      {
        ..r,
        trial: Some({
          trial: id,
          participant: @app.LiveRunId("A"),
          phase: id,
          action: id,
        }),
      },
    ] {
    let rejected = try {
      ignore(@improvements.Observation(invalid))
      false
    } catch {
      @evidence.InvalidObservation => true
      err => raise err
    }
    @expect.expect(rejected).to_equal(true)
  }
}
