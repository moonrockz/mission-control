///|
/// The parts of a small engine module that a test can change.
priv struct TestEngine {
  marker : String
  functions : Array[String]
  /// The limits of `env.memory`.
  limits : Bytes
  /// The module of the imported memory.
  memory_module : String
  /// Sections that the module does not have.
  without : Array[SectionId]
}

///|
fn test_engine(
  marker~ : String = "rego_engine_payload_1",
  functions~ : Array[String] = abi_functions.iter().collect(),
  limits~ : Bytes = b"\x00\x01",
  memory_module~ : String = "env",
  without~ : Array[SectionId] = [],
) -> TestEngine {
  { marker, functions, limits, memory_module, without, }
}

///|
fn list(items : Array[Bytes]) -> Bytes {
  let buffer = @buffer.Buffer()
  buffer.write_leb128(items.length().reinterpret_as_uint())
  for item in items {
    buffer.write_bytesview(item)
  }
  buffer.to_bytes()
}

///|
fn name_bytes(name : String) -> Bytes {
  let buffer = @buffer.Buffer()
  write_sized(buffer, @utf8.encode(name))
  buffer.to_bytes()
}

///|
/// A module with one function of the type `() -> ()`, which has each name. It is
/// a valid Wasm module.
fn TestEngine::bytes(self : TestEngine) -> Bytes {
  let exports : Array[Bytes] = [name_bytes("memory") + b"\x02\x00"]
  for name in [self.marker, ..self.functions, "print_char"] {
    exports.push(name_bytes(name) + b"\x00\x01")
  }
  let sections : Array[(SectionId, Bytes)] = [
    (Other(1), b"\x01\x60\x00\x00"),
    (
      Import,
      list([
        name_bytes("env") + name_bytes("opa_abort") + b"\x00\x00",
        name_bytes(self.memory_module) +
        name_bytes("memory") +
        b"\x02" +
        self.limits,
      ]),
    ),
    (Other(3), b"\x01\x00"),
    (Global, b"\x01\x7f\x00\x41\x07\x0b"),
    (Export, list(exports)),
    (DataCount, b"\x01"),
    (Other(10), b"\x01\x02\x00\x0b"),
    (Data, b"\x01\x01\x02ab"),
    (Other(0), name_bytes("producers")),
  ]
  write_sections(
    sections
    .iter()
    .filter(section => !self.without.contains(section.0))
    .map(section => { id: section.0, content: section.1, })
    .collect(),
  )
}

///|
/// The text of the error of the engine check, or the text `no error`.
fn engine_error(bytes : Bytes) -> String {
  try EngineModule(bytes) catch {
    error => "\{error}"
  } noraise {
    _ => "no error"
  }
}

///|
fn small_definition() -> @policy.ModuleDefinition raise {
  @policy.ModuleDefinition(sources=["package demo\nr := 1"], entrypoints=[
    @policy.Entrypoint("demo/r"),
  ])
}

///|
fn section(bytes : Bytes, id : SectionId) -> BytesView raise EngineModuleError {
  for section in read_sections(bytes) {
    if section.id == id {
      return section.content
    }
  }
  raise IncompleteModule
}

///|
test "the engine check names the problem of a module" {
  let functions = abi_functions.iter().collect()
  let cases = [
    (test_engine(), "no error"),
    (test_engine(limits=b"\x01\x01\x05"), "no error"),
    (test_engine(without=[DataCount]), "no error"),
    (
      test_engine(marker="start"),
      "the WebAssembly module is not an engine module of moonrockz/rego",
    ),
    (
      test_engine(without=[Export]),
      "the WebAssembly module is not an engine module of moonrockz/rego",
    ),
    (
      test_engine(marker="rego_engine_payload_2"),
      "the engine module reads payload version 2, and this bundler writes version 1",
    ),
    (
      test_engine(functions=functions.filter(name => name != "opa_eval")),
      "the engine module does not export `opa_eval`",
    ),
    (test_engine(without=[Data]), "the engine module has no data section"),
    (test_engine(without=[Import]), "the engine module has no import section"),
    (
      test_engine(memory_module="other"),
      "the engine module has an import that is not a function or `env.memory`",
    ),
    (
      test_engine(limits=b"\x03\x01\x05"),
      "the engine module has a shared memory or a memory of 64 bits",
    ),
  ]
  for item in cases {
    assert_eq(engine_error(item.0.bytes()), item.1)
  }
}

///|
test "bytes that are no complete module are errors" {
  assert_eq(engine_error(b""), "the engine file is not a WebAssembly module")
  assert_eq(
    engine_error(b"\x00asm\x0d\x00\x01\x00"),
    "the engine file is not a WebAssembly module",
  )
  let bytes = test_engine(without=[Other(0)]).bytes()
  let mut incomplete = 0
  for length in 8..<bytes.length() {
    let message = engine_error(bytes[:length].to_owned())
    // A cut between two sections leaves a module without the later sections.
    if message == "the engine module is not complete" {
      incomplete += 1
    } else {
      assert_true(
        message == "the engine module has no data section" ||
        message.contains("is not an engine module"),
        msg=message,
      )
    }
  }
  assert_true(incomplete > bytes.length() - 18)
}

///|
test "a policy module has the exports of the ABI, two globals and the payload" {
  let definition = small_definition()
  let engine = EngineModule(test_engine(limits=b"\x01\x01\x05").bytes())
  let bytes = bundle(engine~, definition~)
  let exports = read_exports(section(bytes, Export))
  assert_eq(
    exports.map(item => item.name),
    [
      "memory", ..abi_functions, "opa_wasm_abi_version", "opa_wasm_abi_minor_version",
    ],
  )
  assert_eq(
    exports
    .iter()
    .filter(item => item.kind == Global)
    .map(item => item.index)
    .collect(),
    [1, 2],
  )
  assert_eq(
    section(bytes, Global).to_owned(),
    b"\x03\x7f\x00\x41\x07\x0b\x7f\x00\x41\x01\x0b\x7f\x00\x41\x03\x0b",
  )
  assert_eq(section(bytes, DataCount).to_owned(), b"\x02")
  // The smallest memory has 2 pages, and there is no largest one.
  assert_true(
    section(bytes, Import)
    .to_owned()
    .iter()
    .collect()
    .has_suffix([0x06, b'm', b'e', b'm', b'o', b'r', b'y', 0x02, 0x00, 0x02]),
  )
  let payload = encode_payload(definition)
  let data = section(bytes, Data)
  assert_eq(data[data.length() - payload.length():].to_owned(), payload)
  assert_eq(decode_payload(payload), definition)
  assert_eq(bundle(engine~, definition~), bytes)
}

///|
test "a module for a large policy needs a memory for it" {
  // The payload and the byte after it must be in the memory.
  assert_eq(
    [0, 65536, 131072 - 1024 - 1, 131072 - 1024, 400_000].map(pages_for),
    [2, 2, 2, 3, 7],
  )
}

///|
test "a policy with an error gives no module" {
  let engine = EngineModule(test_engine().bytes())
  let definition = @policy.ModuleDefinition(sources=["package demo\nr := 1"], entrypoints=[
    @policy.Entrypoint("demo/missing"),
  ])
  let message = try bundle(engine~, definition~) catch {
    error => "\{error}"
  } noraise {
    _ => "no error"
  }
  assert_eq(message, "entrypoint `demo/missing` refers to no rule or package")
}

///|
test "each target makes the same bytes" {
  let bytes = bundle(
    engine=EngineModule(test_engine().bytes()),
    definition=small_definition(),
  )
  // The FNV-1a hash of the module.
  let hash = bytes
    .iter()
    .fold(init=0x811C_9DC5U, (hash, byte) => {
      (hash ^ byte.to_uint()) * 0x0100_0193
    })
  assert_eq((bytes.length(), hash), (713, 3052143216U))
}
