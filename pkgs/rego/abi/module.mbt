///|
/// The place of an abort message. It is below the heap, so a message needs no
/// new memory when the memory is full.
let message_start : UInt32 = 8

///|
/// The largest number of bytes of an abort message.
let message_bytes : Int32 = 1000

///|
/// The smallest address that the heap of a module can start at. The bytes below
/// it are for abort messages.
pub let smallest_heap_base : Address = Address(1024)

///|
/// Writes the message into the bytes below the heap and calls `abort` of the
/// host. A module uses this function itself when it cannot start.
pub fn[M : LinearMemory, H : Host] report(
  memory : M,
  host : H,
  message : String,
) -> Unit raise {
  let text = @utf8.encode(ascii(message))
  let length = if text.length() < message_bytes {
    text.length()
  } else {
    message_bytes
  }
  let address = Address(message_start)
  write_bytes(memory, address, text[:length])
  host.abort(address)
}

///|
/// The format of the result text of `opa_eval`.
#derive(Eq, Debug)
pub(all) enum DumpFormat {
  Json
  Rego
}

///|
/// The format for the number of the ABI: 0 is JSON.
pub fn DumpFormat::of_int(format : Int32) -> DumpFormat {
  if format == 0 {
    Json
  } else {
    Rego
  }
}

///|
/// A policy with the functions of the OPA Wasm ABI 1.3.
///
/// Each function gets and gives the numbers of the ABI. When a function cannot
/// give a result, it writes the reason into the memory, calls `abort` of the
/// host, and raises `Aborted`.
struct PolicyModule[M, H] {
  arena : Arena[M]
  host : H
  policy : @policy.PreparedPolicy
  calls : HostCalls
}

///|
/// What the functions of the host builtins need during an evaluation.
priv struct HostCalls {
  ids : Map[String, HostBuiltinId]
  /// The error that ended a call of the host in this evaluation.
  mut failure : Error?
}

///|
/// Prepares the policy. The heap starts at `heap_base`, or at
/// `smallest_heap_base` when that address is higher.
pub fn[M : LinearMemory, H : Host] PolicyModule::PolicyModule(
  memory~ : M,
  host~ : H,
  heap_base~ : Address,
  definition~ : @policy.ModuleDefinition,
) -> PolicyModule[M, H] raise @policy.PrepareError {
  let base = if heap_base < smallest_heap_base {
    smallest_heap_base
  } else {
    heap_base
  }
  // The first call of `opa_heap_ptr_get` must give an address that a later
  // allocation starts at.
  let base = Address(align(base.offset.to_uint64()).to_uint())
  let arena = Arena(memory, base)
  let calls : HostCalls = { ids: {}, failure: None, }
  let policy = definition.prepare(signature => {
    let name = signature.name().to_string()
    args => call_host(arena, host, calls, name, args)
  })
  for id, signature in policy.host_builtins() {
    calls.ids[signature.name().to_string()] = { index: id, }
  }
  { arena, host, policy, calls, }
}

///|
/// Calls a host builtin. The engine makes a call undefined when its function
/// fails, so the error is also in `calls`, and `evaluate` raises it again.
fn[M : LinearMemory, H : Host] call_host(
  arena : Arena[M],
  host : H,
  calls : HostCalls,
  name : String,
  args : ReadOnlyArray[@value.Value],
) -> @value.Value? raise {
  if calls.failure is Some(failure) {
    raise failure
  }
  let failure = try ask_host(arena, host, calls.ids[name], args) catch {
    error => error
  } noraise {
    value => return value
  }
  calls.failure = Some(failure)
  raise failure
}

///|
/// Gives each argument an address, and looks for the result after the call,
/// because the host can call the module before it returns.
fn[M : LinearMemory, H : Host] ask_host(
  arena : Arena[M],
  host : H,
  id : HostBuiltinId,
  args : ReadOnlyArray[@value.Value],
) -> @value.Value? raise {
  let addresses : Array[Address] = []
  for arg in args {
    addresses.push(arena.put(arg))
  }
  let result = host.call_builtin(id~, addresses)
  if result.is_null() {
    None
  } else {
    Some(arena.get("opa_builtin\{addresses.length()}", result))
  }
}

///|
/// Runs one call of the host and reports its fault.
fn[M : LinearMemory, H : Host, T] PolicyModule::run(
  self : PolicyModule[M, H],
  action : () -> T raise,
) -> T raise {
  action() catch {
    Fault(fault) => {
      report(self.arena.memory, self.host, "\{fault}")
      raise Aborted(fault)
    }
    error => raise error
  }
}

///|
/// Evaluates for this function of the ABI.
fn[M, H] PolicyModule::evaluate(
  self : PolicyModule[M, H],
  function : String,
  entrypoint : Int32,
  input : @value.Value?,
  data : Address,
) -> @value.Value raise {
  guard self.policy.entrypoint_at(entrypoint) is Some(id) else {
    raise Fault(UnknownEntrypoint(id=entrypoint))
  }
  // The engine finds no rule in data that is not an object, as OPA does.
  let data = if !data.is_null() &&
    self.arena.get(function, data) is Object(data) {
    data
  } else {
    @value.RegoObject::empty()
  }
  // A host can evaluate during a call of a builtin.
  let outer = self.calls.failure
  self.calls.failure = None
  let result = try self.policy.evaluate(id, input?, data~) catch {
    error => Err(error)
  } noraise {
    value => Ok(value)
  }
  let failure = self.calls.failure
  self.calls.failure = outer
  match (failure, result) {
    (Some(failure), _) => raise failure
    (None, Err(error)) => raise Fault(EvaluationFailed(error))
    (None, Ok(None)) => @value.Value::set([])
    (None, Ok(Some(value))) =>
      @value.Value::set([@value.Value::string_object([("result", value)])])
  }
}

///|
fn name_table(names : Iter[String]) -> @value.Value {
  @value.Value::string_object(
    names.mapi((id, name) => (name, @value.Value::int(id))).collect(),
  )
}

///|
/// `entrypoints`: the address of an object from each entrypoint to its ID.
pub fn[M : LinearMemory, H : Host] PolicyModule::entrypoints(
  self : PolicyModule[M, H],
) -> Address raise {
  self.run(() => {
    self.arena.put(
      name_table(
        self.policy
        .entrypoints()
        .iter()
        .map(entrypoint => entrypoint.to_string()),
      ),
    )
  })
}

///|
/// `builtins`: the address of an object from each used host builtin to its ID.
pub fn[M : LinearMemory, H : Host] PolicyModule::builtins(
  self : PolicyModule[M, H],
) -> Address raise {
  self.run(() => {
    self.arena.put(
      name_table(
        self.policy
        .host_builtins()
        .iter()
        .map(signature => signature.name().to_string()),
      ),
    )
  })
}

///|
/// The fields of an evaluation context, with 4 bytes for each one. A context has
/// no entry in the table, because a host can reset the heap pointer between
/// `opa_eval_ctx_new` and `eval`.
priv enum ContextField {
  Input
  Data
  Result
  Entrypoint
}

///|
/// The address of the field. The complete context must be in the memory, so the
/// sum is also a number of 32 bits.
fn[M : LinearMemory] Arena::field(
  self : Arena[M],
  function : String,
  context : Address,
  field : ContextField,
) -> Address raise Fault {
  self.check_range(function, context, 16)
  let offset = match field {
    Input => 0U
    Data => 4
    Result => 8
    Entrypoint => 12
  }
  Address(context.offset + offset)
}

///|
/// `opa_eval_ctx_new`: the address of a context for the entrypoint 0 without an
/// input and without data.
pub fn[M : LinearMemory, H : Host] PolicyModule::eval_ctx_new(
  self : PolicyModule[M, H],
) -> Address raise {
  self.run(() => {
    let context = self.arena.allocate(16)
    for field in ([Input, Data, Result, Entrypoint] : Array[ContextField]) {
      let function = "opa_eval_ctx_new"
      self.arena.write_word(
        function,
        self.arena.field(function, context, field),
        0,
      )
    }
    context
  })
}

///|
/// `opa_eval_ctx_set_input`.
pub fn[M : LinearMemory, H : Host] PolicyModule::eval_ctx_set_input(
  self : PolicyModule[M, H],
  context : Address,
  input : Address,
) -> Unit raise {
  self.run(() => {
    self.arena.write_word(
      "opa_eval_ctx_set_input",
      self.arena.field("opa_eval_ctx_set_input", context, Input),
      input.offset,
    )
  })
}

///|
/// `opa_eval_ctx_set_data`.
pub fn[M : LinearMemory, H : Host] PolicyModule::eval_ctx_set_data(
  self : PolicyModule[M, H],
  context : Address,
  data : Address,
) -> Unit raise {
  self.run(() => {
    self.arena.write_word(
      "opa_eval_ctx_set_data",
      self.arena.field("opa_eval_ctx_set_data", context, Data),
      data.offset,
    )
  })
}

///|
/// `opa_eval_ctx_set_entrypoint`.
pub fn[M : LinearMemory, H : Host] PolicyModule::eval_ctx_set_entrypoint(
  self : PolicyModule[M, H],
  context : Address,
  entrypoint : Int32,
) -> Unit raise {
  self.run(() => {
    self.arena.write_word(
      "opa_eval_ctx_set_entrypoint",
      self.arena.field("opa_eval_ctx_set_entrypoint", context, Entrypoint),
      entrypoint.reinterpret_as_uint(),
    )
  })
}

///|
/// `opa_eval_ctx_get_result`: the address of the result set, or 0 before `eval`.
pub fn[M : LinearMemory, H : Host] PolicyModule::eval_ctx_get_result(
  self : PolicyModule[M, H],
  context : Address,
) -> Address raise {
  self.run(() => {
    Address(
      self.arena.read_word(
        "opa_eval_ctx_get_result",
        self.arena.field("opa_eval_ctx_get_result", context, Result),
      ),
    )
  })
}

///|
/// `eval`: evaluates a context and puts the address of the result set in it. The
/// result is always 0.
pub fn[M : LinearMemory, H : Host] PolicyModule::eval(
  self : PolicyModule[M, H],
  context : Address,
) -> Int32 raise {
  self.run(() => {
    // New values can use the bytes of a context that is above the heap pointer.
    // So read all fields first, and write the result after the last allocation.
    let read = field => {
      self.arena.read_word("eval", self.arena.field("eval", context, field))
    }
    let input = Address(read(Input))
    let data = Address(read(Data))
    let entrypoint = read(Entrypoint).reinterpret_as_int()
    let input = if input.is_null() {
      None
    } else {
      Some(self.arena.get("eval", input))
    }
    let result = self.arena.put(self.evaluate("eval", entrypoint, input, data))
    self.arena.write_word(
      "eval",
      self.arena.field("eval", context, Result),
      result.offset,
    )
    0
  })
}

///|
/// `opa_eval`: evaluates an entrypoint with the text of an input and gives the
/// address of the result text.
pub fn[M : LinearMemory, H : Host] PolicyModule::opa_eval(
  self : PolicyModule[M, H],
  reserved~ : Int32,
  entrypoint~ : Int32,
  data~ : Address,
  input~ : Address,
  input_length~ : UInt32,
  heap_pointer~ : Address,
  format~ : DumpFormat,
) -> Address raise {
  self.run(() => {
    if reserved != 0 {
      raise Fault(InvalidReservedArgument)
    }
    let value = parse_value(
      self.arena.read_text("opa_eval", input, input_length),
    )
    self.arena.reset(heap_pointer)
    // The host wrote the input over the cells of earlier values, and the new
    // heap pointer is after them.
    self.arena.table.remove_range(input, Address(input.offset + input_length))
    let result = self.evaluate("opa_eval", entrypoint, value, data)
    self.arena.put_text(
      match format {
        Json => json_text(result)
        Rego => result.format_rego()
      },
    )
  })
}

///|
/// `opa_malloc`: the address of new bytes.
pub fn[M : LinearMemory, H : Host] PolicyModule::malloc(
  self : PolicyModule[M, H],
  length : UInt32,
) -> Address raise {
  self.run(() => self.arena.allocate(length))
}

///|
/// `opa_value_free`: removes the value at the address. The bytes come back when
/// the host sets the heap pointer.
pub fn[M, H] PolicyModule::free(
  self : PolicyModule[M, H],
  address : Address,
) -> Unit {
  if self.arena.table.index_of(address) is Some(_) {
    self.arena.table.remove_range(address, Address(address.offset + 1))
  }
}

///|
/// `opa_json_parse`: the address of the value, or 0 when the text is not JSON.
pub fn[M : LinearMemory, H : Host] PolicyModule::json_parse(
  self : PolicyModule[M, H],
  address : Address,
  length : UInt32,
) -> Address raise {
  self.run(() => {
    let text = self.arena.read_text("opa_json_parse", address, length)
    let value = @value.Value::from_json_string(text) catch {
      _ => return Address::null()
    }
    self.arena.put(value)
  })
}

///|
/// `opa_value_parse`: the address of the value, or 0 when the text is not a
/// value. The text can have sets and object keys of each type.
pub fn[M : LinearMemory, H : Host] PolicyModule::value_parse(
  self : PolicyModule[M, H],
  address : Address,
  length : UInt32,
) -> Address raise {
  self.run(() => {
    match
      parse_value(self.arena.read_text("opa_value_parse", address, length)) {
      Some(value) => self.arena.put(value)
      None => Address::null()
    }
  })
}

///|
/// `opa_json_dump`: the address of the JSON text of a value, or 0 for 0.
pub fn[M : LinearMemory, H : Host] PolicyModule::json_dump(
  self : PolicyModule[M, H],
  address : Address,
) -> Address raise {
  self.dump("opa_json_dump", address, json_text)
}

///|
/// `opa_value_dump`: the address of the Rego text of a value, or 0 for 0.
pub fn[M : LinearMemory, H : Host] PolicyModule::value_dump(
  self : PolicyModule[M, H],
  address : Address,
) -> Address raise {
  self.dump("opa_value_dump", address, value => value.format_rego())
}

///|
fn[M : LinearMemory, H : Host] PolicyModule::dump(
  self : PolicyModule[M, H],
  function : String,
  address : Address,
  format : (@value.Value) -> String,
) -> Address raise {
  self.run(() => {
    if address.is_null() {
      address
    } else {
      self.arena.put_text(format(self.arena.get(function, address)))
    }
  })
}

///|
/// `opa_heap_ptr_get`: the address after the bytes in use.
pub fn[M, H] PolicyModule::heap_ptr_get(self : PolicyModule[M, H]) -> Address {
  self.arena.top
}

///|
/// `opa_heap_ptr_set`: removes each value at the address or after it, and uses
/// the address for the next bytes.
pub fn[M, H] PolicyModule::heap_ptr_set(
  self : PolicyModule[M, H],
  address : Address,
) -> Unit {
  self.arena.reset(address)
}

///|
/// `opa_value_add_path`: puts a value at a path of a document. The address of
/// the document then has the changed document.
pub fn[M : LinearMemory, H : Host] PolicyModule::value_add_path(
  self : PolicyModule[M, H],
  document : Address,
  path : Address,
  value : Address,
) -> DocumentStatus raise {
  let function = "opa_value_add_path"
  self.run(() => {
    self.change(function, document, path, (current, path) => {
      let value = self.arena.get(function, value)
      try add_at(current, path, value) catch {
        NotAnObject => None
      } noraise {
        changed => Some(changed)
      }
    })
  })
}

///|
/// `opa_value_remove_path`: removes the key at a path of a document, when there
/// is one.
pub fn[M : LinearMemory, H : Host] PolicyModule::value_remove_path(
  self : PolicyModule[M, H],
  document : Address,
  path : Address,
) -> DocumentStatus raise {
  self.run(() => {
    self.change("opa_value_remove_path", document, path, (current, path) => {
      Some(remove_at(current, path))
    })
  })
}

///|
/// Puts the result of `apply` at the address of the document.
fn[M, H] PolicyModule::change(
  self : PolicyModule[M, H],
  function : String,
  document : Address,
  path : Address,
  apply : (@value.Value, DocumentPath) -> @value.Value? raise Fault,
) -> DocumentStatus raise Fault {
  if path.is_null() {
    return WrongPath
  }
  guard DocumentPath::of(self.arena.get(function, path)) is Some(path) else {
    return WrongPath
  }
  if document.is_null() {
    return WrongType
  }
  let current = self.arena.get(function, document)
  guard apply(current, path) is Some(changed) else { return WrongType }
  self.arena.table.set(document, changed)
  Changed
}
