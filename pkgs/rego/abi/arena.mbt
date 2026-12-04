///|
let page_bytes : UInt64 = 65536

///|
/// The bytes that the host and the module take from the memory, one after the
/// other. Only a move of the top gives bytes back.
priv struct Arena[M] {
  memory : M
  base : Address
  mut top : Address
  table : ValueTable
}

///|
fn[M] Arena::Arena(memory : M, base : Address) -> Arena[M] {
  { memory, base, top: base, table: ValueTable(), }
}

///|
fn align(offset : UInt64) -> UInt64 {
  (offset + 7) & 0xFFFF_FFFF_FFFF_FFF8UL
}

///|
/// Takes bytes from a multiple of 8 and grows the memory when it must. The
/// address is never below the base, so it is never 0.
fn[M : LinearMemory] Arena::allocate(
  self : Arena[M],
  length : UInt32,
) -> Address raise Fault {
  let top = if self.top < self.base { self.base } else { self.top }
  let start = align(top.offset.to_uint64())
  let end = align(start + length.to_uint64())
  let pages = self.memory.pages().to_uint64()
  let needed = (end + page_bytes - 1) / page_bytes
  // The address after the last byte must be a number of 32 bits.
  if end > 0xFFFF_FFFFUL ||
    (needed > pages && !self.memory.grow((needed - pages).to_uint())) {
    raise Fault(OutOfMemory)
  }
  self.top = Address(end.to_uint())
  Address(start.to_uint())
}

///|
/// Removes each value at the address or after it, and uses the address for the
/// next bytes.
fn[M] Arena::reset(self : Arena[M], top : Address) -> Unit {
  self.table.remove_from(top)
  self.top = top
}

///|
/// Gives the value an address.
fn[M : LinearMemory] Arena::put(
  self : Arena[M],
  value : @value.Value,
) -> Address raise Fault {
  let address = self.allocate(8)
  self.table.set(address, value)
  address
}

///|
fn[M] Arena::get(
  self : Arena[M],
  function : String,
  address : Address,
) -> @value.Value raise Fault {
  guard self.table.get(address) is Some(value) else {
    raise Fault(UnknownValue(function~, address~))
  }
  value
}

///|
fn[M : LinearMemory] Arena::check_range(
  self : Arena[M],
  function : String,
  address : Address,
  length : UInt32,
) -> Unit raise Fault {
  if address.offset.to_uint64() + length.to_uint64() >
    self.memory.pages().to_uint64() * page_bytes {
    raise Fault(OutsideMemory(function~, address~, length~))
  }
}

///|
fn[M : LinearMemory] Arena::read_text(
  self : Arena[M],
  function : String,
  address : Address,
  length : UInt32,
) -> String raise Fault {
  self.check_range(function, address, length)
  if length > 0x7FFF_FFFF {
    raise Fault(TextTooLong(function~, length~))
  }
  let bytes = self.memory.read(address, length.reinterpret_as_int())
  @utf8.decode(bytes) catch {
    _ => raise Fault(InvalidUtf8)
  }
}

///|
/// Writes the text and a zero byte into new memory.
fn[M : LinearMemory] Arena::put_text(
  self : Arena[M],
  text : String,
) -> Address raise Fault {
  let bytes = @utf8.encode(text)
  let address = self.allocate(bytes.length().reinterpret_as_uint() + 1)
  write_bytes(self.memory, address, bytes)
  address
}

///|
/// Writes the bytes and a zero byte.
fn[M : LinearMemory] write_bytes(
  memory : M,
  address : Address,
  bytes : BytesView,
) -> Unit {
  memory.write(address, bytes)
  memory.write(
    Address(address.offset + bytes.length().reinterpret_as_uint()),
    b"\x00",
  )
}

///|
fn[M : LinearMemory] Arena::read_word(
  self : Arena[M],
  function : String,
  address : Address,
) -> UInt32 raise Fault {
  self.check_range(function, address, 4)
  guard self.memory.read(address, 4) is [u32le(word), ..] else {
    raise Fault(OutsideMemory(function~, address~, length=4))
  }
  word
}

///|
fn[M : LinearMemory] Arena::write_word(
  self : Arena[M],
  function : String,
  address : Address,
  word : UInt32,
) -> Unit raise Fault {
  self.check_range(function, address, 4)
  self.memory.write(
    address,
    Bytes::makei(4, index => (word >> (8 * index)).to_byte()),
  )
}
