// The bundler of the SDK tests. For each folder `<cases>/<name>`, it makes
// `<out>/<name>.wasm` from the Rego files and the file `case.json`.
//
// Usage: moon run tests/rego-wasm-program --target js -- <engine.wasm> <cases> <out>

///|
/// Raised when a case file does not have the form that `tests/rego-wasm-sdk/README.md` gives.
suberror CaseError {
  CaseError(String)
}

///|
impl Show for CaseError with fn output(self, logger) {
  let CaseError(message) = self
  logger.write_string(message)
}

///|
fn strings(value : @value.Value?) -> Array[String] raise CaseError {
  guard value is Some(Array(items)) else {
    raise CaseError("a list of strings is missing")
  }
  let texts : Array[String] = []
  for item in items {
    guard item is String(text) else {
      raise CaseError("\{item} is not a string")
    }
    texts.push(text)
  }
  texts
}

///|
fn number(value : @value.Value?) -> Int32 raise CaseError {
  guard value is Some(Number(number)) && number.to_int() is Some(number) else {
    raise CaseError("a number is missing")
  }
  number
}

///|
fn signatures(value : @value.Value?) -> Array[@policy.HostSignature] raise {
  let signatures : Array[@policy.HostSignature] = []
  match value {
    None => ()
    Some(Object(builtins)) =>
      for entry in builtins.entries() {
        guard entry is (String(name), Object(builtin)) else {
          raise CaseError("`builtins` is not an object of objects")
        }
        signatures.push(
          @policy.HostSignature(
            @builtins.BuiltinName(name),
            @policy.HostArity(number(builtin.get_string("arity"))),
          ),
        )
      }
    Some(_) => raise CaseError("`builtins` is not an object")
  }
  signatures
}

///|
fn definition_of(folder : String) -> @policy.ModuleDefinition raise {
  let files = @fs.read_dir(folder).filter(name => name.has_suffix(".rego"))
  files.sort()
  let sources = files.map(name => @fs.read_file_to_string("\{folder}/\{name}"))
  let text = @fs.read_file_to_string("\{folder}/case.json")
  guard @value.Value::from_json_string(text) is Object(settings) else {
    raise CaseError("case.json is not an object")
  }
  let entrypoints = strings(settings.get_string("entrypoints")).map(text => {
    @policy.Entrypoint(text)
  })
  let host_builtins = signatures(settings.get_string("builtins"))
  match settings.get_string("budget") {
    None => @policy.ModuleDefinition(sources~, entrypoints~, host_builtins~)
    budget =>
      @policy.ModuleDefinition(
        sources~,
        entrypoints~,
        host_builtins~,
        step_budget=@vm.StepBudget(number(budget)),
      )
  }
}

///|
fn run(engine : String, cases : String, out : String) -> Unit raise {
  let engine = @bundle.EngineModule(@fs.read_file_to_bytes(engine))
  for name in @fs.read_dir(cases) {
    let folder = "\{cases}/\{name}"
    if @fs.is_dir(folder) {
      let bytes = @bundle.bundle(engine~, definition=definition_of(folder)) catch {
        error => raise CaseError("\{folder}: \{error}")
      }
      @fs.write_bytes_to_file("\{out}/\{name}.wasm", bytes)
    }
  }
}

///|
fn main {
  match @env.args() {
    // On js, Node.js and the script are before the arguments.
    [_, engine, cases, out] | [_, _, engine, cases, out] =>
      run(engine, cases, out) catch {
        error => {
          println("❌ \{error}")
          @env.exit(1)
        }
      }
    _ => {
      println("Usage: rego-wasm-program <engine.wasm> <cases> <out>")
      @env.exit(2)
    }
  }
}
