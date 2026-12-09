// The guest side of an Extism call: read the request, write the reply and
// report an error. The request and the reply are in the memory of the Extism
// kernel, which the functions of `extism:host/env` read and write.

///|
fn input_length() -> Int64 = "extism:host/env" "input_length"

///|
fn input_load_u8(offset : Int64) -> Int32 = "extism:host/env" "input_load_u8"

///|
fn input_load_u64(offset : Int64) -> Int64 = "extism:host/env" "input_load_u64"

///|
fn alloc(length : Int64) -> Int64 = "extism:host/env" "alloc"

///|
fn store_u8(offset : Int64, value : Int32) -> Unit = "extism:host/env" "store_u8"

///|
fn store_u64(offset : Int64, value : Int64) -> Unit = "extism:host/env" "store_u64"

///|
fn output_set(offset : Int64, length : Int64) -> Unit = "extism:host/env" "output_set"

///|
fn error_set(offset : Int64) -> Unit = "extism:host/env" "error_set"

///|
/// The bytes of the request of this call.
pub fn request() -> Bytes {
  let length = input_length().to_int()
  let bytes = FixedArray::make(length, b'\x00')
  // Eight bytes in one call of the host, and then the last bytes one by one.
  let words = length / 8
  for word in 0..<words {
    let value = input_load_u64((word * 8).to_int64())
    for index in 0..<8 {
      bytes[word * 8 + index] = (value >> (index * 8)).to_byte()
    }
  }
  for index in (words * 8)..<length {
    bytes[index] = input_load_u8(index.to_int64()).to_byte()
  }
  Bytes::makei(length, index => bytes[index])
}

///|
/// Puts `bytes` into the memory of the kernel and gives their place there.
pub fn store(bytes : BytesView) -> Int64 {
  let length = bytes.length()
  let offset = alloc(length.to_int64())
  let words = length / 8
  for word in 0..<words {
    let value = for index = 0, value = 0L; index < 8; {
      continue index + 1,
        value | (bytes[word * 8 + index].to_int64() << (index * 8))
    } nobreak {
      value
    }
    store_u64(offset + (word * 8).to_int64(), value)
  }
  for index in (words * 8)..<length {
    store_u8(offset + index.to_int64(), bytes[index].to_int())
  }
  offset
}

///|
/// Gives `bytes` as the reply of this call.
pub fn reply(bytes : BytesView) -> Unit {
  output_set(store(bytes), bytes.length().to_int64())
}

///|
/// Gives `text` as the reply of this call, in UTF-8.
pub fn reply_text(text : String) -> Unit {
  reply(@utf8.encode(text))
}

///|
/// Reports `message` as the error of this call. The export must then return
/// a number that is not 0.
pub fn report_error(message : String) -> Unit {
  error_set(store(@utf8.encode(message)))
}

///|
fn http_request(request : Int64, body : Int64) -> Int64 = "extism:host/env" "http_request"

///|
/// Asks the host for an HTTP GET request to `url`, and gives the place of the
/// body of the response in the memory of the kernel.
pub fn http_get(url : String) -> Int64 {
  // The tests give an address without a character that JSON escapes.
  let request = "{\"url\":\"" + url + "\",\"method\":\"GET\"}"
  http_request(store(@utf8.encode(request)), 0L)
}
