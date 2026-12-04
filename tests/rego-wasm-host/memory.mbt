///|
let page_bytes : Int32 = 65536

///|
/// A linear memory for tests, with a largest number of pages.
struct TestMemory {
  mut bytes : FixedArray[Byte]
  largest_pages : Int32
}

///|
/// Makes a memory. The bytes are not 0 at the start, so a test finds code that
/// needs a 0 that it did not write.
pub fn TestMemory::TestMemory(
  pages~ : Int32 = 5,
  largest_pages~ : Int32 = 512,
) -> TestMemory {
  { bytes: FixedArray::make(pages * page_bytes, b'\xaa'), largest_pages, }
}

///|
/// The number of pages.
pub fn TestMemory::page_count(self : TestMemory) -> Int32 {
  self.bytes.length() / page_bytes
}

///|
fn index(address : @abi.Address) -> Int32 {
  address.to_uint().reinterpret_as_int()
}

///|
/// The text from the address to the next zero byte.
pub fn TestMemory::text(
  self : TestMemory,
  address : @abi.Address,
) -> String raise {
  let start = index(address)
  let mut end = start
  while self.bytes[end] != 0 {
    end += 1
  }
  @utf8.decode(Bytes::makei(end - start, offset => self.bytes[start + offset]))
}

///|
pub impl @abi.LinearMemory for TestMemory with fn read(self, address, length) {
  let start = index(address)
  Bytes::makei(length, offset => self.bytes[start + offset])
}

///|
pub impl @abi.LinearMemory for TestMemory with fn write(self, address, bytes) {
  let start = index(address)
  for offset, byte in bytes {
    self.bytes[start + offset] = byte
  }
}

///|
pub impl @abi.LinearMemory for TestMemory with fn pages(self) {
  self.page_count().reinterpret_as_uint()
}

///|
pub impl @abi.LinearMemory for TestMemory with fn grow(self, pages) {
  let count = self.page_count() + pages.reinterpret_as_int()
  let possible = count <= self.largest_pages
  if possible {
    let old = self.bytes
    self.bytes = FixedArray::make(count * page_bytes, 0)
    old.blit_to(self.bytes, len=old.length())
  }
  possible
}
