// The text of a document, its fingerprint, and the positions in it. Pure,
// zero-I/O, four-target.

///|
/// The byte order mark, as one UTF-16 code unit.
const BYTE_ORDER_MARK : UInt16 = 0xFEFF

///|
/// The text of a document: the text that a fingerprint and a range of text are
/// about.
///
/// `document_text` makes it from the decoded text of a file. A position in it
/// counts Unicode code points from 0. A surrogate pair is one code point, and a
/// surrogate that is not in a pair is also one.
#derive(Eq, Debug)
pub struct DocumentText {
  priv text : String
}

///|
pub extend DocumentText with Eq::{equal, not_equal}

///|
pub extend DocumentText with @debug.Debug::{to_repr}

///|
/// Gives the text of a document from the decoded text of its file: without a
/// byte order mark at the start, and with each `CRLF` changed to `LF`.
///
/// A checkout with a different line ending thus has the same text. A `CR` that
/// is not before an `LF` stays. The function removes one byte order mark and
/// changes each `CRLF` one time, so do not give it a text that is already the
/// text of a document. Use `DocumentText::of_document_text` for such a text.
///
/// # Example
/// ```mbt check
/// test {
///   let text = @text.document_text("\u{FEFF}# Proposal\r\n\r\nText.\r\n")
///   inspect(text.as_str() == "# Proposal\n\nText.\n", content="true")
/// }
/// ```
pub fn document_text(decoded : String) -> DocumentText {
  let length = decoded.length()
  let start = if length > 0 && decoded.code_unit_at(0) == BYTE_ORDER_MARK {
    1
  } else {
    0
  }
  let buf = StringBuilder(capacity=length)
  // Copy each part between two `CRLF` as one substring, so that a surrogate
  // pair or a lone surrogate stays as it is.
  for index = start, part = start; index < length; {
    if decoded.code_unit_at(index) == '\r' &&
      index + 1 < length &&
      decoded.code_unit_at(index + 1) == '\n' {
      buf.write_string(decoded.unsafe_substring(start=part, end=index))
      continue index + 1, index + 1
    }
    continue index + 1, part
  } nobreak {
    buf.write_string(decoded.unsafe_substring(start=part, end=length))
  }
  { text: buf.to_string(), }
}

///|
/// Takes a text that is already the text of a document, with no change.
///
/// Use it for a text that `document_text` made and that came through a channel
/// as a `String`, such as the reply of a server. `document_text` on that text
/// can change it a second time: the file text `CR CR LF` becomes `CR LF`, and
/// then `LF`.
pub fn DocumentText::of_document_text(text : String) -> DocumentText {
  { text, }
}

///|
/// The text as a `String`.
pub fn DocumentText::as_str(self : DocumentText) -> String {
  self.text
}

///|
/// The number of Unicode code points in the text.
pub fn DocumentText::length(self : DocumentText) -> Int32 {
  count_code_points(self.text)
}

///|
fn is_high_surrogate(unit : UInt16) -> Bool {
  unit >= 0xD800 && unit <= 0xDBFF
}

///|
fn is_low_surrogate(unit : UInt16) -> Bool {
  unit >= 0xDC00 && unit <= 0xDFFF
}

///|
/// The number of UTF-16 code units of the code point that starts at `index`:
/// 2 for a surrogate pair, 1 for each other code unit.
fn code_point_width(text : String, index : Int32) -> Int32 {
  if is_high_surrogate(text.code_unit_at(index)) &&
    index + 1 < text.length() &&
    is_low_surrogate(text.code_unit_at(index + 1)) {
    2
  } else {
    1
  }
}

///|
/// The number of Unicode code points in `text`.
fn count_code_points(text : String) -> Int32 {
  let length = text.length()
  for index = 0, count = 0; index < length; {
    continue index + code_point_width(text, index), count + 1
  } nobreak {
    count
  }
}

///|
/// The rule that a position or a range of text broke.
#derive(Eq, Debug)
pub(all) enum RangeRule {
  /// The start is less than 0.
  NegativeStart
  /// The end is before the start.
  EndBeforeStart
  /// A position is after the end of the text.
  OutsideText
  /// A UTF-16 position is between the two code units of a surrogate pair.
  InsideSurrogatePair
}

///|
pub extend RangeRule with Eq::{equal, not_equal}

///|
pub extend RangeRule with @debug.Debug::{to_repr}

///|
/// A position or a range of text broke a rule.
#derive(Eq, Debug)
pub suberror RangeError {
  InvalidRange(start~ : Int32, end~ : Int32, rule~ : RangeRule)
}

///|
pub extend RangeError with Eq::{equal, not_equal}

///|
pub extend RangeError with @debug.Debug::{to_repr}

///|
/// A range of text in Unicode code points, counted from 0. The character at
/// `start` is in the range, and the character at `end` is not, as in the
/// `TextPositionSelector` of the W3C Web Annotation model.
///
/// A range can be empty. It does not know its text, so `DocumentText::slice`
/// and `select` check that it is in a text.
#derive(Eq, Compare, Hash, Debug)
pub struct TextRange {
  priv start : Int32
  priv end : Int32
}

///|
pub extend TextRange with Eq::{equal, not_equal}

///|
pub extend TextRange with Compare::{compare}

///|
pub extend TextRange with Hash::{hash_combine}

///|
pub extend TextRange with @debug.Debug::{to_repr}

///|
/// Makes a range from `start` to `end`. `start` is 0 or more, and `end` is
/// `start` or more.
pub fn TextRange::TextRange(
  start~ : Int32,
  end~ : Int32,
) -> TextRange raise RangeError {
  if start < 0 {
    raise InvalidRange(start~, end~, rule=NegativeStart)
  }
  if end < start {
    raise InvalidRange(start~, end~, rule=EndBeforeStart)
  }
  { start, end, }
}

///|
/// The first code point of the range.
pub fn TextRange::start(self : TextRange) -> Int32 {
  self.start
}

///|
/// The code point after the last one of the range.
pub fn TextRange::end(self : TextRange) -> Int32 {
  self.end
}

///|
/// The number of code points in the range.
pub fn TextRange::length(self : TextRange) -> Int32 {
  self.end - self.start
}

///|
/// The UTF-16 position of the code point `code_point` of the text. The
/// position after the last code point is the length of the text in UTF-16
/// code units.
pub fn DocumentText::utf16_offset(
  self : DocumentText,
  code_point : Int32,
) -> Int32 raise RangeError {
  if code_point < 0 {
    raise InvalidRange(start=code_point, end=code_point, rule=NegativeStart)
  }
  let text = self.text
  let length = text.length()
  for index = 0, count = 0; index < length; {
    if count == code_point {
      return index
    }
    continue index + code_point_width(text, index), count + 1
  } nobreak {
    if count == code_point {
      length
    } else {
      raise InvalidRange(start=code_point, end=code_point, rule=OutsideText)
    }
  }
}

///|
/// The code point position of the UTF-16 position `utf16` of the text. A
/// MoonBit `String` and a selection in a browser count UTF-16 code units.
pub fn DocumentText::code_point_offset(
  self : DocumentText,
  utf16 : Int32,
) -> Int32 raise RangeError {
  if utf16 < 0 {
    raise InvalidRange(start=utf16, end=utf16, rule=NegativeStart)
  }
  let text = self.text
  let length = text.length()
  if utf16 > length {
    raise InvalidRange(start=utf16, end=utf16, rule=OutsideText)
  }
  for index = 0, count = 0; index < utf16; {
    let next = index + code_point_width(text, index)
    if next > utf16 {
      raise InvalidRange(start=utf16, end=utf16, rule=InsideSurrogatePair)
    }
    continue next, count + 1
  } nobreak {
    count
  }
}

///|
/// The text of `range`. Fails when the range is not in the text.
pub fn DocumentText::slice(
  self : DocumentText,
  range : TextRange,
) -> String raise RangeError {
  let (start, end) = self.utf16_bounds(range)
  self.text.unsafe_substring(start~, end~)
}

///|
/// The UTF-16 positions of the start and of the end of `range`.
fn DocumentText::utf16_bounds(
  self : DocumentText,
  range : TextRange,
) -> (Int32, Int32) raise RangeError {
  let text = self.text
  let length = text.length()
  let mut start = -1
  for index = 0, count = 0; index < length; {
    if count == range.start {
      start = index
    }
    if count == range.end {
      return (start, index)
    }
    continue index + code_point_width(text, index), count + 1
  } nobreak {
    if count == range.start {
      start = length
    }
    if count == range.end {
      (start, length)
    } else {
      raise InvalidRange(start=range.start, end=range.end, rule=OutsideText)
    }
  }
}
