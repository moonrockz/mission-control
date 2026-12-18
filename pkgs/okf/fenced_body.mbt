///|
/// Markdown outside fenced code blocks. Each gap between two segments
/// corresponds to one fence info string, in source order.
pub struct FencedBody {
  prose : String
  segments : ReadOnlyArray[String]
  fences : ReadOnlyArray[String]
}

///|
/// Split the body at the fenced blocks of the parsed Markdown. Keep line
/// endings on both sides of a block. Normalize CRLF only in the result.
pub fn Document::fenced_body(self : Document) -> FencedBody {
  let body = self.body()
  let segments : Array[String] = []
  let fences : Array[String] = []
  let mut cursor = 0
  fn take_until(offset : Int32) {
    let part = body[cursor:offset].to_owned()
    segments.push(
      if part.contains("\r\n") {
        part.replace_all(old="\r\n", new="\n")
      } else {
        part
      },
    )
  }
  if self.markdown is Some(md) {
    @mdc.walk(md.root(), node => {
      guard node is Block(view) && view.fence_info() is Some(info) else {
        return Continue
      }
      guard md.source_range(view.location()) is Some(span) else {
        return SkipChildren
      }
      // parse_markdown adds one LF before the original body.
      let mut start = span.start_offset() - 1
      let end = span.end_offset() - 1
      guard cursor <= start && start <= end && end <= body.length() else {
        return SkipChildren
      }
      // The parser starts at the marker, after optional indentation.
      while start > cursor && body.code_unit_at(start - 1) == ' ' {
        start -= 1
      }
      take_until(start)
      fences.push(info)
      cursor = end
      // The span of a lone opener can end inside its info string.
      while cursor < body.length() &&
            body.code_unit_at(cursor) != '\n' &&
            body.code_unit_at(cursor) != '\r' {
        cursor += 1
      }
      SkipChildren
    })
  }
  take_until(body.length())
  {
    prose: if fences.is_empty() {
      segments[0]
    } else {
      segments.join("")
    },
    segments: ReadOnlyArray::from_array(segments),
    fences: ReadOnlyArray::from_array(fences),
  }
}
