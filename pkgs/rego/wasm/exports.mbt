///|
/// The module that the start function makes. The host cannot call an export
/// before the start function ends.
let loaded : Ref[@abi.PolicyModule[EnvMemory, EnvHost]?] = Ref(None)

///|
/// Reads the payload that the bundler put into the memory, and prepares the
/// policy.
fn start() -> @abi.PolicyModule[EnvMemory, EnvHost] raise {
  let memory = EnvMemory::{ }
  let payload = @abi.Address(@bundle.payload_address)
  let header = @abi.LinearMemory::read(
    memory, payload, @bundle.payload_header_length,
  )
  let length = @bundle.payload_length(header)
  let definition = @bundle.decode_payload(
    @abi.LinearMemory::read(memory, payload, length),
  )
  @abi.PolicyModule(
    memory~,
    host=EnvHost::{ },
    heap_base=@abi.Address(
      @bundle.payload_address + length.reinterpret_as_uint(),
    ),
    definition~,
  )
}

///|
/// A host does not come back from `opa_abort`, and the trap is for one that does.
fn init {
  loaded.val = Some(start()) catch {
    error => {
      @abi.report(
        EnvMemory::{ },
        EnvHost::{ },
        "the policy module cannot start: \{error}",
      ) catch {
        _ => ()
      }
      abort("stopped")
    }
  }
}

///|
/// Runs one function of the module. The module called `opa_abort` before it
/// raised an error, and the trap is for a host that came back from it.
fn[T] run(action : (@abi.PolicyModule[EnvMemory, EnvHost]) -> T raise) -> T {
  guard loaded.val is Some(policy) else { abort("not loaded") }
  action(policy) catch {
    _ => abort("stopped")
  }
}

///|
/// The bundler looks for this name to know the engine module and the version of
/// the payload, and removes it from the policy module.
#export_name("rego_engine_payload_1")
pub fn payload_marker() -> Unit {

}

///|
#export_name("entrypoints")
pub fn entrypoints() -> UInt32 {
  run(policy => policy.entrypoints().to_uint())
}

///|
#export_name("builtins")
pub fn builtins() -> UInt32 {
  run(policy => policy.builtins().to_uint())
}

///|
#export_name("eval")
pub fn eval(context : UInt32) -> Int32 {
  run(policy => policy.eval(@abi.Address(context)))
}

///|
#export_name("opa_eval")
pub fn opa_eval(
  reserved : Int32,
  entrypoint : Int32,
  data : UInt32,
  input : UInt32,
  input_length : UInt32,
  heap_pointer : UInt32,
  format : Int32,
) -> UInt32 {
  run(policy => {
    policy
    .opa_eval(
      reserved~,
      entrypoint~,
      data=@abi.Address(data),
      input=@abi.Address(input),
      input_length~,
      heap_pointer=@abi.Address(heap_pointer),
      format=@abi.DumpFormat::of_int(format),
    )
    .to_uint()
  })
}

///|
#export_name("opa_eval_ctx_new")
pub fn opa_eval_ctx_new() -> UInt32 {
  run(policy => policy.eval_ctx_new().to_uint())
}

///|
#export_name("opa_eval_ctx_set_input")
pub fn opa_eval_ctx_set_input(context : UInt32, input : UInt32) -> Unit {
  run(policy => {
    policy.eval_ctx_set_input(@abi.Address(context), @abi.Address(input))
  })
}

///|
#export_name("opa_eval_ctx_set_data")
pub fn opa_eval_ctx_set_data(context : UInt32, data : UInt32) -> Unit {
  run(policy => {
    policy.eval_ctx_set_data(@abi.Address(context), @abi.Address(data))
  })
}

///|
#export_name("opa_eval_ctx_set_entrypoint")
pub fn opa_eval_ctx_set_entrypoint(
  context : UInt32,
  entrypoint : Int32,
) -> Unit {
  run(policy => {
    policy.eval_ctx_set_entrypoint(@abi.Address(context), entrypoint)
  })
}

///|
#export_name("opa_eval_ctx_get_result")
pub fn opa_eval_ctx_get_result(context : UInt32) -> UInt32 {
  run(policy => policy.eval_ctx_get_result(@abi.Address(context)).to_uint())
}

///|
#export_name("opa_malloc")
pub fn opa_malloc(length : UInt32) -> UInt32 {
  run(policy => policy.malloc(length).to_uint())
}

///|
/// The address is the one of bytes and not of a value. Bytes with the length 0
/// have the same address as the next value, so this function keeps all values. The
/// bytes come back when the host sets the heap pointer.
#export_name("opa_free")
pub fn opa_free(address : UInt32) -> Unit {
  ignore(address)
}

///|
#export_name("opa_value_free")
pub fn opa_value_free(address : UInt32) -> Unit {
  run(policy => policy.free(@abi.Address(address)))
}

///|
#export_name("opa_json_parse")
pub fn opa_json_parse(address : UInt32, length : UInt32) -> UInt32 {
  run(policy => policy.json_parse(@abi.Address(address), length).to_uint())
}

///|
#export_name("opa_value_parse")
pub fn opa_value_parse(address : UInt32, length : UInt32) -> UInt32 {
  run(policy => policy.value_parse(@abi.Address(address), length).to_uint())
}

///|
#export_name("opa_json_dump")
pub fn opa_json_dump(address : UInt32) -> UInt32 {
  run(policy => policy.json_dump(@abi.Address(address)).to_uint())
}

///|
#export_name("opa_value_dump")
pub fn opa_value_dump(address : UInt32) -> UInt32 {
  run(policy => policy.value_dump(@abi.Address(address)).to_uint())
}

///|
#export_name("opa_value_add_path")
pub fn opa_value_add_path(
  document : UInt32,
  path : UInt32,
  value : UInt32,
) -> Int32 {
  run(policy => {
    policy
    .value_add_path(
      @abi.Address(document),
      @abi.Address(path),
      @abi.Address(value),
    )
    .to_int()
  })
}

///|
#export_name("opa_value_remove_path")
pub fn opa_value_remove_path(document : UInt32, path : UInt32) -> Int32 {
  run(policy => {
    policy
    .value_remove_path(@abi.Address(document), @abi.Address(path))
    .to_int()
  })
}

///|
#export_name("opa_heap_ptr_get")
pub fn opa_heap_ptr_get() -> UInt32 {
  run(policy => policy.heap_ptr_get().to_uint())
}

///|
#export_name("opa_heap_ptr_set")
pub fn opa_heap_ptr_set(address : UInt32) -> Unit {
  run(policy => policy.heap_ptr_set(@abi.Address(address)))
}

///|
/// The module has no list of free blocks, so the three stash functions have
/// nothing to hide.
#export_name("opa_heap_blocks_stash")
pub fn opa_heap_blocks_stash() -> Unit {

}

///|
#export_name("opa_heap_blocks_restore")
pub fn opa_heap_blocks_restore() -> Unit {

}

///|
#export_name("opa_heap_stash_clear")
pub fn opa_heap_stash_clear() -> Unit {

}
