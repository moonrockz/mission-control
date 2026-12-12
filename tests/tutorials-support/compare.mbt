///|
/// The lines of a text for a comparison (MARK-3): each CRLF becomes LF, each line loses
/// the spaces and tabs at its end, and the empty lines at the end of the text go. The
/// result does not change when the function runs on its own lines again.
pub fn normalize(text : String) -> ReadOnlyArray[String] {
  let lines : Array[String] = text
    .replace_all(old="\r\n", new="\n")
    .split("\n")
    .map(line => line.trim_end(chars=" \t").to_owned())
    .collect()
  while lines.last() is Some("") {
    ignore(lines.pop())
  }
  ReadOnlyArray::from_array(lines[:])
}

///|
/// The lines of the actual output of a command on a platform. On Windows each `\` becomes
/// `/`, because the command prints the paths of Windows and a tutorial shows them with
/// `/`.
pub fn actual_lines(
  text : String,
  platform : @core.Platform,
) -> ReadOnlyArray[String] {
  match platform {
    Windows => normalize(text.replace_all(old="\\", new="/"))
    MacOs | Linux => normalize(text)
  }
}

///|
/// The marker of the text that a tutorial does not show.
let wildcard : String = "..."

///|
/// One expected line: `...` alone matches zero or more lines, and `...` in a longer line
/// matches zero or more characters.
fn expected_line(line : String) -> ExpectedLine {
  if line == wildcard {
    return AnyLines
  }
  let pieces = []
  for i, part in line.split(wildcard).collect() {
    if i > 0 {
      pieces.push(Piece::Any)
    }
    if !part.is_empty() {
      pieces.push(Literal(part.to_owned()))
    }
  }
  Text(ReadOnlyArray::from_array(pieces[:]))
}

///|
/// The expected lines of the text of an expected output block, after `normalize`.
pub fn expected_lines(text : String) -> ReadOnlyArray[ExpectedLine] {
  normalize(text).map(expected_line)
}

///|
/// True when the pieces of an expected line match the text. The search is a dynamic
/// program on the pairs (piece, position), so an `Any` can take any length.
fn line_matches(pieces : ReadOnlyArray[Piece], text : String) -> Bool {
  let chars = text.to_array()
  let n = pieces.length()
  let m = chars.length()
  // `rest[j]` is true when the pieces after the current one match the characters from `j`.
  let mut rest = Array::make(m + 1, false)
  rest[m] = true
  for i = n - 1; i >= 0; i = i - 1 {
    let here = Array::make(m + 1, false)
    match pieces[i] {
      Any =>
        for j = m; j >= 0; j = j - 1 {
          here[j] = rest[j] || (j < m && here[j + 1])
        }
      Literal(literal) => {
        let wanted = literal.to_array()
        for j in 0..<=m {
          if j + wanted.length() <= m && rest[j + wanted.length()] {
            let mut equal = true
            for k in 0..<wanted.length() {
              if chars[j + k] != wanted[k] {
                equal = false
                break
              }
            }
            here[j] = equal
          }
        }
      }
    }
    rest = here
  }
  rest[0]
}

///|
/// True when one assignment of lines to each line `...` and of text to each `...` in a line
/// makes the expected lines equal to the actual lines (MARK-3). The search is a dynamic
/// program on the pairs (expected line, actual line), so a first match that fails later
/// does not stop it.
pub fn output_matches(
  expected : ReadOnlyArray[ExpectedLine],
  actual : ReadOnlyArray[String],
) -> Bool {
  let n = expected.length()
  let m = actual.length()
  // `rest[j]` is true when the expected lines after the current one match the actual
  // lines from `j`.
  let mut rest = Array::make(m + 1, false)
  rest[m] = true
  for i = n - 1; i >= 0; i = i - 1 {
    let here = Array::make(m + 1, false)
    match expected[i] {
      AnyLines =>
        for j = m; j >= 0; j = j - 1 {
          here[j] = rest[j] || (j < m && here[j + 1])
        }
      Text(pieces) =>
        for j in 0..<m {
          here[j] = rest[j + 1] && line_matches(pieces, actual[j])
        }
    }
    rest = here
  }
  rest[0]
}
