///|
/// Return the raw link from the index to the concept. An index in a sibling
/// directory can be the only index of a bundle.
fn index_destination(
  index : BundlePath,
  concept : BundlePath,
  base : LinkBase,
) -> String {
  let target = concept.segments()
  if base is BundleRoot {
    return target.join("/")
  }
  let dir = index.directory()
  let mut shared = 0
  while shared < dir.length() &&
        shared < concept.depth() &&
        dir[shared] == target[shared] {
    shared += 1
  }
  "../".repeat(dir.length() - shared) +
  target.exact_view(start=shared).to_owned().join("/")
}

///|
/// An index entry occupies one line even when a YAML scalar spans several.
fn index_description(text : String) -> String {
  text
  .replace_all(old="\r\n", new="\n")
  .replace_all(old="\r", new="\n")
  .replace_all(old="\n", new=" ")
  .trim(chars=" \t")
  .to_owned()
}

///|
/// Formats one Markdown list item for an OKF index. The link uses the
/// bundle's link base and escapes the path segments from their raw text.
/// For example, a space becomes %20 and a literal %20 becomes %2520.
pub fn index_entry_markdown(
  title : String,
  index : BundlePath,
  concept : BundlePath,
  base : LinkBase,
  description : String?,
) -> String {
  let destination = index_destination(index, concept, base)
  let out = StringBuilder()
  out.write_string("* [")
  for ch in title {
    match ch {
      // The index parser counts brackets even after a backslash. Character
      // references keep the label intact for both that parser and Markdown.
      '[' | ']' | '\\' | '&' | '<' | '>' | '*' | '_' | '`' =>
        out.write_string("&#\{ch.to_int()};")
      '\r' | '\n' => out.write_char(' ')
      _ => out.write_char(ch)
    }
  }
  out.write_string("](")
  let hex = "0123456789ABCDEF"
  for byte in encode_utf8(destination) {
    let code = byte.to_int()
    let ch = code.unsafe_to_char()
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch is ('/' | '-' | '.' | '_' | '~') {
      out.write_char(ch)
    } else {
      out.write_char('%')
      out.write_char(hex[code / 16].to_int().unsafe_to_char())
      out.write_char(hex[code % 16].to_int().unsafe_to_char())
    }
  }
  out.write_char(')')
  if description is Some(text) {
    out.write_string(" - ")
    let line = index_description(text)
    out.write_string(line)
    // The parser treats a lone dash as a missing description. A final
    // full stop keeps the value present and does not count as drift.
    if line is ("-" | "—" | "") {
      out.write_char('.')
    }
  }
  out.to_string()
}
