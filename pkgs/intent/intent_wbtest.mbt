// Unit and boundary tests for `moonrockz/intent`.

///|
fn id_rule(text : String) -> IntentIdRule? {
  try {
    ignore(IntentId(text))
    None
  } catch {
    InvalidIntentId(rule~, ..) => Some(rule)
  }
}

///|
fn path_rule(text : String) -> DocumentPathRule? {
  try {
    ignore(DocumentPath(text))
    None
  } catch {
    InvalidDocumentPath(rule~, ..) => Some(rule)
  }
}

///|
fn title_rule(text : String) -> IntentTitleRule? {
  try {
    ignore(IntentTitle(text))
    None
  } catch {
    InvalidIntentTitle(rule~, ..) => Some(rule)
  }
}

///|
test "IntentId derives deterministically per workspace and round-trips" {
  let a = IntentId::for_origin(
    workspace_urn="urn:mc:ws:payments-11111111",
    adapter=AdapterId::openspec(),
    label="add-auth",
    origin_key="openspec/changes/add-auth",
  )
  let b = IntentId::for_origin(
    workspace_urn="urn:mc:ws:payments-22222222",
    adapter=AdapterId::openspec(),
    label="add-auth",
    origin_key="openspec/changes/add-auth",
  )
  let parsed = IntentId(a.as_str())
  @expect.expect_all(s => {
    s.expect(a != b).to_equal(true)
    s.expect(parsed).to_equal(a)
    s.expect(a.as_str().has_prefix("urn:mc:intent:add-auth-")).to_equal(true)
  })
}

///|
test "IntentId rejects malformed inputs with typed rules" {
  @expect.expect_all(s => {
    s.expect(id_rule("not-a-urn")).to_equal(Some(MissingPrefix))
    s
    .expect(id_rule("urn:mc:intent:add-auth-ZZZZZZZZ"))
    .to_equal(Some(InvalidHashHex))
    s
    .expect(id_rule("urn:mc:intent:Bad_Slug-12345678"))
    .to_equal(Some(InvalidSlug))
  })
}

///|
test "DocumentPath enforces confinement rules across boundaries" {
  let ok = DocumentPath("openspec/changes/add-auth/proposal.md")
  let max_ok = DocumentPath("a".repeat(256))
  @expect.expect_all(s => {
    s.expect(ok.as_str()).to_equal("openspec/changes/add-auth/proposal.md")
    s.expect(max_ok.as_str().length()).to_equal(256)
    s.expect(path_rule("a".repeat(257))).to_equal(Some(TooLong))
    s.expect(path_rule("../secrets.md")).to_equal(Some(PathTraversal))
    s
    .expect(path_rule("specs\\auth\\spec.md"))
    .to_equal(Some(BackslashNotAllowed))
    s.expect(path_rule("C:specs/auth.md")).to_equal(Some(ColonNotAllowed))
    s.expect(path_rule("/etc/passwd")).to_equal(Some(AbsolutePath))
    s.expect(path_rule("./proposal.md")).to_equal(Some(DotSegment))
    s.expect(path_rule("openspec//proposal.md")).to_equal(Some(EmptySegment))
  })
}

///|
test "IntentTitle trims valid text and rejects empty, control, and over-200 titles" {
  let ok = IntentTitle("  Add authentication  ")
  let max_ok = IntentTitle("x".repeat(200))
  @expect.expect_all(s => {
    s.expect(ok.as_str()).to_equal("Add authentication")
    s.expect(max_ok.as_str().length()).to_equal(200)
    s.expect(title_rule("   ")).to_equal(Some(Empty))
    s.expect(title_rule("Line 1\nLine 2")).to_equal(Some(ControlCharacter))
    s.expect(title_rule("x".repeat(201))).to_equal(Some(TooLong))
  })
}

///|
test "ReadingPacket numbers steps monotonically and computes TaskProgress" {
  let prop = DocumentInput(
    role=Proposal,
    title=IntentTitle("Proposal"),
    path=DocumentPath("openspec/changes/demo/proposal.md"),
  )
  let tasks = DocumentInput(
    role=Tasks,
    title=IntentTitle("Tasks"),
    path=DocumentPath("openspec/changes/demo/tasks.md"),
    tasks=[
      TaskItem(code="1.1", label=IntentTitle("First"), completed=true),
      TaskItem(code="1.2", label=IntentTitle("Second"), completed=true),
      TaskItem(code="2.1", label=IntentTitle("Third"), completed=false),
      TaskItem(code="2.2", label=IntentTitle("Fourth"), completed=false),
    ],
  )
  let packet = ReadingPacket([prop, tasks])
  let progress = packet.task_progress()
  @expect.expect_all(s => {
    s.expect(packet.step_count()).to_equal(2)
    s.expect(packet.document_at(1).map(d => d.step())).to_equal(Some(1))
    s.expect(packet.document_at(2).map(d => d.step())).to_equal(Some(2))
    s
    .expect(packet.document_by_role(Tasks).map(d => d.step()))
    .to_equal(Some(2))
    s.expect(progress.completed()).to_equal(2)
    s.expect(progress.total()).to_equal(4)
    s.expect(progress.percent()).to_equal(50)
    s.expect(progress.all_done()).to_equal(false)
  })
}

///|
test "compose_projections preserves first duplicate item and emits DuplicateId diagnostic" {
  let id = IntentId::for_origin(
    workspace_urn="urn:mc:ws:demo-12345678",
    adapter=AdapterId::openspec(),
    label="demo",
    origin_key="openspec/changes/demo",
  )
  let first = IntentItem(
    id~,
    slug="demo",
    title=IntentTitle("First Winner"),
    adapter=AdapterId::openspec(),
    stage=StageId::propose(),
    status=Active,
    origin_path=DocumentPath("openspec/changes/demo"),
    packet=ReadingPacket([]),
  )
  let second = IntentItem(
    id~,
    slug="demo",
    title=IntentTitle("Duplicate Loser"),
    adapter=AdapterId("bmad"),
    stage=StageId::implement(),
    status=Active,
    origin_path=DocumentPath("bmad/demo"),
    packet=ReadingPacket([]),
  )
  let combined = compose_projections([
    IntentProjection(items=[first]),
    IntentProjection(items=[second]),
  ])
  @expect.expect_all(s => {
    s.expect(combined.items().length()).to_equal(1)
    s
    .expect(combined.find(id).map(i => i.title().as_str()))
    .to_equal(Some("First Winner"))
    s.expect(combined.diagnostics().length()).to_equal(1)
    s.expect(combined.diagnostics()[0].kind()).to_equal(DuplicateId(id))
  })
}
