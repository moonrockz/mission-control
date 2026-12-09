// The encoding of a request and of a reply: one JSON document in UTF-8. Pure,
// zero-I/O, four-target.

///|
/// The most levels of nested JSON arrays and objects that a reply can have.
/// The limit is fixed, and a caller cannot raise it.
pub const MAX_REPLY_NESTING : Int32 = 128

///|
/// The default limit for the bytes of a reply.
pub const DEFAULT_REPLY_BYTES : Int32 = 4194304

///|
/// The default limit for the number of parts of an outline reply.
pub const DEFAULT_REPLY_PARTS : Int32 = 50000

///|
/// The default limit for the depth of the parts of an outline reply.
pub const DEFAULT_REPLY_DEPTH : Int32 = 32

///|
/// Writes `text` into `buf` as a JSON string, with its quotation marks.
///
/// The writer of each request of the contract uses this function for each
/// text. It writes U+FFFD in the place of each surrogate that is not in a
/// pair, so the request is valid UTF-8 and each position in the text of the
/// request is the same position in the text of the resource.
pub fn write_json_text(buf : StringBuilder, text : String) -> Unit {
  buf.write_char('"')
  let length = text.length()
  for index = 0; index < length; {
    let unit = text.code_unit_at(index).to_int()
    let width = match unit {
      0x22 => {
        buf.write_string("\\\"")
        1
      }
      0x5C => {
        buf.write_string("\\\\")
        1
      }
      0x08 => {
        buf.write_string("\\b")
        1
      }
      0x0C => {
        buf.write_string("\\f")
        1
      }
      0x0A => {
        buf.write_string("\\n")
        1
      }
      0x0D => {
        buf.write_string("\\r")
        1
      }
      0x09 => {
        buf.write_string("\\t")
        1
      }
      _ if unit < 0x20 => {
        buf.write_string("\\u00")
        buf.write_char(hex_digit(unit >> 4))
        buf.write_char(hex_digit(unit & 0xF))
        1
      }
      _ => write_code_point_at(buf, text, index)
    }
    continue index + width
  }
  buf.write_char('"')
}

///|
fn hex_digit(value : Int32) -> Char {
  "0123456789abcdef".code_unit_at(value).to_int().unsafe_to_char()
}

///|
/// The limit of a reply that a value broke.
#derive(Eq, Debug)
pub(all) enum ReplyLimitKind {
  Bytes
  Parts
  Depth
}

///|
pub extend ReplyLimitKind with Eq::{equal, not_equal}

///|
pub extend ReplyLimitKind with @debug.Debug::{to_repr}

///|
/// Raised when a number is not a limit of a reply: each limit is 1 or more.
#derive(Eq, Debug)
pub(all) suberror ReplyLimitError {
  InvalidReplyLimit(limit~ : ReplyLimitKind, value~ : Int32)
}

///|
pub extend ReplyLimitError with Eq::{equal, not_equal}

///|
pub extend ReplyLimitError with @debug.Debug::{to_repr}

///|
/// The most bytes that a reply can have. It is 1 or more.
#derive(Eq, Compare, Debug)
pub struct ByteLimit {
  priv value : Int32
}

///|
pub extend ByteLimit with Eq::{equal, not_equal}

///|
pub extend ByteLimit with Compare::{compare}

///|
pub extend ByteLimit with @debug.Debug::{to_repr}

///|
/// Makes a limit for the bytes of a reply, or raises when `value` is less
/// than 1.
pub fn ByteLimit::ByteLimit(value : Int32) -> ByteLimit raise ReplyLimitError {
  if value < 1 {
    raise InvalidReplyLimit(limit=Bytes, value~)
  }
  { value, }
}

///|
/// The default limit of a reply: 4194304 bytes.
pub fn ByteLimit::default() -> ByteLimit {
  { value: DEFAULT_REPLY_BYTES, }
}

///|
/// The number of bytes.
pub fn ByteLimit::value(self : ByteLimit) -> Int32 {
  self.value
}

///|
/// The limits for the reply of an outline: its bytes, the number of its parts
/// and the depth of its nested parts.
///
/// A reply is input that the product does not trust, so the reader counts
/// before it makes an outline.
#derive(Eq, Debug)
pub struct ReplyLimits {
  priv bytes : ByteLimit
  priv parts : Int32
  priv depth : Int32
}

///|
pub extend ReplyLimits with Eq::{equal, not_equal}

///|
pub extend ReplyLimits with @debug.Debug::{to_repr}

///|
/// Makes the limits of a reply. Each limit is 1 or more, and each limit that
/// the caller does not give has its default: 4194304 bytes, 50000 parts and a
/// depth of 32.
///
/// The nesting limit of 128 for the JSON of a reply is fixed, and an outline
/// at the depth `d` has `2 * d + 3` levels. Thus a reply with parts deeper
/// than 62 gets the nesting error, also when `depth` is more than 62.
pub fn ReplyLimits::ReplyLimits(
  bytes~ : Int32 = DEFAULT_REPLY_BYTES,
  parts~ : Int32 = DEFAULT_REPLY_PARTS,
  depth~ : Int32 = DEFAULT_REPLY_DEPTH,
) -> ReplyLimits raise ReplyLimitError {
  let bytes = ByteLimit(bytes)
  if parts < 1 {
    raise InvalidReplyLimit(limit=Parts, value=parts)
  }
  if depth < 1 {
    raise InvalidReplyLimit(limit=Depth, value=depth)
  }
  { bytes, parts, depth, }
}

///|
/// The default limits: 4194304 bytes, 50000 parts and a depth of 32.
pub fn ReplyLimits::default() -> ReplyLimits {
  {
    bytes: ByteLimit::default(),
    parts: DEFAULT_REPLY_PARTS,
    depth: DEFAULT_REPLY_DEPTH,
  }
}

///|
/// The limit for the bytes of the reply.
pub fn ReplyLimits::bytes(self : ReplyLimits) -> ByteLimit {
  self.bytes
}

///|
/// The limit for the number of parts.
pub fn ReplyLimits::parts(self : ReplyLimits) -> Int32 {
  self.parts
}

///|
/// The limit for the depth of the nested parts. A part at the top of the
/// outline has the depth 1.
pub fn ReplyLimits::depth(self : ReplyLimits) -> Int32 {
  self.depth
}

///|
/// The cause for which the bytes of a reply are not a JSON document that the
/// contract allows.
#derive(Eq, Debug)
pub(all) suberror ReplyError {
  /// The reply has more bytes than the limit. The reader did not parse it.
  TooManyBytes(bytes~ : Int32, limit~ : Int32)
  /// The bytes are not valid UTF-8.
  NotUtf8
  /// The text is not one JSON document. `detail` is the message of the
  /// parser, for a person.
  NotJson(detail~ : String)
  /// The arrays and objects of the document are nested more than `limit`
  /// deep.
  NestedTooDeep(limit~ : Int32)
}

///|
pub extend ReplyError with Eq::{equal, not_equal}

///|
pub extend ReplyError with @debug.Debug::{to_repr}

///|
/// Reads the bytes of a reply as one JSON document.
///
/// The reader of the reply of each export calls this function first. It checks
/// the number of bytes before it reads them, then the UTF-8 encoding, then the
/// nesting, then the JSON. It refuses a document whose arrays and objects are
/// nested more than 128 deep before it parses, so the parser and each later
/// step can read the value with a function that calls itself.
///
/// When an object has one key more than one time, the value has the last
/// value of that key.
pub fn read_reply_document(
  reply : BytesView,
  limit : ByteLimit,
) -> Json raise ReplyError {
  let bytes = reply.length()
  if bytes > limit.value {
    raise TooManyBytes(bytes~, limit=limit.value)
  }
  let text = @utf8.decode(reply) catch { _ => raise NotUtf8 }
  check_nesting(text)
  @json.parse(text) catch {
    error => raise NotJson(detail=error.to_string())
  }
}

///|
/// Refuses a JSON text whose arrays and objects are nested more than 128
/// deep.
///
/// It counts the brackets outside the strings of the text, with a counter and
/// no function that calls itself, before the parser reads the text. Thus the
/// limit does not depend on a limit of the parser, and a reply cannot make
/// the stack of the program too deep. For a text that is not JSON the count
/// has no meaning, and the parser then refuses that text.
fn check_nesting(text : String) -> Unit raise ReplyError {
  let length = text.length()
  for index = 0, depth = 0, in_string = false; index < length; {
    let unit = text.code_unit_at(index).to_int()
    if in_string {
      if unit == 0x5C {
        // A backslash: the next unit is not the end of the string.
        continue index + 2, depth, true
      }
      continue index + 1, depth, unit != 0x22
    }
    if unit == 0x22 {
      continue index + 1, depth, true
    }
    if unit == 0x5B || unit == 0x7B {
      if depth + 1 > MAX_REPLY_NESTING {
        raise NestedTooDeep(limit=MAX_REPLY_NESTING)
      }
      continue index + 1, depth + 1, false
    }
    if unit == 0x5D || unit == 0x7D {
      continue index + 1, if depth > 0 { depth - 1 } else { 0 }, false
    }
    continue index + 1, depth, false
  }
}
