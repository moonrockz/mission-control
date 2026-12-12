///|
/// A policy that is compiled one time, with its entrypoints and its host
/// builtins, and that can evaluate many inputs. It does not change.
struct PreparedPolicy {
  compiled : @compile.CompiledPolicy
  entrypoints : ReadOnlyArray[Entrypoint]
  host_builtins : ReadOnlyArray[HostSignature]
  options : @vm.EngineOptions
}

///|
/// Compiles the sources and checks the entrypoints.
///
/// Each different entrypoint gets an ID, in the order of the list. A host
/// builtin that has the name of a standard builtin takes its place.
pub fn PreparedPolicy::PreparedPolicy(
  sources~ : ArrayView[String],
  entrypoints~ : ArrayView[Entrypoint],
  host_builtins~ : ArrayView[HostBuiltin] = [],
  step_budget~ : @vm.StepBudget = @vm.StepBudget::default(),
  strict_builtin_errors~ : Bool = false,
) -> PreparedPolicy raise PrepareError {
  if entrypoints.is_empty() {
    raise NoEntrypoint
  }
  let registry = registry_with(host_builtins)
  let modules : Array[@ast.Module] = []
  for index, source in sources {
    modules.push(
      @ast.lower_module(@syntax.parse_module_cst(source)) catch {
        cause => raise InvalidSource(index~, cause~)
      },
    )
  }
  let compiled = @compile.compile_modules(modules, registry) catch {
    cause => raise InvalidPolicy(cause)
  }
  let unique : Array[Entrypoint] = []
  for entrypoint in entrypoints {
    match find_target(compiled, entrypoint.path()) {
      Missing => raise MissingEntrypoint(entrypoint)
      Function => raise FunctionEntrypoint(entrypoint)
      Value => if !unique.contains(entrypoint) { unique.push(entrypoint) }
    }
  }
  let called = called_builtins(compiled)
  let used = host_builtins
    .iter()
    .map(host => host.signature)
    .filter(signature => called.contains(signature.name.to_string()))
    .collect()
  used.sort_by_key(signature => signature.name)
  {
    compiled,
    entrypoints: ReadOnlyArray::from_array(unique),
    host_builtins: ReadOnlyArray::from_array(used),
    options: @vm.EngineOptions::default()
    .with_step_budget(step_budget)
    .with_strict_builtin_errors(strict_builtin_errors),
  }
}

///|
/// The entrypoints. The index of an entrypoint is the number of its ID.
pub fn PreparedPolicy::entrypoints(
  self : PreparedPolicy,
) -> ReadOnlyArray[Entrypoint] {
  self.entrypoints
}

///|
/// The ID of an entrypoint, or `None` when the policy was prepared without it.
pub fn PreparedPolicy::entrypoint_id(
  self : PreparedPolicy,
  entrypoint : Entrypoint,
) -> EntrypointId? {
  self.entrypoints.search(entrypoint).map(index => { index, })
}

///|
/// The ID with this number, or `None` when the policy has no such entrypoint.
/// A host with the OPA Wasm ABI sends numbers.
pub fn PreparedPolicy::entrypoint_at(
  self : PreparedPolicy,
  number : Int32,
) -> EntrypointId? {
  if number >= 0 && number < self.entrypoints.length() {
    Some({ index: number, })
  } else {
    None
  }
}

///|
/// The host builtins that a rule of the policy can call, in the order of their
/// names. The index of a host builtin is its ID.
pub fn PreparedPolicy::host_builtins(
  self : PreparedPolicy,
) -> ReadOnlyArray[HostSignature] {
  self.host_builtins
}

///|
/// The largest number of steps of one evaluation.
pub fn PreparedPolicy::step_budget(self : PreparedPolicy) -> @vm.StepBudget {
  self.options.step_budget()
}

///|
/// Reports whether built-in failures abort evaluation instead of producing
/// undefined.
pub fn PreparedPolicy::strict_builtin_errors(self : PreparedPolicy) -> Bool {
  self.options.strict_builtin_errors()
}

///|
/// Evaluates one entrypoint and returns both the evaluation outcome and the
/// exact number of VM steps consumed.
///
/// When `step_budget` is provided, it overrides the policy's configured step
/// budget for this call so callers can deduct steps from a shared aggregate
/// budget.
pub fn PreparedPolicy::evaluate_counted(
  self : PreparedPolicy,
  entrypoint : EntrypointId,
  input? : @value.Value,
  data~ : @value.RegoObject = @value.RegoObject::empty(),
  step_budget? : @vm.StepBudget,
) -> (Result[@value.Value?, EvaluateError], Int32) {
  guard entrypoint.index >= 0 && entrypoint.index < self.entrypoints.length() else {
    return (Err(UnknownEntrypoint(entrypoint)), 0)
  }
  let options = match step_budget {
    Some(budget) => self.options.with_step_budget(budget)
    None => self.options
  }
  let (result, steps) = @vm.eval_rule_counted(
    self.compiled,
    self.entrypoints[entrypoint.index].path(),
    input~,
    data=Object(data),
    options~,
  )
  match result {
    Ok(value) => (Ok(value), steps)
    Err(cause) => (Err(EvaluationFailed(cause)), steps)
  }
}

///|
/// Evaluates one entrypoint. The result is `None` when it is undefined.
///
/// Without `input`, each reference to `input` is undefined. Each call has the
/// complete step budget and keeps nothing for the next call.
pub fn PreparedPolicy::evaluate(
  self : PreparedPolicy,
  entrypoint : EntrypointId,
  input? : @value.Value,
  data~ : @value.RegoObject = @value.RegoObject::empty(),
) -> @value.Value? raise EvaluateError {
  guard entrypoint.index < self.entrypoints.length() else {
    raise UnknownEntrypoint(entrypoint)
  }
  @vm.eval_rule(
    self.compiled,
    self.entrypoints[entrypoint.index].path(),
    input~,
    data=Object(data),
    options=self.options,
  ) catch {
    cause => raise EvaluationFailed(cause)
  }
}
