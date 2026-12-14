///|
/// The repository fixture owns the review and synchronized files. Neither
/// client can provide the verification or edit the source during approval.
fn WorkbenchOwner::location(self : WorkbenchOwner) -> @execution.SourceLocation {
  let head = self.head.unwrap()
  {
    repository: head.repository,
    branch: head.branch,
    layer: Workspace,
    path: review_ref(head.files.workspace_packs[0].path()),
  }
}

///|
impl @server.PromotionRepository for WorkbenchOwner with fn with_head(
  self,
  p,
  _,
  read,
) {
  assert_eq(self.policy.unwrap().project, p)
  read(self.head.unwrap())
}

///|
impl @server.PromotionRepository for WorkbenchOwner with fn writable(
  self,
  p,
  location,
) {
  self.policy.map(a => a.project) == Some(p) && self.location() == location
}

///|
impl @server.PromotionRepository for WorkbenchOwner with fn prepare(
  self,
  p,
  id,
  patch,
) {
  assert_eq(self.policy.unwrap().project, p)
  assert_eq(self.head.unwrap().commit, patch.source.base)
  self.patch = Some((id, patch))
}

///|
async fn Place::promote_improvement(
  self : Place,
  owner : WorkbenchOwner,
  trial : String,
) -> Unit {
  let preview = self.improve("preview-promotion --trial " + trial)
  let promotion = preview.preview.unwrap()
  let key = promotion.to_string()
  assert_true(
    preview.rows
    .iter()
    .any(r => r.kind == Impact && r.title.contains("comparison at")),
  )
  ignore(self.improve("approve-promotion --request promote --preview " + key))
  ignore(self.improve("prepare --request propose --promotion " + key))
  let (id, patch) = owner.patch.unwrap()
  assert_eq(id, promotion)
  let before = owner.head.unwrap()
  let refused = self.run(
    "mission-control improve reconcile --request early --decision " + key,
    folder="/code/checks",
  )
  assert_true(refused.exit != 0)
  @fs.write_file(
    self.path("/code/checks/.mission-control/workflows/check.yaml"),
    patch.content,
    create_mode=CreateOrTruncate,
  )
  let files = @server.promotion_files(
    @core.FolderPath(self.path("/code/checks"), @server.machine_platform()),
  )
  let merged = @app.RevisionId("c".repeat(40))
  owner.head = Some({
    ..before,
    files,
    commit: merged,
    review: Merged({
      request: id,
      location: owner.location(),
      base: before.commit,
      reviewer: owner_actor(),
      reviewed: @app.RevisionId("b".repeat(40)),
      reviewed_files: files,
      merged,
      merged_files: files,
    }),
  })
  let results = self.improve(
    "reconcile --request after-review --decision " + key,
  )
  assert_eq(
    results.rows
    .filter(r => r.kind == Outcome && r.title.contains("Applied"))
    .length(),
    2,
  )
  assert_true(
    results.rows
    .iter()
    .any(r => {
      r.kind == Outcome &&
      r.title.contains("gamma") &&
      r.title.contains("excluded")
    }),
  )
  let adoption = self.improve(
    "preview-adoption --promotion " + key + " --runs gamma",
  )
  let project = owner.policy.unwrap().project
  let server = self.server()
  ignore(
    server.call(@app.advance_live_run, {
      project,
      run_id: @app.LiveRunId("gamma"),
      expected_version: Some(1L),
      action: AdvanceStage(
        stage=@app.WireStageId("deliver"),
        step=None,
        gate_satisfied=None,
      ),
    }),
  )
  let changed = self.improve(
    "adopt --request apply --preview " + adoption.preview.unwrap().to_string(),
  )
  assert_true(
    changed.rows
    .iter()
    .any(r => {
      r.kind == Outcome &&
      r.title.contains("gamma") &&
      r.title.contains("preview again")
    }),
  )
  let new_run = server.call(@app.start_live_run, {
    project,
    run_id: Some(@app.LiveRunId("future")),
    binding: @app.LiveRunBinding(
      level=Change,
      branch=@app.LineName("feat/future"),
    ),
    workflow: @app.WireWorkflowName("check-flow"),
    stage: @app.WireStageId("propose"),
    step: None,
    policy: None,
  })
  // Cooldown is a rule revision. The structural workflow digest stays stable.
  let current = self.improve(
    "preview-adoption --promotion " +
    key +
    " --runs gamma," +
    new_run.summary.run_id.to_string(),
  )
  assert_true(
    current.rows
    .iter()
    .any(r => {
      r.kind == Impact &&
      r.title.contains("future") &&
      r.title.contains("already current")
    }),
  )
  assert_true(
    current.rows
    .iter()
    .any(r => {
      r.kind == Impact &&
      r.title.contains("gamma") &&
      r.title.contains("eligible")
    }),
  )
  let applied = if budget_browser() is Some(engine) {
    self.browser_improvements(engine, "", "", retry=true)
    self.improve("overview")
  } else {
    self.improve(
      "adopt --request choose --preview " + current.preview.unwrap().to_string(),
    )
  }
  assert_true(
    applied.rows
    .iter()
    .any(r => {
      r.kind == Outcome &&
      r.title.contains("gamma") &&
      r.title.contains("Applied")
    }),
  )
}
