///|
/// The sections that the bundler reads or changes, with their numbers of the
/// Wasm specification.
#derive(Eq)
priv enum SectionId {
  Import
  Global
  Export
  DataCount
  Data
  Other(Byte)
}

///|
fn SectionId::of_byte(byte : Byte) -> SectionId {
  match byte {
    2 => Import
    6 => Global
    7 => Export
    11 => Data
    12 => DataCount
    _ => Other(byte)
  }
}

///|
fn SectionId::to_byte(self : SectionId) -> Byte {
  match self {
    Import => 2
    Global => 6
    Export => 7
    Data => 11
    DataCount => 12
    Other(byte) => byte
  }
}

///|
priv struct Section {
  id : SectionId
  content : BytesView
}

///|
/// What an import or an export is.
#derive(Eq)
priv enum ExternKind {
  Func
  Table
  Memory
  Global
  Tag
}

///|
fn ExternKind::of_byte(byte : Byte) -> ExternKind raise EngineModuleError {
  match byte {
    0 => Func
    1 => Table
    2 => Memory
    3 => Global
    4 => Tag
    _ => raise UnsupportedModule(reason="an unknown kind of import or export")
  }
}

///|
fn ExternKind::to_byte(self : ExternKind) -> Byte {
  match self {
    Func => 0
    Table => 1
    Memory => 2
    Global => 3
    Tag => 4
  }
}

///|
/// Reads a part of a module from its start to its end.
priv struct WasmReader {
  bytes : BytesView
  mut next : Int32
}

///|
fn WasmReader::take(
  self : WasmReader,
  length : Int32,
) -> BytesView raise EngineModuleError {
  // A length that is too large for an `Int32` is negative.
  guard length >= 0 && length <= self.bytes.length() - self.next else {
    raise IncompleteModule
  }
  let start = self.next
  self.next += length
  self.bytes[start:self.next]
}

///|
fn WasmReader::byte(self : WasmReader) -> Byte raise EngineModuleError {
  self.take(1)[0]
}

///|
/// An unsigned number in the LEB128 form, which has 1 to 5 bytes here.
fn WasmReader::number(self : WasmReader) -> UInt32 raise EngineModuleError {
  let mut number = 0U
  for shift = 0; shift < 35; shift = shift + 7 {
    let byte = self.byte().to_uint()
    number = number | ((byte & 0x7F) << shift)
    if byte < 0x80 {
      return number
    }
  }
  raise UnsupportedModule(reason="a number with more than 5 bytes")
}

///|
/// The bytes after a number that gives their length.
fn WasmReader::sized(self : WasmReader) -> BytesView raise EngineModuleError {
  self.take(self.number().reinterpret_as_int())
}

///|
fn WasmReader::rest(self : WasmReader) -> BytesView {
  self.bytes[self.next:]
}

///|
fn write_sized(buffer : @buffer.Buffer, bytes : BytesView) -> Unit {
  buffer.write_leb128(bytes.length().reinterpret_as_uint())
  buffer.write_bytesview(bytes)
}

///|
let wasm_header : Bytes = b"\x00asm\x01\x00\x00\x00"

///|
fn read_sections(bytes : BytesView) -> Array[Section] raise EngineModuleError {
  guard bytes is [.. b"\x00asm\x01\x00\x00\x00", .. rest] else {
    raise NotWasmModule
  }
  let reader : WasmReader = { bytes: rest, next: 0, }
  let sections : Array[Section] = []
  while reader.next < rest.length() {
    let id = SectionId::of_byte(reader.byte())
    sections.push({ id, content: reader.sized(), })
  }
  sections
}

///|
fn write_sections(sections : ArrayView[Section]) -> Bytes {
  let length = sections.fold(init=wasm_header.length(), (sum, section) => {
    sum + section.content.length() + 6
  })
  let buffer = @buffer.Buffer(capacity=length)
  buffer.write_bytesview(wasm_header)
  for section in sections {
    buffer.write_byte(section.id.to_byte())
    write_sized(buffer, section.content)
  }
  buffer.to_bytes()
}

///|
/// The content of a section that is a list, as the number of its items and the
/// bytes of the items.
fn split_list(
  content : BytesView,
) -> (UInt32, BytesView) raise EngineModuleError {
  let reader : WasmReader = { bytes: content, next: 0, }
  let count = reader.number()
  (count, reader.rest())
}

///|
/// The content of a section with more items at its end.
fn join_list(
  count : UInt32,
  items : BytesView,
  added : UInt32,
  added_items : BytesView,
) -> BytesView {
  let buffer = @buffer.Buffer(
    capacity=items.length() + added_items.length() + 5,
  )
  buffer.write_leb128(count + added)
  buffer.write_bytesview(items)
  buffer.write_bytesview(added_items)
  buffer.to_bytes()
}
