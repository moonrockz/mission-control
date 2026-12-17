///|
fn digest(c : Char) -> String {
  c.to_string().repeat(64)
}

///|
fn account(c : Char) -> @app.AccountId raise {
  @app.AccountId(digest(c))
}

///|
let effects : ReadOnlyArray[@app.ToolEffect] = [
  ReadOnly,
  WorkspaceMutation,
  DestructiveMutation,
  AdminOrControl,
]

///|
fn allows(
  instance : @accounts.Instance,
  who : Char,
  need : @access.Need,
  projects~ : Array[@app.ProjectId] = [],
) -> Bool raise {
  @access.InstancePolicy(instance, projects)
  .decide(account(who), need, now=@app.UnixMillis(1_000_000L))
  .allowed()
}

///|
/// A shared instance of Sam, `a`, with Lee, `b`, who used an invitation.
fn shared_with_lee() -> @accounts.Instance raise {
  let now = @app.UnixMillis(0L)
  let key : @accounts.MethodKey = GitHub(@app.GitHubUserId("7"))
  let value = @accounts.InvitationDigest(digest('d'))
  @accounts.Instance::shared(
    @accounts.InstanceId(digest('1')),
    account('a'),
    Password(@accounts.LocalLogin("sam")),
    PasswordOrGitHub,
  )
  .issue_invitation(
    account('a'),
    @accounts.InvitationId(digest('e')),
    { digest: value, key, individual: None, expires: @app.UnixMillis(9L), },
    now~,
  )
  .accept_invitation(value, key, account('b'), None, now~)
}

///|
test "each command of the server has a kind, and an unknown command has none" {
  for command in @app.server_commands {
    @expect.expect(@access.CommandAccess::of(command) is Some(_)).to_equal(true)
  }
  @expect.expect(@access.CommandAccess::of("made_up")).to_equal(None)
}

///|
test "only three commands of the whole instance are for every user" {
  let open = @app.server_commands.filter(command => {
    @access.CommandAccess::of(command) is Some(Visit | OwnAccount | Setup)
  })
  @expect.expect(open).to_equal(["app_info", "guided_setup", "list_profiles"])
  for
    command in [
      "list_projects", "list_activity", "list_diagnostics", "list_process_activity",
      "stop_instance", "instance_launch_link", "stop_app", "start_agent_session",
      "read_agent_session", "save_config_file", "add_project",
    ] {
    @expect.expect(@access.CommandAccess::of(command)).to_equal(Some(Operate))
  }
}

///|
test "a user can change their own setup, and not the directory" {
  @expect.expect(@access.CommandAccess::of("guided_setup")).to_equal(
    Some(Setup),
  )
  let own : Array[@app.SetupAction] = [Status, Persona("engineer")]
  let identity : @app.GitHubIdentity = { id: "7", login: "sam", }
  // Through this command a link uses the GitHub CLI of the operator.
  let shared : Array[@app.SetupAction] = [
    VerifyGitHub,
    LinkAccount(identity),
    Register("C:/work"),
  ]
  for action in own {
    let request : @app.SetupRequest = {
      project: None,
      workspace: None,
      action,
    }
    @expect.expect(@access.setup_access(request)).to_equal([OwnAccount])
    // The reply shows what the request names.
    let project = Some(@app.ProjectId("urn:mc:proj:search-11223344"))
    let workspace = Some(@app.WorkspaceId("urn:mc:ws:search-11223344"))
    for
      named in [
        { ..request, project, },
        { ..request, workspace, },
        { ..request, project, workspace, },
      ] {
      @expect.expect(@access.setup_access(named)).to_equal([
        OwnAccount,
        OneProject(ReadOnly),
      ])
    }
  }
  for action in shared {
    @expect.expect(
      @access.setup_access({ project: None, workspace: None, action, }),
    ).to_equal([Operate])
  }
}

///|
test "the permission for one effect is not the permission for another effect" {
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  let policy = @access.InstancePolicy(shared_with_lee(), [project])
  let names = effects.map(effect => {
    policy.decide(
      account('a'),
      UseProject(project, effect),
      now=@app.UnixMillis(0L),
    ).entitlement.text()
  })
  @expect.expect(names).to_equal([
    "project.read", "project.change", "project.delete", "project.control",
  ])
}

///|
test "Lee can read the Account of Lee, and not the one of Sam" {
  let instance = shared_with_lee()
  @expect.expect_all(s => {
    s.expect(try! allows(instance, 'b', Visit)).to_equal(true)
    s
    .expect(try! allows(instance, 'b', UseAccount(try! account('b'))))
    .to_equal(true)
    s
    .expect(try! allows(instance, 'b', UseAccount(try! account('a'))))
    .to_equal(false)
    // The administrator cannot open the Account of Lee.
    s
    .expect(try! allows(instance, 'a', UseAccount(try! account('b'))))
    .to_equal(false)
    // Nobody gets a right over an Account that is not there.
    s
    .expect(try! allows(instance, 'a', UseAccount(try! account('c'))))
    .to_equal(false)
    s.expect(try! allows(instance, 'c', Visit)).to_equal(false)
  })
}

///|
test "only a stored grant manages invitations and registration" {
  let instance = shared_with_lee()
  let without = @accounts.Instance::restore({
    ..instance.records(),
    grants: [{ account: account('b'), right: ManageInvitations, }],
  })
  @expect.expect_all(s => {
    for need in ([ManageInvitations, ManageRegistration] : Array[@access.Need]) {
      s.expect(try! allows(instance, 'a', need)).to_equal(true)
      s.expect(try! allows(instance, 'b', need)).to_equal(false)
      s.expect(try! allows(without, 'a', need)).to_equal(false)
      s
      .expect(try! allows(without, 'b', need))
      .to_equal(need == ManageInvitations)
    }
  })
}

///|
test "the owner of a personal instance can work on its projects and nobody else can" {
  let known = @app.ProjectId("urn:mc:proj:search-11223344")
  let other = @app.ProjectId("urn:mc:proj:search-11223342")
  let personal = @accounts.Instance::personal(
    @accounts.InstanceId(digest('1')),
    account('a'),
  )
  let shared = shared_with_lee()
  let projects = [known]
  @expect.expect_all(s => {
    s.expect(try! allows(personal, 'a', Operate, projects~)).to_equal(true)
    s.expect(try! allows(personal, 'b', Operate, projects~)).to_equal(false)
    s
    .expect(try! allows(personal, 'a', ManageInvitations, projects~))
    .to_equal(false)
    for effect in effects {
      s
      .expect(try! allows(personal, 'a', UseProject(known, effect), projects~))
      .to_equal(true)
      s
      .expect(try! allows(personal, 'a', UseProject(other, effect), projects~))
      .to_equal(false)
      for who in ['a', 'b'] {
        s
        .expect(try! allows(shared, who, UseProject(known, effect), projects~))
        .to_equal(false)
      }
    }
    for who in ['a', 'b'] {
      s.expect(try! allows(shared, who, Operate, projects~)).to_equal(false)
    }
  })
}

///|
test "a request needs the permission for each project that it names" {
  let sam = account('a')
  let one = @app.ProjectId("urn:mc:proj:search-11223344")
  let two = @app.ProjectId("urn:mc:proj:docs-55667788")
  fn needs(command : String, request : Json) -> ReadOnlyArray[@access.Need] {
    @access.CommandAccess::of(command).unwrap().needs(sam, request)
  }

  @expect.expect(needs("app_info", {})).to_equal([Visit])
  @expect.expect(needs("list_profiles", {})).to_equal([UseAccount(sam)])
  // The text of an operator command can name a project, and that gives nothing.
  @expect.expect(needs("add_project", one.to_json())).to_equal([Operate])
  @expect.expect(needs("list_workspaces", one.to_json())).to_equal([
    UseProject(one, ReadOnly),
  ])
  @expect.expect(
    needs("add_comment", {
      "workspace": { "project": one.to_json() },
      "others": [two.to_json(), one.to_json()],
      "text": "See \{two.to_string()}",
    }),
  ).to_equal([
    UseProject(one, WorkspaceMutation),
    UseProject(two, WorkspaceMutation),
  ])
  // A feedback target names its project in a different form.
  for command in ["improvements", "contribute_feedback"] {
    let names = needs(command, {
      "project": one.to_json(),
      "target": "project:\{two.to_string()}",
    })
    @expect.expect(names.length()).to_equal(2)
    @expect.expect(names[1] is UseProject(id, _) && id == two).to_equal(true)
  }
  // A text that only contains an identifier names no project.
  for
    request in (
      [{}, null, "search", { "text": "See \{two.to_string()}" }] : Array[Json]) {
    @expect.expect(needs("list_workspaces", request)).to_equal([Operate])
  }
}

///|
test "a setup request needs its action and its project" {
  let sam = account('a')
  let project = @app.ProjectId("urn:mc:proj:search-11223344")
  fn needs(request : Json) -> ReadOnlyArray[@access.Need] {
    @access.CommandAccess::of("guided_setup").unwrap().needs(sam, request)
  }

  let status : @app.SetupRequest = {
    project: None,
    workspace: None,
    action: Status,
  }
  @expect.expect(needs(ToJson::to_json(status))).to_equal([UseAccount(sam)])
  @expect.expect(needs(ToJson::to_json({ ..status, project: Some(project), }))).to_equal([
      UseAccount(sam),
      UseProject(project, ReadOnly),
    ],
  )
  @expect.expect(
    needs(ToJson::to_json({ ..status, action: Register("C:/work"), })),
  ).to_equal([Operate])
  @expect.expect(needs({ "action": "made up" })).to_equal([Operate])
}
