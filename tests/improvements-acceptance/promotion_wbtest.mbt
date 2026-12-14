///|
priv struct PromotionWorld {
  repo : ReviewRepo
  trial : @server.TrialPreview
  mut preview : @server.PromotionPreview?
  steps : Array[async () -> Unit]
}

///|
impl @moonspec.World for PromotionWorld with fn configure(self, setup) {
  let repo = self.repo
  let c = repo.c
  let f = c.f
  let owner = f.policy.owner_access
  setup.given0("the owner has prepared a change for two participants", () => {
    self.steps.push(() => {
      ignore(repo.git(["init", "-q", "--initial-branch=main", "--template="]))
      let base = repo.commit("Base")
      repo.head = { ..repo.head, commit: base, }
      let p = repo.approve(self.trial)
      self.preview = Some(p)
      @expect.expect(p.runs.map(r => (r.selected, r.eligibility))).to_equal([
        (true, Eligible),
        (true, Eligible),
        (false, Eligible),
      ])
      @expect.expect(p.comparison is Some(_)).to_equal(true)
      repo.service().prepare(f.project, owner, p.id)
      let waiting = try {
        ignore(repo.finish(p.id))
        false
      } catch {
        @server.PromotionError::PendingReview => true
        err => raise err
      }
      @expect.expect(waiting).to_equal(true)
      let before = c.another(@app.LiveRunId("before"))
      @expect.expect(
        before.rules.contains(self.trial.selection.pins[0].original),
      ).to_equal(true)
    })
  })
  setup.when0("a person reviews the patch and the repository squashes it", () => {
    self.steps.push(() => {
      guard self.preview is Some(p) && p.patch is Some(patch) else {
        fail("no patch")
      }
      ignore(repo.git(["switch", "-q", "-c", "review"]))
      repo.write(patch.content)
      let reviewed = repo.commit("Review")
      let reviewed_files = @server.promotion_files(f.folder)
      ignore(repo.git(["switch", "-q", "main"]))
      ignore(repo.git(["merge", "-q", "--squash", "review"]))
      let merged = repo.commit("Squash")
      @expect.expect(merged != reviewed).to_equal(true)
      let files = @server.promotion_files(f.folder)
      repo.head = {
        ..repo.head,
        commit: merged,
        files,
        review: Merged({
          request: p.id,
          location: repo.location,
          base: p.decision.head,
          reviewer: f.policy.owner,
          reviewed,
          reviewed_files,
          merged,
          merged_files: files,
        }),
      }
      repo.write(pack())
      let blocked = try {
        ignore(repo.finish(p.id))
        false
      } catch {
        @server.PromotionError::NotSynchronized => true
        err => raise err
      }
      @expect.expect(blocked).to_equal(true)
      ignore(repo.git(["restore", "--", "workflows/trial-flow.yaml"]))
    })
  })
  setup.then0(
    "only active participants move and new starts use the synchronized workflow",
    () => {
      self.steps.push(() => {
        guard self.preview is Some(p) else { fail("missing decision") }
        let first = repo.service().reconcile(f.project, owner, p.id, limit=1)
        @expect.expect(first.pending).to_equal(true)
        @expect.expect(first.outcomes.map(r => r.result)).to_equal([Applied])
        f.now = c.request.window.end
        let done = repo.finish(p.id)
        @expect.expect(done.pending).to_equal(false)
        @expect.expect(done.outcomes.map(r => r.result)).to_equal([
          Applied,
          Skipped(RolledBack),
          Skipped(Excluded),
        ])
        @expect.expect(repo.finish(p.id).outcomes).to_equal(done.outcomes)
        let pin = self.trial.selection.pins[0]
        @expect.expect(
          c.another(@app.LiveRunId("after")).rules.contains(pin.temporary),
        ).to_equal(true)
        @expect.expect(
          c.execution().sync_live_run(f.project, f.run).snapshot.rules.contains(
            pin.temporary,
          ),
        ).to_equal(true)
        let second = c.request.runs[1]
        @expect.expect(
          c.execution().sync_live_run(f.project, second).snapshot.rules.contains(
            pin.original,
          ),
        ).to_equal(true)
        let adopted = repo.select_runs(p.id, [second])
        @expect.expect(repo.finish(adopted.id).outcomes.map(r => r.result)).to_equal([
            Applied,
            Skipped(Excluded),
            Skipped(Excluded),
          ],
        )
      })
    },
  )
}

///|
async test "reviewed squash, synchronization, partial expiry and restoration" {
  isolated(f => {
    let c = f.trial_case("check")
    let world : PromotionWorld = {
      repo: c.repo(),
      trial: c.start(),
      preview: None,
      steps: [],
    }
    @moonspec.run_or_fail(
      () => world,
      @moonspec.RunOptions([File("improvements-acceptance/promotion.feature")]),
    )
    @expect.expect(world.steps.length()).to_equal(3)
    for step in world.steps {
      step()
    }
  })
}

///|
async test "approval rejects a protected source, missing authority and changed preview" {
  isolated(f => {
    let c = f.trial_case("check")
    let trial = c.start()
    let repo = c.repo()
    let svc = repo.service()
    let owner = f.policy.owner_access
    repo.protected_source = true
    let protected_change = try {
      ignore(svc.preview(f.project, owner, trial.id))
      false
    } catch {
      @server.PromotionError::ProtectedSource => true
      err => raise err
    }
    @expect.expect(protected_change).to_equal(true)
    repo.protected_source = false
    let p = svc.preview(f.project, owner, trial.id)
    c.grant()
    let denied = try {
      svc.approve(f.project, owner, p)
      false
    } catch {
      @server.ImprovementError::Denied => true
      err => raise err
    }
    @expect.expect(denied).to_equal(true)
    c.grant(location=repo.location)
    repo.head = { ..repo.head, commit: rev("e"), }
    let stale = try {
      svc.approve(f.project, owner, p)
      false
    } catch {
      @server.PromotionError::ChangedPreview => true
      err => raise err
    }
    @expect.expect(stale).to_equal(true)
    @expect.expect(repo.request is None).to_equal(true)
    c.advance(c.request.runs[1], deliver())
    let fresh = svc.preview(f.project, owner, trial.id)
    @expect.expect(fresh.runs.map(r => (r.run.to_string(), r.eligibility))).to_equal([
        ("first", Eligible),
        ("second", Skip(Stale)),
        ("third", Eligible),
      ],
    )
  })
}

///|
async test "altered approval, changed inherited inputs and delayed proof after a revert" {
  isolated(f => {
    let c = f.trial_case("check")
    let repo = c.repo()
    let base = repo.head.files
    let p = repo.approve(c.start())
    let proof = repo.merged()
    let inherited = {
      ..proof.merged_files,
      policy_packs: [PackText(path="policy.yaml", text=pack())],
    }
    for
      bad in [
        { ..proof, reviewed_files: base, },
        { ..proof, merged_files: base, },
        { ..proof, merged_files: inherited, },
        { ..proof, reviewer: { ..proof.reviewer, kind: Agent, }, },
      ] {
      repo.head = { ..repo.head, review: Merged(bad), }
      let mismatch = try {
        ignore(repo.finish(p.id))
        false
      } catch {
        @server.PromotionError::DifferentMerge => true
        err => raise err
      }
      @expect.expect(mismatch).to_equal(true)
    }
    repo.head = {
      ..repo.head,
      files: base,
      commit: rev("d"),
      review: Merged(proof),
    }
    @expect.expect(repo.finish(p.id).outcomes.map(r => r.result)).to_equal([
      Skipped(Superseded),
      Skipped(Superseded),
      Skipped(Excluded),
    ])
    f.now = c.request.window.end
    @expect.expect(
      c.execution().sync_live_run(f.project, f.run).snapshot.rules[0].cooldown_ms,
    ).to_equal(1000L)
  })
}
