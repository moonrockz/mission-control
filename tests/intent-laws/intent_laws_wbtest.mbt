// Property-based laws for `moonrockz/intent` across all four targets
// (`wasm`, `wasm-gc`, `js`, `native`).

///|
fn pick(seed : UInt32, modulo : Int32) -> Int32 {
  (seed % modulo.reinterpret_as_uint()).reinterpret_as_int()
}

///|
let slug_pool : ReadOnlyArray[String] = [
  "add-auth", "payments", "billing-v2", "rdf-core", "openspec", "delta-sync", "worktree",
  "cli-doctor", "scorecard", "glossary",
]

///|
#derive(Debug)
priv struct PairInput {
  a : UInt32
  b : UInt32
  c : UInt32
}

///|
impl @quickcheck.Arbitrary for PairInput with fn arbitrary(size, state) {
  {
    a: @quickcheck.Arbitrary::arbitrary(size, state),
    b: @quickcheck.Arbitrary::arbitrary(size, state),
    c: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for PairInput with fn shrink(self) {
  @shrink.Shrink::shrink((self.a, self.b, self.c)).map(t => {
    a: t.0,
    b: t.1,
    c: t.2,
  })
}

///|
#derive(Debug)
priv struct TaskFlagsInput {
  mask : UInt32
  count : UInt32
}

///|
impl @quickcheck.Arbitrary for TaskFlagsInput with fn arbitrary(size, state) {
  {
    mask: @quickcheck.Arbitrary::arbitrary(size, state),
    count: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for TaskFlagsInput with fn shrink(self) {
  @shrink.Shrink::shrink((self.mask, self.count)).map(t => {
    mask: t.0,
    count: t.1,
  })
}

///|
test "law: IntentId::for_origin is deterministic and round-trips through IntentId" {
  @expect.for_all(
    (input : PairInput) => {
      let ws = slug_pool[pick(input.a, slug_pool.length())]
      let label = slug_pool[pick(input.b, slug_pool.length())]
      let ws_urn = "urn:mc:ws:\{ws}-12345678"
      let id1 = @intent.IntentId::for_origin(
        workspace_urn=ws_urn,
        adapter=@intent.AdapterId::openspec(),
        label~,
        origin_key="openspec/changes/\{label}",
      )
      let id2 = @intent.IntentId::for_origin(
        workspace_urn=ws_urn,
        adapter=@intent.AdapterId::openspec(),
        label~,
        origin_key="openspec/changes/\{label}",
      )
      let parsed = @intent.IntentId(id1.as_str())
      @expect.expect(id1).to_equal(id2)
      @expect.expect(parsed).to_equal(id1)
    },
    count=80U,
    max_size=20U,
    seed=0x1494_0001UL,
  )
}

///|
test "law: DocumentPath accepts safe multi-segment paths and rejects traversal and backslashes" {
  @expect.for_all(
    (input : PairInput) => {
      let dir = slug_pool[pick(input.a, slug_pool.length())]
      let file = slug_pool[pick(input.b, slug_pool.length())]
      let path = @intent.DocumentPath("\{dir}/\{file}.md")
      let escaped : Result[@intent.DocumentPath, @intent.DocumentPathError] = Ok(
        @intent.DocumentPath("\{dir}/../\{file}.md"),
      ) catch {
        err => Err(err)
      }
      let backslash : Result[@intent.DocumentPath, @intent.DocumentPathError] = Ok(
        @intent.DocumentPath("\{dir}\\\{file}.md"),
      ) catch {
        err => Err(err)
      }
      @expect.expect_all(s => {
        s.expect(path.as_str()).to_equal("\{dir}/\{file}.md")
        s
        .expect(escaped is Err(InvalidDocumentPath(rule=PathTraversal, ..)))
        .to_equal(true)
        s
        .expect(
          backslash is Err(InvalidDocumentPath(rule=BackslashNotAllowed, ..)),
        )
        .to_equal(true)
      })
    },
    count=80U,
    max_size=20U,
    seed=0x1494_0002UL,
  )
}

///|
test "law: ReadingPacket steps are 1..N and TaskProgress bounds always hold" {
  @expect.for_all(
    (input : TaskFlagsInput) => {
      let total = pick(input.count, 12)
      let tasks : Array[@intent.TaskItem] = []
      let mut expected_done = 0
      for i in 0..<total {
        let done = ((input.mask >> i) & 1U) == 1U
        if done {
          expected_done += 1
        }
        tasks.push(
          @intent.TaskItem(
            code="\{i + 1}",
            label=@intent.IntentTitle("Task \{i + 1}"),
            completed=done,
          ),
        )
      }
      let packet = @intent.ReadingPacket([
        @intent.DocumentInput(
          role=Proposal,
          title=@intent.IntentTitle("Proposal"),
          path=@intent.DocumentPath("openspec/changes/demo/proposal.md"),
        ),
        @intent.DocumentInput(
          role=Tasks,
          title=@intent.IntentTitle("Tasks"),
          path=@intent.DocumentPath("openspec/changes/demo/tasks.md"),
          tasks~,
        ),
      ])
      let progress = packet.task_progress()
      @expect.expect_all(s => {
        s.expect(packet.step_count()).to_equal(2)
        s.expect(packet.document_at(1).map(d => d.step())).to_equal(Some(1))
        s.expect(packet.document_at(2).map(d => d.step())).to_equal(Some(2))
        s.expect(progress.completed()).to_equal(expected_done)
        s.expect(progress.total()).to_equal(total)
        s
        .expect(progress.percent() >= 0 && progress.percent() <= 100)
        .to_equal(true)
      })
    },
    count=80U,
    max_size=16U,
    seed=0x1494_0003UL,
  )
}

///|
test "law: compose_projections is order-independent for distinct items" {
  @expect.for_all(
    (input : PairInput) => {
      let a = slug_pool[pick(input.a, slug_pool.length())]
      let b = slug_pool[pick(input.b, slug_pool.length())]
      if a == b {
        return
      }
      let mk = (slug : String) => {
        let id = @intent.IntentId::for_origin(
          workspace_urn="urn:mc:ws:test-abcdef01",
          adapter=@intent.AdapterId::openspec(),
          label=slug,
          origin_key="openspec/changes/\{slug}",
        )
        let title = @intent.IntentTitle("Change \{slug}") catch {
          _ => abort("valid title")
        }
        let path = @intent.DocumentPath("openspec/changes/\{slug}") catch {
          _ => abort("valid path")
        }
        @intent.IntentItem(
          id~,
          slug~,
          title~,
          adapter=@intent.AdapterId::openspec(),
          stage=@intent.StageId::propose(),
          status=Active,
          origin_path=path,
          packet=@intent.ReadingPacket([]),
        )
      }
      let p1 = @intent.IntentProjection(items=[mk(a)])
      let p2 = @intent.IntentProjection(items=[mk(b)])
      @expect.expect(@intent.compose_projections([p1, p2])).to_equal(
        @intent.compose_projections([p2, p1]),
      )
    },
    count=80U,
    max_size=16U,
    seed=0x1494_0004UL,
  )
}
