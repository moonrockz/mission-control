///|
priv struct ReviewRepo {
  c : TrialCase
  location : @execution.SourceLocation
  mut head : @server.PromotionHead
  mut protected_source : Bool
  mut open_after : Int32?
  mut finish_check : @execution.Reference?
  mut request : (@app.RevisionId, @server.PromotionPatch)?
}

///|
impl @server.PromotionRepository for ReviewRepo with fn with_head(
  self,
  project,
  _,
  use_head,
) {
  @expect.expect(project).to_equal(self.c.f.project)
  if self.finish_check is Some(id) {
    self.finish_check = None
    ignore(self.c.execution().dispatch(project, id))
  }
  if self.open_after is Some(remaining) {
    if remaining == 0 {
      self.open_after = None
      return use_head({ ..self.head, review: Open, })
    }
    self.open_after = Some(remaining - 1)
  }
  use_head(self.head)
}

///|
impl @server.PromotionRepository for ReviewRepo with fn writable(
  self,
  project,
  location,
) {
  !self.protected_source &&
  project == self.c.f.project &&
  location == self.location
}

///|
impl @server.PromotionRepository for ReviewRepo with fn prepare(
  self,
  project,
  id,
  patch,
) {
  guard project == self.c.f.project && patch.source.base == self.head.commit else {
    fail("wrong base")
  }
  if self.request is Some((existing, prior)) {
    @expect.expect(existing).to_equal(id)
    @expect.expect(prior.content).to_equal(patch.content)
  }
  self.request = Some((id, patch))
}

///|
fn rev(mark : String) -> @app.RevisionId raise {
  @app.RevisionId(mark.repeat(40))
}

///|
async fn TrialCase::repo(self : TrialCase) -> ReviewRepo {
  let files = @server.promotion_files(self.f.folder)
  let location : @execution.SourceLocation = {
    repository: ref_("project-repo"),
    branch: @app.LineName("main"),
    layer: Workspace,
    path: ref_(files.workspace_packs[0].path()),
  }
  self.grant(location~)
  {
    c: self,
    location,
    head: {
      repository: location.repository,
      branch: location.branch,
      commit: rev("a"),
      files,
      review: Open,
    },
    protected_source: false,
    open_after: None,
    finish_check: None,
    request: None,
  }
}

///|
fn ReviewRepo::service(self : ReviewRepo) -> @server.WorkflowPromotions raise {
  @server.WorkflowPromotions(self.c.trials(), self, self.c.f.folder)
}

///|
async fn ReviewRepo::approve(
  self : ReviewRepo,
  t : @server.TrialPreview,
) -> @server.PromotionPreview {
  let f = self.c.f
  let owner = f.policy.owner_access
  let service = self.service()
  let p = service.preview(f.project, owner, t.id)
  f.now = @app.UnixMillis(f.now.to_int64() + 1)
  service.approve(f.project, owner, p)
  service.prepare(f.project, owner, p.id)
  p
}

///|
async fn ReviewRepo::write(self : ReviewRepo, content : String) -> Unit {
  @fs.write_file(
    self.c.f.folder
    .child(".mission-control")
    .child("workflows")
    .child("trial-flow.yaml")
    .to_string(),
    content,
    create_mode=CreateOrTruncate,
  )
}

///|
async fn ReviewRepo::merged(self : ReviewRepo) -> @server.PromotionReview {
  guard self.request is Some((id, patch)) else { fail("no approved review") }
  self.write(patch.content)
  let files = @server.promotion_files(self.c.f.folder)
  let review : @server.PromotionReview = {
    request: id,
    location: self.location,
    base: self.head.commit,
    reviewer: self.c.f.policy.owner,
    reviewed: rev("b"),
    merged: rev("c"),
    reviewed_files: files,
    merged_files: files,
  }
  self.head = {
    ..self.head,
    files,
    commit: review.merged,
    review: Merged(review),
  }
  review
}

///|
async fn ReviewRepo::git(self : ReviewRepo, args : Array[String]) -> String {
  let root = self.c.f.folder.child(".mission-control")
  let empty = root.child("empty.gitconfig").to_string()
  @fs.write_file(empty, "", create_mode=CreateOrTruncate)
  let options = []
  for setting in @core.isolated_git_settings() {
    options.push("-c")
    options.push(setting.name + "=" + setting.value)
  }
  let (code, out, err) = @process.collect_output(
    "git",
    [..options, ..args],
    extra_env={
      "GIT_CONFIG_NOSYSTEM": "1",
      "GIT_CONFIG_GLOBAL": empty,
      "GIT_ATTR_NOSYSTEM": "1",
      "GIT_CEILING_DIRECTORIES": root.to_string(),
    },
    cwd=root.to_string(),
    no_console_window=true,
  )
  guard code == 0 else {
    fail("git \{args.join(" ")} exited \{code} \{err.text()}")
  }
  out.text().trim().to_owned()
}

///|
async fn ReviewRepo::commit(
  self : ReviewRepo,
  message : String,
) -> @app.RevisionId {
  ignore(self.git(["add", "--", "workflows/trial-flow.yaml"]))
  ignore(self.git(["commit", "-q", "-m", message]))
  @app.RevisionId(self.git(["rev-parse", "HEAD"]))
}

///|
async fn TrialCase::another(
  self : TrialCase,
  run : @app.LiveRunId,
) -> @execution.Snapshot {
  let f = self.f
  ignore(
    self.runs.start_live_run(
      {
        project: f.project,
        run_id: Some(run),
        binding: @app.LiveRunBinding(
          level=Change,
          branch=@app.LineName("feat/" + run.to_string()),
        ),
        workflow: @app.WireWorkflowName("trial-flow"),
        stage: @app.WireStageId("propose"),
        step: None,
        policy: None,
      },
      f.folder,
    ),
  )
  self.execution().sync_live_run(f.project, run).snapshot
}

///|
fn deliver() -> @app.LiveRunAdvanceAction raise {
  AdvanceStage(
    stage=@app.WireStageId("deliver"),
    step=None,
    gate_satisfied=None,
  )
}

///|
async fn ReviewRepo::finish(
  self : ReviewRepo,
  id : @app.RevisionId,
) -> @server.PromotionReport {
  let f = self.c.f
  self.service().reconcile(f.project, f.policy.owner_access, id)
}

///|
async fn ReviewRepo::select_runs(
  self : ReviewRepo,
  id : @app.RevisionId,
  runs : ReadOnlyArray[@app.LiveRunId],
) -> @server.PromotionPreview {
  let f = self.c.f
  let owner = f.policy.owner_access
  let p = self.service().preview_adoption(f.project, owner, id, runs)
  self.service().select(f.project, owner, p)
  p
}
