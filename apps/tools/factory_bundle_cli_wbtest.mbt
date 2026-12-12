///|
test "factory install and check parse their options and keep the agents in table order" {
  guard parse([
      "factory", "install", "--agents", "codex,claude", "--profile", "scala3-sbt-kyo",
      "--repo", "x",
    ])
    is FactoryBundle(
      FactoryInstall(Some(agents), Some(Scala3SbtKyo)),
      repository,
    ) else {
    fail("not a factory install")
  }
  assert_eq(agents.map(agent => agent.id()), ["claude", "codex"])
  assert_eq(repository.text(), "x")
  assert_true(
    parse(["factory", "install"])
    is FactoryBundle(FactoryInstall(None, None), _),
  )
  assert_true(
    parse(["factory", "install", "--profile", "custom"])
    is FactoryBundle(FactoryInstall(None, Some(Custom)), _),
  )
  assert_true(
    parse(["factory", "check", "--json", "--bundle"])
    is FactoryBundle(FactoryCheck(Bundle, JsonReport), _),
  )
  assert_true(
    parse(["factory", "check"])
    is FactoryBundle(FactoryCheck(Snapshot, Text), _),
  )
}

///|
test "the bundle verbs refuse ledger options, positional arguments and malformed values" {
  let cases = [
    (["factory", "check", "--storage", "local"], "unknown option '--storage'"),
    (["factory", "install", "--branch", "x"], "unknown option '--branch'"),
    (
      ["factory", "install", "--store-path", "x"],
      "unknown option '--store-path'",
    ),
    (["factory", "check", "--agents", "claude"], "unknown option '--agents'"),
    (["factory", "check", "--profile", "moonbit"], "unknown option '--profile'"),
    (["factory", "check", "../consumer"], "unexpected argument '../consumer'"),
    (["factory", "install", "change-1"], "unexpected argument 'change-1'"),
    (["factory", "install", "--agents"], "option '--agents' requires a value"),
    (["factory", "install", "--profile"], "option '--profile' requires a value"),
    (
      ["factory", "install", "--agents", "claude", "--agents", "codex"],
      "option '--agents' is given more than one time",
    ),
    (
      ["factory", "install", "--profile", "moonbit", "--profile", "custom"],
      "option '--profile' is given more than one time",
    ),
    (
      ["factory", "check", "--json", "--json"],
      "option '--json' is given more than one time",
    ),
    (["factory", "install", "--agents", "claude,vim"], "unknown agent 'vim'"),
    (
      ["factory", "install", "--agents", "claude", "--profile", "rust"],
      "unknown profile 'rust'",
    ),
    (
      ["factory", "install", "--agents", "all,claude"],
      "invalid agent list 'all,claude'",
    ),
  ]
  for case in cases {
    assert_eq(usage_error(case.0), case.1)
  }
}

///|
test "a change named like a bundle verb is a ledger change" {
  guard parse(["factory", "open", "install", "--base-branch", "main"])
    is Factory(command) else {
    fail("not a ledger command")
  }
  guard command.action() is Open(change_id~, ..) else { fail("not open") }
  assert_eq("\{change_id}", "install")
}

///|
/// The codes of a JSON factory check.
async fn check_codes(root : String, scope : CheckScope) -> Array[String] {
  let outcome = check_example(root, scope, format=JsonReport)
  guard @json.parse(outcome.stdout[0]) is Object(report) &&
    report.get("problems") is Some(Array(problems)) else {
    fail("no problems")
  }
  problems.map(problem => {
    guard problem is Object(fields) && fields.get("code") is Some(String(code)) else {
      return "?"
    }
    code
  })
}

///|
async test "a factory check reports file-set for an omitted lock entry, unsupported-lock for an invalid digest, and line-endings" {
  let root = @async_fs.tmpdir(prefix="factory-codes")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => {
    guard fields.get("files") is Some(Object(files)) else { abort("no files") }
    files.remove(notes_path)
  })
  assert_eq(check_codes(root, Bundle), ["file-set"])
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => {
    guard fields.get("files") is Some(Object(files)) else { abort("no files") }
    files[notes_path] = Json("not a digest")
  })
  assert_eq(check_codes(root, Snapshot), ["unsupported-lock"])
  let _ = @async_fs.remove("\{root}/\{factory_lock}")
  let _ = install_example(root, Some("claude"))
  let skill = @async_fs.read_file("\{root}/\{skill_path}").text()
  @async_fs.write_file(
    "\{root}/\{skill_path}",
    skill.replace_all(old="\n", new="\r\n"),
  )
  assert_eq(check_codes(root, Snapshot), ["line-endings"])
  let outcome = check_example(root, Snapshot)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Line endings: \{skill_path} has CRLF in place of LF. Add \"\{skill_path} text eol=lf\" to .gitattributes and check the file out again.",
  ])
}

///|
async test "a linked .agents/skills folder stops the install before a write through the link" {
  let root = @async_fs.tmpdir(prefix="factory-link")
  defer @async_fs.rmdir(root, recursive=true)
  let outside = @async_fs.tmpdir(prefix="factory-outside")
  defer @async_fs.rmdir(outside, recursive=true)
  @async_fs.mkdir("\{root}/.agents")
  @async_fs.symlink(target=outside, "\{root}/.agents/skills")
  let outcome = install_example(root, Some("claude"))
  assert_true(outcome.exit_code is Failure)
  let sep = if @async.platform is Windows { "\\" } else { "/" }
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Refusing symlink destination: \{@async_fs.realpath(root)}\{sep}.agents\{sep}skills",
  ])
  assert_eq(@async_fs.readdir(outside).length(), 0)
  assert_false(@async_fs.exists("\{root}/\{factory_lock}"))
}

///|
async test "malformed factory lock selections are rejected as unsupported without touching wrappers or lock" {
  let cases : Array[(String, Json)] = [
    ("omitted agents", {}),
    ("empty agents", { "agents": [] }),
    ("duplicate agents", { "agents": ["claude", "claude"] }),
    ("empty agent id", { "agents": [""] }),
    ("empty profile", { "agents": ["claude"], "profile": [] }),
    ("two profiles", { "agents": ["claude"], "profile": ["moonbit", "custom"] }),
  ]
  for case in cases {
    let (label, bad_selection) = case
    let root = @async_fs.tmpdir(prefix="factory-bad-sel")
    defer @async_fs.rmdir(root, recursive=true)
    let _ = install_example(root, Some("claude"))
    edit_lock(root, fields => fields["selection"] = bad_selection)
    let before = files_of(root)
    if label != "empty profile" && label != "two profiles" {
      assert_eq(check_codes(root, Snapshot), ["unsupported-lock"], msg=label)
    }
    assert_eq(check_codes(root, Bundle), ["unsupported-lock"], msg=label)
    for flag in [None, Some("claude")] {
      let outcome = install_example(root, flag)
      assert_true(outcome.exit_code is Failure, msg=label)
      assert_true(
        outcome.stderr[0].has_prefix(
          "mission-control-tools factory: Unsupported factory lock (",
        ),
        msg="\{label}: \{outcome.stderr[0]}",
      )
    }
    assert_eq(files_of(root), before, msg=label)
  }
}
