// The run of a test case of a rule pack with extensions: the scenarios of the
// ADDED requirements of `okf/rule-packs`, `okf/extension-checks` and
// `okf/extension-classifiers` in the change `run-extensions-in-rule-tests`,
// with test doubles for the call ports and for the source.

///|
/// A call port of a test of a test case. It records each request, and its
/// reply is a function of the number of its earlier requests and of the
/// request. As the host does, it stops after four failed calls, and an error
/// that the guest reports does not count as a failure.
priv struct RtPort {
  requests : Array[String]
  answer : (Int32, String) -> String raise @extension.ExtensionCallError
  mut failures : Int32
  mut stop : @extension.StopReason?
  /// Each request of each port of the source, in the order of the calls.
  log : Array[String]
}

///|
impl @extension.ExtensionPort for RtPort with fn call(self, _, request) {
  if self.stop is Some(reason) {
    raise Stopped(reason)
  }
  let text = @utf8.decode_lossy(request)
  let earlier = self.requests.length()
  self.requests.push(text)
  self.log.push(text)
  let reply = (self.answer)(earlier, text) catch {
    Guest(_) as error => raise error
    NoExport(_) as error => raise error
    error => {
      self.failures += 1
      if self.failures >= 4 {
        self.stop = Some(FailedCalls)
      }
      raise error
    }
  }
  @utf8.encode(reply)
}

///|
impl @extension.ExtensionPort for RtPort with fn stop_reason(self) {
  self.stop
}

///|
/// The source of a caller that declares the names that a test gives. It counts
/// each question of its sets for a name, and each question for a declared
/// name gives a new port.
priv struct RtSource {
  names : Array[String]
  unavailable : @extension.UnavailableReason?
  answer : (Int32, String) -> String raise @extension.ExtensionCallError
  ports : Array[RtPort]
  log : Array[String]
  mut questions : Int32
}

///|
/// The guest of the two exports: `classify_v1` gives the facts of the example
/// of `okf/extension-classifiers`, and `check_v1` gives the findings of the
/// example of `okf/extension-checks`.
fn rt_guest(request : String) -> String {
  if request.has_prefix("{\"classifier\"") {
    tf_guest(request)
  } else {
    tc_guest(request)
  }
}

///|
fn RtSource::new(
  names~ : Array[String] = ["team-checks"],
  unavailable? : @extension.UnavailableReason,
  answer~ : (Int32, String) -> String raise @extension.ExtensionCallError = (
    _,
    request,
  ) => rt_guest(request),
) -> RtSource {
  { names, unavailable, answer, ports: [], log: [], questions: 0, }
}

///|
fn RtSource::source(self : RtSource) -> @packs.ExtensionSource {
  @packs.ExtensionSource(() => {
    @extension.ExtensionSet(name => {
      self.questions += 1
      guard self.names.contains(name.as_str()) else { return None }
      match self.unavailable {
        Some(reason) => Some(Unavailable(reason))
        None => {
          let port : RtPort = {
            requests: [],
            answer: self.answer,
            failures: 0,
            stop: None,
            log: self.log,
          }
          self.ports.push(port)
          Some(Loaded(port))
        }
      }
    })
  })
}

///|
/// A release note whose only fix starts with the text that the caller gives.
fn rt_note(fix : String) -> String {
  "---\ntype: Release Note\n---\n## Fixes\n\n\{fix}\n"
}

///|
/// The pack `rules/notes.yaml`.
fn rt_pack(yaml : String) -> @packs.RulePack raise {
  @packs.RulePack(rp_origin("rules/notes.yaml"), yaml)
}

///|
/// The tests of a pack that expect the findings of `rule` on the paths that
/// the caller gives, one test case for each list.
fn rt_tests(rule : String, cases : Array[Array[String]]) -> String {
  let buf = StringBuilder()
  buf.write_string("tests:\n")
  for index, paths in cases {
    buf.write_string("  - fixture: fixtures/case-\{index}\n")
    if paths.is_empty() {
      buf.write_string("    expect: []\n")
    } else {
      buf.write_string("    expect:\n")
      for path in paths {
        buf.write_string("      - { rule: \{rule}, path: \{path} }\n")
      }
    }
  }
  buf.to_string()
}

///|
/// The pack of the example of `okf/extension-checks` with the test cases that
/// the caller gives.
fn rt_check_pack(cases : Array[Array[String]]) -> @packs.RulePack raise {
  rt_pack(tc_notes_pack + rt_tests("release-note-fix-has-ticket", cases))
}

///|
/// The classifier of the example of `okf/extension-classifiers` and the rule
/// `note-needs-fix`.
let rt_facts_body : String =
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    extension: team-facts
  #|rules:
  #|  - name: note-needs-fix
  #|    select: { type: Release Note }
  #|    parts: { of: { type: Fix }, min: 1 }
  #|

///|
/// A pack with the extension classifier `release-note-fixes` of `team-facts`
/// and the rule `note-needs-fix`, with the test cases that the caller gives.
fn rt_facts_pack(cases : Array[Array[String]]) -> @packs.RulePack raise {
  rt_pack(
    "pack: team-notes\n" + rt_facts_body + rt_tests("note-needs-fix", cases),
  )
}

///|
/// The faults of a run as pairs of a cause and a message.
fn rt_faults(
  run : @packs.PackTestRun,
) -> Array[(@packs.ExtensionFaultCause, String)] {
  run.faults.iter().map(fault => (fault.cause, fault.message)).collect()
}

///|
fn rt_expected(
  findings : ReadOnlyArray[@packs.ExpectedFinding],
) -> Array[String] {
  findings.iter().map(e => "\{e.rule} \{e.path}").collect()
}

///|
test "Extensions in a rule pack test case: extension check that gives the expected finding" {
  let pack = rt_check_pack([["/releases/1.4.md"], []])
  let source = RtSource::new()
  let open = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-1042 No crash on start."))]),
    rp_clock(),
    extensions=source.source(),
  )
  let closed = pack.tests()[1].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-2000 No crash on start."))]),
    rp_clock(),
    extensions=source.source(),
  )
  @expect.expect_all(s => {
    s.expect(rt_expected(open.outcome.missing)).to_equal([])
    s.expect(rt_expected(open.outcome.unexpected)).to_equal([])
    s.expect(rt_faults(open)).to_equal([])
    s.expect(open.passed()).to_equal(true)
    s.expect(open.loads).to_equal(1)
    s.expect(closed.passed()).to_equal(true)
    s.expect(source.ports.length()).to_equal(2)
  })
}

///|
test "Extension check in a rule pack test case: two fixes of a release note" {
  let pack = rt_check_pack([["/releases/1.4.md", "/releases/1.4.md"]])
  let run = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", tc_release_note)]),
    rp_clock(),
    extensions=RtSource::new().source(),
  )
  @expect.expect_all(s => {
    s.expect(run.passed()).to_equal(true)
    s.expect(rt_faults(run)).to_equal([])
  })
}

///|
test "Extensions in a rule pack test case: pack that names no extension" {
  let yaml =
    #|pack: team-decisions
    #|rules:
    #|  - name: decision-needs-owner
    #|    select: { type: Decision }
    #|    require: { fields: [owner] }
    #|tests:
    #|  - fixture: fixtures/missing-owner
    #|    expect:
    #|      - { rule: decision-needs-owner, path: /decisions/0001.md }
    #|
  let pack = rt_pack(yaml)
  let kb = rp_knowledge([
    ("design", [("decisions/0001.md", "---\ntype: Decision\n---\n# One\n")]),
  ])
  let source = RtSource::new(names=["team-checks"])
  let with_source = pack.tests()[0].run(
    pack,
    kb,
    rp_clock(),
    extensions=source.source(),
  )
  let without = pack.tests()[0].run(pack, kb, rp_clock())
  @expect.expect_all(s => {
    s.expect(with_source).to_equal(without)
    s.expect(with_source.passed()).to_equal(true)
    s.expect(with_source.loads).to_equal(0)
    s.expect(source.questions).to_equal(0)
    s.expect(pack.tests()[0].extension_loads(pack)).to_equal(0)
  })
}

///|
test "Call ports of a rule pack test case: guest that counts its calls" {
  // The guest gives its finding only in its first call, and an error in each
  // later call. So a test case passes only with its own call port.
  let answer = (earlier : Int32, request : String) => {
    if earlier > 0 {
      raise @extension.ExtensionCallError::Guest(
        @extension.GuestMessage("\{earlier}"),
      )
    }
    tc_guest(request)
  }
  let pack = rt_check_pack([["/releases/1.4.md"], ["/releases/1.4.md"]])
  let kb = tc_kb([("releases/1.4.md", rt_note("PAY-1042 No crash on start."))])
  let in_order = (order : Array[Int32]) => {
    let source = RtSource::new(answer~)
    let results = order.map(index => {
      pack.tests()[index].run(pack, kb, rp_clock(), extensions=source.source())
    })
    (results, source.ports.map(port => port.requests.length()))
  }
  let (forward, forward_ports) = in_order([0, 1])
  let (backward, backward_ports) = in_order([1, 0])
  @expect.expect_all(s => {
    s.expect(forward.map(run => run.passed())).to_equal([true, true])
    s.expect(backward.map(run => run.passed())).to_equal([true, true])
    s.expect(forward_ports).to_equal([1, 1])
    s.expect(backward_ports).to_equal([1, 1])
  })
}

///|
test "Call ports of a rule pack test case: source that counts its questions" {
  let yaml = "pack: team-notes\n" +
    rt_facts_body +
    tc_rule +
    rt_tests("note-needs-fix", [[], []])
  let pack = rt_pack(yaml)
  let source = RtSource::new(names=["team-facts", "team-checks"])
  let kb = tc_kb([("releases/1.4.md", rt_note("PAY-2000 No crash on start."))])
  let runs = pack
    .tests()
    .iter()
    .map(test_case => {
      test_case.run(pack, kb, rp_clock(), extensions=source.source())
    })
    .collect()
  @expect.expect_all(s => {
    s.expect(source.questions).to_equal(4)
    s.expect(source.ports.length()).to_equal(4)
    s.expect(runs.map(run => run.loads)).to_equal([2, 2])
    s.expect(runs.map(run => run.passed())).to_equal([true, true])
    s
    .expect(pack.tests().iter().map(t => t.extension_loads(pack)).collect())
    .to_equal([2, 2])
  })
}

///|
test "Order of the calls of a rule pack test case: two runs" {
  let pack = rt_check_pack([[]])
  let kb = () => {
    tc_kb([
      ("releases/1.5.md", rt_note("PAY-1005 Fix five.")),
      ("releases/1.3.md", rt_note("PAY-1003 Fix three.")),
      ("releases/1.4.md", rt_note("PAY-1004 Fix four.")),
    ])
  }
  let record = () => {
    let source = RtSource::new()
    pack.tests()[0].run(pack, kb(), rp_clock(), extensions=source.source())
    |> ignore
    source.log
  }
  let first = record()
  let second = record()
  @expect.expect_all(s => {
    s.expect(first).to_equal(second)
    s
    .expect(tc_request_keys(first, ["PAY-1003", "PAY-1004", "PAY-1005"]))
    .to_equal(["PAY-1003", "PAY-1004", "PAY-1005"])
  })
}

///|
test "Rego classifier limits of a rule pack test case: limit of steps of a classifier" {
  let yaml =
    #|pack: team-notes
    #|classify:
    #|  - name: release-note-work
    #|    in: { type: Release Note }
    #|    rego: |
    #|      package work
    #|      facts contains {"part": "0", "key": "sum", "value": sprintf("%d", [n])} if {
    #|        n := count([x | some x in numbers.range(1, 2000)])
    #|      }
    #|rules:
    #|  - name: release-note-fix-has-ticket
    #|    select: { type: Release Note }
    #|    extension: team-checks
    #|tests:
    #|  - fixture: fixtures/closed
    #|    expect: []
    #|
  let pack = rt_pack(yaml)
  let kb = tc_kb([("releases/1.4.md", rt_note("PAY-2000 Fix."))])
  let run = pack.tests()[0].run(
    pack,
    kb,
    rp_clock(),
    extensions=RtSource::new(answer=(_, _) => "{\"findings\":[]}").source(),
    limits=@packs.RegoClassifierLimits(per_classifier_steps=1000),
  )
  @expect.expect_all(s => {
    s
    .expect(rt_faults(run))
    .to_equal([
      (
        ClassifierFailed,
        "release-note-work in rules/notes.yaml: host limit of 1000 steps for one classifier exceeded",
      ),
    ])
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Extension fault in a rule pack test case: program without a host" {
  let pack = rt_check_pack([[]])
  let run = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-2000 Fix."))]),
    rp_clock(),
    extensions=RtSource::new(unavailable=NoHost).source(),
  )
  @expect.expect_all(s => {
    s
    .expect(rt_faults(run))
    .to_equal([
      (
        Unavailable,
        "the extension `team-checks` is unavailable: the program has no extension host",
      ),
    ])
    s.expect(run.passed()).to_equal(false)
    s.expect(run.outcome.passed()).to_equal(true)
    s.expect(run.loads).to_equal(1)
  })
}

///|
test "Extension fault in a rule pack test case: extension without a declaration" {
  let pack = rt_check_pack([[]])
  let run = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-2000 Fix."))]),
    rp_clock(),
    extensions=RtSource::new(names=[]).source(),
  )
  @expect.expect_all(s => {
    s
    .expect(rt_faults(run))
    .to_equal([
      (
        Unavailable,
        "the extension `team-checks` is unavailable: no declaration names it",
      ),
    ])
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Extension fault in a rule pack test case: call that reaches a limit" {
  let pack = rt_check_pack([[]])
  let answer = (_, request : String) => {
    if request.contains("PAY-1005") {
      raise @extension.ExtensionCallError::InstructionLimit
    }
    "{\"findings\":[]}"
  }
  let run = pack.tests()[0].run(
    pack,
    tc_kb([
      ("releases/1.4.md", rt_note("PAY-1004 Fix four.")),
      ("releases/1.5.md", rt_note("PAY-1005 Fix five.")),
    ]),
    rp_clock(),
    extensions=RtSource::new(answer~).source(),
  )
  @expect.expect_all(s => {
    s
    .expect(rt_faults(run))
    .to_equal([
      (
        CheckFailed,
        "/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit",
      ),
    ])
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Extension check in a rule pack test case: guest error" {
  let pack = rt_check_pack([[]])
  let answer = (_, _) => {
    raise @extension.ExtensionCallError::Guest(
      @extension.GuestMessage("ticket table is absent"),
    )
  }
  let run = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.5.md", rt_note("PAY-1005 Fix five."))]),
    rp_clock(),
    extensions=RtSource::new(answer~).source(),
  )
  @expect.expect_all(s => {
    s
    .expect(rt_faults(run))
    .to_equal([
      (
        CheckFailed,
        "/releases/1.5.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent",
      ),
    ])
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Extension fault in a rule pack test case: host that stops a call port" {
  let pack = rt_check_pack([[]])
  let answer = (_, _) => raise @extension.ExtensionCallError::TimeLimit
  let notes = [1, 2, 3, 4, 5].map(n => {
    ("releases/1.\{n}.md", rt_note("PAY-100\{n} Fix \{n}."))
  })
  let run = pack.tests()[0].run(
    pack,
    tc_kb(notes),
    rp_clock(),
    extensions=RtSource::new(answer~).source(),
  )
  let faults = rt_faults(run)
  @expect.expect_all(s => {
    s
    .expect(
      faults.contains(
        (
          Stopped,
          "the extension `team-checks`: the host stopped it in the configuration: four of its calls failed",
        ),
      ),
    )
    .to_equal(true)
    s
    .expect(faults.iter().filter(pair => pair.0 is CheckFailed).count())
    .to_equal(4)
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Extension classifier in a rule pack test case: guest error in a classifier" {
  let pack = rt_facts_pack([[]])
  let answer = (_, _) => {
    raise @extension.ExtensionCallError::Guest(
      @extension.GuestMessage("bad ticket table"),
    )
  }
  let run = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-1042 No crash on start."))]),
    rp_clock(),
    extensions=RtSource::new(names=["team-facts"], answer~).source(),
  )
  @expect.expect_all(s => {
    s
    .expect(rt_faults(run))
    .to_equal([
      (
        ClassifierFailed,
        "release-note-fixes in rules/notes.yaml: extension team-facts: it reported the error: bad ticket table",
      ),
    ])
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Extension classifier in a rule pack test case: fact that a rule needs" {
  let pack = rt_facts_pack([[], ["/releases/1.5.md"]])
  let source = RtSource::new(names=["team-facts"])
  let with_ticket = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-1042 No crash on start."))]),
    rp_clock(),
    extensions=source.source(),
  )
  let without_ticket = pack.tests()[1].run(
    pack,
    tc_kb([("releases/1.5.md", rt_note("No crash on start."))]),
    rp_clock(),
    extensions=source.source(),
  )
  @expect.expect_all(s => {
    s.expect(with_ticket.passed()).to_equal(true)
    s.expect(rt_faults(with_ticket)).to_equal([])
    s.expect(without_ticket.passed()).to_equal(true)
    s.expect(source.ports.length()).to_equal(2)
  })
}

///|
test "Extension fault in a rule pack test case: pack that the rule plan refuses" {
  let buf = StringBuilder()
  buf.write_string("pack: team-notes\nrules:\n")
  for index in 0..<65 {
    buf.write_string(
      "  - name: check-\{index}\n    select: { type: Release Note }\n    extension: team-checks\n",
    )
  }
  buf.write_string("tests:\n  - fixture: fixtures/any\n    expect: []\n")
  let pack = rt_pack(buf.to_string())
  let source = RtSource::new()
  let run = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-2000 Fix."))]),
    rp_clock(),
    extensions=source.source(),
  )
  let faults = rt_faults(run)
  @expect.expect_all(s => {
    s.expect(faults.length()).to_equal(1)
    s.expect(faults.map(pair => pair.0)).to_equal([PackRefused])
    s.expect(faults.iter().all(pair => pair.1.contains("64"))).to_equal(true)
    s.expect(source.questions).to_equal(0)
    s.expect(run.loads).to_equal(0)
    s.expect(pack.tests()[0].extension_loads(pack)).to_equal(0)
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Extension fault in a rule pack test case: fault and a missing finding" {
  let pack = rt_check_pack([["/releases/1.4.md"]])
  let run = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-1042 No crash on start."))]),
    rp_clock(),
    extensions=RtSource::new(unavailable=NoHost).source(),
  )
  @expect.expect_all(s => {
    s
    .expect(rt_expected(run.outcome.missing))
    .to_equal(["release-note-fix-has-ticket /releases/1.4.md"])
    s
    .expect(rt_faults(run))
    .to_equal([
      (
        Unavailable,
        "the extension `team-checks` is unavailable: the program has no extension host",
      ),
    ])
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Number of the faults of a rule pack test case: guest error for twenty documents" {
  let pack = rt_check_pack([[]])
  let answer = (_, _) => {
    raise @extension.ExtensionCallError::Guest(
      @extension.GuestMessage("ticket table is absent"),
    )
  }
  let notes = Array::makei(20, index => {
    let n = if index + 1 < 10 { "0\{index + 1}" } else { "\{index + 1}" }
    ("releases/1.\{n}.md", rt_note("PAY-10\{n} Fix."))
  })
  let run = pack.tests()[0].run(
    pack,
    tc_kb(notes),
    rp_clock(),
    extensions=RtSource::new(answer~).source(),
  )
  let expected = Array::makei(8, index => {
    (
      @packs.ExtensionFaultCause::CheckFailed,
      "/releases/1.0\{index + 1}.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent",
    )
  })
  @expect.expect_all(s => {
    s.expect(rt_faults(run)).to_equal(expected)
    s.expect(run.more_faults).to_equal(12)
    s.expect(run.fault_messages().length()).to_equal(9)
    s.expect(run.fault_messages()[8]).to_equal("12 more faults")
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Number of the faults of a rule pack test case: one fault after the first 8" {
  let pack = rt_check_pack([[]])
  let answer = (_, _) => {
    raise @extension.ExtensionCallError::Guest(
      @extension.GuestMessage("ticket table is absent"),
    )
  }
  let notes = Array::makei(9, index => {
    ("releases/1.0\{index + 1}.md", rt_note("PAY-100\{index + 1} Fix."))
  })
  let run = pack.tests()[0].run(
    pack,
    tc_kb(notes),
    rp_clock(),
    extensions=RtSource::new(answer~).source(),
  )
  @expect.expect_all(s => {
    s.expect(run.more_faults).to_equal(1)
    s.expect(run.fault_messages().length()).to_equal(9)
    s.expect(run.fault_messages()[8]).to_equal("1 more fault")
    s.expect(run.passed()).to_equal(false)
  })
}

///|
test "Step budget of a rule pack test case: pack with a Rego rule and an extension check" {
  let yaml =
    #|pack: team-notes
    #|rules:
    #|  - name: release-note-numbers
    #|    select: { type: Release Note }
    #|    rego: |
    #|      package notes
    #|      deny contains msg if {
    #|        some x in numbers.range(1, 500)
    #|        msg := sprintf("%d", [x])
    #|      }
    #|  - name: release-note-fix-has-ticket
    #|    select: { type: Release Note }
    #|    extension: team-checks
    #|tests:
    #|  - fixture: fixtures/any
    #|    expect: []
    #|
  let pack = rt_pack(yaml)
  let budget = @packs.PackStepBudget(20L)
  let run = pack.tests()[0].run(
    pack,
    tc_kb([("releases/1.4.md", rt_note("PAY-2000 Fix."))]),
    rp_clock(),
    extensions=RtSource::new(answer=(_, _) => "{\"findings\":[]}").source(),
    step_budget=budget,
  )
  @expect.expect_all(s => {
    s.expect(budget.limit_reached()).to_equal(true)
    s.expect(budget.remaining()).to_equal(0L)
    s.expect(run.loads).to_equal(1)
  })
}
