///|
/// Re-exported immutable Rego runtime value types.
pub type Value = @value.Value

///|
/// Re-exported exact arbitrary-precision decimal number type.
pub type Decimal = @value.Decimal

///|
/// Re-exported immutable Rego object type.
pub type RegoObject = @value.RegoObject

///|
/// Re-exported immutable Rego set type.
pub type RegoSet = @value.RegoSet

///|
/// Re-exported immutable built-in registry and signature types.
pub type BuiltinRegistry = @builtins.BuiltinRegistry

///|
/// Re-exported validated built-in name.
pub type BuiltinName = @builtins.BuiltinName

///|
/// Re-exported validated built-in arity.
pub type BuiltinArity = @builtins.BuiltinArity

///|
/// Re-exported validated built-in signature.
pub type BuiltinSignature = @builtins.BuiltinSignature

///|
/// Re-exported pure built-in execution context.
pub type BuiltinContext = @builtins.BuiltinContext

///|
/// Re-exported immutable Unix nanosecond timestamp type.
pub type UnixNanos = @builtins.UnixNanos

///|
/// Re-exported immutable injected deterministic clock type.
pub type Clock = @builtins.Clock

///|
/// Re-exported immutable injected deterministic random seed type.
pub type RandomSeed = @builtins.RandomSeed

///|
/// Re-exported built-in error type.
pub type BuiltinError = @builtins.BuiltinError

///|
/// Re-exported compiled Rego v1 policy.
pub type CompiledPolicy = @compile.CompiledPolicy

///|
/// Re-exported compiled Rego v1 query.
pub type CompiledQuery = @compile.CompiledQuery

///|
/// Re-exported compiler error type.
pub type CompileError = @compile.CompileError

///|
/// Re-exported VM evaluation options.
pub type EngineOptions = @vm.EngineOptions

///|
/// Re-exported validated positive VM step budget.
pub type StepBudget = @vm.StepBudget

///|
/// Re-exported engine configuration error type.
pub type EngineError = @vm.EngineError

///|
/// Re-exported VM evaluation error type.
pub type EvalError = @vm.EvalError

///|
/// Re-exported query evaluation result set.
pub type EvalResult = @vm.EvalResult

///|
/// Re-exported single query solution row.
pub type BindingSet = @vm.BindingSet

///|
/// Re-exported pure Rego test discovery filter.
pub type TestFilter = @testing.TestFilter

///|
/// Re-exported outcome status of one Rego test rule.
pub type TestStatus = @testing.TestStatus

///|
/// Re-exported immutable single Rego test case result.
pub type TestCaseResult = @testing.TestCaseResult

///|
/// Re-exported immutable Rego test suite report.
pub type TestReport = @testing.TestReport

///|
/// Combined error raised by convenience end-to-end source compilation and
/// evaluation helpers.
#derive(Eq, Debug)
pub(all) suberror PolicyError {
  Lower(@ast.LowerError)
  Compile(@compile.CompileError)
  Eval(@vm.EvalError)
}

///|
pub impl Show for PolicyError with fn output(self, logger) {
  match self {
    Lower(err) => Show::output(err, logger)
    Compile(err) => Show::output(err, logger)
    Eval(err) => Show::output(err, logger)
  }
}

///|
/// Parses a strict Rego v1 module into a lossless, error-recovering CST and
/// any syntax diagnostics.
pub fn parse_module_cst(source : String) -> @syntax.ParseResult {
  @syntax.parse_module_cst(source)
}

///|
/// Parses a standalone Rego v1 query into a lossless, error-recovering CST and
/// any syntax diagnostics.
pub fn parse_query_cst(source : String) -> @syntax.ParseResult {
  @syntax.parse_query_cst(source)
}

///|
/// Parses and lowers a strict Rego v1 module into an immutable AST.
pub fn parse_module(source : String) -> @ast.Module raise @ast.LowerError {
  @ast.lower_module(@syntax.parse_module_cst(source))
}

///|
/// Parses and lowers a standalone Rego v1 query into an immutable AST.
pub fn parse_query(source : String) -> @ast.Query raise @ast.LowerError {
  @ast.lower_query(@syntax.parse_query_cst(source))
}

///|
/// Returns the minimal Tier-1 pure built-in registry matching OPA v1.23.0.
pub fn tier1_builtins() -> @builtins.BuiltinRegistry {
  @builtins.BuiltinRegistry::tier1()
}

///|
/// Returns the full pure standard library built-in registry (Tier-1 + Tier-2)
/// matching OPA v1.23.0.
pub fn standard_builtins() -> @builtins.BuiltinRegistry {
  @builtins.BuiltinRegistry::standard()
}

///|
/// Constructs a validated positive `StepBudget`.
pub fn step_budget(limit : Int32) -> @vm.StepBudget raise @vm.EngineError {
  @vm.StepBudget(limit)
}

///|
/// Returns default `EngineOptions` (`StepBudget::default()`, standard pure
/// built-ins, epoch `Clock`, and default deterministic `RandomSeed`).
pub fn default_options() -> @vm.EngineOptions {
  @vm.EngineOptions::default()
}

///|
/// Compiles Rego v1 AST modules into an immutable `CompiledPolicy`.
pub fn compile(
  modules : ArrayView[@ast.Module],
  builtins~ : @builtins.BuiltinRegistry = @builtins.BuiltinRegistry::standard(),
) -> @compile.CompiledPolicy raise @compile.CompileError {
  @compile.compile_modules(modules, builtins)
}

///|
/// Parses, lowers, and compiles one or more Rego v1 source strings into an
/// immutable `CompiledPolicy`.
pub fn compile_sources(
  sources : ArrayView[String],
  builtins~ : @builtins.BuiltinRegistry = @builtins.BuiltinRegistry::standard(),
) -> @compile.CompiledPolicy raise PolicyError {
  let mods : Array[@ast.Module] = []
  for src in sources {
    let m = parse_module(src) catch { err => raise Lower(err) }
    mods.push(m)
  }
  @compile.compile_modules(mods, builtins) catch {
    err => raise Compile(err)
  }
}

///|
/// Compiles a standalone Rego v1 AST query against a `CompiledPolicy`.
pub fn compile_query(
  query : @ast.Query,
  policy : @compile.CompiledPolicy,
) -> @compile.CompiledQuery raise @compile.CompileError {
  @compile.compile_query(query, policy)
}

///|
/// Evaluates a compiled Rego v1 query on the structured Plan VM.
pub fn eval_query(
  policy : @compile.CompiledPolicy,
  query : @compile.CompiledQuery,
  input~ : @value.Value? = None,
  data~ : @value.Value = @value.Value::Object(@value.RegoObject::empty()),
  options~ : @vm.EngineOptions = @vm.EngineOptions::default(),
) -> @vm.EvalResult raise @vm.EvalError {
  @vm.eval_query(policy, query, input~, data~, options~)
}

///|
/// Parses, compiles, and evaluates a Rego v1 query string against `policy`.
pub fn eval_query_source(
  policy : @compile.CompiledPolicy,
  query_source : String,
  input~ : @value.Value? = None,
  data~ : @value.Value = @value.Value::Object(@value.RegoObject::empty()),
  options~ : @vm.EngineOptions = @vm.EngineOptions::default(),
) -> @vm.EvalResult raise PolicyError {
  let q_ast = parse_query(query_source) catch { err => raise Lower(err) }
  let q_plan = @compile.compile_query(q_ast, policy) catch {
    err => raise Compile(err)
  }
  @vm.eval_query(policy, q_plan, input~, data~, options~) catch {
    err => raise Eval(err)
  }
}

///|
/// Directly evaluates a `data.<path...>` rule or package document in `policy`.
/// `path` holds arbitrary `data` object keys (`ArrayView[String]`), which have
/// no character-set restrictions in Rego or JSON.
pub fn eval_rule(
  policy : @compile.CompiledPolicy,
  path : ArrayView[String],
  input~ : @value.Value? = None,
  data~ : @value.Value = @value.Value::Object(@value.RegoObject::empty()),
  options~ : @vm.EngineOptions = @vm.EngineOptions::default(),
) -> @value.Value? raise @vm.EvalError {
  @vm.eval_rule(policy, path, input~, data~, options~)
}

///|
/// Discovers and runs `test_*` and `todo_test_*` rules in `policy` with zero
/// I/O, giving each test its own isolated `StepBudget`.
pub fn run_tests(
  policy : @compile.CompiledPolicy,
  data~ : @value.Value = @value.Value::Object(@value.RegoObject::empty()),
  options~ : @vm.EngineOptions = @vm.EngineOptions::default(),
  filter~ : @testing.TestFilter = @testing.TestFilter::all(),
) -> @testing.TestReport {
  @testing.run_tests(policy, data~, options~, filter~)
}
