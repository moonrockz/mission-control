///|
test "version prints the contract version" {
  inspect(@contracts.version(), content="0.2.0")
  guard run(["version"]) is Text(text) else { panic() }
  assert_eq(text, "mission-control " + @contracts.version().to_string())
}

///|
test "help is the default" {
  guard run([]) is Text(text) else { panic() }
  assert_true(text.has_prefix("Usage: mission-control"))
}

///|
test "an unknown command is rejected with the usage exit code" {
  let result = run(["nope"])
  guard result is Unknown(command) else { panic() }
  inspect(command, content="nope")
  assert_eq(result.exit_code().to_int(), 2)
  assert_eq(run(["version"]).exit_code().to_int(), 0)
}

///|
test "the usage lists the nouns and the single commands" {
  assert_eq(
    usage(),
    "Usage: mission-control <command>\n\nCommands:\n  kb         Check and inspect knowledge bundles\n  config     Show the configuration\n  help       Print this help\n  version    Print the version",
  )
}

///|
test "a noun without a verb prints the usage of the noun" {
  let result = run(["kb"])
  guard result is MissingVerb(text) else { panic() }
  assert_true(text.has_prefix("Usage: mission-control kb <command>"))
  assert_true(text.contains("  kb validate "))
  assert_true(text.contains("  kb rules list "))
  assert_eq(result.exit_code().to_int(), 2)
  guard run(["kb", "rules"]) is MissingVerb(rules) else { panic() }
  assert_true(rules.contains("  kb rules test "))
  assert_false(rules.contains("kb validate"))
}

///|
test "an unknown verb names the words" {
  guard run(["kb", "nope", "--strict"]) is Unknown(words) else { panic() }
  inspect(words, content="kb nope")
}

///|
test "noun commands are pending until they are built" {
  let result = run(["kb", "validate", "docs"])
  guard result is Pending(command) else { panic() }
  inspect(command.path_text(), content="kb validate")
  assert_eq(result.exit_code().to_int(), 1)
}

///|
test "exit codes run from 0 to 255" {
  assert_eq(ExitCode::success().to_int(), 0)
  assert_eq(ExitCode::failure().to_int(), 1)
  assert_eq(ExitCode::usage().to_int(), 2)
  assert_eq(ExitCode::ExitCode(0).to_int(), 0)
  assert_eq(ExitCode::ExitCode(255).to_int(), 255)
  for value in [-1, 256] {
    let refused = try ExitCode::ExitCode(value) catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(InvalidExitCode(value)))
  }
}
