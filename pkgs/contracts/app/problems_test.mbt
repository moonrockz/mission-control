// Tests of the wire types of `list_workspace_problems`: the rules of each
// smart constructor, the JSON form, the order, and the limit of a reply.

///|
fn problem_message(text : String) -> @app.ProblemMessage raise {
  @app.ProblemMessage::ProblemMessage(text)
}

///|
/// A problem of a rule for a document.
fn rule_problem(
  severity : @app.WireFindingSeverity,
  rule : String,
  path : String,
  line? : Int32,
  message~ : String = "The requirement is not in EARS form.",
) -> @app.WireProblem raise {
  @app.WireProblem::WireProblem(
    severity~,
    source=Rule(rule~),
    subject=Document(path~),
    line?,
    message=problem_message(message),
  )
}

///|
/// `count` problems of one severity, each for a different line of one
/// document.
fn numbered_problems(
  severity : @app.WireFindingSeverity,
  count : Int32,
) -> Array[@app.WireProblem] raise {
  let problems : Array[@app.WireProblem] = []
  for line in 1..<(count + 1) {
    problems.push(rule_problem(severity, "link-broken", "docs/a.md", line~))
  }
  problems
}

///|
fn counts(
  errors : Int32,
  warnings : Int32,
  infos : Int32,
) -> @app.WireProblemCounts raise {
  @app.WireProblemCounts::WireProblemCounts(errors~, warnings~, infos~)
}

///|
/// The error of the smart constructor of a reply, or `None` for a valid reply.
fn reply_error(
  problems : Array[@app.WireProblem],
  counts : @app.WireProblemCounts,
  omitted : Int32,
) -> @app.WorkspaceProblemsError? raise {
  let workspace = main_ws_id()
  try
    @app.WorkspaceProblems::WorkspaceProblems(
      workspace~,
      problems=ReadOnlyArray::from_array(problems),
      counts~,
      omitted~,
    )
  catch {
    err => Some(err)
  } noraise {
    _ => None
  }
}

///|
/// The JSON text of a reply with these problems, counts and omitted number.
fn reply_text(
  problems : Array[@app.WireProblem],
  errors : Int32,
  warnings : Int32,
  infos : Int32,
  omitted : Int32,
) -> String raise {
  Json::object({
    "workspace": main_ws_id().to_json(),
    "problems": Json::array(problems.map(problem => problem.to_json())),
    "counts": Json::object({
      "errors": @json.to_json(errors),
      "warnings": @json.to_json(warnings),
      "infos": @json.to_json(infos),
    }),
    "omitted": @json.to_json(omitted),
  }).stringify()
}

///|
test "problem messages: the limit of 4,096 bytes of UTF-8 with its boundaries" {
  assert_eq(problem_message("").as_str(), "")
  assert_eq(problem_message("a".repeat(4096)).utf8_bytes(), 4096)
  // `é` has two bytes and `€` has three bytes in UTF-8.
  assert_eq(problem_message("é".repeat(2048)).utf8_bytes(), 4096)
  assert_eq(problem_message("€".repeat(1365)).utf8_bytes(), 4095)
  // U+1F600 has four bytes in UTF-8, and two code units in a MoonBit string.
  assert_eq(problem_message("\u{1F600}".repeat(1024)).utf8_bytes(), 4096)
  for
    text in [
      "a".repeat(4097),
      "é".repeat(2049),
      "€".repeat(1366),
      "\u{1F600}".repeat(1025),
    ] {
    let refused = try @app.ProblemMessage::ProblemMessage(text) catch {
      MessageTooLong(bytes~) => Some(bytes)
    } noraise {
      _ => None
    }
    assert_true(
      refused is Some(bytes) && bytes > 4096L,
      msg=text[:4].to_owned(),
    )
  }
}

///|
test "problem messages: a cut keeps the start, adds the mark and splits no character" {
  assert_eq(@app.ProblemMessage::cut("short").as_str(), "short")
  let at_limit = "a".repeat(4096)
  assert_eq(@app.ProblemMessage::cut(at_limit).as_str(), at_limit)
  // 4,097 bytes: the mark has three bytes, so 4,093 bytes of the text stay.
  let ascii = @app.ProblemMessage::cut("a".repeat(4097))
  assert_eq(ascii.as_str(), "a".repeat(4093) + "\u{2026}")
  assert_eq(ascii.utf8_bytes(), 4096)
  // Two-byte characters: 2,046 of them are 4,092 bytes, and one more does not
  // fit before the mark.
  let two = @app.ProblemMessage::cut("é".repeat(10000))
  assert_eq(two.as_str(), "é".repeat(2046) + "\u{2026}")
  assert_eq(two.utf8_bytes(), 4095)
  // Four-byte characters: the cut is not between the two code units of one.
  let four = @app.ProblemMessage::cut("\u{1F600}".repeat(5000))
  assert_eq(four.as_str(), "\u{1F600}".repeat(1023) + "\u{2026}")
  assert_eq(four.utf8_bytes(), 4095)
  // A message of 20,000 bytes of a rule (scenario `Long message of a rule`).
  let long = @app.ProblemMessage::cut("x".repeat(20000))
  assert_true(long.utf8_bytes() <= 4096)
  assert_true(long.as_str().has_suffix("\u{2026}"))
  // The result of a cut is a message again.
  assert_eq(problem_message(long.as_str()), long)
}

///|
test "problem messages: JSON form, and the decoder refuses 4,097 bytes" {
  assert_json(problem_message("Use `main`."), "\"Use `main`.\"")
  assert_true(
    refuses(Json::string("a".repeat(4097)).stringify(), (
      _ : @app.ProblemMessage,
    ) => ()),
  )
  assert_true(refuses("12", (_ : @app.ProblemMessage) => ()))
}

///|
test "problem sources: JSON of each source, with no kind field" {
  assert_json(
    (Rule(rule="link-broken") : @app.WireProblemSource),
    "{\"Rule\":{\"rule\":\"link-broken\"}}",
  )
  assert_json((RulePlan : @app.WireProblemSource), "\"RulePlan\"")
  assert_json((Configuration : @app.WireProblemSource), "\"Configuration\"")
  assert_json((TermAudit : @app.WireProblemSource), "\"TermAudit\"")
  assert_json(
    (Workflow(code=NotUsable) : @app.WireProblemSource),
    "{\"Workflow\":{\"code\":\"NotUsable\"}}",
  )
  let workflow_codes : Array[(@app.WireWorkflowProblemCode, String)] = [
    (OverrideRefused, "OverrideRefused"),
    (ChangeRefused, "ChangeRefused"),
    (ChangeNotApplied, "ChangeNotApplied"),
    (NameConflict, "NameConflict"),
    (NotUsable, "NotUsable"),
    (PolicyNotApplied, "PolicyNotApplied"),
    (PackInvalid, "PackInvalid"),
  ]
  for pair in workflow_codes {
    let (code, name) = pair
    assert_json(
      (Workflow(code~) : @app.WireProblemSource),
      "{\"Workflow\":{\"code\":\"\{name}\"}}",
    )
  }
  // Ordering: TermAudit comes before Workflow, and Workflow codes sort by name.
  assert_true(
    @app.WireProblemSource::TermAudit.compare(Workflow(code=ChangeNotApplied)) <
    0,
  )
  assert_true(
    @app.WireProblemSource::Workflow(code=ChangeNotApplied).compare(
      Workflow(code=NotUsable),
    ) <
    0,
  )
  assert_eq(
    @app.WireProblemSource::Workflow(code=NotUsable).compare(
      Workflow(code=NotUsable),
    ),
    0,
  )
  for
    text in [
      // A source that is not known.
      "\"Lint\"", "{\"Lint\":{}}",
      // Forms with a discriminator field, an empty object, two keys, and a
      // payload without its field.
       "{\"kind\":\"Rule\",\"rule\":\"link-broken\"}", "{}", "{\"Rule\":{\"rule\":\"a\"},\"RulePlan\":{}}",
      "{\"Rule\":{}}", "{\"Rule\":\"link-broken\"}", "\"Rule\"", "\"Workflow\"",
      "{\"Workflow\":{}}", "{\"Workflow\":\"NotUsable\"}", "{\"Workflow\":{\"code\":\"\"}}",
      "{\"Workflow\":{\"code\":123}}", "12", "null",
    ] {
    assert_true(refuses(text, (_ : @app.WireProblemSource) => ()), msg=text)
  }
}

///|
test "problems: a line starts at 1" {
  let message = problem_message("m")
  let with_line = (line : Int32) => {
    try
      @app.WireProblem::WireProblem(
        severity=Error,
        source=RulePlan,
        subject=Configuration(path="mission-control.toml"),
        line~,
        message~,
      )
    catch {
      LineBelowOne(refused) => Some(refused)
    } noraise {
      _ => None
    }
  }
  assert_eq(with_line(1), None)
  assert_eq(with_line(2147483647), None)
  assert_eq(with_line(0), Some(0))
  assert_eq(with_line(-3), Some(-3))
  let none = @app.WireProblem::without_line(
    severity=Warning,
    source=TermAudit,
    subject=Document(path="a.md"),
    message~,
  )
  assert_eq(none.line, None)
}

///|
test "problems: JSON form of a problem, and the subject of a configuration problem" {
  assert_json(
    rule_problem(
      Warning,
      "openspec-requirement-not-ears",
      "openspec/changes/add-status/specs/status/spec.md",
      line=14,
    ),
    "{\"severity\":\"Warning\",\"source\":{\"Rule\":{\"rule\":\"openspec-requirement-not-ears\"}},\"subject\":{\"Document\":{\"path\":\"openspec/changes/add-status/specs/status/spec.md\"}},\"line\":14,\"message\":\"The requirement is not in EARS form.\"}",
  )
  // A problem without a line has no `line` field.
  assert_json(
    @app.WireProblem::without_line(
      severity=Error,
      source=RulePlan,
      subject=Configuration(path="mission-control.toml"),
      message=problem_message("No layer defines the rule `link-brokn`."),
    ),
    "{\"severity\":\"Error\",\"source\":\"RulePlan\",\"subject\":{\"Configuration\":{\"path\":\"mission-control.toml\"}},\"message\":\"No layer defines the rule `link-brokn`.\"}",
  )
  let problem = "{\"severity\":\"Error\",\"source\":\"RulePlan\",\"subject\":{\"Other\":{\"label\":\"x\"}},\"message\":\"m\""
  for
    text in [
      // The line 0 and a negative line.
      problem + ",\"line\":0}",
      problem + ",\"line\":-1}",
      // A line that is not a number.
      problem + ",\"line\":\"3\"}",
      // A severity that is not known, and a missing field.
      "{\"severity\":\"Fatal\",\"source\":\"RulePlan\",\"subject\":{\"Other\":{\"label\":\"x\"}},\"message\":\"m\"}",
      "{\"severity\":\"Error\",\"subject\":{\"Other\":{\"label\":\"x\"}},\"message\":\"m\"}",
      "{\"severity\":\"Error\",\"source\":\"RulePlan\",\"message\":\"m\"}",
      "{\"severity\":\"Error\",\"source\":\"RulePlan\",\"subject\":{\"Other\":{\"label\":\"x\"}}}",
      // A message of 4,097 bytes.
      "{\"severity\":\"Error\",\"source\":\"RulePlan\",\"subject\":{\"Other\":{\"label\":\"x\"}},\"message\":\"" +
      "a".repeat(4097) +
      "\"}",
    ] {
    assert_true(
      refuses(text, (_ : @app.WireProblem) => ()),
      msg=text[:if text.length() < 120 { text.length() } else { 120 }].to_owned(),
    )
  }
  let with_line_1 : @app.WireProblem = @json.from_json(
    @json.parse(problem + ",\"line\":1}"),
  )
  assert_eq(with_line_1.line, Some(1))
}

///|
test "problems: the order of a reply" {
  let config = @app.WireProblem::without_line(
    severity=Info,
    source=Configuration,
    subject=Configuration(path="z.toml"),
    message=problem_message("m"),
  )
  let policy = @app.WireProblem::without_line(
    severity=Info,
    source=Rule(rule="rule-pack-invalid"),
    subject=PolicyFile(path="rules/bad.yaml"),
    message=problem_message("m"),
  )
  let other = @app.WireProblem::without_line(
    severity=Info,
    source=Configuration,
    subject=Other(label="docs"),
    message=problem_message("m"),
  )
  let doc_no_line = rule_problem(Info, "z-rule", "a.md")
  let doc_line_3_warning = rule_problem(Warning, "z-rule", "a.md", line=3)
  let doc_line_3_error = rule_problem(Error, "z-rule", "a.md", line=3)
  let doc_line_3_error_a = rule_problem(Error, "a-rule", "a.md", line=3)
  let doc_line_3_audit = @app.WireProblem::WireProblem(
    severity=Error,
    source=TermAudit,
    subject=Document(path="a.md"),
    line=3,
    message=problem_message("m"),
  )
  let doc_line_3_error_a_first = rule_problem(
    Error,
    "a-rule",
    "a.md",
    line=3,
    message="A message.",
  )
  let doc_line_20 = rule_problem(Error, "a-rule", "a.md", line=20)
  // A longer path is after a shorter path with the same start, and the order
  // is of code points: `ab.md` is before `b.md`.
  let doc_ab = rule_problem(Error, "a-rule", "ab.md")
  let doc_b = rule_problem(Error, "a-rule", "b.md")
  let ordered = [
    config, policy, other, doc_no_line, doc_line_3_error_a_first, doc_line_3_error_a,
    doc_line_3_error, doc_line_3_audit, doc_line_3_warning, doc_line_20, doc_ab,
    doc_b,
  ]
  for i in 0..<ordered.length() {
    for j in 0..<ordered.length() {
      let result = ordered[i].compare(ordered[j])
      let expected = Compare::compare(i, j)
      assert_eq(
        Compare::compare(result, 0),
        expected,
        msg="problems \{i} and \{j}",
      )
    }
  }
  // Scenario `Two findings in one document`: line 3 is before line 20, also
  // when the problem of line 20 has the higher severity.
  assert_true(doc_line_3_warning.compare(doc_line_20) < 0)
  // The rows of one subject have the same order without the subject.
  assert_true(doc_no_line.compare_in_subject(doc_line_3_error) < 0)
  assert_true(
    rule_problem(Warning, "frontmatter-missing", "a.md").compare_in_subject(
      rule_problem(Warning, "link-broken", "a.md"),
    ) <
    0,
  )
}

///|
test "problem counts: no number is less than 0" {
  let made = counts(2, 1, 0)
  assert_eq((made.errors, made.warnings, made.infos), (2, 1, 0))
  assert_eq(made.total(), 3L)
  assert_eq(counts(2147483647, 2147483647, 2).total(), 4294967296L)
  assert_eq(@app.WireProblemCounts::zero(), counts(0, 0, 0))
  for numbers in [(-1, 0, 0), (0, -1, 0), (0, 0, -1)] {
    let refused = try
      @app.WireProblemCounts::WireProblemCounts(
        errors=numbers.0,
        warnings=numbers.1,
        infos=numbers.2,
      )
    catch {
      NegativeCount(count~, ..) => Some(count)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(-1))
  }
  assert_json(counts(2, 1, 0), "{\"errors\":2,\"warnings\":1,\"infos\":0}")
  for
    text in [
      "{\"errors\":-1,\"warnings\":0,\"infos\":0}", "{\"errors\":0,\"warnings\":-1,\"infos\":0}",
      "{\"errors\":0,\"warnings\":0,\"infos\":-1}", "{\"errors\":0,\"warnings\":0}",
      "[]",
    ] {
    assert_true(refuses(text, (_ : @app.WireProblemCounts) => ()), msg=text)
  }
}

///|
test "problems reply: round trip of the running example, and the empty reply" {
  let problems = [
    @app.WireProblem::without_line(
      severity=Error,
      source=RulePlan,
      subject=Configuration(path="mission-control.toml"),
      message=problem_message("No layer defines the rule `link-brokn`."),
    ),
    @app.WireProblem::without_line(
      severity=Warning,
      source=TermAudit,
      subject=Document(path="openspec/changes/add-status/proposal.md"),
      message=problem_message(
        "Use `workflow status` in place of `workflow state`.",
      ),
    ),
    rule_problem(
      Warning,
      "openspec-requirement-not-ears",
      "openspec/changes/add-status/specs/status/spec.md",
      line=14,
    ),
  ]
  let reply = @app.WorkspaceProblems::WorkspaceProblems(
    workspace=main_ws_id(),
    problems=ReadOnlyArray::from_array(problems),
    counts=counts(1, 2, 0),
    omitted=0,
  )
  let read : @app.WorkspaceProblems = @json.from_json(
    @json.parse(reply.to_json().stringify()),
  )
  assert_eq(read, reply)
  assert_eq(read.problems.iter().map(problem => problem.line).collect(), [
    None,
    None,
    Some(14),
  ])
  let empty = @app.WorkspaceProblems::WorkspaceProblems(
    workspace=main_ws_id(),
    problems=ReadOnlyArray::from_array([]),
    counts=@app.WireProblemCounts::zero(),
    omitted=0,
  )
  assert_json(
    empty, "{\"workspace\":\"urn:mc:ws:payments-11223344\",\"problems\":[],\"counts\":{\"errors\":0,\"warnings\":0,\"infos\":0},\"omitted\":0}",
  )
}

///|
test "problems reply: the command, its name and its place in the server commands" {
  assert_eq(@app.list_workspace_problems.name(), "list_workspace_problems")
  assert_true(@app.server_commands.contains("list_workspace_problems"))
  let _ : @proton_contract.Command[@app.WorkspaceRef, @app.WorkspaceProblems] = @app.list_workspace_problems
  assert_eq(@app.max_workspace_problems, 1000)
  assert_eq(@app.max_problem_message_bytes, 4096)
}

///|
test "problems reply: each rule of the smart constructor" {
  let error = rule_problem(Error, "link-broken", "a.md", line=1)
  let warning = rule_problem(Warning, "link-broken", "a.md", line=2)
  let info = rule_problem(Info, "link-broken", "a.md", line=3)
  // Valid replies below the limit.
  assert_eq(reply_error([], counts(0, 0, 0), 0), None)
  assert_eq(reply_error([error, warning, info], counts(1, 1, 1), 0), None)
  // The limit of the list.
  let thousand = numbered_problems(Error, 1000)
  assert_eq(reply_error(thousand, counts(1000, 0, 0), 0), None)
  assert_eq(
    reply_error(numbered_problems(Error, 1001), counts(1001, 0, 0), 0),
    Some(TooManyProblems(length=1001)),
  )
  // The number of omitted problems.
  assert_eq(
    reply_error([], counts(0, 0, 0), -1),
    Some(NegativeOmitted(omitted=-1)),
  )
  assert_eq(reply_error(thousand, counts(1005, 0, 0), 5), None)
  // The first reply of the adversarial review: omitted problems with an empty
  // list.
  assert_eq(
    reply_error([], counts(5, 0, 0), 5),
    Some(OmittedBelowLimit(length=0, omitted=5)),
  )
  assert_eq(
    reply_error(numbered_problems(Error, 999), counts(1000, 0, 0), 1),
    Some(OmittedBelowLimit(length=999, omitted=1)),
  )
  // The second reply: counts that contradict the severities of the problems.
  let two_errors = numbered_problems(Error, 2)
  assert_eq(
    reply_error(two_errors, counts(0, 2, 0), 0),
    Some(CountBelowKept(severity=Error, count=0, kept=2)),
  )
  assert_eq(
    reply_error([warning], counts(1, 0, 0), 0),
    Some(CountBelowKept(severity=Warning, count=0, kept=1)),
  )
  assert_eq(
    reply_error([info], counts(0, 1, 0), 0),
    Some(CountBelowKept(severity=Info, count=0, kept=1)),
  )
  // Counts that do not agree with the length of the list.
  assert_eq(
    reply_error(two_errors, counts(1, 0, 0), 0),
    Some(CountBelowKept(severity=Error, count=1, kept=2)),
  )
  assert_eq(
    reply_error(two_errors, counts(2, 1, 0), 0),
    Some(CountsDoNotAgree(total=3L, length=2, omitted=0)),
  )
  assert_eq(
    reply_error(thousand, counts(1000, 0, 0), 1),
    Some(CountsDoNotAgree(total=1000L, length=1000, omitted=1)),
  )
  // The fourth reply: a sum that wraps to 0 in 32 bits.
  assert_eq(
    reply_error([], counts(2147483647, 2147483647, 2), 0),
    Some(CountsDoNotAgree(total=4294967296L, length=0, omitted=0)),
  )
  // The third reply: an omitted error next to kept warnings.
  let errors_and_warnings = numbered_problems(Error, 100)
  errors_and_warnings.append(numbered_problems(Warning, 900))
  assert_eq(
    reply_error(errors_and_warnings, counts(110, 900, 0), 10),
    Some(HigherSeverityOmitted(omitted=Error, kept=Warning)),
  )
  let errors_and_infos = numbered_problems(Error, 100)
  errors_and_infos.append(numbered_problems(Info, 900))
  assert_eq(
    reply_error(errors_and_infos, counts(110, 0, 900), 10),
    Some(HigherSeverityOmitted(omitted=Error, kept=Info)),
  )
  let warnings_and_infos = numbered_problems(Warning, 100)
  warnings_and_infos.append(numbered_problems(Info, 900))
  assert_eq(
    reply_error(warnings_and_infos, counts(0, 110, 900), 10),
    Some(HigherSeverityOmitted(omitted=Warning, kept=Info)),
  )
  // Omitted problems of the lowest severity of the list are valid.
  assert_eq(reply_error(errors_and_warnings, counts(100, 910, 0), 10), None)
  assert_eq(reply_error(errors_and_warnings, counts(100, 900, 10), 10), None)
}

///|
test "problems reply: the decoder refuses each reply that is not valid" {
  let two_errors = numbered_problems(Error, 2)
  let errors_and_warnings = numbered_problems(Error, 100)
  errors_and_warnings.append(numbered_problems(Warning, 900))
  let refused = [
    // Scenario `Counts that do not agree`.
    ("counts 1,0,0 for two problems", reply_text(two_errors, 1, 0, 0, 0)),
    // Scenario `Omitted problems below the limit`.
    ("omitted with an empty list", reply_text([], 5, 0, 0, 5)),
    // Scenario `Counts that contradict the problems`.
    ("counts 0,2,0 for two errors", reply_text(two_errors, 0, 2, 0, 0)),
    // Scenario `Omitted error with a warning in the reply`.
    (
      "omitted error with warnings",
      reply_text(errors_and_warnings, 110, 900, 0, 10),
    ),
    // Scenario `Sum that does not fit in 32 bits`.
    ("sum of 2^32", reply_text([], 2147483647, 2147483647, 2, 0)),
    // More than 1,000 problems.
    (
      "1,001 problems",
      reply_text(numbered_problems(Error, 1001), 1001, 0, 0, 0),
    ),
    // A number that is less than 0.
    ("omitted -1", reply_text([], 0, 0, 0, -1)),
    ("errors -1", reply_text([], -1, 0, 1, 0)),
  ]
  for entry in refused {
    assert_true(
      refuses(entry.1, (_ : @app.WorkspaceProblems) => ()),
      msg=entry.0,
    )
  }
  // Scenario `Line zero`: one problem of the reply has the line 0.
  let line_zero = reply_text([], 1, 0, 0, 0).replace(
    old="\"problems\":[]",
    new="\"problems\":[{\"severity\":\"Error\",\"source\":\"RulePlan\",\"subject\":{\"Other\":{\"label\":\"x\"}},\"line\":0,\"message\":\"m\"}]",
  )
  assert_true(refuses(line_zero, (_ : @app.WorkspaceProblems) => ()))
  let line_one : @app.WorkspaceProblems = @json.from_json(
    @json.parse(line_zero.replace(old="\"line\":0", new="\"line\":1")),
  )
  assert_eq(line_one.problems.length(), 1)
  // Scenario `Message that is too long`: 4,097 bytes.
  let long_message = line_zero
    .replace(old="\"line\":0,", new="")
    .replace(old="\"message\":\"m\"", new="\"message\":\"\{"a".repeat(4097)}\"")
  assert_true(refuses(long_message, (_ : @app.WorkspaceProblems) => ()))
  // Missing fields.
  for
    text in [
      "{}", "[]", "{\"workspace\":\"urn:mc:ws:payments-11223344\",\"problems\":[],\"counts\":{\"errors\":0,\"warnings\":0,\"infos\":0}}",
      "{\"workspace\":\"urn:mc:ws:payments-11223344\",\"problems\":[],\"omitted\":0}",
      "{\"workspace\":\"urn:mc:ws:payments-11223344\",\"counts\":{\"errors\":0,\"warnings\":0,\"infos\":0},\"omitted\":0}",
      "{\"problems\":[],\"counts\":{\"errors\":0,\"warnings\":0,\"infos\":0},\"omitted\":0}",
    ] {
    assert_true(refuses(text, (_ : @app.WorkspaceProblems) => ()), msg=text)
  }
}

///|
test "problems reply: a reply at the limit decodes" {
  // Scenario `Reply at the limit`: 1,000 problems (40 errors, 900 warnings and
  // 60 infos), 240 omitted problems, and the numbers 40, 900 and 300.
  let problems = numbered_problems(Error, 40)
  problems.append(numbered_problems(Warning, 900))
  problems.append(numbered_problems(Info, 60))
  let read : @app.WorkspaceProblems = @json.from_json(
    @json.parse(reply_text(problems, 40, 900, 300, 240)),
  )
  assert_eq(read.problems.length(), 1000)
  assert_eq(read.omitted, 240)
  assert_eq(read.counts, counts(40, 900, 300))
}

///|
test "problems reply: the reply of all problems sorts, counts and cuts by severity" {
  // Fewer problems than the limit (scenario `Fewer problems than the limit`).
  let twelve = numbered_problems(Warning, 12)
  let small = @app.WorkspaceProblems::of_all(
    workspace=main_ws_id(),
    problems=ReadOnlyArray::from_array(twelve.rev()),
  )
  assert_eq(small.problems.length(), 12)
  assert_eq(small.omitted, 0)
  assert_eq(small.counts, counts(0, 12, 0))
  assert_eq(small.problems.iter().collect(), twelve)
  // No problem.
  let none = @app.WorkspaceProblems::of_all(
    workspace=main_ws_id(),
    problems=ReadOnlyArray::from_array([]),
  )
  assert_eq(none.problems.length(), 0)
  assert_eq(none.counts, @app.WireProblemCounts::zero())
  // Exactly the limit.
  let full = @app.WorkspaceProblems::of_all(
    workspace=main_ws_id(),
    problems=ReadOnlyArray::from_array(numbered_problems(Info, 1000)),
  )
  assert_eq((full.problems.length(), full.omitted), (1000, 0))
  // Scenario `More problems than the limit`: 40 errors, 900 warnings and 300
  // infos. The infos are first in the input, and the documents of the infos
  // are first in the order.
  let all : Array[@app.WireProblem] = []
  for line in 1..<301 {
    all.push(rule_problem(Info, "link-broken", "a.md", line~))
  }
  for line in 1..<901 {
    all.push(rule_problem(Warning, "link-broken", "b.md", line~))
  }
  for line in 1..<41 {
    all.push(rule_problem(Error, "link-broken", "c.md", line~))
  }
  let cut = @app.WorkspaceProblems::of_all(
    workspace=main_ws_id(),
    problems=ReadOnlyArray::from_array(all),
  )
  assert_eq(cut.problems.length(), 1000)
  assert_eq(cut.omitted, 240)
  assert_eq(cut.counts, counts(40, 900, 300))
  assert_eq(
    @app.WireProblemCounts::of_problems(cut.problems),
    counts(40, 900, 60),
  )
  // The kept infos are the first 60 in the order, and the list is in order.
  assert_eq(cut.problems[0], rule_problem(Info, "link-broken", "a.md", line=1))
  assert_eq(
    cut.problems[59],
    rule_problem(Info, "link-broken", "a.md", line=60),
  )
  assert_eq(
    cut.problems[60],
    rule_problem(Warning, "link-broken", "b.md", line=1),
  )
  for i in 1..<cut.problems.length() {
    assert_true(cut.problems[i - 1].compare(cut.problems[i]) <= 0)
  }
  // The reply passes the smart constructor, and a different input order
  // gives the same reply.
  assert_eq(
    @app.WorkspaceProblems::WorkspaceProblems(
      workspace=main_ws_id(),
      problems=cut.problems,
      counts=cut.counts,
      omitted=cut.omitted,
    ),
    cut,
  )
  assert_eq(
    @app.WorkspaceProblems::of_all(
      workspace=main_ws_id(),
      problems=ReadOnlyArray::from_array(all.rev()),
    ),
    cut,
  )
  // More errors than the limit: only errors stay.
  let many_errors = numbered_problems(Error, 1200)
  many_errors.append(numbered_problems(Warning, 5))
  let only_errors = @app.WorkspaceProblems::of_all(
    workspace=main_ws_id(),
    problems=ReadOnlyArray::from_array(many_errors),
  )
  assert_eq(
    @app.WireProblemCounts::of_problems(only_errors.problems),
    counts(1000, 0, 0),
  )
  assert_eq(only_errors.omitted, 205)
  assert_eq(only_errors.counts, counts(1200, 5, 0))
}
