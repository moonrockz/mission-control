///|
/// The number of arguments of a host builtin, from 0 to 4. The OPA Wasm ABI has
/// no import for more.
#derive(Eq, Compare, Hash, Debug)
struct HostArity {
  count : Int32
}

///|
/// Checks the number of arguments.
pub fn HostArity::HostArity(count : Int32) -> HostArity raise HostArityError {
  if count < 0 || count > 4 {
    raise OutOfRange(arity=count)
  }
  { count, }
}

///|
/// The number of arguments.
pub fn HostArity::to_int(self : HostArity) -> Int32 {
  self.count
}

///|
/// The name and the number of arguments of a host builtin.
#derive(Eq, Hash, Debug)
struct HostSignature {
  name : @builtins.BuiltinName
  arity : HostArity
}

///|
/// Joins a name and a number of arguments.
pub fn HostSignature::HostSignature(
  name : @builtins.BuiltinName,
  arity : HostArity,
) -> HostSignature {
  { name, arity, }
}

///|
/// The name that a policy calls.
pub fn HostSignature::name(self : HostSignature) -> @builtins.BuiltinName {
  self.name
}

///|
/// The number of arguments.
pub fn HostSignature::arity(self : HostSignature) -> HostArity {
  self.arity
}

///|
/// A builtin that the host of the engine supplies.
struct HostBuiltin {
  signature : HostSignature
  call : (ReadOnlyArray[@value.Value]) -> @value.Value? raise
}

///|
/// Joins a signature and the function of the host. The function gets as many
/// values as the signature says. `None` and an error make the call undefined in
/// the policy.
pub fn HostBuiltin::HostBuiltin(
  signature : HostSignature,
  call : (ReadOnlyArray[@value.Value]) -> @value.Value? raise,
) -> HostBuiltin {
  { signature, call, }
}

///|
/// The name and the number of arguments.
pub fn HostBuiltin::signature(self : HostBuiltin) -> HostSignature {
  self.signature
}

///|
/// The standard builtins with the host builtins. A host builtin replaces the
/// standard one of the same name.
fn registry_with(
  hosts : ArrayView[HostBuiltin],
) -> @builtins.BuiltinRegistry raise PrepareError {
  let standard = @builtins.BuiltinRegistry::standard()
  let seen : Set[@builtins.BuiltinName] = Set([])
  let mut registry = standard
  for host in hosts {
    let name = host.signature.name
    let count = host.signature.arity.count
    if !seen.insert_and_check(name) {
      raise DuplicateHostBuiltin(name)
    }
    // The compiler writes `walk` as a scan of the VM, so no call would reach
    // the host.
    if name.to_string() == "walk" {
      raise ReservedHostBuiltin(name)
    }
    let arity = match standard.get(name) {
      Some(entry) =>
        match entry.arity() {
          Fixed(expected) if expected != count =>
            raise HostBuiltinArity(name~, expected~, actual=count)
          arity => arity
        }
      None =>
        @builtins.BuiltinArity::fixed(count) catch {
          // `HostArity` is never negative.
          _ => abort("host builtin with a negative number of arguments")
        }
    }
    registry = registry.with_builtin(name, arity, (args, _) => {
      Ok((host.call)(args)) catch {
        error => Err(EvalFailure(name=name.to_string(), message="\{error}"))
      }
    })
  }
  registry
}
