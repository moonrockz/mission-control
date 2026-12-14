///|
test "stale or nonhuman decisions never accept the replacement" {
  @expect.for_all(
    (seed : UInt32) => {
      let a = @evidence.Reference("first-\{seed}")
      let b = @evidence.Reference("second-\{seed}")
      let next = @evidence.Reference("merge-\{seed}")
      let actor : @evidence.Author = { issuer: a, subject: b, }
      let key : @evidence.Key = {
        project: @app.ProjectId("urn:mc:proj:a-\{seed}"),
        source: RunLog,
        subject: Run(@app.LiveRunId("source")),
        occurrence: a,
      }
      let old = @improvements.propose([], a, a, [key], actor, Person)
      let peer = @improvements.propose(
        [],
        b,
        b,
        [key, { ..key, occurrence: b, }],
        actor,
        Assisted,
      )
      let merged = @improvements.decide(
        [old, peer],
        a,
        Merge(b, b),
        Some(actor),
        next,
      )
      @expect.expect(merged[2].citations.length()).to_equal(2)
      @expect.expect(merged[2].predecessors).to_equal([a, b])
      for id in [a, b, next] {
        let refused = try {
          ignore(
            @improvements.decide(
              merged,
              id,
              Accept,
              if id == next {
                None
              } else {
                Some(actor)
              },
              @evidence.Reference("after"),
            ),
          )
          false
        } catch {
          @evidence.EvidenceError::Conflict => true
          err => raise err
        }
        @expect.expect(refused).to_equal(true)
      }
      let accepted = @improvements.decide([old], a, Accept, Some(actor), b)
      let successor = @improvements.decide(
        accepted,
        a,
        Refine(b),
        Some(actor),
        next,
      )
      @expect.expect(accepted[0].status).to_equal(Accepted)
      @expect.expect(successor[0].status).to_equal(Pending)
    },
    seed=11902,
    count=100,
    max_size=32,
    max_shrinks=48,
  )
}
