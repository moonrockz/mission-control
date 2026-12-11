///|
/// The usage error of the arguments, or `None` when they parse.
fn usage_error(args : Array[String]) -> ConvergeUsageError? {
  try {
    Options::parse(args[:]) |> ignore
    None
  } catch {
    error => Some(error)
  }
}

///|
/// The error of a budget text, or `None` when it is a budget.
fn budget_error(text : String) -> ConvergeUsageError? {
  try {
    Budget(text) |> ignore
    None
  } catch {
    error => Some(error)
  }
}

///|
/// The error of a base text, or `None` when it is a base reference.
fn base_error(text : String) -> ConvergeUsageError? {
  try {
    BaseRef(text) |> ignore
    None
  } catch {
    error => Some(error)
  }
}

///|
/// The error of the log text, or `None` when it parses.
fn log_error(text : String) -> LogError? {
  try {
    parse_log(text) |> ignore
    None
  } catch {
    error => Some(error)
  }
}

///|
test "budget boundaries" {
  for text in ["1", "2000", "999999999"] {
    assert_eq(budget_error(text), None, msg=text)
  }
  for text in ["", "0", "00", "-1", "+1", "1.5", " 1", "1000000000", "many"] {
    assert_eq(budget_error(text), Some(InvalidBudget(text)), msg=text)
  }
  for text in ["", "-x", "--base", "a b", "a\tb", "a\u{7f}"] {
    assert_eq(base_error(text), Some(InvalidBase(text)), msg=text)
  }
  assert_eq(Budget("2000"), Budget::default_lines())
  assert_eq(Budget("5"), Budget::default_commits())
}

///|
test "options: defaults and each option" {
  let defaults = Options::parse([][:])
  assert_eq(defaults.base.text(), "origin/main")
  assert_eq(defaults.max_lines.value(), 2000)
  assert_eq(defaults.max_commits.value(), 5)
  assert_eq(defaults.form, TextForm)
  let given = Options::parse(
    [
      "--json", "--max-commits", "7", "--base", "origin/campaign/x/integration",
      "--max-lines", "100",
    ][:],
  )
  assert_eq(given.base.text(), "origin/campaign/x/integration")
  assert_eq(given.max_lines.value(), 100)
  assert_eq(given.max_commits.value(), 7)
  assert_eq(given.form, JsonForm)
}

///|
test "options: usage errors" {
  let cases : Array[(Array[String], ConvergeUsageError)] = [
    (["--head", "topic"], UnknownOption("--head")),
    (["--storage", "local"], UnknownOption("--storage")),
    (["--repo", "."], UnknownOption("--repo")),
    (["topic"], UnexpectedArgument("topic")),
    (["--base"], MissingValue("--base")),
    (["--json", "--max-lines"], MissingValue("--max-lines")),
    (["--base", "main", "--base", "topic"], RepeatedOption("--base")),
    (["--max-lines", "1", "--max-lines", "2"], RepeatedOption("--max-lines")),
    (
      ["--max-commits", "1", "--max-commits", "1"],
      RepeatedOption("--max-commits"),
    ),
    (["--json", "--json"], RepeatedOption("--json")),
    (["--max-lines", "many"], InvalidBudget("many")),
    (["--max-commits", "0"], InvalidBudget("0")),
    (["--base", "--json"], InvalidBase("--json")),
  ]
  for case in cases {
    let (args, error) = case
    assert_eq(usage_error(args), Some(error), msg=args.join(" "))
  }
}

///|
test "usage error messages" {
  assert_eq(UnknownOption("--head").message(), "unknown option '--head'")
  assert_eq(
    RepeatedOption("--base").message(),
    "option '--base' is given more than one time",
  )
  assert_eq(
    MissingValue("--base").message(),
    "option '--base' requires a value",
  )
  assert_eq(
    InvalidBudget("many").message(),
    "a budget must be a whole number above zero: many",
  )
}

///|
test "output of git log that the parser cannot read" {
  for
    text in [
      "1\t0\tfile.txt\n",
      "\{commit_marker}abcd\n1\t0\n",
      "\{commit_marker}abcd\nx\t0\tfile\n",
      "\{commit_marker}abcd\n1\t0\t\n",
      "\{commit_marker}not-a-commit\n1\t0\tfile\n",
      "\{commit_marker}abcd\n1234567890\t0\tfile\n",
    ] {
    assert_true(log_error(text) is Some(BadOutput(_)), msg=text)
  }
}

///|
test "a quoted path keeps its kind and its change" {
  let commits = parse_log(
    "\{commit_marker}abcd\n\n1\t0\t\"openspec/changes/a/specs/\\303\\251/spec.md\"\n2\t0\t\"apps/\\303\\251.mbt\"\n",
  )
  assert_eq(
    commits[0].changes.iter().map(change => change.path.kind()).collect(),
    [Requirement, Delivery],
  )
  assert_eq(change_folders(commits[:]).map(ChangeFolder::path), [
    "openspec/changes/a",
  ])
  assert_eq(
    parse_log("\{commit_marker}abcd\n1\t0\topenspec/changesets.md\n")[0].changes[0].path.kind(),
    Delivery,
  )
  assert_eq(
    parse_log("\{commit_marker}abcd\n1\t0\topenspec/changes\n")[0].changes[0].path.kind(),
    Delivery,
  )
}

///|
/// The path of the one file of a `--numstat` line with the path field `field`.
fn numstat_path(field : String) -> String raise {
  parse_log("\{commit_marker}abcd\n1\t0\t\{field}\n")[0].changes[0].path.text()
}

///|
test "a quoted path has the text without the escapes of Git" {
  let cases : Array[(String, String)] = [
    (
      "\"openspec/changes/a\\303\\261adir/tasks.md\"", "openspec/changes/a\u{f1}adir/tasks.md",
    ),
    ("\"a\\tb\\nc\\\"d\\\\e\"", "a\tb\nc\"d\\e"),
    ("\"\\a\\b\\v\\f\\r\\001\\177\"", "\u{7}\u{8}\u{b}\u{c}\r\u{1}\u{7f}"),
    ("plain/path.md", "plain/path.md"),
    // Bytes that are not UTF-8 keep the escapes.
    ("\"apps/\\377.mbt\"", "apps/\\377.mbt"),
  ]
  for case in cases {
    let (field, path) = case
    assert_eq(numstat_path(field), path, msg=field)
  }
  let commits = parse_log(
    "\{commit_marker}abcd\n1\t0\t\"openspec/changes/a\\303\\261adir/tasks.md\"\n",
  )
  let folder = change_folders(commits[:])[0]
  assert_eq(folder.name(), "a\u{f1}adir")
  assert_eq(folder.tasks_file(), "openspec/changes/a\u{f1}adir/tasks.md")
}

///|
test "a non-UTF-8 filename does not hide a valid UTF-8 change folder, and a non-UTF-8 folder is skipped" {
  let commits = parse_log(
    (
      #|@@commit abcd
      #|1	0	"openspec/changes/a\303\261adir/specs/\377.md"
      #|1	0	"openspec/changes/\377/tasks.md"
      #|1	0	"openspec/changes/archive/\377/tasks.md"
      #|1	0	openspec/changes/archive/README.md
    ),
  )
  assert_eq(
    commits[0].changes.iter().map(change => change.path.kind()).collect(),
    [Requirement, Requirement, Requirement, Requirement],
  )
  assert_eq(
    commits[0].changes[0].path.text(),
    "openspec/changes/a\u{f1}adir/specs/\\377.md",
  )
  let folders = change_folders(commits[:])
  assert_eq(folders.map(ChangeFolder::path), ["openspec/changes/a\u{f1}adir"])
  assert_eq(folders.map(ChangeFolder::name), ["a\u{f1}adir"])
}

///|
test "Report::render escapes control characters in a change name while JSON keeps the decoded name" {
  let commits = parse_log(
    "\{commit_marker}abcd\n1\t0\t\"openspec/changes/add-widget\\nnotes/tasks.md\"\n",
  )
  let folder = change_folders(commits[:])[0]
  let report = Report(commits[:], [TaskCount::of(folder, "- [x] 1.1 Done\n")])
  let rendered = report.render()
  assert_eq(rendered.split("\n").collect().length(), 6)
  assert_true(
    rendered.has_suffix("tasks of add-widget\\nnotes: 1 ticked, 0 open"),
  )
  assert_eq(report.tasks[0].change(), "add-widget\nnotes")
  let tool = @extension.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version("1.2.3"),
  )
  let json = report_json(report, Options::parse([][:]), tool).stringify()
  assert_true(json.contains("\"change\":\"add-widget\\nnotes\""))
}

///|
test "a quoted path with an escape that Git does not write is bad output" {
  for
    field in [
      "\"a\\\"", "\"a\\x41\"", "\"a\\4\"", "\"a\\08\"", "\"a\\400\"", "\"a\\q\"",
    ] {
    assert_true(
      log_error("\{commit_marker}abcd\n1\t0\t\{field}\n") is Some(BadOutput(_)),
      msg=field,
    )
  }
}

///|
test "change folders: archive, order and a file at the top of changes" {
  let commits = parse_log(
    (
      #|@@commit 1111
      #|1	0	openspec/changes/add-zed/tasks.md
      #|1	0	openspec/changes/archive/2026-01-01-add-old/tasks.md
      #|1	0	openspec/changes/README.md
      #|@@commit 2222
      #|1	0	openspec/changes/add-check-extensions/proposal.md
      #|1	0	openspec/changes/add-zed/design.md
    ),
  )
  let folders = change_folders(commits[:])
  assert_eq(folders.map(ChangeFolder::path), [
    "openspec/changes/add-check-extensions", "openspec/changes/add-zed", "openspec/changes/archive/2026-01-01-add-old",
  ])
  assert_eq(folders.map(ChangeFolder::name), [
    "add-check-extensions", "add-zed", "2026-01-01-add-old",
  ])
  assert_eq(folders[1].tasks_file(), "openspec/changes/add-zed/tasks.md")
}

///|
test "log arguments fix the output of each setting of Git" {
  let args = log_args(CommitId("abcdef0123"))
  let log = args.search("log").unwrap_or(-1)
  assert_true(log > 0)
  // The `-c` options come before the name of the command.
  assert_eq(args[:log].to_owned(), [
    "-c", "core.quotePath=true", "-c", "core.attributesFile=", "-c", "core.bigFileThreshold=512m",
  ])
  for
    option in [
      "--no-merges", "--no-renames", "--date-order", "--no-show-signature", "--numstat",
      "--diff-algorithm=myers", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative",
      "--ignore-submodules=none", "--format=@@commit %H",
    ] {
    assert_true(args[log:].contains(option), msg=option)
  }
  assert_eq(args[args.length() - 2:].to_owned(), ["abcdef0123..HEAD", "--"])
}

///|
test "task count" {
  let folder = change_folders(
      parse_log(
        "\{commit_marker}abcd\n1\t0\topenspec/changes/add-widget/tasks.md\n",
      )[:],
    )[0]
  let count = TaskCount::of(
    folder,
    (
      #|# Tasks
      #|
      #|- [x] 1.1 One
      #|- [X] 1.2 Two
      #|  - [ ] 1.3 Three
      #|- [ ] 1.4 Four
      #|- [] not a task
    ),
  )
  assert_eq(count.change(), "add-widget")
  assert_eq(count.ticked, 2)
  assert_eq(count.open, 2)
}

///|
/// The report of the example run of the design: commit `a` adds 1,500 lines
/// to the proposal, and commit `b` adds 40 lines to the tasks, with 2 ticked
/// and 6 open tasks.
fn example_report() -> Report raise {
  let commits = parse_log(
    (
      #|@@commit bbbb
      #|40	0	openspec/changes/add-codec/tasks.md
      #|@@commit aaaa
      #|1500	0	openspec/changes/add-codec/proposal.md
    ),
  )
  let folder = change_folders(commits[:])[0]
  Report(commits[:], [
    TaskCount::of(
      folder, "- [x] a\n- [x] b\n- [ ] c\n- [ ] d\n- [ ] e\n- [ ] f\n- [ ] g\n- [ ] h\n",
    ),
  ])
}

///|
test "report of the example run" {
  let report = example_report()
  assert_eq(
    report.render(),
    (
      #|commits: 2
      #|requirement lines: 1540
      #|delivery lines: 0
      #|commits after the last delivery commit: 2
      #|requirement lines after the last delivery commit: 1540
      #|tasks of add-codec: 2 ticked, 6 open
    ),
  )
  assert_eq(report.exceeded(Options::parse([][:])), [])
  assert_eq(report.exceeded(Options::parse(["--max-lines", "1540"][:])), [])
  assert_eq(report.exceeded(Options::parse(["--max-lines", "1539"][:])), [
    LineBudget(lines=1540, budget=Budget("1539")),
  ])
  assert_eq(
    report.exceeded(
      Options::parse(["--max-lines", "1000", "--max-commits", "1"][:]),
    ),
    [
      LineBudget(lines=1540, budget=Budget("1000")),
      CommitBudget(commits=2, budget=Budget("1")),
    ],
  )
}

///|
test "exceeded budget lines" {
  assert_eq(
    LineBudget(lines=3698, budget=Budget("2000")).describe(),
    "line budget exceeded: 3698 requirement lines after the last delivery commit, budget 2000",
  )
  assert_eq(
    CommitBudget(commits=6, budget=Budget("5")).describe(),
    "commit budget exceeded: 6 commits after the last delivery commit, budget 5",
  )
}

///|
test "JSON form: key order and wrapper form" {
  let tool = @extension.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version("1.2.3"),
  )
  let json = report_json(
    example_report(),
    Options::parse(["--max-lines", "1000"][:]),
    tool,
  )
  assert_eq(
    json.stringify(),
    "{\"tool\":\"mission-control-tools\",\"version\":\"1.2.3\",\"command\":\"factory converge\",\"base\":\"origin/main\",\"ok\":false,\"commits\":2,\"requirement_lines\":1540,\"delivery_lines\":0,\"commits_after_last_delivery\":2,\"requirement_lines_after_last_delivery\":1540,\"tasks\":[{\"change\":\"add-codec\",\"ticked\":2,\"open\":6}],\"budgets\":{\"lines\":1000,\"commits\":5},\"exceeded\":[{\"LineBudget\":{\"lines\":1540,\"budget\":1000}}]}",
  )
}
