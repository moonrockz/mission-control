// The pure steps of the conversion of a notes log of v0.9.0 into the comment
// log (CONV-1 of the change `rename-notes-to-comments`).

///|
/// The lines of a notes log of v0.9.0 for the conversion: without a byte order
/// mark at the start, split at each line feed, each without one carriage
/// return at its end, and without the empty lines (only spaces and tabs). An
/// unterminated last line is a line like the others: no writer of v0.9.0 leaves
/// one, so it is the rest of a stopped write.
pub fn notes_log_lines(text : String) -> Array[String] {
  let text = match text.strip_prefix("\u{FEFF}") {
    Some(rest) => rest
    None => text[:]
  }
  let lines : Array[String] = []
  for part in text.split("\n") {
    let part = if part.has_suffix("\r") {
      part[:part.length() - 1]
    } else {
      part
    }
    if part.iter().all(ch => ch == ' ' || ch == '\t') {
      continue
    }
    lines.push(part.to_owned())
  }
  lines
}

///|
/// The lines of `lines`, in their order, that are not a complete line of the
/// comment log `log`. A complete line has a line feed after it, and it counts
/// without one carriage return at its end. An unterminated last line of the log
/// does not count, because the reader skips it.
pub fn lines_to_append(
  log : String,
  lines : ArrayView[String],
) -> Array[String] {
  let log = match log.strip_prefix("\u{FEFF}") {
    Some(rest) => rest
    None => log[:]
  }
  let parts = log.split("\n").collect()
  let complete : @hashset.HashSet[String] = @hashset.HashSet([])
  for index, part in parts {
    // The part after the last line feed is not a complete line.
    if index == parts.length() - 1 {
      break
    }
    let part = if part.has_suffix("\r") {
      part[:part.length() - 1]
    } else {
      part
    }
    complete.insert(part.to_owned())
  }
  lines.iter().filter(line => !complete.contains(line)).collect()
}
