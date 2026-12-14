// The scenarios of the requirements "Extension of a rule plan that is
// unavailable" and "Extension that the host stopped" of the capability
// `okf/rule-packs`. Each scenario has the name of its scenario in the
// specification.

///|
/// A call port that follows a script. It is a test double of the port of a
/// host.
priv struct ScriptedPort {
  /// The number of the first calls that end with the instruction limit.
  failing : Int32
  /// The failed calls after which the host stops the port, when it does.
  stop_after_failures : Int32?
  /// The calls after which the host stops the port for the total time.
  stop_after_calls : Int32?
  mut calls : Int32
  mut failures : Int32
  mut stop : @extension.StopReason?
}

///|
impl @extension.ExtensionPort for ScriptedPort with fn call(
  self,
  _export_name,
  _request,
) {
  if self.stop is Some(reason) {
    raise Stopped(reason)
  }
  self.calls += 1
  if self.calls <= self.failing {
    self.failures += 1
    if self.stop_after_failures is Some(limit) && self.failures >= limit {
      self.stop = Some(FailedCalls)
    }
    raise InstructionLimit
  }
  if self.stop_after_calls is Some(limit) && self.calls >= limit {
    self.stop = Some(TotalTime)
  }
  b"[]"
}

///|
impl @extension.ExtensionPort for ScriptedPort with fn stop_reason(self) {
  self.stop
}

///|
/// The state of one scenario.
priv struct PlanWorld {
  files : Array[(String, String)]
  rules : Array[@knowledge.Rule]
  uses : Array[@packs.ExtensionUse]
  mut answer : @extension.ExtensionState?
  mut port : ScriptedPort?
  /// The plan, for the rule that calls an extension through it.
  plan : Ref[@packs.RulePlan?]
  mut report : @knowledge.Report?
  ran : Array[String]
}

///|
fn PlanWorld::PlanWorld(ran : Array[String]) -> PlanWorld {
  {
    files: [],
    rules: [],
    uses: [],
    answer: None,
    port: None,
    plan: Ref(None),
    report: None,
    ran,
  }
}

///|
fn plan_rule_name(text : String) -> @knowledge.RuleName raise {
  @knowledge.RuleName(text)
}

///|
fn plan_extension_name(text : String) -> @extension.ExtensionName raise {
  @extension.ExtensionName(text)
}

///|
fn PlanWorld::use_extension(
  self : PlanWorld,
  name : String,
  answer : @extension.ExtensionState?,
) -> Unit raise {
  self.uses.push(@packs.ExtensionUse(plan_extension_name(name), PolicyRoot))
  self.answer = answer
}

///|
fn PlanWorld::use_port(
  self : PlanWorld,
  name : String,
  port : ScriptedPort,
) -> Unit raise {
  self.port = Some(port)
  self.use_extension(name, Some(Loaded(port)))
}

///|
fn PlanWorld::findings_of(
  self : PlanWorld,
  rule : String,
) -> Array[@knowledge.Finding] raise {
  guard self.report is Some(report) else {
    fail("this step needs a validation report")
  }
  let name = plan_rule_name(rule)
  report.findings().iter().filter(finding => finding.rule == name).collect()
}

///|
impl @moonspec.World for PlanWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => self.ran.push(ctx.scenario().scenario_name))
  setup.given1("a knowledge of {int} documents", (count : Int32) => {
    // The root index of the bundle is one of the documents.
    self.files.push(("notes/index.md", "---\nokf_version: \"0.3\"\n---\n"))
    for index in 1..<count {
      self.files.push(
        (
          "notes/note-\{index}.md",
          "---\ntype: Note\ntitle: Note \{index}\n---\n# Note \{index}\n",
        ),
      )
    }
  })
  setup.given0("a rule that reports each document", () => {
    self.rules.push(
      @knowledge.Rule::Rule(plan_rule_name("each-document"), Warning, ctx => {
        ctx.knowledge
        .documents()
        .iter()
        .map(pair => @knowledge.Issue::at(pair.0, pair.1, "a document"))
        .collect()
      }),
    )
  })
  setup.given2(
    "the rule {string} calls the extension {string} for each document",
    (rule : String, extension : String) => {
      let extension = plan_extension_name(extension)
      let export_name = @extension.ExportName(function="check", version=1)
      let plan = self.plan
      self.rules.push(
        @knowledge.Rule::Rule(plan_rule_name(rule), Warning, ctx => {
          guard plan.val is Some(plan) else { return [] }
          let issues = []
          for pair in ctx.knowledge.documents() {
            let (bundle, doc) = pair
            match
              plan.call_extension(
                extension,
                PolicyRoot,
                bundle.label(),
                export_name,
                b"{}",
              ) {
              Replied(_) =>
                issues.push(
                  @knowledge.Issue::at(bundle, doc, "the extension replied"),
                )
              Failed(_) =>
                issues.push(
                  @knowledge.Issue::at(bundle, doc, "the call failed"),
                )
              OutOfScope | NoPort | Stopped => ()
            }
          }
          issues
        }),
      )
    },
  )
  setup.given1(
    "the rule plan uses the extension {string}, which is unavailable because the program has no host",
    (name : String) => self.use_extension(name, Some(Unavailable(NoHost))),
  )
  setup.given1(
    "the rule plan uses the extension {string}, which no declaration names",
    (name : String) => self.use_extension(name, None),
  )
  setup.given2(
    "the rule plan uses the extension {string}, whose call reaches the instruction limit for each document, and whose host stops it after {int} failed calls",
    (name : String, limit : Int32) => {
      self.use_port(name, {
        failing: 2147483647,
        stop_after_failures: Some(limit),
        stop_after_calls: None,
        calls: 0,
        failures: 0,
        stop: None,
      })
    },
  )
  setup.given2(
    "the rule plan uses the extension {string}, whose host stops it for the total time after {int} calls",
    (name : String, limit : Int32) => {
      self.use_port(name, {
        failing: 0,
        stop_after_failures: None,
        stop_after_calls: Some(limit),
        calls: 0,
        failures: 0,
        stop: None,
      })
    },
  )
  setup.given2(
    "the rule plan uses the extension {string}, whose first {int} calls end with a limit",
    (name : String, failing : Int32) => {
      self.use_port(name, {
        failing,
        stop_after_failures: Some(4),
        stop_after_calls: None,
        calls: 0,
        failures: 0,
        stop: None,
      })
    },
  )
  setup.when0("the knowledge is validated with the rule plan", () => {
    let knowledge = @okf.discover(@okf.DocumentSet::of_texts(self.files))
    let answer = self.answer
    let plan = @packs.RulePlan::merge(
      [@knowledge.RuleSet("team", self.rules)],
      @packs.PolicyLayer(),
      [],
      extensions=@packs.ExtensionSource(() => {
        @extension.ExtensionSet(_ => answer)
      }),
      extension_uses=self.uses,
    )
    self.plan.val = Some(plan)
    self.report = Some(
      @knowledge.validate(
        knowledge,
        plan.rule_sets(),
        @okf.FixedClock(@okf.Instant::of_millis(0L)),
        config=plan.config(),
        profiles=plan.profiles(),
      ),
    )
  })
  setup.then2(
    "the report has {int} {string} finding, with the severity error, on the configuration",
    (count : Int32, rule : String) => {
      let findings = self.findings_of(rule)
      @expect.expect_all(s => {
        s.expect(findings.length()).to_equal(count)
        for finding in findings {
          s.expect(finding.severity).to_equal(Error)
          s.expect(finding.subject).to_equal(ConfigSubject)
        }
      })
    },
  )
  setup.then2("the report has {int} {string} findings", (
    count : Int32,
    rule : String,
  ) => @expect.expect(self.findings_of(rule).length()).to_equal(count))
  setup.then2("the {string} finding says {string}", (
    rule : String,
    message : String,
  ) => {
    @expect.expect(self.findings_of(rule).map(finding => finding.message)).to_equal([
        message,
      ],
    )
  })
  setup.then2("the report has {int} findings of the rule {string}", (
    count : Int32,
    rule : String,
  ) => @expect.expect(self.findings_of(rule).length()).to_equal(count))
  setup.then1("the extension got {int} calls", (count : Int32) => {
    guard self.port is Some(port) else { fail("this step needs a call port") }
    @expect.expect(port.calls).to_equal(count)
  })
}

///|
async test "Extensions of a rule plan" {
  let ran = []
  @moonspec.run_or_fail(
    () => PlanWorld(ran),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "okf-acceptance/features/rule-plan-extensions.feature",
      ),
    ]),
  )
  @expect.expect(ran).to_equal([
    "Program without a host", "Extension without a declaration", "One finding for many documents",
    "Stop after four failed calls", "Stop for the total time", "Port that is not stopped",
  ])
}
