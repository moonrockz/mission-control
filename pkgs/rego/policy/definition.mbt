///|
/// The builtins that a module of `opa build` always gets from its host, with
/// their number of arguments. The engine has only fixed values for them.
let host_only_builtins : ReadOnlyArray[(String, Int32)] = [
  ("rand.intn", 2),
  ("time.now_ns", 0),
  ("uuid.rfc4122", 1),
]

///|
/// The number of steps of one evaluation when a caller gives no budget for a
/// policy module.
let module_step_budget : @vm.StepBudget = @vm.StepBudget(10_000_000) catch {
  _ => @vm.StepBudget::default()
}

///|
/// What a policy module has in addition to the engine. It is not checked: only
/// `prepare` knows if the parts fit together.
#derive(Eq, Debug)
struct ModuleDefinition {
  sources : ReadOnlyArray[String]
  entrypoints : ReadOnlyArray[Entrypoint]
  host_builtins : ReadOnlyArray[HostSignature]
  step_budget : @vm.StepBudget
}

///|
/// Joins the parts of a policy module.
///
/// `time.now_ns`, `rand.intn` and `uuid.rfc4122` are always host builtins of a
/// module, also when the list does not have them.
pub fn ModuleDefinition::ModuleDefinition(
  sources~ : ArrayView[String],
  entrypoints~ : ArrayView[Entrypoint],
  host_builtins~ : ArrayView[HostSignature] = [],
  step_budget~ : @vm.StepBudget = module_step_budget,
) -> ModuleDefinition {
  let signatures = host_builtins.to_owned()
  for builtin in host_only_builtins {
    let (name, count) = builtin
    if !signatures.iter().any(signature => signature.name.to_string() == name) {
      signatures.push({
        name: @builtins.BuiltinName(name) catch {
          _ => abort("invalid builtin name \{name}")
        },
        arity: { count, },
      })
    }
  }
  {
    sources: ReadOnlyArray::from_array(sources.to_owned()),
    entrypoints: ReadOnlyArray::from_array(entrypoints.to_owned()),
    host_builtins: ReadOnlyArray::from_array(signatures),
    step_budget,
  }
}

///|
/// The Rego sources.
pub fn ModuleDefinition::sources(
  self : ModuleDefinition,
) -> ReadOnlyArray[String] {
  self.sources
}

///|
/// The entrypoints, in the order of their IDs.
pub fn ModuleDefinition::entrypoints(
  self : ModuleDefinition,
) -> ReadOnlyArray[Entrypoint] {
  self.entrypoints
}

///|
/// The host builtins that the policy can call.
pub fn ModuleDefinition::host_builtins(
  self : ModuleDefinition,
) -> ReadOnlyArray[HostSignature] {
  self.host_builtins
}

///|
/// The largest number of steps of one evaluation.
pub fn ModuleDefinition::step_budget(self : ModuleDefinition) -> @vm.StepBudget {
  self.step_budget
}

///|
/// Prepares the policy. `bind` gives the function for each host builtin.
pub fn ModuleDefinition::prepare(
  self : ModuleDefinition,
  bind : (HostSignature) -> (ReadOnlyArray[@value.Value]) -> @value.Value? raise,
) -> PreparedPolicy raise PrepareError {
  PreparedPolicy(
    sources=self.sources.iter().collect(),
    entrypoints=self.entrypoints.iter().collect(),
    host_builtins=self.host_builtins
      .iter()
      .map(signature => HostBuiltin(signature, bind(signature)))
      .collect(),
    step_budget=self.step_budget,
  )
}
