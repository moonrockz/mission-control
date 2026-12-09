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
///
/// The text keeps the positions of its surrogate pairs and of its `LF`
/// characters. A change between a code point position, a UTF-16 position and a
/// line thus does not read the text again from its start.
pub struct DocumentText {
  priv text : String
  /// The UTF-16 position of the first code unit of each surrogate pair, in
  /// order.
  priv pairs : ReadOnlyArray[Int32]
  /// The UTF-16 position of each `LF`, in order.
  priv line_ends : ReadOnlyArray[Int32]
}

///|
/// Two texts are equal when their characters are equal. The positions that a
/// text keeps are a function of its characters.
pub impl Eq for DocumentText with fn equal(self, other) {
  self.text == other.text
}

///|
pub impl @debug.Debug for DocumentText with fn to_repr(self) {
  @debug.Repr::record({ "text": @debug.Repr(self.text) })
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
  DocumentText::with_positions(buf.to_string())
}

///|
/// Takes a text that is already the text of a document, with no change.
///
/// Use it for a text that `document_text` made and that came through a channel
/// as a `String`, such as the reply of a server. `document_text` on that text
/// can change it a second time: the file text `CR CR LF` becomes `CR LF`, and
/// then `LF`.
pub fn DocumentText::of_document_text(text : String) -> DocumentText {
  DocumentText::with_positions(text)
}

///|
/// The text `text` with the positions of its surrogate pairs and of its `LF`
/// characters. It reads the text one time.
fn DocumentText::with_positions(text : String) -> DocumentText {
  let length = text.length()
  let pairs : Array[Int32] = []
  let line_ends : Array[Int32] = []
  for index = 0; index < length; {
    let width = code_point_width(text, index)
    if width == 2 {
      pairs.push(index)
    } else if text.code_unit_at(index) == '\n' {
      line_ends.push(index)
    }
    continue index + width
  }
  {
    text,
    pairs: ReadOnlyArray::from_array(pairs),
    line_ends: ReadOnlyArray::from_array(line_ends),
  }
}

///|
/// The text as a `String`.
pub fn DocumentText::as_str(self : DocumentText) -> String {
  self.text
}

///|
/// The number of Unicode code points in the text.
pub fn DocumentText::length(self : DocumentText) -> Int32 {
  self.text.length() - self.pairs.length()
}

///|
/// The number of items of `sorted` for which `before` is true. `before` must be
/// true for the first items of `sorted` and false for all the items after
/// them.
///
/// Verification choice: the law "each position of a text agrees with a scan of
/// the text from its start" in `tests/resource-laws` checks this search and
/// each function that uses it against a scan. A `moon prove` contract was not
/// added: the invariant that matters is in the callers, which give sorted
/// positions and a predicate that changes one time, and the law checks them
/// together with the search on each target.
fn count_before(
  sorted : ReadOnlyArray[Int32],
  before : (Int32, Int32) -> Bool,
) -> Int32 {
  for low = 0, high = sorted.length(); low < high; {
    let middle = low + (high - low) / 2
    if before(middle, sorted[middle]) {
      continue middle + 1, high
    }
    continue low, middle
  } nobreak {
    low
  }
}

///|
/// The UTF-16 position of the code point `code_point`, which must be from 0
/// through the number of code points of the text.
fn DocumentText::utf16_of(self : DocumentText, code_point : Int32) -> Int32 {
  // The surrogate pair with the index `index` starts at the code point
  // `position - index`, because each pair before it has one more code unit
  // than code points.
  code_point +
  count_before(self.pairs, (index, position) => position - index < code_point)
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
  if code_point > self.length() {
    raise InvalidRange(start=code_point, end=code_point, rule=OutsideText)
  }
  self.utf16_of(code_point)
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
  if utf16 > self.text.length() {
    raise InvalidRange(start=utf16, end=utf16, rule=OutsideText)
  }
  let pairs_before = count_before(self.pairs, (_, position) => position < utf16)
  if pairs_before > 0 && self.pairs[pairs_before - 1] + 1 == utf16 {
    raise InvalidRange(start=utf16, end=utf16, rule=InsideSurrogatePair)
  }
  utf16 - pairs_before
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
  if range.end > self.length() {
    raise InvalidRange(start=range.start, end=range.end, rule=OutsideText)
  }
  (self.utf16_of(range.start), self.utf16_of(range.end))
}
