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
