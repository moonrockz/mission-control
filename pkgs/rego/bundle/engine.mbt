///|
/// Raised when bytes are not an engine module that this package can use.
#derive(Eq, Debug)
pub(all) suberror EngineModuleError {
  /// The bytes do not start as a Wasm module.
  NotWasmModule
  /// The bytes end before the module ends.
  IncompleteModule
  /// The module has a form that the build of the engine does not write.
  UnsupportedModule(reason~ : String)
  /// The Wasm module is not an engine module.
  NotEngineModule
  /// The engine module reads another version of the payload.
  OtherPayloadVersion(engine~ : String, bundler~ : UInt32)
  /// The engine module does not export a function of the ABI or the memory.
  MissingExport(name~ : String)
}

///|
pub impl Show for EngineModuleError with fn output(self, logger) {
  match self {
    NotWasmModule =>
      logger.write_string("the engine file is not a WebAssembly module")
    IncompleteModule => logger.write_string("the engine module is not complete")
    UnsupportedModule(reason~) =>
      logger.write_string("the engine module has \{reason}")
    NotEngineModule =>
      logger.write_string(
        "the WebAssembly module is not an engine module of moonrockz/rego",
      )
    OtherPayloadVersion(engine~, bundler~) =>
      logger.write_string(
        "the engine module reads payload version \{engine}, and this bundler writes version \{bundler}",
      )
    MissingExport(name~) =>
      logger.write_string("the engine module does not export `\{name}`")
  }
}

///|
/// The start of the name of the function that an engine module exports for the
/// bundler. The payload version follows it.
let marker_prefix : String = "rego_engine_payload_"

///|
let memory_name : String = "memory"

///|
/// The functions of the OPA Wasm ABI 1.3 that a module of OPA 1.23.0 exports.
let abi_functions : ReadOnlyArray[String] = [
  "builtins", "entrypoints", "eval", "opa_eval", "opa_eval_ctx_get_result", "opa_eval_ctx_new",
  "opa_eval_ctx_set_data", "opa_eval_ctx_set_entrypoint", "opa_eval_ctx_set_input",
  "opa_free", "opa_heap_blocks_restore", "opa_heap_blocks_stash", "opa_heap_ptr_get",
  "opa_heap_ptr_set", "opa_heap_stash_clear", "opa_json_dump", "opa_json_parse",
  "opa_malloc", "opa_value_add_path", "opa_value_dump", "opa_value_free", "opa_value_parse",
  "opa_value_remove_path",
]

///|
/// A checked engine module, which the bundler can add a policy to.
struct EngineModule {
  sections : ReadOnlyArray[Section]
  /// The exports that a policy module keeps, as the bytes of their list items.
  exports : BytesView
  export_count : UInt32
}

///|
priv struct Export {
  name : String
  kind : ExternKind
  index : UInt32
}

///|
/// Checks the bytes of an engine file of a release.
pub fn EngineModule::EngineModule(
  bytes : BytesView,
) -> EngineModule raise EngineModuleError {
  let sections = read_sections(bytes)
  let exports = match sections.iter().find_first(s => s.id == Export) {
    Some(section) => read_exports(section.content)
    None => []
  }
  let version = exports
    .iter()
    .filter_map(item => {
      item.name.strip_prefix(marker_prefix).map(version => version.to_owned())
    })
    .next()
  match version {
    None => raise NotEngineModule
    Some(version) =>
      if version != payload_version.to_string() {
        raise OtherPayloadVersion(engine=version, bundler=payload_version)
      }
  }
  let kept : Array[Export] = []
  let keep = (name : String, kind : ExternKind) => {
    match
      exports.iter().find_first(item => item.name == name && item.kind == kind) {
      Some(item) => kept.push(item)
      None => raise MissingExport(name~)
    }
  }
  keep(memory_name, Memory)
  for name in abi_functions {
    keep(name, Func)
  }
  // The bundler changes these sections, so they must be there.
  for
    required in (
      [(Import, "import"), (Global, "global"), (Data, "data")] :
      Array[(SectionId, String)]) {
    let (id, name) = required
    if !sections.iter().any(section => section.id == id) {
      raise UnsupportedModule(reason="no \{name} section")
    }
  }
  let buffer = @buffer.Buffer()
  for item in kept {
    write_export(buffer, item)
  }
  let engine : EngineModule = {
    sections: ReadOnlyArray::from_array(sections),
    exports: buffer.to_bytes(),
    export_count: kept.length().reinterpret_as_uint(),
  }
  // A test with no payload reads each part that `bundle` reads later.
  add_payload(engine, b"") |> ignore
  engine
}

///|
fn read_exports(content : BytesView) -> Array[Export] raise EngineModuleError {
  let reader : WasmReader = { bytes: content, next: 0, }
  let exports : Array[Export] = []
  for _ in 0U..<reader.number() {
    let name = @utf8.decode_lossy(reader.sized())
    let kind = ExternKind::of_byte(reader.byte())
    exports.push({ name, kind, index: reader.number(), })
  }
  exports
}

///|
fn write_export(buffer : @buffer.Buffer, item : Export) -> Unit {
  write_sized(buffer, @utf8.encode(item.name))
  buffer.write_byte(item.kind.to_byte())
  buffer.write_leb128(item.index)
}

///|
/// The import section with this smallest size of `env.memory` and without a
/// largest size.
fn set_memory_pages(
  content : BytesView,
  pages : UInt32,
) -> BytesView raise EngineModuleError {
  let reader : WasmReader = { bytes: content, next: 0, }
  let buffer = @buffer.Buffer(capacity=content.length() + 5)
  let count = reader.number()
  buffer.write_leb128(count)
  let mut found = false
  for _ in 0U..<count {
    let module_ = reader.sized()
    let name = reader.sized()
    let kind = ExternKind::of_byte(reader.byte())
    write_sized(buffer, module_)
    write_sized(buffer, name)
    buffer.write_byte(kind.to_byte())
    match kind {
      Func => buffer.write_leb128(reader.number())
      Memory if module_ == b"env" && name == b"memory" => {
        let limits = reader.byte()
        reader.number() |> ignore
        match limits {
          0 => ()
          1 => reader.number() |> ignore
          _ =>
            raise UnsupportedModule(
              reason="a shared memory or a memory of 64 bits",
            )
        }
        buffer.write_byte(0)
        buffer.write_leb128(pages)
        found = true
      }
      _ =>
        raise UnsupportedModule(
          reason="an import that is not a function or `env.memory`",
        )
    }
  }
  guard found else {
    raise UnsupportedModule(reason="no import of `env.memory`")
  }
  buffer.to_bytes()
}
