// Property-based JSON codec laws for connected work wire DTOs (`pkgs/contracts/app/work.mbt`).

///|
#derive(Debug)
priv struct WorkSeed {
  s : UInt64
}

///|
impl @quickcheck.Arbitrary for WorkSeed with fn arbitrary(size, rs) {
  let _ = size
  { s: rs.next_uint64(), }
}

///|
impl @shrink.Shrink for WorkSeed

///|
priv struct WorkDice {
  mut state : UInt64
}

///|
fn WorkDice::new(seed : UInt64) -> WorkDice {
  { state: if seed == 0UL { 0x9e3779b97f4a7c15UL } else { seed }, }
}

///|
fn WorkDice::next(self : WorkDice) -> UInt64 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  self.state = x
  x
}

///|
fn WorkDice::roll(self : WorkDice, bound : Int32) -> Int32 {
  if bound <= 1 {
    0
  } else {
    (self.next() % bound.to_uint64()).to_int()
  }
}

///|
fn WorkDice::bool(self : WorkDice) -> Bool {
  (self.next() & 1UL) == 1UL
}

///|
fn[T] WorkDice::pick(self : WorkDice, items : Array[T]) -> T {
  items[self.roll(items.length())]
}

///|
fn WorkDice::opt_str(self : WorkDice, pool : Array[String]) -> String? {
  if self.bool() {
    Some(self.pick(pool))
  } else {
    None
  }
}

///|
fn gen_source_kind(d : WorkDice) -> @app.WorkSourceKind {
  match d.roll(3) {
    0 => GitHub
    1 => JiraFixture
    _ => Custom(d.pick(["Linear", "AzureBoards", "Tracker"]))
  }
}

///|
fn gen_source_status(d : WorkDice) -> @app.WorkSourceStatus {
  match d.roll(3) {
    0 => NotConfigured
    1 => Available(item_count=d.roll(20))
    _ =>
      Unavailable(reason=d.pick(["offline", "missing fixture", "auth expired"]))
  }
}

///|
fn gen_actor_summary(d : WorkDice) -> @app.WorkActorSummary {
  match d.roll(4) {
    0 => NotRequired
    1 =>
      Authenticated(login=d.pick(["ada", "octocat", "grace"]), sources=[
        gen_source_kind(d),
      ])
    2 => ConfiguredActor(actor=d.pick(["ada", "linus"]))
    _ => ReadOnly(reason="No authenticated actor")
  }
}

///|
fn gen_item_kind(d : WorkDice) -> @app.WorkItemKind {
  match d.roll(4) {
    0 => Issue
    1 => PullRequest
    2 => Task
    _ => Custom(d.pick(["Incident", "Review"]))
  }
}

///|
fn gen_work_report(d : WorkDice) -> @app.WorkspaceWorkReport {
  let ws = @app.WorkspaceId("urn:mc:ws:work-law-12345678") catch {
    _ => abort("valid ws urn")
  }
  let source_count = d.roll(4)
  let sources : Array[@app.WorkSourceReport] = []
  for i in 0..<source_count {
    sources.push({
      kind: gen_source_kind(d),
      label: "Source \{i}",
      status: gen_source_status(d),
    })
  }
  let item_count = d.roll(4)
  let items : Array[@app.WorkItem] = []
  for i in 0..<item_count {
    let sk = gen_source_kind(d)
    let ext = "ITEM-\{i}"
    let url = d.opt_str(["https://example.test/work/\{i}"])
    items.push({
      id: ext,
      title: "Work item \{i}",
      summary: d.pick(["", "Summary line \{i}"]),
      kind: gen_item_kind(d),
      status: d.pick(["open", "in_progress", "draft"]),
      source_kind: sk,
      external_id: ext,
      url,
      assignee: d.opt_str(["ada", "grace"]),
      activity: d.opt_str(["pull-request-review", "issue-assignment"]),
      revision: d.opt_str(["abc123", "def456"]),
      updated_at: d.opt_str(["2026-12-12T10:00:00Z", "2026-12-13T08:00:00Z"]),
      read_only: d.bool(),
      linked_sources: [{ source_kind: sk, external_id: ext, url, }],
      product_path: d.opt_str(["kb/products/demo/product.md"]),
      capability_path: d.opt_str(["kb/capabilities/review.md"]),
      component_path: d.opt_str(["kb/components/engine.md"]),
      linked_documents: if d.bool() {
        ["kb/docs/prd.md"]
      } else {
        []
      },
      policy: None,
    })
  }
  {
    workspace: ws,
    configured: d.bool(),
    actor: gen_actor_summary(d),
    sources: ReadOnlyArray::from_array(sources),
    items: ReadOnlyArray::from_array(items),
    problems: if d.bool() {
      ["minor config notice"]
    } else {
      []
    },
  }
}

///|
test "law: WorkspaceWorkReport JSON codec round-trips losslessly" {
  @expect.for_all(
    (seed : WorkSeed) => {
      let d = WorkDice::new(seed.s)
      let report = gen_work_report(d)
      let encoded = report.to_json()
      let decoded : @app.WorkspaceWorkReport = @json.from_json(encoded)
      @expect.expect(decoded).to_equal(report)
    },
    count=80U,
    max_size=16U,
    seed=0x574f524b01UL,
  )
}
