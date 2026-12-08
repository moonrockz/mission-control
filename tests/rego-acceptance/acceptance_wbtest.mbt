///|
enum RegoInput {
  ModuleText(String)
  QueryText(String)
}

///|
enum WorldState {
  Empty
  Loaded(RegoInput)
  ParsedModule(String, @syntax.ParseResult)
  ParsedQuery(String, @syntax.ParseResult)
}

///|
struct RegoWorld {
  mut state : WorldState
}

///|
fn RegoWorld::RegoWorld() -> RegoWorld {
  { state: Empty, }
}

///|
impl @moonspec.World for RegoWorld with fn configure(self, setup) {
  setup.given1("the Rego v1 module:", (doc : @moonspec.DocString) => {
    self.state = Loaded(ModuleText(doc.content))
  })
  setup.given1("the Rego v1 query:", (doc : @moonspec.DocString) => {
    self.state = Loaded(QueryText(doc.content))
  })
  setup.when0("the module is parsed", () => {
    guard self.state is Loaded(ModuleText(src)) else { fail("no module") }
    self.state = ParsedModule(src, @rego.parse_module_cst(src))
  })
  setup.when0("the query is parsed", () => {
    guard self.state is Loaded(QueryText(src)) else { fail("no query") }
    self.state = ParsedQuery(src, @rego.parse_query_cst(src))
  })
  setup.then1("the CST has {int} diagnostics and reproduces the exact source", (
    expected_diags : Int32,
  ) => {
    let (src, parsed) = match self.state {
      ParsedModule(s, p) | ParsedQuery(s, p) => (s, p)
      _ => fail("not parsed")
    }
    @expect.expect_all(s => {
      s.expect(parsed.diagnostics().length()).to_equal(expected_diags)
      s.expect(parsed.to_source()).to_equal(src)
    })
  })
  setup.then2("the lowered module has package {string} and {int} rule", (
    pkg : String,
    rule_count : Int32,
  ) => {
    guard self.state is ParsedModule(_, parsed) else { fail("not a module") }
    let mod = @ast.lower_module(parsed)
    @expect.expect_all(s => {
      s.expect(mod.package_path().to_string()).to_equal(pkg)
      s.expect(mod.rules().length()).to_equal(rule_count)
    })
  })
  setup.then3("rule {int} has {int} annotation with title {string}", (
    idx : Int32,
    ann_count : Int32,
    title : String,
  ) => {
    guard self.state is ParsedModule(_, parsed) else { fail("not a module") }
    let mod = @ast.lower_module(parsed)
    let rule = mod.rules()[idx]
    @expect.expect_all(s => {
      s.expect(rule.annotations().length()).to_equal(ann_count)
      s.expect(rule.annotations()[0].title()).to_equal(Some(title))
    })
  })
  setup.then1("the lowered query has {int} expressions", (count : Int32) => {
    guard self.state is ParsedQuery(_, parsed) else { fail("not a query") }
    let q = @ast.lower_query(parsed)
    @expect.expect(q.exprs().length()).to_equal(count)
  })
  setup.then0("lowering the module fails with syntax errors", () => {
    guard self.state is ParsedModule(_, parsed) else { fail("not a module") }
    let mut failed_with_syntax = false
    try {
      let _ = @ast.lower_module(parsed)
    } catch {
      @ast.SyntaxErrors(_) => failed_with_syntax = true
      _ => fail("unexpected lowering error")
    }
    @expect.expect(failed_with_syntax).to_equal(true)
  })
}

///|
async test "rego syntax acceptance features" {
  @moonspec.run_or_fail(
    () => RegoWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "rego-acceptance/features/rego_syntax.feature",
      ),
    ]),
  )
  |> ignore
}

///|
struct EngineWorld {
  modules : Array[String]
  mut input_doc : @value.Value?
  mut clock : @builtins.Clock
  mut random_seed : @builtins.RandomSeed
  mut last_result : @vm.EvalResult?
  mut last_error_kind : String?
  mut last_error_name : String?
  mut last_error_digits : Int64?
  mut last_report : @testing.TestReport?
}

///|
fn EngineWorld::EngineWorld() -> EngineWorld {
  {
    modules: [],
    input_doc: None,
    clock: @builtins.Clock::epoch(),
    random_seed: @builtins.RandomSeed::default(),
    last_result: None,
    last_error_kind: None,
    last_error_name: None,
    last_error_digits: None,
    last_report: None,
  }
}

///|
impl @moonspec.World for EngineWorld with fn configure(self, setup) {
  setup.given1("the Rego v1 policy module:", (doc : @moonspec.DocString) => {
    self.modules.push(doc.content)
  })
  setup.given1("the JSON input document:", (doc : @moonspec.DocString) => {
    self.input_doc = Some(@value.Value::from_json_string(doc.content))
  })
  setup.given2("an input field {string} with {int} digits of 9", (
    field : String,
    count : Int32,
  ) => {
    let buf = StringBuilder(capacity=count)
    for _ in 0..<count {
      buf.write_char('9')
    }
    let d = @value.Decimal(buf.to_string())
    self.input_doc = Some(@value.Value::string_object([(field, Number(d))]))
  })
  setup.given2("a numerics decimal {string} in input field {string}", (
    text : String,
    field : String,
  ) => {
    let d : @numerics.Decimal = @numerics.Decimal(text)
    self.input_doc = Some(@value.Value::string_object([(field, Number(d))]))
  })
  setup.given2(
    "the engine clock is set to {string} nanoseconds and random seed {int}",
    (nanos_str : String, seed : Int32) => {
      guard @value.Decimal(nanos_str).to_int64() is Some(nanos) else {
        fail("invalid clock nanos: \{nanos_str}")
      }
      self.clock = @builtins.Clock::from_unix_nanos(nanos)
      self.random_seed = @builtins.RandomSeed::from_u64(seed.to_uint64())
    },
  )
  setup.when1("the query {string} is evaluated", (query_src : String) => {
    let policy = @rego.compile_sources(self.modules)
    let opts = @vm.EngineOptions::default()
      .with_clock(self.clock)
      .with_random_seed(self.random_seed)
    self.last_result = Some(
      @rego.eval_query_source(
        policy,
        query_src,
        input=self.input_doc,
        options=opts,
      ),
    )
    self.last_error_kind = None
  })
  setup.when1("pure Rego tests are run with filter {string}", (prefix : String) => {
    let policy = @rego.compile_sources(self.modules)
    let opts = @vm.EngineOptions::default()
      .with_clock(self.clock)
      .with_random_seed(self.random_seed)
    let filter = @testing.TestFilter::prefix(prefix)
    self.last_report = Some(@rego.run_tests(policy, options=opts, filter~))
  })
  setup.when1("evaluating the query {string} expecting an evaluation error", (
    query_src : String,
  ) => {
    let policy = @rego.compile_sources(self.modules)
    self.last_result = None
    self.last_error_name = None
    self.last_error_digits = None
    try {
      let _ = @rego.eval_query_source(policy, query_src, input=self.input_doc)
      self.last_error_kind = Some("none")
    } catch {
      @rego.Eval(@vm.Conflict(..)) => self.last_error_kind = Some("conflict")
      @rego.Eval(@vm.BudgetExceeded(..)) =>
        self.last_error_kind = Some("budget_exceeded")
      @rego.Eval(@vm.BuiltinFailure(name~, ..)) => {
        self.last_error_kind = Some("builtin_failure")
        self.last_error_name = Some(name)
      }
      @rego.Eval(@vm.DecimalLimit(name~, digits~)) => {
        self.last_error_kind = Some("decimal_limit")
        self.last_error_name = Some(name)
        self.last_error_digits = Some(digits)
      }
      _ => self.last_error_kind = Some("other")
    }
  })
  setup.when1(
    "evaluating the query {string} with strict built-in errors expecting an evaluation error",
    (query_src : String) => {
      let policy = @rego.compile_sources(self.modules)
      let opts = @vm.EngineOptions::default().with_strict_builtin_errors(true)
      self.last_result = None
      self.last_error_name = None
      self.last_error_digits = None
      try {
        let _ = @rego.eval_query_source(
          policy,
          query_src,
          input=self.input_doc,
          options=opts,
        )
        self.last_error_kind = Some("none")
      } catch {
        @rego.Eval(@vm.Conflict(..)) => self.last_error_kind = Some("conflict")
        @rego.Eval(@vm.BudgetExceeded(..)) =>
          self.last_error_kind = Some("budget_exceeded")
        @rego.Eval(@vm.BuiltinFailure(name~, ..)) => {
          self.last_error_kind = Some("builtin_failure")
          self.last_error_name = Some(name)
        }
        @rego.Eval(@vm.DecimalLimit(name~, digits~)) => {
          self.last_error_kind = Some("decimal_limit")
          self.last_error_name = Some(name)
          self.last_error_digits = Some(digits)
        }
        _ => self.last_error_kind = Some("other")
      }
    },
  )
  setup.when0("reading a YAML real with 0.5 followed by 9999998 zeros and 1", () => {
    let buf = StringBuilder(capacity=10000003)
    buf.write_string("0.5")
    for _ in 0..<9999998 {
      buf.write_char('0')
    }
    buf.write_char('1')
    self.last_result = None
    self.last_error_name = None
    self.last_error_digits = None
    try {
      let _ = @value.Value::from_yaml_string(buf.to_string())
      self.last_error_kind = Some("none")
    } catch {
      @value.InvalidNumber(@value.DecimalError::TooManyDigits(digits~)) => {
        self.last_error_kind = Some("invalid_number_too_many_digits")
        self.last_error_digits = Some(digits)
      }
      _ => self.last_error_kind = Some("other")
    }
  })
  setup.when2(
    "evaluating the query {string} with step budget {int} expecting an evaluation error",
    (query_src : String, budget : Int32) => {
      let policy = @rego.compile_sources(self.modules)
      let opts = @vm.EngineOptions::default().with_step_budget(
        @vm.StepBudget(budget),
      )
      self.last_result = None
      try {
        let _ = @rego.eval_query_source(
          policy,
          query_src,
          input=self.input_doc,
          options=opts,
        )
        self.last_error_kind = Some("none")
      } catch {
        @rego.Eval(@vm.Conflict(..)) => self.last_error_kind = Some("conflict")
        @rego.Eval(@vm.BudgetExceeded(..)) =>
          self.last_error_kind = Some("budget_exceeded")
        @rego.Eval(@vm.BuiltinFailure(..)) =>
          self.last_error_kind = Some("builtin_failure")
        _ => self.last_error_kind = Some("other")
      }
    },
  )
  setup.then1("the first result JSON equals {string}", (expected : String) => {
    guard self.last_result is Some(res) else { fail("no result") }
    guard res.first_value() is Some(val) else { fail("empty result") }
    @expect.expect(val.to_json_string()).to_equal(expected)
  })
  setup.then1("the evaluation error kind is {string}", (expected : String) => {
    @expect.expect(self.last_error_kind).to_equal(Some(expected))
  })
  setup.then0("the evaluation result is undefined", () => {
    guard self.last_result is Some(res) else { fail("no result") }
    @expect.expect(res.is_empty()).to_equal(true)
  })
  setup.then2(
    "the decimal limit error names {string} with at least {int} digits",
    (expected_name : String, min_digits : Int32) => {
      @expect.expect_all(s => {
        s.expect(self.last_error_kind).to_equal(Some("decimal_limit"))
        s.expect(self.last_error_name).to_equal(Some(expected_name))
        s
        .expect(
          match self.last_error_digits {
            Some(d) => d >= min_digits.to_int64()
            None => false
          },
        )
        .to_equal(true)
      })
    },
  )
  setup.then2(
    "the decimal limit error names {string} with exact {int} digits",
    (expected_name : String, expected_digits : Int32) => {
      @expect.expect_all(s => {
        s.expect(self.last_error_kind).to_equal(Some("decimal_limit"))
        s.expect(self.last_error_name).to_equal(Some(expected_name))
        s
        .expect(self.last_error_digits)
        .to_equal(Some(expected_digits.to_int64()))
      })
    },
  )
  setup.then1("the built-in failure names {string}", (expected_name : String) => {
    @expect.expect_all(s => {
      s.expect(self.last_error_kind).to_equal(Some("builtin_failure"))
      s.expect(self.last_error_name).to_equal(Some(expected_name))
    })
  })
  setup.then1("the reader failed with TooManyDigits of {int} digits", (
    expected_digits : Int32,
  ) => {
    @expect.expect_all(s => {
      s
      .expect(self.last_error_kind)
      .to_equal(Some("invalid_number_too_many_digits"))
      s
      .expect(self.last_error_digits)
      .to_equal(Some(expected_digits.to_int64()))
    })
  })
  setup.then4(
    "the test report has {int} passed, {int} failed, {int} skipped and {int} error",
    (passed : Int32, failed : Int32, skipped : Int32, errored : Int32) => {
      guard self.last_report is Some(rep) else { fail("no test report") }
      @expect.expect_all(s => {
        s.expect(rep.passed_count()).to_equal(passed)
        s.expect(rep.failed_count()).to_equal(failed)
        s.expect(rep.skipped_count()).to_equal(skipped)
        s.expect(rep.error_count()).to_equal(errored)
      })
    },
  )
}

///|
async test "rego engine acceptance features" {
  @moonspec.run_or_fail(
    () => EngineWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "rego-acceptance/features/rego_engine.feature",
      ),
      @moonspec.FeatureSource::File(
        "rego-acceptance/features/rego_stdlib.feature",
      ),
    ]),
  )
  |> ignore
}
