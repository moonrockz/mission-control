///|
async test "review resolves relative paths directly without opening or reconciling projects" {
  let fake = launcher()
  let outcome = @command.execute(
    ["setup", "--existing", "docs", "--no-knowledge", "--workflow"],
    fake.host(),
  )
  let summary = stdout(outcome).join("\n")
  guard fake.calls is [_, call] else { fail("expected start and one review") }
  let request : @app.RepositorySetupRequest = @json.from_json(
    @json.parse(call.strip_prefix("repository_setup ").unwrap().to_owned()),
  )
  @expect.expect_all(s => {
    s.expect(outcome.exit.to_int()).to_equal(0)
    s.expect(request.target).to_equal(Existing("/w/docs"))
    s
    .expect(request.options)
    .to_equal({ product: true, knowledge: false, workflow: true, })
    s.expect(request.confirm).to_equal(None)
    for
      text in [
        "Location · /w/docs", "Product · keep", "Knowledge · skip", "Workflow · include",
        "Keep · Existing product", "Add · Register docs", "--confirm reviewed",
      ] {
      s.expect(summary.contains(text), label=text).to_be_true()
    }
  })
}

///|
async test "interactive setup confirms only a clean review and an explicit yes" {
  for answer in [None, Some(""), Some("no"), Some("y"), Some("YES")] {
    let fake = launcher()
    let outcome = @command.execute(
      ["setup", "--starter", "docs", "--interactive"],
      {
        ..fake.host(),
        read_stdin_line: Some(fn() {
          answer.map(a => @command.StdinLine::Line(a))
        }),
      },
    )
    let confirmed = answer == Some("YES")
    let summary = stdout(outcome).join("\n")
    @expect.expect_all(s => {
      s.expect(outcome.exit.to_int()).to_equal(0)
      s.expect(fake.written is [Stdout(_), Stdout(_)]).to_be_true()
      s.expect(fake.calls.length()).to_equal(if confirmed { 3 } else { 2 })
      if confirmed {
        s
        .expect(fake.calls.last().unwrap().contains("\"confirm\":\"reviewed\""))
        .to_be_true()
        s.expect(summary.contains("Project · urn:mc:proj:docs")).to_be_true()
      } else {
        s.expect(summary.contains("Cancelled")).to_be_true()
      }
    })
  }
  let fake = launcher()
  let outcome = @command.execute(
    ["setup", "--starter", "taken", "--interactive"],
    { ..fake.host(), read_stdin_line: Some(fn() { Some(Line("yes")) }), },
  )
  @expect.expect_all(s => {
    s.expect(outcome.exit.to_int()).to_equal(1)
    s.expect(fake.calls.length()).to_equal(2)
    s.expect(fake.written.is_empty()).to_be_true()
    s
    .expect(
      stdout(outcome).join("\n").contains("Conflict · Location occupied"),
    )
    .to_be_true()
  })
}
