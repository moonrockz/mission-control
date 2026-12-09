// The format of team notes, which is the example of a structure provider.
//
// A note has blocks, and an empty line ends a block. The first line of a
// block is the title of a section, and the lines after it are one paragraph
// of that section. A block whose first line starts with a space or a tab has
// no title, and the parser reports its line.

///|
/// One line of a note.
priv struct Line {
  /// The number of the line. The first line has the number 1.
  number : Int32
  /// The place of the first code point of the line in the text.
  start : Int32
  /// The place after the last code point of the line, before its line end.
  end : Int32
  text : String
}

///|
/// The lines of a text. A line end is the character U+000A, and a text that
/// ends with a line end has no line after it.
fn lines_of(text : String) -> Array[Line] {
  let lines : Array[Line] = []
  let buf = StringBuilder()
  let mut position = 0
  let mut start = 0
  for char in text {
    if char == '\n' {
      lines.push({
        number: lines.length() + 1,
        start,
        end: position,
        text: buf.to_string(),
      })
      buf.reset()
      start = position + 1
    } else {
      buf.write_char(char)
    }
    position += 1
  }
  if position > start {
    lines.push({
      number: lines.length() + 1,
      start,
      end: position,
      text: buf.to_string(),
    })
  }
  lines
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
/// What the parser gives for a note.
priv enum Parsed {
  /// One section for each block.
  Sections(Array[Json])
  /// The number of the first line of a block without a title.
  NoHeading(Int32)
}

///|
/// Reads the blocks of a note.
fn parse(lines : Array[Line]) -> Parsed {
  let sections : Array[Json] = []
  let mut index = 0
  while index < lines.length() {
    let first = lines[index]
    if first.text.is_empty() {
      index += 1
      continue
    }
    if first.text.has_prefix(" ") || first.text.has_prefix("\t") {
      return NoHeading(first.number)
    }
    // The block has each line up to the next empty line.
    let mut last = index
    while last + 1 < lines.length() && !lines[last + 1].text.is_empty() {
      last += 1
    }
    let end = lines[last].end
    let paragraphs : Array[Json] = if last > index {
      [{ "kind": "Paragraph", "selector": span(lines[index + 1].start, end) }]
    } else {
      []
    }
    sections.push({
      "kind": { "Section": { "level": 1 } },
      "selector": span(first.start, end),
      "title": Json::string(first.text),
      "parts": Json::array(paragraphs),
    })
    index = last + 1
  }
  Sections(sections)
}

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
/// The outline of a file of team notes. A block without a title is an error
/// that the guest reports, with the number of the line.
#export_name("outline_v1")
pub fn outline_v1() -> Int32 {
  guard request_text() is Some(text) else {
    @guest.report_error("the request has no text")
    return 1
  }
  match parse(lines_of(text)) {
    NoHeading(number) => {
      @guest.report_error("line \{number}: no heading")
      1
    }
    Sections(sections) => {
      let reply : Json = { "parts": Json::array(sections) }
      @guest.reply_text(reply.stringify())
      0
    }
  }
}
