///|
/// A memory that can grow to a number of pages.
priv struct TestMemory {
  mut bytes : FixedArray[Byte]
  limit : Int32
}

///|
fn TestMemory::TestMemory(pages : Int32, limit : Int32) -> TestMemory {
  { bytes: FixedArray::make(pages * 65536, b'\xaa'), limit, }
}

///|
impl LinearMemory for TestMemory with fn read(self, address, length) {
  let start = address.to_uint().reinterpret_as_int()
  Bytes::makei(length, offset => self.bytes[start + offset])
}

///|
impl LinearMemory for TestMemory with fn write(self, address, bytes) {
  let start = address.to_uint().reinterpret_as_int()
  for offset, byte in bytes {
    self.bytes[start + offset] = byte
  }
}

///|
impl LinearMemory for TestMemory with fn pages(self) {
  (self.bytes.length() / 65536).reinterpret_as_uint()
}

///|
impl LinearMemory for TestMemory with fn grow(self, pages) {
  let old = self.bytes
  let length = old.length() + pages.reinterpret_as_int() * 65536
  let possible = length <= self.limit * 65536
  if possible {
    self.bytes = FixedArray::make(length, 0)
    old.blit_to(self.bytes, len=old.length())
  }
  possible
}

///|
fn arena(pages~ : Int32 = 1, limit~ : Int32 = 1) -> Arena[TestMemory] {
  Arena(TestMemory(pages, limit), Address(1024))
}

///|
/// The fault of an action.
fn fault_of(action : () -> Unit raise Fault) -> ModuleFault? {
  try action() catch {
    Fault(fault) => Some(fault)
  } noraise {
    _ => None
  }
}

///|
test "each allocation starts at a multiple of 8, also after another heap pointer" {
  let arena = arena()
  assert_eq(arena.allocate(1), Address(1024))
  assert_eq(arena.allocate(8), Address(1032))
  assert_eq(arena.allocate(0), Address(1040))
  arena.reset(Address(1043))
  assert_eq(arena.top, Address(1043))
  assert_eq(arena.allocate(3), Address(1048))
  assert_eq(arena.top, Address(1056))
}

///|
test "no allocation is below the base" {
  let arena = arena()
  arena.reset(Address::null())
  assert_eq(arena.allocate(4), Address(1024))
}

///|
test "a full memory grows up to its limit" {
  let arena = arena(limit=2)
  assert_eq(arena.allocate(65536 - 1024), Address(1024))
  assert_eq(LinearMemory::pages(arena.memory), 1)
  assert_eq(arena.allocate(65536), Address(65536))
  assert_eq(LinearMemory::pages(arena.memory), 2)
  assert_eq(fault_of(() => arena.allocate(1) |> ignore), Some(OutOfMemory))
  // A failed allocation takes no bytes.
  assert_eq(arena.top, Address(131072))
  assert_eq(
    fault_of(() => arena.allocate(0xFFFF_FFFF) |> ignore),
    Some(OutOfMemory),
  )
}

///|
test "a reset removes the values at the address and after it" {
  let arena = arena()
  let cells = [1, 2, 3].map(number => arena.put(@value.Value::int(number)))
  arena.reset(cells[1])
  assert_eq(cells.map(cell => arena.table.get(cell)), [
    Some(@value.Value::int(1)),
    None,
    None,
  ])
  assert_eq(
    fault_of(() => arena.get("opa_json_dump", cells[1]) |> ignore),
    Some(UnknownValue(function="opa_json_dump", address=cells[1])),
  )
}

///|
test "a text has a zero byte after it" {
  let arena = arena()
  let address = arena.put_text("é😀")
  assert_eq(arena.read_text("test", address, 6), "é😀")
  assert_eq(arena.read_text("test", address, 7), "é😀\u{0}")
  assert_eq(arena.read_text("test", address, 0), "")
}

///|
test "a text must be UTF-8 and in the memory" {
  let arena = arena()
  let address = arena.allocate(8)
  arena.memory.bytes[1024] = 0xff
  assert_eq(
    fault_of(() => arena.read_text("f", address, 1) |> ignore),
    Some(InvalidUtf8),
  )
  let last = Address(65535)
  arena.memory.bytes[65535] = b'a'
  assert_eq(arena.read_text("f", last, 1), "a")
  for length in [2U, 0xFFFF_FFFF] {
    assert_eq(
      fault_of(() => arena.read_text("f", last, length) |> ignore),
      Some(OutsideMemory(function="f", address=last, length~)),
    )
  }
}

///|
test "a word has its lowest byte first" {
  let arena = arena()
  let address = arena.allocate(4)
  arena.write_word("f", address, 0x80FF_0102)
  assert_eq(LinearMemory::read(arena.memory, address, 4), b"\x02\x01\xff\x80")
  assert_eq(arena.read_word("f", address), 0x80FF_0102)
  assert_eq(
    fault_of(() => arena.read_word("f", Address(65533)) |> ignore),
    Some(OutsideMemory(function="f", address=Address(65533), length=4)),
  )
}

///|
test "an abort message has only ASCII characters" {
  assert_eq(ascii("eval `é😀`\n"), "eval `\\u{e9}\\u{1f600}`\\u{a}")
}
