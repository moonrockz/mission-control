// The exports of the guest. Each export is one case of the host tests. An
// export gives 0 after a reply, and 1 after an error that it reports.

///|
/// The number of calls of `count_v1` in this instance.
let calls : Ref[Int32] = Ref(0)

///|
/// The text of the request, when the request is the JSON object of an
/// outline request.
fn request_text() -> String? {
  let text = @utf8.decode(@guest.request()) catch { _ => return None }
  let json = @json.parse(text) catch { _ => return None }
  match json {
    Object(fields) =>
      match fields.get("text") {
        Some(String(value)) => Some(value)
        _ => None
      }
    _ => None
  }
}

///|
/// A range of the text, in code points.
fn span(start : Int32, end : Int32) -> Json {
  {
    "TextSpan": {
      "start": Json::number(start.to_double()),
      "end": Json::number(end.to_double()),
    },
  }
}

///|
/// The outline of a file of team notes. The first line is the title of a
/// section that has the whole text. Each later line that is not empty is a
/// paragraph of that section.
#export_name("outline_v1")
pub fn outline_v1() -> Int32 {
  guard request_text() is Some(text) else {
    @guest.report_error("the request has no text")
    return 1
  }
  let title = StringBuilder()
  let paragraphs : Array[Json] = []
  let mut position = 0
  let mut line = 0
  let mut line_start = 0
  let end_line = () => {
    if line > 0 && position > line_start {
      paragraphs.push({
        "kind": "Paragraph",
        "selector": span(line_start, position),
      })
    }
  }
  for char in text {
    if char == '\n' {
      end_line()
      line += 1
      line_start = position + 1
    } else if line == 0 {
      title.write_char(char)
    }
    position += 1
  }
  end_line()
  let parts : Array[Json] = if position == 0 {
    []
  } else {
    [
      {
        "kind": { "Section": { "level": 1 } },
        "selector": span(0, position),
        "title": Json::string(title.to_string()),
        "parts": Json::array(paragraphs),
      },
    ]
  }
  let reply : Json = { "parts": Json::array(parts) }
  @guest.reply_text(reply.stringify())
  0
}

///|
/// An error that the guest reports.
#export_name("fail_v1")
pub fn fail_v1() -> Int32 {
  @guest.report_error("line 3: no heading")
  1
}

///|
/// A trap.
#export_name("trap_v1")
pub fn trap_v1() -> Int32 {
  stop_with_trap()
  0
}

///|
/// A read of the fourth element of an empty array.
#export_name("index_v1")
pub fn index_v1() -> Int32 {
  let empty : Array[Int32] = []
  // The length of the request is 0 in the test, so the index is 3.
  let index = @guest.request().length() + 3
  @guest.reply_text("\{empty[index]}")
  0
}

///|
/// A loop without an end.
#export_name("spin_v1")
pub fn spin_v1() -> Int32 {
  loop_without_end()
  0
}

///|
/// Fills 64 mebibytes of memory again and again, with instructions that each
/// fill the whole range in one step.
#export_name("fill_v1")
pub fn fill_v1() -> Int32 {
  let pages = memory_grow(1024)
  if pages < 0 {
    @guest.report_error("no memory of 64 MiB")
    return 1
  }
  fill_without_end(pages * 65536, 1024 * 65536)
  0
}

///|
/// Takes memory without an end, one mebibyte in each step. When the host
/// gives no more memory, the guest stops, as an allocator does.
#export_name("grow_v1")
pub fn grow_v1() -> Int32 {
  for ;; {
    if memory_grow(16) < 0 {
      stop_with_trap()
    }
  }
}

///|
/// Counts the calls of this export in the memory of the instance, and gives
/// the count. The request `fail` is counted, and then it ends with an error
/// that the guest reports.
#export_name("count_v1")
pub fn count_v1() -> Int32 {
  calls.val += 1
  if @guest.request() == b"fail" {
    @guest.report_error("call \{calls.val} failed")
    return 1
  }
  @guest.reply_text("\{calls.val}")
  0
}

///|
/// Asks the host for an HTTP request.
#export_name("http_v1")
pub fn http_v1() -> Int32 {
  let body = @guest.http_get("https://example.com")
  @guest.reply_text("the host gave a response at \{body}")
  0
}

///|
/// Writes 10 mebibytes to standard output, and then gives a reply.
#export_name("print_v1")
pub fn print_v1() -> Int32 {
  // The letter `x` in each byte of the block.
  memory_fill(DATA_ADDRESS, 0x78, DATA_BYTES)
  store_i32(IOVEC_ADDRESS, DATA_ADDRESS)
  store_i32(IOVEC_ADDRESS + 4, DATA_BYTES)
  let mut written = 0
  for _ in 0..<320 {
    store_i32(RESULT_ADDRESS, 0)
    if fd_write(1, IOVEC_ADDRESS, 1, RESULT_ADDRESS) == 0 {
      written += load_i32(RESULT_ADDRESS)
    }
  }
  @guest.reply_text("\{written}")
  0
}

///|
/// Reads the clock of WASI: the error number and the time in nanoseconds.
#export_name("clock_v1")
pub fn clock_v1() -> Int32 {
  let buf = StringBuilder()
  // The realtime clock and the monotonic clock.
  for id in 0..<2 {
    store_i32(RESULT_ADDRESS, -1)
    store_i32(RESULT_ADDRESS + 4, -1)
    let error = clock_time_get(id, 1L, RESULT_ADDRESS)
    if id > 0 {
      buf.write_char(' ')
    }
    buf.write_string("\{error}:\{load_i64(RESULT_ADDRESS)}")
  }
  @guest.reply_text(buf.to_string())
  0
}

///|
/// Asks WASI for 16 random bytes: the error number and the bytes.
#export_name("random_v1")
pub fn random_v1() -> Int32 {
  memory_fill(DATA_ADDRESS, 0, 16)
  let error = random_get(DATA_ADDRESS, 16)
  let buf = StringBuilder()
  buf.write_string("\{error}:")
  for index in 0..<16 {
    buf.write_string(" \{load_u8(DATA_ADDRESS + index)}")
  }
  @guest.reply_text(buf.to_string())
  0
}

///|
/// Asks WASI for the environment variables and for the arguments: the error
/// number, the count and the size of each.
#export_name("environ_v1")
pub fn environ_v1() -> Int32 {
  store_i32(RESULT_ADDRESS, -1)
  store_i32(RESULT_ADDRESS + 4, -1)
  let variables = environ_sizes_get(RESULT_ADDRESS, RESULT_ADDRESS + 4)
  let variable_count = load_i32(RESULT_ADDRESS)
  let variable_size = load_i32(RESULT_ADDRESS + 4)
  store_i32(RESULT_ADDRESS, -1)
  store_i32(RESULT_ADDRESS + 4, -1)
  let arguments = args_sizes_get(RESULT_ADDRESS, RESULT_ADDRESS + 4)
  let argument_count = load_i32(RESULT_ADDRESS)
  let argument_size = load_i32(RESULT_ADDRESS + 4)
  @guest.reply_text(
    "\{variables}:\{variable_count}:\{variable_size} \{arguments}:\{argument_count}:\{argument_size}",
  )
  0
}

///|
/// Tries to open and to read two files of the machine: the number of opens
/// that did not fail, and the number of bytes that the guest got.
#export_name("open_v1")
pub fn open_v1() -> Int32 {
  let (unix_error, unix_bytes) = try_open("/etc/passwd")
  let (windows_error, windows_bytes) = try_open("C:\\Windows\\win.ini")
  let opened = (if unix_error == 0 { 1 } else { 0 }) +
    (if windows_error == 0 { 1 } else { 0 })
  @guest.reply_text("\{opened} \{unix_bytes + windows_bytes}")
  0
}

///|
/// Takes the number of mebibytes of memory that the request gives as a
/// decimal text, and says that it has them.
#export_name("reserve_v1")
pub fn reserve_v1() -> Int32 {
  let mut mebibytes = 0
  for byte in @guest.request() {
    mebibytes = mebibytes * 10 + (byte.to_int() - 0x30)
  }
  if memory_grow(mebibytes * 16) < 0 {
    @guest.report_error("no memory of \{mebibytes} MiB")
    return 1
  }
  @guest.reply_text("\{mebibytes} MiB")
  0
}

///|
/// A collection provider for the two small sources in the host scenario.
/// Confirm the caller in the second source before citing it.
#export_name("analyze_v1")
pub fn analyze_v1() -> Int32 {
  let request = @json.parse(@utf8.decode(@guest.request())) catch {
    _ => return 1
  }
  guard request
    is {
      "format": 1,
      "provider": "notes@1",
      "scope": String(scope),
      "files": [
        { "text": "pub fn a() { 1 }", .. },
        { "text": "fn b() { a() }", .. },
      ],
      ..
    } else {
    return 1
  }
  let reply : Json = {
    "format": 1,
    "provider": "notes@1",
    "scope": scope,
    "definitions": [
      {
        "file": 0,
        "name": "a",
        "start": 7,
        "body": 11,
        "end": 16,
        "visible": true,
        "complete": true,
        "uses": [{ "file": 1, "start": 9, "end": 10 }],
      },
    ],
  }
  @guest.reply_text(reply.stringify())
  0
}
