// Lines and columns of the text of a document, for a view that shows the text
// in lines, such as the Source view of the web UI.

///|
/// The lines of the text: the parts between the `LF` characters, without them.
/// A text that ends with `LF` has an empty last line, and the empty text has
/// one empty line.
pub fn DocumentText::lines(self : DocumentText) -> Array[String] {
  self.text.split("\n").map(line => line.to_owned()).to_array()
}

///|
/// The code point position of a line and a column of the text. `line` counts
/// the lines of `DocumentText::lines` from 0. `utf16_column` counts the UTF-16
/// code units from the start of the line, as a selection in a browser does.
pub fn DocumentText::position_of(
  self : DocumentText,
  line~ : Int32,
  utf16_column~ : Int32,
) -> Int32 raise RangeError {
  if line < 0 || utf16_column < 0 {
    raise InvalidRange(start=line, end=utf16_column, rule=NegativeStart)
  }
  let line_ends = self.line_ends
  if line > line_ends.length() {
    raise InvalidRange(start=line, end=utf16_column, rule=OutsideText)
  }
  // The line starts after the `LF` of the line before it.
  let line_start = if line == 0 { 0 } else { line_ends[line - 1] + 1 }
  let line_end = if line < line_ends.length() {
    line_ends[line]
  } else {
    self.text.length()
  }
  let at = line_start + utf16_column
  if at > line_end {
    raise InvalidRange(start=line, end=utf16_column, rule=OutsideText)
  }
  self.code_point_offset(at)
}

///|
/// A line and a UTF-16 column of the text, as `DocumentText::position_of` takes
/// them.
#derive(Eq, Debug)
pub(all) struct LineColumn {
  /// The line, from 0.
  line : Int32
  /// The UTF-16 code units from the start of the line.
  utf16_column : Int32
}

///|
pub extend LineColumn with Eq::{equal, not_equal}

///|
pub extend LineColumn with @debug.Debug::{to_repr}

///|
/// The line and the UTF-16 column of the code point position `code_point`.
/// It is the opposite of `DocumentText::position_of`.
pub fn DocumentText::line_column_of(
  self : DocumentText,
  code_point : Int32,
) -> LineColumn raise RangeError {
  let at = self.utf16_offset(code_point)
  let line_ends = self.line_ends
  // The line is the number of `LF` characters before the position.
  let line = count_before(line_ends, (_, position) => position < at)
  let line_start = if line == 0 { 0 } else { line_ends[line - 1] + 1 }
  { line, utf16_column: at - line_start, }
}
