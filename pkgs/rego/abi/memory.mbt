///|
/// A place in the linear memory. Each number of 32 bits is an address, also one
/// after the end of the memory.
#derive(Eq, Compare, Hash, Debug)
struct Address {
  offset : UInt32
}

///|
/// The address with this number of bytes before it.
pub fn Address::Address(offset : UInt32) -> Address {
  { offset, }
}

///|
/// The address 0, which means "no value".
pub fn Address::null() -> Address {
  { offset: 0, }
}

///|
/// True for the address 0.
pub fn Address::is_null(self : Address) -> Bool {
  self.offset == 0
}

///|
/// The number of bytes before the address.
pub fn Address::to_uint(self : Address) -> UInt32 {
  self.offset
}

///|
pub impl Show for Address with fn output(self, logger) {
  logger.write_string(self.offset.to_string())
}

///|
/// The linear memory that the host and the module share.
///
/// The functions that read and write get only addresses inside the memory.
pub(open) trait LinearMemory {
  /// The bytes from the address, with this length.
  fn read(Self, Address, Int32) -> Bytes
  fn write(Self, Address, BytesView) -> Unit
  /// The size in pages of 65,536 bytes.
  fn pages(Self) -> UInt32
  /// Adds pages. The result is false when the memory cannot grow.
  fn grow(Self, UInt32) -> Bool
}

///|
/// The ID of a host builtin in the table that `builtins` gives to the host. Only
/// a policy module makes it.
#derive(Eq, Hash, Debug)
struct HostBuiltinId {
  index : Int32
}

///|
/// The number that the ABI uses for the builtin.
pub fn HostBuiltinId::to_int(self : HostBuiltinId) -> Int32 {
  self.index
}

///|
/// The functions that the host gives to the module.
pub(open) trait Host {
  /// Gives the address of an ASCII text with a zero byte at its end. A host
  /// raises an error here, or stops the module.
  fn abort(Self, Address) -> Unit raise
  /// Calls the host builtin with this ID. The result is 0 when it is undefined.
  fn call_builtin(Self, id~ : HostBuiltinId, args : ArrayView[Address]) -> Address raise
}
