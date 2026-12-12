// Unit tests for `SuperpowersIntentAdapter` and `SuperpowersSyncAdapter`
// (SUPR-1) across all four targets.

///|
test "SuperpowersIntentAdapter pairs spec and plan and ignores fenced, indented, and blockquote checkboxes" {
  let adapter = @core.SuperpowersIntentAdapter()
  let spec_path = @intent.DocumentPath(
    "docs/superpowers/specs/2026-12-10-bookmark-removal-design.md",
  )
  let plan_path = @intent.DocumentPath(
    "docs/superpowers/plans/2026-12-10-bookmark-removal.md",
  )
  let spec_text =
    #|# Bookmark Removal Design
    #|
    #|## Purpose
    #|Allow users to delete unwanted bookmarks from the list.
  let plan_text =
    #|# Bookmark Removal Plan
    #|
    #|## Tasks
    #|
    #|- [x] Add delete operation to bookmarks service
    #|- [ ] Add remove button to each bookmark row
    #|- [ ] Add acceptance tests for bookmark removal
    #|
    #|Example markdown snippet (must not be counted):
    #|
    #|```markdown
    #|- [ ] Fenced backtick example 1
    #|- [x] Fenced backtick example 2
    #|```
    #|
    #|~~~markdown
    #|- [ ] Fenced tilde example
    #|~~~
    #|
    #|> - [ ] Blockquote example checkbox
    #|
    #|Indented code block outside a list:
    #|
    #|    - [ ] Indented code block checkbox
    #|
  let proj = adapter.project(workspace_urn="urn:mc:ws:bookmarks-12345678", [
    (spec_path, spec_text),
    (plan_path, plan_text),
  ])
  assert_eq(proj.items().length(), 1)
  let item = proj.items()[0]
  assert_eq(item.adapter(), @intent.AdapterId::superpowers())
  assert_eq(item.slug(), "bookmark-removal")
  assert_eq(item.stage(), @intent.StageId::implement())
  assert_eq(item.status(), Active)
  assert_eq(item.packet().step_count(), 2)
  assert_eq(item.task_progress().completed(), 1)
  assert_eq(item.task_progress().total(), 3)
}

///|
test "SuperpowersIntentAdapter supports custom SuperpowersAdapterOptions directory overrides" {
  let opts = @core.SuperpowersAdapterOptions(
    specs_dir=@intent.DocumentPath("custom/specs"),
    plans_dir=@intent.DocumentPath("custom/plans"),
  )
  let adapter = @core.SuperpowersIntentAdapter(options=opts)
  let proj = adapter.project(workspace_urn="urn:mc:ws:custom-12345678", [
    (
      @intent.DocumentPath("custom/specs/2026-12-11-alerts-design.md"),
      "# Alerts Design\n\nAlert operators.",
    ),
    (
      @intent.DocumentPath("custom/plans/2026-12-11-alerts.md"),
      "# Alerts Plan\n\n- [x] Ship alerts\n",
    ),
  ])
  assert_eq(proj.items().length(), 1)
  assert_eq(proj.items()[0].slug(), "alerts")
  assert_eq(proj.items()[0].stage(), @intent.StageId::verify())
  assert_eq(proj.items()[0].status(), ReadyToVerify)
}

///|
test "SuperpowersSyncAdapter validates real calendar dates and materializes with portable URI" {
  let adapter = @core.SuperpowersSyncAdapter()
  let doc_text =
    #|---
    #|type: Product Intent
    #|id: bookmark-removal
    #|product_urn: "urn:mc:product:bookmarks"
    #|title: "Bookmark Removal"
    #|status: Ready
    #|---
    #|# Bookmark Removal
    #|
    #|## Purpose
    #|Allow users to delete unwanted bookmarks.
    #|
    #|## Scope
    #|- Delete a single bookmark by ID.
    #|
  let doc = @intent.parse_product_intent_document(
    path=@intent.DocumentPath("kb/bookmarks/removal.md"),
    raw_text=doc_text,
    default_product_urn=@intent.ProductUrn("urn:mc:product:bookmarks"),
  )
  let target_ws = @intent.WorkspaceKey("bookmarks-service")
  // Impossible date 2026-02-30 must raise InvalidDate
  let bad_date : Result[@intent.MaterializePlan, @intent.IntentSyncError] = Ok(
    adapter.plan_materialize(
      @intent.MaterializeInput(
        product_doc=doc,
        slug="bookmark-removal",
        target_workspace=target_ws,
        date=Some("2026-02-30"),
      ),
    ),
  ) catch {
    err => Err(err)
  }
  assert_true(bad_date is Err(InvalidDate(..)))
  // Valid date succeeds
  let plan = adapter.plan_materialize(
    @intent.MaterializeInput(
      product_doc=doc,
      slug="bookmark-removal",
      target_workspace=target_ws,
      date=Some("2026-12-10"),
    ),
  )
  let paths = plan.writes().iter().map(w => w.path().as_str()).collect()
  assert_eq(paths, [
    "docs/superpowers/specs/2026-12-10-bookmark-removal-design.md", "docs/superpowers/plans/2026-12-10-bookmark-removal.md",
    "kb/bookmarks/removal.md",
  ])
  let expected_uri = plan.link().portable_uri().as_str()
  assert_true(plan.writes()[0].content().contains(expected_uri))
  assert_true(plan.writes()[1].content().contains(expected_uri))
}
