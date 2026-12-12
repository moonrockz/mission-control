///|
/// The kind of the parse result, so that a test can say what it expects without the value.
fn parse_kind(args : Array[String]) -> String {
  let _ = parse(args[:]) catch {
    UnknownCommand(_) => return "unknown command"
    UnknownOption(_) => return "unknown option"
    _ => return "other error"
  }
  "ok"
}

///|
test "each path of the command table parses without an unknown command" {
  for row in @commands.table() {
    assert_true(parse_kind(row.path()) != "unknown command", msg=row.name())
  }
}

///|
test "each option of the command table is an option of the parser" {
  for row in @commands.table() {
    for option in row.options() {
      let args = [..row.path(), option.name()]
      if option.takes_value() {
        args.push("x")
      }
      let kind = parse_kind(args)
      assert_true(
        kind != "unknown command" && kind != "unknown option",
        msg="\{row.name()} \{option.name()}: \{kind}",
      )
    }
  }
}

///|
test "the help aliases parse as the help rows of their level" {
  for word in ["help", ..@commands.help_aliases] {
    assert_true(parse([word]) is Help)
    assert_true(parse(["openspec", word]) is Help)
    assert_true(parse(["factory", word]) is FactoryHelp)
    assert_true(parse(["port", word]) is PortHelp)
  }
}

///|
test "a missing factory subcommand names the bundle verbs and each ledger subcommand" {
  let message = usage_error(["factory"])
  for row in @commands.table() {
    let path = row.path()
    if path[0] == "factory" && path[1] != "help" {
      assert_true(message.contains(path[1]), msg=path[1])
    }
  }
  assert_true(
    message.has_prefix(
      "factory needs a command: install, check, converge, open,",
    ),
  )
}

///|
test "factory help has the bundle section and the ledger section" {
  let outcome = factory_help_outcome()
  assert_true(outcome.exit_code is Success)
  let text = outcome.stdout[0]
  assert_true(
    text.contains(
      "Factory bundle:\n  install [--agents LIST] [--profile PROFILE] [--repo PATH]",
    ),
  )
  assert_true(text.contains("Factory ledger:\n  open CHANGE"))
}
