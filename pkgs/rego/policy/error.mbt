///|
/// Raised when the text of an entrypoint is not a path.
#derive(Eq, Debug)
pub(all) suberror EntrypointError {
  /// The text is empty, or it starts or ends with `/`, or it has `//`.
  EmptyPart(text~ : String)
}

///|
pub impl Show for EntrypointError with fn output(self, logger) {
  match self {
    EmptyPart(text~) =>
      logger.write_string("entrypoint `\{text}` has an empty path part")
  }
}

///|
/// Raised when a host builtin has a number of arguments that the OPA Wasm ABI
/// cannot pass.
#derive(Eq, Debug)
pub(all) suberror HostArityError {
  /// The number is not between 0 and 4.
  OutOfRange(arity~ : Int32)
}

///|
pub impl Show for HostArityError with fn output(self, logger) {
  match self {
    OutOfRange(arity~) =>
      logger.write_string(
        "a host builtin has 0 to 4 arguments, and not \{arity}",
      )
  }
}

///|
/// Raised when a policy cannot be prepared.
#derive(Eq, Debug)
pub(all) suberror PrepareError {
  /// The source with this index, from 0, is not a Rego v1 module.
  InvalidSource(index~ : Int32, cause~ : @ast.LowerError)
  /// The sources are not a valid policy.
  InvalidPolicy(@compile.CompileError)
  /// The list of entrypoints is empty.
  NoEntrypoint
  /// The entrypoint refers to no package, no rule and no path below a rule.
  MissingEntrypoint(Entrypoint)
  /// The entrypoint refers to a function.
  FunctionEntrypoint(Entrypoint)
  /// Two host builtins have this name.
  DuplicateHostBuiltin(@builtins.BuiltinName)
  /// The standard builtin of this name has another number of arguments.
  HostBuiltinArity(
    name~ : @builtins.BuiltinName,
    expected~ : Int32,
    actual~ : Int32,
  )
  /// The engine evaluates this builtin as a part of the language.
  ReservedHostBuiltin(@builtins.BuiltinName)
}

///|
pub impl Show for PrepareError with fn output(self, logger) {
  match self {
    InvalidSource(index~, cause~) =>
      logger.write_string("source \{index}: \{cause}")
    InvalidPolicy(cause) => Show::output(cause, logger)
    NoEntrypoint =>
      logger.write_string("a prepared policy needs one entrypoint or more")
    MissingEntrypoint(entrypoint) =>
      logger.write_string(
        "entrypoint `\{entrypoint}` refers to no rule or package",
      )
    FunctionEntrypoint(entrypoint) =>
      logger.write_string("entrypoint `\{entrypoint}` is a function")
    DuplicateHostBuiltin(name) =>
      logger.write_string("host builtin `\{name}` is declared two times")
    HostBuiltinArity(name~, expected~, actual~) =>
      logger.write_string(
        "host builtin `\{name}` has another number of arguments (\{actual}) than the standard builtin (\{expected})",
      )
    ReservedHostBuiltin(name) =>
      logger.write_string("a host builtin cannot replace `\{name}`")
  }
}

///|
/// Raised when a prepared policy cannot evaluate an entrypoint.
#derive(Eq, Debug)
pub(all) suberror EvaluateError {
  /// The ID comes from another policy that has more entrypoints.
  UnknownEntrypoint(EntrypointId)
  /// The evaluation ended with an error of the engine.
  EvaluationFailed(@vm.EvalError)
}

///|
pub impl Show for EvaluateError with fn output(self, logger) {
  match self {
    UnknownEntrypoint(id) =>
      logger.write_string("the policy has no entrypoint \{id.to_int()}")
    EvaluationFailed(cause) => Show::output(cause, logger)
  }
}
