///|
fn opa_abort(message : UInt32) -> Unit = "env" "opa_abort"

///|
fn opa_builtin0(id : Int32, context : UInt32) -> UInt32 = "env" "opa_builtin0"

///|
fn opa_builtin1(id : Int32, context : UInt32, arg1 : UInt32) -> UInt32 = "env" "opa_builtin1"

///|
fn opa_builtin2(
  id : Int32,
  context : UInt32,
  arg1 : UInt32,
  arg2 : UInt32,
) -> UInt32 = "env" "opa_builtin2"

///|
fn opa_builtin3(
  id : Int32,
  context : UInt32,
  arg1 : UInt32,
  arg2 : UInt32,
  arg3 : UInt32,
) -> UInt32 = "env" "opa_builtin3"

///|
fn opa_builtin4(
  id : Int32,
  context : UInt32,
  arg1 : UInt32,
  arg2 : UInt32,
  arg3 : UInt32,
  arg4 : UInt32,
) -> UInt32 = "env" "opa_builtin4"

///|
extern "wasm" fn load_byte(offset : UInt32) -> Byte =
  #|(func (param i32) (result i32) (i32.load8_u (local.get 0)))

///|
extern "wasm" fn store_byte(offset : UInt32, byte : Byte) -> Unit =
  #|(func (param i32) (param i32) (i32.store8 (local.get 0) (local.get 1)))

///|
extern "wasm" fn memory_size() -> UInt32 =
  #|(func (result i32) (memory.size))

///|
extern "wasm" fn memory_grow(pages : UInt32) -> Int32 =
  #|(func (param i32) (result i32) (memory.grow (local.get 0)))

///|
/// The memory that the host gives to the module.
priv struct EnvMemory {}

///|
impl @abi.LinearMemory for EnvMemory with fn read(_, address, length) {
  let start = address.to_uint()
  Bytes::makei(length, index => load_byte(start + index.reinterpret_as_uint()))
}

///|
impl @abi.LinearMemory for EnvMemory with fn write(_, address, bytes) {
  let start = address.to_uint()
  for index, byte in bytes {
    store_byte(start + index.reinterpret_as_uint(), byte)
  }
}

///|
impl @abi.LinearMemory for EnvMemory with fn pages(_) {
  memory_size()
}

///|
impl @abi.LinearMemory for EnvMemory with fn grow(_, pages) {
  memory_grow(pages) >= 0
}

///|
/// The functions that the host gives to the module.
priv struct EnvHost {}

///|
impl @abi.Host for EnvHost with fn abort(_, message) {
  opa_abort(message.to_uint())
}

///|
impl @abi.Host for EnvHost with fn call_builtin(_, id~, args) {
  let id = id.to_int()
  let args = args.map(arg => arg.to_uint())
  // The context of OPA is always 0.
  @abi.Address(
    match args {
      [] => opa_builtin0(id, 0)
      [a] => opa_builtin1(id, 0, a)
      [a, b] => opa_builtin2(id, 0, a, b)
      [a, b, c] => opa_builtin3(id, 0, a, b, c)
      [a, b, c, d] => opa_builtin4(id, 0, a, b, c, d)
      // `HostArity` has no more than 4 arguments.
      _ => abort("a host builtin with more than 4 arguments")
    },
  )
}
