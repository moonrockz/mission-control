///|
let page_bytes : Int64 = 65536

///|
/// The smallest number of pages. OPA modules have 2 pages too.
let smallest_pages : Int64 = 2

///|
/// The version of the OPA Wasm ABI that the module exports.
let abi_versions : ReadOnlyArray[(String, Int32)] = [
  ("opa_wasm_abi_version", 1),
  ("opa_wasm_abi_minor_version", 3),
]

///|
/// Makes a policy module: the bytes of one `policy.wasm` for a host that knows
/// the OPA Wasm ABI.
///
/// The bundler prepares the policy first, so an error in the policy is an error
/// here, and not at the start of the host. The same arguments give the same
/// bytes.
pub fn bundle(
  engine~ : EngineModule,
  definition~ : @policy.ModuleDefinition,
) -> Bytes raise @policy.PrepareError {
  definition.prepare(_ => _ => None) |> ignore
  let payload = encode_payload(definition)
  // `EngineModule` ran the next function one time, so it cannot fail here.
  add_payload(engine, payload) catch {
    error => abort("engine module: \{error}")
  }
}

///|
/// The pages that hold the payload and one more part for the heap.
fn pages_for(payload : Int32) -> UInt32 {
  let end = payload_address.to_int64() + payload.to_int64()
  let pages = end / page_bytes + 1
  (if pages < smallest_pages { smallest_pages } else { pages })
  .to_int()
  .reinterpret_as_uint()
}

///|
fn add_payload(
  engine : EngineModule,
  payload : Bytes,
) -> Bytes raise EngineModuleError {
  let sections : Array[Section] = []
  let globals = @buffer.Buffer()
  let exports = @buffer.Buffer()
  let mut first_global = 0U
  for section in engine.sections {
    if section.id == Global {
      first_global = split_list(section.content).0
    }
  }
  for index, version in abi_versions {
    let (name, number) = version
    // The type `i32`, no change, and the value `i32.const number`.
    globals.write_bytesview(b"\x7f\x00\x41")
    globals.write_leb128(number)
    globals.write_byte(0x0b)
    write_export(exports, {
      name,
      kind: Global,
      index: first_global + index.reinterpret_as_uint(),
    })
  }
  let added = abi_versions.length().reinterpret_as_uint()
  let segment = @buffer.Buffer(capacity=payload.length() + 16)
  // An active segment of the memory 0 at `i32.const payload_address`.
  segment.write_bytesview(b"\x00\x41")
  segment.write_leb128(payload_address.reinterpret_as_int())
  segment.write_byte(0x0b)
  write_sized(segment, payload)
  for section in engine.sections {
    let content = match section.id {
      Import => set_memory_pages(section.content, pages_for(payload.length()))
      Global => {
        let (count, items) = split_list(section.content)
        join_list(count, items, added, globals.to_bytes())
      }
      Export =>
        join_list(
          engine.export_count,
          engine.exports,
          added,
          exports.to_bytes(),
        )
      DataCount => {
        let (count, _) = split_list(section.content)
        join_list(count, b"", 1, b"")
      }
      Data => {
        let (count, items) = split_list(section.content)
        join_list(count, items, 1, segment.to_bytes())
      }
      Other(_) => section.content
    }
    sections.push({ id: section.id, content, })
  }
  write_sections(sections)
}
