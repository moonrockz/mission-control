///|
priv struct FakeWorktree {
  root : String
  branch : String?
  revision : String?
  unborn : Bool
}

///|
priv struct FakeRepo {
  store : String
  bare : Bool
  remote : String
  worktrees : Array[FakeWorktree]
  mut store_missing : Bool
}

///|
priv struct WorkspaceWorld {
  repos : Array[FakeRepo]
  mut list : @core.ProjectList
  mut last_workspaces : @core.DomainProjectWorkspaces?
  mut saved_urn : @app.WorkspaceId?
  mut clock : Int64
  backends : @core.Backends
  derivers : @core.MetadataDerivers
}

///|
fn WorkspaceWorld::WorkspaceWorld() -> WorkspaceWorld {
  {
    repos: [],
    list: @core.ProjectList::empty(),
    last_workspaces: None,
    saved_urn: None,
    clock: 1764720000000L,
    backends: @server.default_backends(),
    derivers: @server.default_derivers(),
  }
}

///|
fn WorkspaceWorld::next_time(self : WorkspaceWorld) -> @app.UnixMillis {
  let t = self.clock
  self.clock += 1000L
  @app.UnixMillis::UnixMillis(t) catch {
    _ => abort("bad clock")
  }
}

///|
fn WorkspaceWorld::find_repo_for_path(
  self : WorkspaceWorld,
  path : String,
) -> (FakeRepo, String?)? {
  // Deepest worktree root wins (so submodules beat superprojects).
  let mut best : (FakeRepo, String?, Int32)? = None
  for repo in self.repos {
    if repo.bare && (path == repo.store || path.has_prefix(repo.store + "/")) {
      let depth = repo.store.length()
      match best {
        Some((_, _, d)) if depth <= d => ()
        _ => best = Some((repo, None, depth))
      }
    }
    for wt in repo.worktrees {
      if path == wt.root || path.has_prefix(wt.root + "/") {
        let depth = wt.root.length()
        match best {
          Some((_, _, d)) if depth <= d => ()
          _ => best = Some((repo, Some(wt.root), depth))
        }
      }
    }
  }
  best.map(b => (b.0, b.1))
}

///|
fn WorkspaceWorld::find_repo_by_store(
  self : WorkspaceWorld,
  store : String,
) -> FakeRepo? {
  self.repos.iter().find_first(r => r.store == store)
}

///|
fn WorkspaceWorld::machine(self : WorkspaceWorld) -> @server.FakeMachine {
  @server.FakeMachine::FakeMachine(
    on_run=call => {
      guard call.program == @core.ToolName::git() else { return NotInstalled }
      let cwd = call.cwd.to_string()
      if call.args.contains("--is-bare-repository") {
        match self.find_repo_for_path(cwd) {
          Some((repo, _)) => {
            let bare_text = if repo.bare { "true" } else { "false" }
            Exited(code=0, stdout="\{repo.store}\n\{bare_text}\n", stderr="")
          }
          None => Exited(code=128, stdout="", stderr="not a git repository")
        }
      } else if call.args.contains("--show-toplevel") {
        match self.find_repo_for_path(cwd) {
          Some((_, Some(root))) => Exited(code=0, stdout="\{root}\n", stderr="")
          _ => Exited(code=128, stdout="", stderr="not a work tree")
        }
      } else if call.args.contains("remote.origin.url") {
        match self.find_repo_by_store(cwd) {
          Some(repo) if !repo.remote.is_empty() =>
            Exited(code=0, stdout="\{repo.remote}\n", stderr="")
          _ => Exited(code=1, stdout="", stderr="")
        }
      } else if call.args.contains("worktree") {
        match self.find_repo_by_store(cwd) {
          None => Exited(code=128, stdout="", stderr="not a git repository")
          Some(repo) => {
            let buf = StringBuilder()
            if repo.bare {
              buf.write_string("worktree \{repo.store}\u{0}bare\u{0}\u{0}")
            }
            for wt in repo.worktrees {
              buf.write_string("worktree \{wt.root}\u{0}")
              if wt.unborn {
                buf.write_string(
                  "HEAD 0000000000000000000000000000000000000000\u{0}",
                )
              } else if wt.revision is Some(rev) {
                buf.write_string("HEAD \{rev}\u{0}")
              }
              match wt.branch {
                Some(b) => buf.write_string("branch refs/heads/\{b}\u{0}")
                None => buf.write_string("detached\u{0}")
              }
              buf.write_char('\u{0}')
            }
            Exited(code=0, stdout=buf.to_string(), stderr="")
          }
        }
      } else {
        Exited(code=1, stdout="", stderr="unsupported test git command")
      }
    },
    on_look=path => {
      let text = path.to_string()
      for repo in self.repos {
        if repo.store == text && repo.store_missing {
          return Missing
        }
      }
      Folder
    },
  )
}

///|
fn WorkspaceWorld::entry_by_title(
  self : WorkspaceWorld,
  title : String,
) -> @core.Entry raise {
  match
    self.list.entries().iter().find_first(e => e.title.to_string() == title) {
    Some(entry) => entry
    None => fail("no project titled \{title}")
  }
}

///|
impl @moonspec.World for WorkspaceWorld with fn configure(self, setup) {
  setup.given1("a plain folder {string}", (_path : String) => ())
  setup.given3(
    "a Git repository at {string} with store {string} and remote {string}",
    (root : String, store : String, remote : String) => {
      self.repos.push({
        store,
        bare: false,
        remote,
        worktrees: [
          {
            root,
            branch: Some("main"),
            revision: Some("1111111111111111111111111111111111111111"),
            unborn: false,
          },
        ],
        store_missing: false,
      })
    },
  )
  setup.given2("a Git submodule at {string} with store {string}", (
    root : String,
    store : String,
  ) => {
    self.repos.push({
      store,
      bare: false,
      remote: "",
      worktrees: [
        {
          root,
          branch: Some("main"),
          revision: Some("2222222222222222222222222222222222222222"),
          unborn: false,
        },
      ],
      store_missing: false,
    })
  })
  setup.given1("a bare Git repository at {string}", (store : String) => {
    self.repos.push({
      store,
      bare: true,
      remote: "",
      worktrees: [],
      store_missing: false,
    })
  })
  setup.given3(
    "the Git repository {string} has linked worktree {string} on detached revision {string}",
    (store : String, root : String, rev : String) => {
      guard self.find_repo_by_store(store) is Some(repo) else {
        fail("no repo \{store}")
      }
      repo.worktrees.push({
        root,
        branch: None,
        revision: Some(rev),
        unborn: false,
      })
    },
  )
  setup.given4(
    "the Git repository {string} has main worktree {string} on branch {string} at {string}",
    (store : String, root : String, branch : String, rev : String) => {
      guard self.find_repo_by_store(store) is Some(repo) else {
        fail("no repo \{store}")
      }
      if repo.worktrees.iter().find_first(wt => wt.root == root) is None {
        repo.worktrees.push({
          root,
          branch: Some(branch),
          revision: Some(rev),
          unborn: false,
        })
      }
    },
  )
  setup.when1("the folder {string} is added as a project", (path : String) => {
    let validated = @core.UnvalidatedFolderPath::{ raw: path, }.validate(Linux)
    let machine = self.machine()
    let located = machine.answer_sync(self.backends.locate(validated))
    let (title, caption) = machine.answer_sync(
      self.derivers.resolve(located, explicit=@core.DerivedMetadata::empty()),
    )
    let (next, _, _) = self.list.admit(
      located,
      title~,
      caption~,
      self.next_time(),
    )
    self.list = next
  })
  setup.when1("workspaces are observed for project {string}", (title : String) => {
    let entry = self.entry_by_title(title)
    let obs = self.machine().answer_sync(self.backends.observe(entry.anchor))
    let (updated, workspaces, _) = entry.reconcile(obs)
    self.list = self.list.replace_entry(updated)
    self.last_workspaces = Some(workspaces)
    if self.saved_urn is None &&
      workspaces is Populated(set) &&
      set.workspaces().get(0) is Some(first) {
      self.saved_urn = Some(first.id)
    }
  })
  setup.when2("the main worktree {string} switches to unborn branch {string}", (
    root : String,
    branch : String,
  ) => {
    for repo in self.repos {
      for i, wt in repo.worktrees {
        if wt.root == root {
          repo.worktrees[i] = {
            root,
            branch: Some(branch),
            revision: None,
            unborn: true,
          }
        }
      }
    }
  })
  setup.when1("the repository store {string} becomes missing", (store : String) => {
    guard self.find_repo_by_store(store) is Some(repo) else {
      fail("no repo \{store}")
    }
    repo.store_missing = true
  })
  setup.then3(
    "the project list has {int} project with backend {string} and title {string}",
    (count : Int32, backend : String, title : String) => {
      @expect.expect(self.list.entries().length()).to_equal(count)
      let entry = self.list.entries()[0]
      @expect.expect_all(s => {
        s.expect(entry.backend().to_string()).to_equal(backend)
        s.expect(entry.title.to_string()).to_equal(title)
      })
    },
  )
  setup.then1("the project list still has {int} project", (count : Int32) => {
    @expect.expect(self.list.entries().length()).to_equal(count)
  })
  setup.then1("the project list has {int} projects", (count : Int32) => {
    @expect.expect(self.list.entries().length()).to_equal(count)
  })
  setup.then2("the project {string} has derived caption {string}", (
    title : String,
    expected : String,
  ) => {
    let entry = self.entry_by_title(title)
    @expect.expect(entry.caption.map(c => c.to_string())).to_equal(
      Some(expected),
    )
  })
  setup.then2(
    "the project has {int} populated workspace with position {string}",
    (count : Int32, pos : String) => {
      guard self.last_workspaces is Some(Populated(set)) else {
        fail("expected Populated")
      }
      @expect.expect(set.workspaces().length()).to_equal(count)
      let actual = match set.workspaces()[0].position {
        Unversioned => "unversioned"
        Unborn(..) => "unborn"
        OnLine(..) => "on_line"
        Detached(..) => "detached"
      }
      @expect.expect(actual).to_equal(pos)
    },
  )
  setup.then1("the project has {int} populated workspaces", (count : Int32) => {
    guard self.last_workspaces is Some(Populated(set)) else {
      fail("expected Populated")
    }
    @expect.expect(set.workspaces().length()).to_equal(count)
  })
  setup.then1(
    "opening the workspace at {string} makes it the default workspace",
    (root_str : String) => {
      let entry = self.list.entries()[0]
      let root = @core.FolderPath::FolderPath(root_str, Linux)
      let ws_id = @core.workspace_id_of(root)
      let obs = self.machine().answer_sync(self.backends.observe(entry.anchor))
      let (next_list, updated, _, _) = self.list.open_workspace(
        entry.id,
        ws_id,
        obs,
        self.next_time(),
      )
      self.list = next_list
      let (_, ws_after, _) = updated.reconcile(obs)
      guard ws_after is Populated(set) else { fail("expected Populated") }
      @expect.expect(set.default_id()).to_equal(ws_id)
    },
  )
  setup.then2(
    "the workspace URN for {string} is unchanged and its position is {string}",
    (root_str : String, pos : String) => {
      guard self.last_workspaces is Some(Populated(set)) else {
        fail("expected Populated")
      }
      let expected_urn = @core.workspace_id_of(
        @core.FolderPath::FolderPath(root_str, Linux),
      )
      guard set.get(expected_urn) is Some(ws) else { fail("missing workspace") }
      let actual = match ws.position {
        Unversioned => "unversioned"
        Unborn(..) => "unborn"
        OnLine(..) => "on_line"
        Detached(..) => "detached"
      }
      @expect.expect_all(s => {
        s.expect(Some(ws.id)).to_equal(self.saved_urn)
        s.expect(actual).to_equal(pos)
      })
    },
  )
  setup.then1("the project workspaces state is {string}", (expected : String) => {
    let actual = match self.last_workspaces {
      Some(Empty) => "empty"
      Some(Populated(_)) => "populated"
      Some(Unavailable(..)) => "unavailable"
      None => "none"
    }
    @expect.expect(actual).to_equal(expected)
  })
  setup.then2("resolving current folder {string} selects project {string}", (
    folder : String,
    expected_title : String,
  ) => {
    let current = @core.FolderPath::FolderPath(folder, Linux)
    guard self.list.project_of_folder(current) is Some((entry, _)) else {
      fail("no project matched \{folder}")
    }
    @expect.expect(entry.title.to_string()).to_equal(expected_title)
  })
  setup.then2(
    "the project workspaces state is {string} with {int} remembered workspace",
    (expected : String, count : Int32) => {
      guard self.last_workspaces is Some(Unavailable(remembered~, ..)) else {
        fail("expected Unavailable")
      }
      @expect.expect_all(s => {
        s.expect("unavailable").to_equal(expected)
        s.expect(remembered.length()).to_equal(count)
      })
    },
  )
}

///|
async test "Workspace acceptance scenarios" {
  @moonspec.run_or_fail(
    () => WorkspaceWorld::WorkspaceWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "workspace-acceptance/features/workspaces.feature",
      ),
    ]),
  )
}

///|
async test "async answer runs real GitBackend and GitMetadataDeriver over Machine" {
  let world = WorkspaceWorld::WorkspaceWorld()
  world.repos.push({
    store: "/code/payments/.git",
    bare: false,
    remote: "git@github.com:acme/payments.git",
    worktrees: [
      {
        root: "/code/payments",
        branch: Some("main"),
        revision: Some("1111111111111111111111111111111111111111"),
        unborn: false,
      },
    ],
    store_missing: false,
  })
  let machine = world.machine() as &@server.Machine
  let validated = @core.UnvalidatedFolderPath::{ raw: "/code/payments/sub", }.validate(
    Linux,
  )
  let located = @server.answer(world.backends.locate(validated), machine)
  let (title, caption) = @server.answer(
    world.derivers.resolve(located, explicit=@core.DerivedMetadata::empty()),
    machine,
  )
  @expect.expect_all(s => {
    s.expect(title.to_string()).to_equal("payments")
    s.expect(caption.map(c => c.to_string())).to_equal(Some("acme/payments"))
  })
}
