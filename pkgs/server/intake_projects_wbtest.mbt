///|
priv struct CountProjectReads {
  mut calls : Int32
}

///|
impl @core.ProjectItemSource for CountProjectReads with fn project_items(
  self,
  _,
  _,
) {
  self.calls += 1
  Done(Err(NotInstalled))
}

///|
async test "project commands check access, scope and issue kind before any provider read" {
  with_product_test_app(fn(_, _) { () }, async fn(original, target, _, _) {
    let counter : CountProjectReads = { calls: 0, }
    let app = {
      ..original,
      work_sources: WorkSources(project_item_source=counter),
    }
    make_private_folder(app.folder.path())
    guard app.resolve_sync_workspace(target) is Ok(ws) else {
      fail("workspace")
    }
    for
      source in [
        @app.WorkSource::Issue({
          url: "https://github.com/example/calendar/issues/42",
          node_id: "I_42",
          title: "Issue",
          state: "open",
        }),
        @app.WorkSource::Discussion({
          url: "https://github.com/example/calendar/discussions/42",
          node_id: "D_42",
          title: "Discussion",
          answered: false,
        }),
      ] {
      let item = source_id(target, source)
      app.save_work({
        target,
        id: item,
        schema: if source is Issue(_) {
          1
        } else {
          2
        },
        source,
        observed_at: (app.now)(),
        promotion: None,
        delivery: None,
      })
      let read : @app.QueryWorkProjects = { target, item, inspect: true, }
      let write : @app.LinkWorkProject = {
        target,
        item,
        expected: "a".repeat(64),
      }
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
        ws.name,
      ])
      assert_true(app.query_work_projects(read) is Refused(_))
      assert_true(
        app.query_work_projects({ ..read, inspect: false, }) is Refused(_),
      )
      assert_true(app.link_work_project(write) is Refused(_))
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_writes=[
        ws.name,
      ])
      assert_true(app.link_work_project(write) is Refused(_))
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy::allow_all()
      if source is Discussion(_) {
        assert_true(app.query_work_projects(read) is Refused(_))
        assert_true(app.link_work_project(write) is Refused(_))
      }
      assert_eq(counter.calls, 0)
    }
  })
}
