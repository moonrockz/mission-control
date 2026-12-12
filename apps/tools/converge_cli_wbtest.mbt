///|
/// The outcome of the arguments as `main` makes it for a usage error, or
/// `None` when they parse.
fn usage_outcome_of(args : Array[String]) -> Outcome? {
  try {
    let _ = parse(args[:])
    None
  } catch {
    error => Some(usage_outcome(error))
  }
}

///|
/// The parsed options of `factory converge` with `args`.
fn converge_options(args : Array[String]) -> @converge.Options raise {
  guard parse(["factory", "converge", ..args][:]) is FactoryConverge(options) else {
    fail("factory converge did not parse to FactoryConverge")
  }
  options
}

///|
/// The report of a branch whose commits, newest first, are in `log`.
fn report_of(log : String) -> @converge.Report raise {
  @converge.Report(@converge.parse_log(log)[:], [])
}

///|
/// The example run of the design: commit `a` adds 1,500 requirement lines,
/// and commit `b` adds 40 lines to `tasks.md`, with 2 ticked and 6 open tasks.
fn example_report() -> @converge.Report raise {
  let commits = @converge.parse_log(
    (
      #|@@commit bbbb
      #|40	0	openspec/changes/add-codec/tasks.md
      #|@@commit aaaa
      #|1500	0	openspec/changes/add-codec/proposal.md
    ),
  )
  let folder = @converge.change_folders(commits[:])[0]
  @converge.Report(commits[:], [
    @converge.TaskCount::of(
      folder, "- [x] a\n- [x] b\n- [ ] c\n- [ ] d\n- [ ] e\n- [ ] f\n- [ ] g\n- [ ] h\n",
    ),
  ])
}

///|
/// `count` requirement commits of 10 lines each, newest first.
fn requirement_commits(count : Int32) -> String {
  let text = StringBuilder()
  for i = count; i >= 1; i = i - 1 {
    text.write_string(
      "@@commit c0ffee\{i}\n10\t0\topenspec/changes/add-widget/design.md\n",
    )
  }
  text.to_string()
}

///|
/// The JSON line from the start to the key `base`, for the version of this
/// binary.
fn json_head(base : String) -> String {
  "{\"tool\":\"mission-control-tools\",\"version\":\"\{version()}\",\"command\":\"factory converge\",\"base\":\"\{base}\","
}

///|
test "factory converge dispatches before the other factory commands" {
  assert_true(parse(["factory", "converge"][:]) is FactoryConverge(_))
  let options = converge_options([
    "--base", "origin/main", "--max-lines", "10", "--max-commits", "2", "--json",
  ])
  assert_eq(options.base.text(), "origin/main")
  assert_eq(options.max_lines.value(), 10)
  assert_eq(options.max_commits.value(), 2)
  assert_true(options.form is JsonForm)
}

///|
test "factory help lists factory converge and its four options" {
  for args in [["factory", "help"], ["factory", "--help"]] {
    assert_true(parse(args[:]) is FactoryHelp)
  }
  assert_true(parse(["help"][:]) is Help)
  let help = help_outcome()
  assert_true(help.exit_code() is Success)
  assert_true(
    help.stdout()[0]
    .split("\n")
    .any(line => {
      line.contains(
        "  factory converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]  ",
      ) &&
      line.contains(
        "Report the delivery convergence facts of the current branch",
      )
    }),
  )
  let factory_help = factory_help_outcome()
  assert_true(factory_help.exit_code() is Success)
  assert_true(
    factory_help.stdout()[0].contains(
      "  converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]  Report the delivery convergence facts of the current branch",
    ),
  )
}

///|
test "factory without a subcommand names converge" {
  guard usage_outcome_of(["factory"]) is Some(outcome) else {
    fail("factory parsed")
  }
  assert_true(outcome.exit_code() is Usage)
  assert_true(
    outcome.stderr()[0].contains(
      "factory needs a command: install, check, converge,",
    ),
  )
}

///|
test "usage errors of factory converge print the usage and exit with 2" {
  let cases : Array[(Array[String], String)] = [
    (["--head", "topic"], "unknown option '--head'"),
    (["--storage", "local"], "unknown option '--storage'"),
    (["--repo", "."], "unknown option '--repo'"),
    (["--branch", "factory-ledger"], "unknown option '--branch'"),
    (["--store-path", ".dev/factory"], "unknown option '--store-path'"),
    (["topic"], "unexpected argument 'topic'"),
    (["--base"], "option '--base' requires a value"),
    (
      ["--base", "main", "--base", "topic"],
      "option '--base' is given more than one time",
    ),
    (
      ["--max-lines", "many"],
      "invalid budget: a budget must be a whole number above zero: many",
    ),
    (
      ["--max-commits", "0"],
      "invalid budget: a budget must be a whole number above zero: 0",
    ),
    (["--base", "-x"], "invalid --base: not a base reference: -x"),
  ]
  for case in cases {
    let (args, message) = case
    guard usage_outcome_of(["factory", "converge", ..args]) is Some(outcome) else {
      fail("parsed: \{args.join(" ")}")
    }
    assert_eq(outcome.exit_code().to_int(), 2, msg=args.join(" "))
    assert_eq(outcome.stdout(), [], msg=args.join(" "))
    assert_eq(outcome.stderr(), ["mission-control-tools: \{message}", usage()])
  }
}

///|
test "text form: report on standard output, budgets on standard error" {
  let in_budget = converge_outcome(
    example_report(),
    converge_options(["--base", "origin/campaign/x/integration"]),
  )
  assert_true(in_budget.exit_code() is Success)
  assert_eq(in_budget.stderr(), [])
  assert_eq(
    in_budget.stdout().join("\n"),
    (
      #|factory converge: base origin/campaign/x/integration
      #|commits: 2
      #|requirement lines: 1540
      #|delivery lines: 0
      #|commits after the last delivery commit: 2
      #|requirement lines after the last delivery commit: 1540
      #|tasks of add-codec: 2 ticked, 6 open
    ),
  )
  let over = converge_outcome(
    report_of(requirement_commits(6)),
    converge_options(["--max-lines", "50"]),
  )
  assert_eq(over.exit_code().to_int(), 1)
  assert_eq(over.stdout()[0], "factory converge: base origin/main")
  assert_eq(over.stderr(), [
    "mission-control-tools factory: line budget exceeded: 60 requirement lines after the last delivery commit, budget 50",
    "mission-control-tools factory: commit budget exceeded: 6 commits after the last delivery commit, budget 5",
  ])
}

///|
test "JSON form over the line budget: the example run of the design" {
  let outcome = converge_outcome(
    example_report(),
    converge_options([
      "--base", "origin/campaign/x/integration", "--max-lines", "1000", "--json",
    ]),
  )
  assert_eq(outcome.exit_code().to_int(), 1)
  assert_eq(outcome.stderr(), [])
  assert_eq(outcome.stdout(), [
    json_head("origin/campaign/x/integration") +
    "\"ok\":false,\"commits\":2,\"requirement_lines\":1540,\"delivery_lines\":0,\"commits_after_last_delivery\":2,\"requirement_lines_after_last_delivery\":1540,\"tasks\":[{\"change\":\"add-codec\",\"ticked\":2,\"open\":6}],\"budgets\":{\"lines\":1000,\"commits\":5},\"exceeded\":[{\"LineBudget\":{\"lines\":1540,\"budget\":1000}}]}",
  ])
}

///|
test "JSON form over the commit budget" {
  let outcome = converge_outcome(
    report_of(requirement_commits(6)),
    converge_options(["--json"]),
  )
  assert_eq(outcome.exit_code().to_int(), 1)
  assert_eq(outcome.stderr(), [])
  assert_eq(outcome.stdout(), [
    json_head("origin/main") +
    "\"ok\":false,\"commits\":6,\"requirement_lines\":60,\"delivery_lines\":0,\"commits_after_last_delivery\":6,\"requirement_lines_after_last_delivery\":60,\"tasks\":[],\"budgets\":{\"lines\":2000,\"commits\":5},\"exceeded\":[{\"CommitBudget\":{\"commits\":6,\"budget\":5}}]}",
  ])
}

///|
test "JSON form over the two budgets: LineBudget before CommitBudget" {
  let outcome = converge_outcome(
    report_of(requirement_commits(6)),
    converge_options(["--json", "--max-lines", "59"]),
  )
  assert_eq(outcome.exit_code().to_int(), 1)
  assert_eq(outcome.stdout(), [
    json_head("origin/main") +
    "\"ok\":false,\"commits\":6,\"requirement_lines\":60,\"delivery_lines\":0,\"commits_after_last_delivery\":6,\"requirement_lines_after_last_delivery\":60,\"tasks\":[],\"budgets\":{\"lines\":59,\"commits\":5},\"exceeded\":[{\"LineBudget\":{\"lines\":60,\"budget\":59}},{\"CommitBudget\":{\"commits\":6,\"budget\":5}}]}",
  ])
}

///|
test "JSON form in budget" {
  let outcome = converge_outcome(
    report_of(requirement_commits(5)),
    converge_options(["--json"]),
  )
  assert_true(outcome.exit_code() is Success)
  assert_eq(outcome.stderr(), [])
  assert_eq(outcome.stdout(), [
    json_head("origin/main") +
    "\"ok\":true,\"commits\":5,\"requirement_lines\":50,\"delivery_lines\":0,\"commits_after_last_delivery\":5,\"requirement_lines_after_last_delivery\":50,\"tasks\":[],\"budgets\":{\"lines\":2000,\"commits\":5},\"exceeded\":[]}",
  ])
}

///|
/// A read function that gives `report` and keeps the base that it gets.
fn reading(
  report : @converge.Report,
  bases : Array[String],
) -> async (@converge.BaseRef) -> @converge.Report raise @converge_git.ConvergeReadError {
  base => {
    bases.push(base.text())
    report
  }
}

///|
/// A read function that raises `error`.
fn failing(
  error : @converge_git.ConvergeReadError,
) -> async (@converge.BaseRef) -> @converge.Report raise @converge_git.ConvergeReadError {
  _ => raise error
}

///|
async test "factory converge reads the base of the options" {
  let bases = []
  let outcome = execute_converge(
    converge_options(["--base", "main"]),
    reading(report_of(requirement_commits(1)), bases),
  )
  assert_eq(bases, ["main"])
  assert_true(outcome.exit_code() is Success, msg=outcome.stderr().join("\n"))
  assert_eq(outcome.stdout()[0], "factory converge: base main")
  assert_true(outcome.stdout()[1].contains("requirement lines: 10"))
}

///|
async test "factory converge over a budget exits with 1 and names the budget" {
  let outcome = execute_converge(
    converge_options(["--base", "main", "--max-lines", "9"]),
    reading(report_of(requirement_commits(1)), []),
  )
  assert_eq(outcome.exit_code().to_int(), 1)
  assert_eq(outcome.stderr(), [
    "mission-control-tools factory: line budget exceeded: 10 requirement lines after the last delivery commit, budget 9",
  ])
}

///|
async test "a read error gives no JSON object and exit code 1" {
  let errors : Array[@converge_git.ConvergeReadError] = [
    GitFailed("fatal: ambiguous argument 'no-such-branch'"),
    GitNotStarted("no such file: git"),
    UnreadableOutput("git log: the output is not UTF-8"),
  ]
  for error in errors {
    for form in [[], ["--json"]] {
      let outcome = execute_converge(
        converge_options(["--base", "no-such-branch", ..form]),
        failing(error),
      )
      let label = "\{error.message()} \{form.join(" ")}"
      assert_eq(outcome.exit_code().to_int(), 1, msg=label)
      assert_eq(outcome.stdout(), [], msg=label)
      assert_eq(
        outcome.stderr(),
        ["mission-control-tools factory: \{error.message()}"],
        msg=label,
      )
    }
  }
}
