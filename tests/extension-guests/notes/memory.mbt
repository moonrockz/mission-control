// The linear memory of the guest, and the functions of WASI that take an
// address in it. The memory below `heap-start-address` of `moon.pkg` is not a
// part of the heap of MoonBit, so the guest uses it for these addresses.

///|
/// The address of two numbers that a function of WASI writes.
const RESULT_ADDRESS : Int32 = 1024

///|
/// The address of the one `iovec` of a write: an address and a length.
const IOVEC_ADDRESS : Int32 = 1040

///|
/// The address of a text or of a block of bytes for a function of WASI.
const DATA_ADDRESS : Int32 = 2048

///|
/// The size of the block of bytes: 32 kibibytes.
const DATA_BYTES : Int32 = 32768

///|
extern "wasm" fn load_u8(address : Int32) -> Int32 =
  #|(func (param i32) (result i32) (i32.load8_u (local.get 0)))

///|
extern "wasm" fn load_i32(address : Int32) -> Int32 =
  #|(func (param i32) (result i32) (i32.load (local.get 0)))

///|
extern "wasm" fn load_i64(address : Int32) -> Int64 =
  #|(func (param i32) (result i64) (i64.load (local.get 0)))

///|
extern "wasm" fn store_u8(address : Int32, value : Int32) -> Unit =
  #|(func (param i32) (param i32) (i32.store8 (local.get 0) (local.get 1)))

///|
extern "wasm" fn store_i32(address : Int32, value : Int32) -> Unit =
  #|(func (param i32) (param i32) (i32.store (local.get 0) (local.get 1)))

///|
extern "wasm" fn memory_grow(pages : Int32) -> Int32 =
  #|(func (param i32) (result i32) (memory.grow (local.get 0)))

///|
extern "wasm" fn memory_fill(
  address : Int32,
  value : Int32,
  length : Int32,
) -> Unit =
  #|(func (param i32) (param i32) (param i32)
  #|  (memory.fill (local.get 0) (local.get 1) (local.get 2)))

///|
/// Fills `length` bytes at `address` again and again, with no end. Each fill
/// is one instruction of the engine.
extern "wasm" fn fill_without_end(address : Int32, length : Int32) -> Unit =
  #|(func (param i32) (param i32)
  #|  (loop $again
  #|    (memory.fill (local.get 0) (i32.const 0) (local.get 1))
  #|    (br $again)))

///|
/// A loop without an end.
extern "wasm" fn loop_without_end() -> Unit =
  #|(func (loop $again (br $again)))

///|
/// Stops the guest with a trap.
extern "wasm" fn stop_with_trap() -> Unit =
  #|(func (unreachable))

///|
fn clock_time_get(id : Int32, precision : Int64, result : Int32) -> Int32 = "wasi_snapshot_preview1" "clock_time_get"

///|
fn random_get(buffer : Int32, length : Int32) -> Int32 = "wasi_snapshot_preview1" "random_get"

///|
fn environ_sizes_get(count : Int32, size : Int32) -> Int32 = "wasi_snapshot_preview1" "environ_sizes_get"

///|
fn args_sizes_get(count : Int32, size : Int32) -> Int32 = "wasi_snapshot_preview1" "args_sizes_get"

///|
fn fd_write(
  fd : Int32,
  iovecs : Int32,
  iovec_count : Int32,
  written : Int32,
) -> Int32 = "wasi_snapshot_preview1" "fd_write"

///|
fn fd_read(
  fd : Int32,
  iovecs : Int32,
  iovec_count : Int32,
  read : Int32,
) -> Int32 = "wasi_snapshot_preview1" "fd_read"

///|
fn path_open(
  fd : Int32,
  dir_flags : Int32,
  path : Int32,
  path_length : Int32,
  open_flags : Int32,
  rights_base : Int64,
  rights_inheriting : Int64,
  fd_flags : Int32,
  opened_fd : Int32,
) -> Int32 = "wasi_snapshot_preview1" "path_open"

///|
/// Tries to open `path` for reading below each of the first folders that a
/// WASI program can have, and to read from the file. Gives the error number
/// of the last open and the number of bytes that the guest got.
fn try_open(path : String) -> (Int32, Int32) {
  let length = path.length()
  for index in 0..<length {
    store_u8(DATA_ADDRESS + index, path.code_unit_at(index).to_int())
  }
  let mut error = 0
  let mut bytes = 0
  // A WASI program gets its folders as the file descriptors from 3.
  for folder in 3..<6 {
    store_i32(RESULT_ADDRESS, -1)
    // The right to read a file is the bit 1 of the rights.
    error = path_open(
      folder,
      0,
      DATA_ADDRESS,
      length,
      0,
      2L,
      2L,
      0,
      RESULT_ADDRESS,
    )
    if error == 0 {
      let opened = load_i32(RESULT_ADDRESS)
      store_i32(IOVEC_ADDRESS, DATA_ADDRESS)
      store_i32(IOVEC_ADDRESS + 4, DATA_BYTES)
      store_i32(RESULT_ADDRESS, 0)
      if fd_read(opened, IOVEC_ADDRESS, 1, RESULT_ADDRESS) == 0 {
        bytes += load_i32(RESULT_ADDRESS)
      }
    }
  }
  (error, bytes)
}
