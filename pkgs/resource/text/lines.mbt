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
  let text = self.text
  let length = text.length()
  // Find the UTF-16 start of the line.
  let line_start = for index = 0, current = 0; current < line; {
    match text[index:].find("\n") {
      Some(offset) => continue index + offset + 1, current + 1
      None => raise InvalidRange(start=line, end=utf16_column, rule=OutsideText)
    }
  } nobreak {
    index
  }
  let line_end = match text[line_start:].find("\n") {
    Some(offset) => line_start + offset
    None => length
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
  let text = self.text
  for index = 0, line = 0, line_start = 0; index < at; {
    if text.code_unit_at(index) == '\n' {
      continue index + 1, line + 1, index + 1
    }
    continue index + 1, line, line_start
  } nobreak {
    { line, utf16_column: at - line_start, }
  }
}
