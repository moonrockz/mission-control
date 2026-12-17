///|
test "repository setup selects exactly one target and keeps positional registration" {
  let id = @app.ProjectId("urn:mc:proj:docs")
  let ws = @app.WorkspaceId("urn:mc:ws:main")
  let project = ["--workspace", ws.to_string(), "--project", id.to_string()]
  let cases : Array[(Array[String], @app.RepositoryTarget)] = [
    (["--starter", "docs"], Starter("docs")),
    (["--demo=orbit"], Demo("orbit")),
    (["--existing", "."], Existing(".")),
    (project, Registered(id, Some(ws))),
    ([..project, "--demo-copy"], DemoCopy(id, Some(ws))),
    (["--demo-copy", "--existing", "docs"], CopyPath("docs")),
    (["--reset-demo", id.to_string()], ResetDemo(id)),
    (["--exit-demo", id.to_string()], ExitDemo(id)),
  ]
  for item in cases {
    let (args, target) = item
    let parsed = @request.Request::parse(Setup, args)
    guard parsed is RepositorySetup(selected, options, mode, _) else {
      fail("setup \{args.join(" ")} did not select repository setup")
    }
    @expect.expect_all(s => {
      s.expect(selected).to_equal(target)
      s.expect(mode).to_equal(Preview)
      s
      .expect(options)
      .to_equal({ product: true, knowledge: true, workflow: false, })
    })
  }
  let register = @request.Request::parse(Setup, ["."])
  let status = @request.Request::parse(Setup, ["--status", "."])
  @expect.expect_all(s => {
    s.expect(register is Setup(Some("."), false, _)).to_be_true()
    s.expect(status is Setup(Some("."), true, _)).to_be_true()
  })
}

///|
test "invalid combinations cannot fall through to registration or confirmation" {
  @expect.expect_all(s => {
    for
      args in [
        [".", "--existing", "."],
        ["--demo", "a", "--starter", "b"],
        ["--existing", ".", "--status"],
        ["--confirm", "yes"],
        [".", "--interactive"],
        ["--starter", "a", "--confirm", "a", "--interactive"],
        ["--starter", "a", "--confirm", "a", "--confirm", "b"],
        ["--starter", "a", "--confirm="],
        ["--starter", "a", "--demo-copy"],
        ["--no-product"],
        ["--demo", "orbit", "--workflow"],
        ["--project", "docs"],
        ["--workspace", "urn:mc:ws:main"],
        ["--workspace", "main", "--project", "urn:mc:proj:docs"],
        ["--demo-copy"],
        ["--existing="],
        ["--existing", "--interactive"],
      ] {
      s
      .expect(refusal(Setup, args) is Some(_), label=args.join(" "))
      .to_be_true()
    }
  })
}
