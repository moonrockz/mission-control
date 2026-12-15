///|
async fn calendar_issue(
  server : @server.RunningServer,
  root : @core.FolderPath,
) -> (@app.WorkspaceRef, @app.WorkItemRef) {
  let project = server.call(@app.add_project, {
      path: root.to_string(),
      title: Some(@app.ProjectTitle("Calendar")),
      caption: None,
    }).project.id
  guard server.call(@app.list_workspaces, project) is Populated(set) else {
    fail("workspace")
  }
  let target : @app.WorkspaceRef = { project, workspace: set.default_id(), }
  guard server.call(@app.change_work, {
      target,
      change: Track(@fixture.url, "I_42"),
    })
    is Items([item]) else {
    fail("track")
  }
  return (target, item.id.unwrap())
}

///|
async fn link_bytes(home : @core.InstanceFolder) -> Map[String, Bytes] {
  let saved : Map[String, Bytes] = Map([])
  for name in @fs.readdir(home.path(), sort=true) {
    if name.has_prefix("issues-") || name.has_prefix("project-links-") {
      saved[name] = @fs.read_file(home.file(name)).binary()
    }
  }
  saved
}

///|
async test "P42 inspection offers distinct selections without changing work or Today" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="project-intake-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let root = tmp.child("calendar")
  @fs.mkdir(root.to_string())
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "I_42", }
  let boards : @fixture.Boards = {
    calls: 0,
    page: Some(
      @fixture.page([
        @fixture.board(2, "In progress"),
        @fixture.board(1, "Done"),
      ]),
    ),
  }
  @fixture.serve_once(home, fixture, boards~, server => {
    let (target, item) = calendar_issue(server, root)
    let before = link_bytes(home)
    let today = server.call(@app.list_workspace_work, target)
    let req : @app.QueryWorkProjects = { target, item, inspect: true, }
    guard server.call(@app.query_work_projects, req) is Projects([a, b]) else {
      fail("two visible projects")
    }
    assert_eq(a.project.title, b.project.title)
    assert_true(a.confirmation is Some(_) && b.confirmation is Some(_))
    assert_not_eq(a.confirmation, b.confirmation)
    assert_eq(a.project.status, Some("Done"))
    assert_eq(b.project.status, Some("In progress"))
    boards.page = Some(@fixture.page([]))
    assert_eq(server.call(@app.query_work_projects, req), Projects([]))
    for
      row in [
        @fixture.board(1, ""),
        @fixture.board(1, "Done").replace(old="\"Done\"", new="null"),
        @fixture.board(1, "Done").replace(
          old="SingleSelectValue",
          new="TextValue",
        ),
      ] {
      boards.page = Some(@fixture.page([row]))
      guard server.call(@app.query_work_projects, req) is Projects([one]) else {
        fail("missing option")
      }
      assert_eq(one.project.status, None)
    }
    assert_eq(boards.calls, 5)
    assert_true(
      server.call(@app.query_work_projects, {
        ..req,
        item: @app.WorkItemRef("work-unknown"),
      })
      is Refused(_),
    )
    assert_true(
      server.call(@app.query_work_projects, {
        ..req,
        target: {
          ..target,
          workspace: @app.WorkspaceId("urn:mc:ws:other-12345678"),
        },
      })
      is Refused(_),
    )
    assert_eq(boards.calls, 5)
    assert_eq(link_bytes(home), before)
    assert_eq(server.call(@app.list_workspace_work, target), today)
  })
}

///|
priv struct P42 {
  item : @app.WorkItemRef
  previews : ReadOnlyArray[@app.WorkProject]
  links : ReadOnlyArray[@app.WorkProject]
  writes : Int32
  offline_reads : Int32
  work_count : Int32
  verified : Bool
}

///|
impl @moonspec.World for P42 with fn configure(self, setup) {
  setup.given0(
    "calendar issue 42 is open and tracked once with no verified merge",
    () => {
      assert_eq(self.previews[0].issue_id, "I_42")
      assert_eq(self.previews[0].work_id, self.item)
    },
  )
  setup.given2("its release board says {string} and support says {string}", (
    a : String,
    b : String,
  ) => {
    assert_eq(self.previews[0].project.status, Some(a))
    assert_eq(self.previews[1].project.status, Some(b))
  })
  setup.when0("I inspect its GitHub Projects and confirm each selection", () => {
    assert_eq(self.previews.length(), 2)
    assert_eq(self.writes, 2)
  })
  setup.when0("I restart Mission Control without GitHub access", () => {
    assert_eq(self.offline_reads, 0)
  })
  setup.then0("the same work item has exactly two saved project links", () => {
    assert_eq(self.links.length(), 2)
    for i, link in self.links {
      assert_eq(link.work_id, self.item)
      assert_eq(link.project, self.previews[i].project)
      assert_true(link.confirmation is None)
    }
  })
  setup.then2("release says {string} and support says {string}", (
    a : String,
    b : String,
  ) => {
    assert_eq(self.links[0].project.status, Some(a))
    assert_eq(self.links[1].project.status, Some(b))
  })
  setup.then0(
    "the work list still has one open issue and delivery is unverified",
    () => {
      assert_eq(self.work_count, 1)
      assert_false(self.verified)
    },
  )
}

///|
async test "P42 two independent confirmations on one issue survive restart" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="project-restart-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let root = tmp.child("calendar")
  @fs.mkdir(root.to_string())
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "I_42", }
  let boards : @fixture.Boards = {
    calls: 0,
    page: Some(
      @fixture.page([
        @fixture.board(1, "Done"),
        @fixture.board(2, "In progress"),
      ]),
    ),
  }
  let mut state = None
  let saved = []
  @fixture.serve_once(home, fixture, boards~, server => {
    let (target, item) = calendar_issue(server, root)
    guard server.call(@app.query_work, { target, query: List, })
      is Items([initial]) &&
      initial.source is Issue(issue) &&
      issue.state == "open" &&
      initial.delivery is None else {
      fail("initial issue")
    }
    guard server.call(@app.query_work_projects, { target, item, inspect: true, })
      is Projects(previews) else {
      fail("preview")
    }
    for row in previews {
      guard server.call(@app.link_work_project, {
          target,
          item,
          expected: row.confirmation.unwrap(),
        })
        is Projects([link]) else {
        fail("link")
      }
      saved.push(link)
      guard server.call(@app.query_work_projects, {
          target,
          item,
          inspect: false,
        })
        is Projects(so_far) else {
        fail("list")
      }
      assert_eq(so_far, ReadOnlyArray::from_array(saved.copy()))
    }
    state = Some((target, item, previews))
    assert_eq(boards.calls, 3)
  })
  let (target, item, previews) = state.unwrap()
  fixture.online = false
  boards.page = None
  @fixture.serve_once(home, fixture, boards~, server => {
    guard server.call(@app.query_work_projects, {
        target,
        item,
        inspect: false,
      })
      is Projects(links) else {
      fail("offline list")
    }
    guard server.call(@app.query_work, { target, query: List, }) is Items(items) &&
      items is [only] &&
      only.id == Some(item) &&
      only.source is Issue(issue) &&
      issue.state == "open" &&
      only.promotion is None else {
      fail("open issue")
    }
    let result : P42 = {
      item,
      previews,
      links,
      writes: saved.length(),
      offline_reads: boards.calls - 3,
      work_count: items.length(),
      verified: only.delivery is Some(_),
    }
    let options = @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "work-intake-acceptance/features/projects.feature",
      ),
    ])
    @moonspec.run_or_fail(() => result, options)
    for
      bad in [
        { ..result, work_count: 2, },
        { ..result, links: [links[0]], },
        { ..result, verified: true, },
      ] {
      assert_eq(@moonspec.run(() => bad, options).summary.failed, 1)
    }
    boards.page = Some(
      @fixture.page([
        @fixture.board(2, "In progress"),
        @fixture.board(1, "Done"),
      ]),
    )
    let before = link_bytes(home)
    assert_eq(
      server.call(@app.link_work_project, {
        target,
        item,
        expected: previews[0].confirmation.unwrap(),
      }),
      Projects([links[0]]),
    )
    assert_eq(link_bytes(home), before)
    let file = home.file(
      before.keys().find_first(n => n.has_prefix("project-links-")).unwrap(),
    )
    // A crash before the private rename leaves the complete old file in use.
    @fs.write_file(file + ".new-1", "partial", create_mode=CreateOrTruncate)
    assert_eq(
      server.call(@app.query_work_projects, { target, item, inspect: false, }),
      Projects(links),
    )
    assert_eq(@fs.read_file(file + ".new-1").text(), "partial")
    @fs.remove(file + ".new-1")
    assert_eq(link_bytes(home), before)
    for
      raw in [
        None,
        Some(@fixture.page([])),
        Some(@fixture.page([@fixture.board(1, "Other")])),
        Some(
          @fixture.page(Array::makei(21, i => @fixture.board(i + 1, "Done"))),
        ),
      ] {
      boards.page = raw
      assert_true(
        server.call(@app.link_work_project, {
          target,
          item,
          expected: previews[0].confirmation.unwrap(),
        })
        is Refused(_),
      )
      assert_eq(link_bytes(home), before)
    }
    boards.page = Some(@fixture.page([@fixture.board(1, "Done")]))
    let original = @fs.read_file(file).text()
    for
      damaged in [
        "{}",
        original.replace(old="Calendar", new="Other"),
        " ".repeat(65537),
      ] {
      @fs.write_file(file, damaged, create_mode=CreateOrTruncate)
      assert_true(
        server.call(@app.query_work_projects, { target, item, inspect: false, })
        is Refused(_),
      )
      assert_true(
        server.call(@app.link_work_project, {
          target,
          item,
          expected: previews[0].confirmation.unwrap(),
        })
        is Refused(_),
      )
      assert_eq(@fs.read_file(file).text(), damaged)
    }
    @fs.write_file(file, original, create_mode=CreateOrTruncate)
    assert_eq(link_bytes(home), before)
  })
}
