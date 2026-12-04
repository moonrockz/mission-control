///|
/// Raised by `opa_abort` of the test host, as the SDKs do.
#derive(Eq, Debug)
pub(all) suberror HostAbort {
  HostAbort(String)
}

///|
pub impl Show for HostAbort with fn output(self, logger) {
  let HostAbort(message) = self
  logger.write_string("opa_abort: \{message}")
}

///|
/// One call of a host builtin, with the JSON text of each argument.
#derive(Eq, Debug)
pub(all) struct BuiltinCall {
  id : Int32
  args : Array[String]
}

///|
/// The functions of the host. It answers a call of a builtin with calls of the
/// module, as the SDKs do.
priv struct TestHost {
  memory : TestMemory
  /// The answer as JSON text, or `None` for an undefined result.
  answer : (BuiltinCall) -> String? raise
  calls : Array[BuiltinCall]
  mut policy : @abi.PolicyModule[TestMemory, TestHost]?
}

///|
impl @abi.Host for TestHost with fn abort(self, message) {
  raise HostAbort(self.memory.text(message))
}

///|
impl @abi.Host for TestHost with fn call_builtin(self, id~, args) {
  guard self.policy is Some(policy) else { fail("the module is not ready") }
  let args = args.map(arg => self.memory.text(policy.json_dump(arg)))
  let call = { id: id.to_int(), args, }
  self.calls.push(call)
  match (self.answer)(call) {
    None => @abi.Address::null()
    Some(text) => load(self.memory, policy, text)
  }
}

///|
/// Copies a JSON text into the module and parses it there.
fn load(
  memory : TestMemory,
  policy : @abi.PolicyModule[TestMemory, TestHost],
  text : String,
) -> @abi.Address raise {
  let bytes = @utf8.encode(text)
  let length = bytes.length().reinterpret_as_uint()
  let address = policy.malloc(length)
  @abi.LinearMemory::write(memory, address, bytes)
  policy.json_parse(address, length)
}

///|
/// A policy module with a host, for tests.
struct Session {
  memory : TestMemory
  host : TestHost
  policy : @abi.PolicyModule[TestMemory, TestHost]
}

///|
/// Starts a module. Without `answer`, each host builtin is undefined.
pub fn Session::Session(
  definition : @policy.ModuleDefinition,
  memory~ : TestMemory = TestMemory(),
  answer~ : (BuiltinCall) -> String? raise = _ => None,
) -> Session raise {
  let host : TestHost = { memory, answer, calls: [], policy: None, }
  let policy = @abi.PolicyModule(
    memory~,
    host~,
    heap_base=@abi.Address(2000),
    definition~,
  )
  host.policy = Some(policy)
  { memory, host, policy, }
}

///|
/// The memory that the host and the module share.
pub fn Session::memory(self : Session) -> TestMemory {
  self.memory
}

///|
/// The calls of host builtins, in their order.
pub fn Session::calls(self : Session) -> Array[BuiltinCall] {
  self.host.calls.copy()
}

///|
/// Copies a JSON text into the module and gives the address of its value, or 0.
pub fn Session::load_json(self : Session, text : String) -> @abi.Address raise {
  load(self.memory, self.policy, text)
}

///|
/// Copies bytes into the module and gives the address of their Rego value.
pub fn Session::load_value(self : Session, bytes : Bytes) -> @abi.Address raise {
  let length = bytes.length().reinterpret_as_uint()
  let address = self.policy.malloc(length)
  @abi.LinearMemory::write(self.memory, address, bytes)
  self.policy.value_parse(address, length)
}

///|
/// The JSON text of the value at the address.
pub fn Session::json(self : Session, address : @abi.Address) -> String raise {
  self.memory.text(self.policy.json_dump(address))
}

///|
/// The Rego text of the value at the address.
pub fn Session::rego(self : Session, address : @abi.Address) -> String raise {
  self.memory.text(self.policy.value_dump(address))
}

///|
/// The functions of the module, for a test that calls them one by one.
pub fn Session::json_dump(
  self : Session,
  address : @abi.Address,
) -> @abi.Address raise {
  self.policy.json_dump(address)
}

///|
/// `opa_value_dump`.
pub fn Session::value_dump(
  self : Session,
  address : @abi.Address,
) -> @abi.Address raise {
  self.policy.value_dump(address)
}

///|
/// `entrypoints`.
pub fn Session::entrypoints(self : Session) -> @abi.Address raise {
  self.policy.entrypoints()
}

///|
/// `builtins`.
pub fn Session::builtins(self : Session) -> @abi.Address raise {
  self.policy.builtins()
}

///|
/// `opa_malloc`.
pub fn Session::malloc(self : Session, length : UInt32) -> @abi.Address raise {
  self.policy.malloc(length)
}

///|
/// `opa_value_free`.
pub fn Session::free(self : Session, address : @abi.Address) -> Unit {
  self.policy.free(address)
}

///|
/// `opa_heap_ptr_get`.
pub fn Session::heap(self : Session) -> @abi.Address {
  self.policy.heap_ptr_get()
}

///|
/// `opa_heap_ptr_set`.
pub fn Session::reset(self : Session, heap : @abi.Address) -> Unit {
  self.policy.heap_ptr_set(heap)
}

///|
/// `opa_value_add_path`, with the number of the status.
pub fn Session::add_path(
  self : Session,
  document : @abi.Address,
  path : @abi.Address,
  value : @abi.Address,
) -> Int32 raise {
  self.policy.value_add_path(document, path, value).to_int()
}

///|
/// `opa_value_remove_path`, with the number of the status.
pub fn Session::remove_path(
  self : Session,
  document : @abi.Address,
  path : @abi.Address,
) -> Int32 raise {
  self.policy.value_remove_path(document, path).to_int()
}

///|
/// `opa_eval_ctx_new`.
pub fn Session::new_context(self : Session) -> @abi.Address raise {
  self.policy.eval_ctx_new()
}

///|
/// Sets the fields of a context that the test gives.
pub fn Session::set_context(
  self : Session,
  context : @abi.Address,
  input? : @abi.Address,
  data? : @abi.Address,
  entrypoint? : Int32,
) -> Unit raise {
  if input is Some(input) {
    self.policy.eval_ctx_set_input(context, input)
  }
  if data is Some(data) {
    self.policy.eval_ctx_set_data(context, data)
  }
  if entrypoint is Some(entrypoint) {
    self.policy.eval_ctx_set_entrypoint(context, entrypoint)
  }
}

///|
/// `opa_eval_ctx_get_result`.
pub fn Session::result(
  self : Session,
  context : @abi.Address,
) -> @abi.Address raise {
  self.policy.eval_ctx_get_result(context)
}

///|
/// `eval`.
pub fn Session::eval(self : Session, context : @abi.Address) -> Int32 raise {
  self.policy.eval(context)
}

///|
/// Loads the input at the heap pointer and evaluates it with a context.
pub fn Session::evaluate(
  self : Session,
  entrypoint : Int32,
  data : @abi.Address,
  heap : @abi.Address,
  input? : String,
) -> String raise {
  self.reset(heap)
  let input = match input {
    None => @abi.Address::null()
    Some(text) => self.load_json(text)
  }
  let context = self.new_context()
  self.set_context(context, input~, data~, entrypoint~)
  let status = self.eval(context)
  guard status == 0 else { fail("eval returned \{status}") }
  self.json(self.result(context))
}

///|
/// Writes the input at the heap pointer without `opa_malloc`, and evaluates it
/// with `opa_eval`, as the npm SDK does.
pub fn Session::opa_eval(
  self : Session,
  entrypoint : Int32,
  data : @abi.Address,
  heap : @abi.Address,
  input? : Bytes,
  reserved~ : Int32 = 0,
  format~ : Int32 = 0,
) -> String raise {
  let (address, length) = match input {
    None => (@abi.Address::null(), 0U)
    Some(bytes) => {
      @abi.LinearMemory::write(self.memory, heap, bytes)
      (heap, bytes.length().reinterpret_as_uint())
    }
  }
  let result = self.policy.opa_eval(
    reserved~,
    entrypoint~,
    data~,
    input=address,
    input_length=length,
    heap_pointer=@abi.Address(heap.to_uint() + length),
    format=@abi.DumpFormat::of_int(format),
  )
  self.memory.text(result)
}

///|
/// The message of `opa_abort` that the action causes, or `None`.
pub fn abort_message(action : () -> Unit raise) -> String? raise {
  try action() catch {
    HostAbort(message) => Some(message)
    error => raise error
  } noraise {
    _ => None
  }
}
