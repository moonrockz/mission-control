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
impl @shrink.Shrink for WorkSeed with fn shrink(self) {
  let smaller : Array[WorkSeed] = []
  if self.s != 0UL {
    smaller.push({ s: self.s / 2UL, })
  }
  smaller.iter()
}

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
    let kind = gen_item_kind(d)
    let ext = "ITEM-\{i}"
    let url = d.opt_str(["https://example.test/work/\{i}"])
    items.push({
      id: ext,
      title: "Work item \{i}",
      summary: d.pick(["", "Summary line \{i}"]),
      kind,
      status: d.pick(["open", "in_progress", "draft"]),
      source_kind: sk,
      external_id: ext,
      url,
      assignee: d.opt_str(["ada", "grace"]),
      activity: d.opt_str(["pull-request-review", "issue-assignment"]),
      revision: d.opt_str(["abc123", "def456"]),
      updated_at: d.opt_str(["2026-12-12T10:00:00Z", "2026-12-13T08:00:00Z"]),
      read_only: d.bool(),
      github_node: if sk is GitHub && kind is Issue {
        d.opt_str(["I_verified_\{i}_\{d.roll(1000)}"])
      } else {
        None
      },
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

///|
#derive(Debug)
priv struct AssignmentSample {
  number : Int32
  others : Int32
  reverse : Bool
}

///|
impl @quickcheck.Arbitrary for AssignmentSample with fn arbitrary(size, rs) {
  let (n, count, reverse) : (UInt32, UInt32, Bool) = @quickcheck.Arbitrary::arbitrary(
    size, rs,
  )
  {
    number: (n % 9999U + 1U).reinterpret_as_int(),
    others: (count % 5U + 1U).reinterpret_as_int(),
    reverse,
  }
}

///|
impl @shrink.Shrink for AssignmentSample with fn shrink(self) {
  let smaller : Array[AssignmentSample] = []
  if self.number > 1 {
    smaller.push({ ..self, number: (self.number + 1) / 2, })
  }
  if self.others > 1 {
    smaller.push({ ..self, others: self.others - 1, })
  }
  if self.reverse {
    smaller.push({ ..self, reverse: false, })
  }
  smaller.iter()
}

///|
/// Start at the public gh JSON parser. Legacy rows lack a node and must
/// stay distinguishable even when the issue number and title are identical.
fn AssignmentSample::report(
  self : AssignmentSample,
  repo : String,
) -> @app.WorkspaceWorkReport raise {
  let rows : Array[Json] = []
  for i in 0..<(self.others + 1) {
    let slug = if i == 0 { repo } else { "other-\{i}" }
    let fields : Map[String, Json] = {
      "number": ToJson::to_json(self.number),
      "url": Json::string(
        "https://github.com/example/\{slug}/issues/\{self.number}",
      ),
      "title": "Same title",
    }
    if i % 2 == 0 {
      fields["id"] = Json::string("I_\{self.number}_\{i}")
    }
    rows.push(Json::object(fields))
  }
  let rows = if self.reverse { rows.rev() } else { rows }
  let items = @server_core.parse_gh_assigned_issues(
    Json::array(rows).stringify(),
    "ada",
  )
  @server_core.fold_workspace_work(
    @app.WorkspaceId("urn:mc:ws:assignment-\{self.number}"),
    { github_assignments: true, jira_fixture: None, actor: None, problems: [], },
    [(GitHub, "GitHub", Fetched(items~, actor_login=Some("ada")))],
  )
}

///|
test "law: a GitHub repository rename preserves the assigned node, workspace and unrelated work through the report codec" {
  @expect.for_all(
    (sample : AssignmentSample) => {
      let before = sample.report("calendar")
      let after : @app.WorkspaceWorkReport = @json.from_json(
        { ..sample, reverse: !sample.reverse, }.report("renamed").to_json(),
      )
      let node = Some("I_\{sample.number}_0")
      let original = before.items
        .iter()
        .find_first(item => item.github_node == node)
      let renamed = after.items
        .iter()
        .find_first(item => item.github_node == node)
      guard original is Some(a) && renamed is Some(b) else {
        fail("Lost the verified assignment")
      }
      @expect.expect_all(s => {
        s.expect(before.workspace).to_equal(after.workspace)
        s.expect(before.actor).to_equal(after.actor)
        s.expect(a.external_id).to_equal("example/calendar#\{sample.number}")
        s.expect(b.external_id).to_equal("example/renamed#\{sample.number}")
        s.expect(b.assignee).to_equal(Some("ada"))
        s.expect(after.items.length()).to_equal(sample.others + 1)
        s
        .expect(after.items.filter(item => item.github_node != node))
        .to_equal(before.items.filter(item => item.github_node != node))
        for i in 1..<(sample.others + 1) {
          let id = "example/other-\{i}#\{sample.number}"
          let other = after.items
            .iter()
            .find_first(item => item.external_id == id)
          let expected = if i % 2 == 0 {
            Some("I_\{sample.number}_\{i}")
          } else {
            None
          }
          s.expect(other.map(item => item.github_node)).to_equal(Some(expected))
        }
      })
    },
    count=80U,
    max_size=16U,
    seed=0x47484e4f4445UL,
  )
}
