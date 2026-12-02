///|
fn validate(args : Array[String]) -> @request.ValidateRequest raise {
  guard @request.Request::parse(Kb(Validate), args) is Validate(r) else {
    fail("not validate")
  }
  r
}

///|
fn refusal(
  command : @contracts.Command,
  args : Array[String],
) -> @request.UsageError? {
  try @request.Request::parse(command, args) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
test "kb validate defaults" {
  let r = validate([])
  assert_eq(r.targets, CurrentDir)
  assert_eq(r.format, Text)
  assert_false(r.strict)
  assert_true(r.related is None)
  assert_eq(r.select.length(), 0)
}

///|
test "kb validate options" {
  let r = validate([
    "docs", "--format", "jsonl", "--strict", "--use", "openspec", "--use=rules/x.yaml",
    "--select", "type=Decision", "--select=owner=platform", "--related=2", "--direction",
    "in", "--severity", "concept-missing-title=error", "--skip", "link-broken", "more",
  ])
  assert_eq(r.targets.to_paths(), ["docs", "more"])
  assert_eq(r.format, Jsonl)
  assert_true(r.strict)
  assert_eq(r.rules.uses.iter().collect(), [
    Builtin(OpenSpec),
    PackPath("rules/x.yaml"),
  ])
  assert_true(r.select[0] is TypeIs(_))
  assert_true(r.select[1] is FieldIs(_, "platform"))
  guard r.related is Some(related) else { fail("related") }
  assert_eq(related.depth.steps(), 2)
  assert_eq(related.direction, Incoming)
  assert_eq(r.rules.severities.length(), 1)
  assert_eq(r.rules.skips.map(n => n.to_string()), ["link-broken"])
}

///|
test "--related takes its depth only inline, and defaults to both directions" {
  let r = validate(["--related", "docs"])
  guard r.related is Some(related) else { fail("related") }
  assert_eq(related.depth.steps(), 1)
  assert_eq(related.direction, Both)
  assert_eq(r.targets.to_paths(), ["docs"])
}

///|
test "--stdin reads targets from standard input" {
  assert_eq(validate(["--stdin"]).targets, Stdin)
  assert_eq(
    refusal(Kb(Validate), ["--stdin", "docs"]),
    Some(Conflict("--stdin", "docs")),
  )
}

///|
test "usage errors" {
  let cases : Array[(Array[String], @request.UsageError)] = [
    (["--format", "xml"], InvalidValue("--format", "xml", "use text or jsonl")),
    (["--format"], MissingValue("--format")),
    (["--nope"], UnknownOption("--nope")),
    (
      ["--related=0"],
      InvalidValue("--related", "0", "a depth is a whole number from 1"),
    ),
    (
      ["--related=x"],
      InvalidValue("--related", "x", "a depth is a whole number from 1"),
    ),
    (
      ["--related", "--direction", "up"],
      InvalidValue("--direction", "up", "use both, out or in"),
    ),
    (["--direction", "in"], Needs("--direction", "--related")),
    (
      ["--severity", "concept-missing-title=loud"],
      InvalidValue("--severity", "loud", "use error, warn or info"),
    ),
    (
      ["--severity", "nolevel"],
      InvalidValue("--severity", "nolevel", "use KEY=VALUE"),
    ),
    (
      ["--skip", "Bad_Name"],
      InvalidValue("--skip", "Bad_Name", "a rule name is kebab case"),
    ),
    (
      ["--select", "bundle=a//b"],
      InvalidValue("--select", "bundle=a//b", "not a valid filter"),
    ),
    (
      ["--use", ""],
      InvalidValue("--use", "", "give a profile name or a rule pack path"),
    ),
  ]
  for case in cases {
    assert_eq(refusal(Kb(Validate), case.0), Some(case.1), msg=case.0.join(" "))
  }
}

///|
test "kb rules commands" {
  guard @request.Request::parse(Kb(Rules(List)), ["docs", "--format", "jsonl"])
    is RulesList(r) else {
    fail("list")
  }
  assert_eq(r.format, Jsonl)
  guard @request.Request::parse(Kb(Rules(Show)), ["link-broken", "docs"])
    is RulesShow(rule, shown) else {
    fail("show")
  }
  inspect(rule, content="link-broken")
  assert_eq(shown.targets.to_paths(), ["docs"])
  assert_eq(refusal(Kb(Rules(Show)), []), Some(MissingValue("rule")))
  assert_eq(
    @request.Request::parse(Kb(Rules(Check)), ["a.yaml", "b.yaml"]),
    RulesCheck(["a.yaml", "b.yaml"], Text),
  )
  assert_eq(
    @request.Request::parse(Kb(Rules(Test)), ["--format=jsonl"]),
    RulesTest([], Jsonl),
  )
  assert_eq(
    refusal(Kb(Rules(Check)), ["--strict"]),
    Some(UnknownOption("--strict")),
  )
}

///|
test "kb profiles and config commands" {
  assert_eq(@request.Request::parse(Kb(Profiles(List)), []), ProfilesList(Text))
  assert_eq(
    @request.Request::parse(Kb(Profiles(Show)), [
      "openspec", "--format", "jsonl",
    ]),
    ProfilesShow("openspec", Jsonl),
  )
  assert_eq(refusal(Kb(Profiles(Show)), []), Some(MissingValue("profile")))
  assert_eq(refusal(Kb(Profiles(List)), ["x"]), Some(UnexpectedArgument("x")))
  assert_eq(
    @request.Request::parse(Config(Show), ["--format", "jsonl"]),
    ConfigShow(Jsonl),
  )
  assert_eq(@request.Request::parse(Version, []), Version)
}

///|
test "usage messages" {
  inspect(
    @request.UsageError::InvalidValue("--format", "xml", "use text or jsonl").message(),
    content="'xml' is not a valid value of '--format': use text or jsonl",
  )
  inspect(
    @request.UsageError::Needs("--direction", "--related").message(),
    content="'--direction' needs '--related'",
  )
}

///|
test "--help after a command asks for the usage of the command" {
  assert_eq(
    @request.Request::parse(Kb(Validate), ["docs", "--help"]),
    CommandHelp(Kb(Validate)),
  )
  assert_eq(
    @request.Request::parse(Config(Show), ["-h"]),
    CommandHelp(Config(Show)),
  )
}
