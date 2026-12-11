///|
/// Why a text is not a managed path. Each case names the rule that the text breaks.
pub suberror PathError {
  /// The text is empty.
  EmptyPath
  /// The text has an empty segment, so also a `/` at the start or at the end.
  EmptySegment(String)
  /// The text has the segment `.` or `..`.
  DotSegment(String)
  /// The text has a character that is not portable across POSIX and Windows:
  /// `<`, `>`, `:`, `"`, `|`, `?`, `*`, `\`, a C0/C1 control character, a
  /// Unicode bidirectional control character, or a line/paragraph separator.
  ForbiddenCharacter(String)
  /// A segment ends with a space or a dot, which Windows strips.
  TrailingSpaceOrDot(String)
  /// A segment names a Windows reserved device (`CON`, `PRN`, `AUX`, `NUL`,
  /// `COM1`..`COM9`, `COM¹`..`COM³`, `LPT1`..`LPT9`, `LPT¹`..`LPT³`), bare or before its first `.`.
  ReservedDeviceName(String)
  /// A segment is `.git*` (case-insensitive) other than `.github`, or an NTFS
  /// 8.3 short-name alias `git~<digits>` (case-insensitive, bare or before its first `.`).
  GitMetadata(String)
}

///|
/// A message that names the rule.
pub fn PathError::message(self : PathError) -> String {
  match self {
    EmptyPath => "a managed path is not empty"
    EmptySegment(text) =>
      "the managed path \{text.escape()} has an empty segment"
    DotSegment(text) =>
      "the managed path \{text.escape()} has a segment . or .."
    ForbiddenCharacter(text) =>
      "the managed path \{text.escape()} has a forbidden character"
    TrailingSpaceOrDot(text) =>
      "the managed path \{text.escape()} has a segment ending with a space or a dot"
    ReservedDeviceName(text) =>
      "the managed path \{text.escape()} has a Windows reserved device name"
    GitMetadata(text) =>
      "the managed path \{text.escape()} has a Git metadata segment"
  }
}

///|
pub impl Show for PathError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
fn is_forbidden_char(c : Char) -> Bool {
  let code = c.to_int()
  code < 0x20 ||
  code == 0x7F ||
  (code >= 0x80 && code <= 0x9F) ||
  code == 0x061C ||
  code == 0x200C ||
  code == 0x200D ||
  code == 0x200E ||
  code == 0x200F ||
  (code >= 0x2028 && code <= 0x202E) ||
  (code >= 0x2066 && code <= 0x206F) ||
  code == 0xFEFF ||
  c == '<' ||
  c == '>' ||
  c == ':' ||
  c == '"' ||
  c == '|' ||
  c == '?' ||
  c == '*' ||
  c == '\\'
}

///|
fn ascii_lower(text : StringView) -> String {
  let out = StringBuilder()
  for c in text {
    out.write_char(c.to_ascii_lowercase())
  }
  out.to_string()
}

///|
fn ascii_upper(text : StringView) -> String {
  let out = StringBuilder()
  for c in text {
    out.write_char(c.to_ascii_uppercase())
  }
  out.to_string()
}

///|
fn is_windows_reserved_name(segment : StringView) -> Bool {
  let stem = match segment.find(".") {
    Some(i) => segment[:i]
    None => segment
  }
  match ascii_upper(stem) {
    "CON"
    | "PRN"
    | "AUX"
    | "NUL"
    | "COM1"
    | "COM2"
    | "COM3"
    | "COM4"
    | "COM5"
    | "COM6"
    | "COM7"
    | "COM8"
    | "COM9"
    | "COM\u{b9}"
    | "COM\u{b2}"
    | "COM\u{b3}"
    | "LPT1"
    | "LPT2"
    | "LPT3"
    | "LPT4"
    | "LPT5"
    | "LPT6"
    | "LPT7"
    | "LPT8"
    | "LPT9"
    | "LPT\u{b9}"
    | "LPT\u{b2}"
    | "LPT\u{b3}" => true
    _ => false
  }
}

///|
fn is_git_metadata_segment(segment : StringView) -> Bool {
  let lower = ascii_lower(segment)
  if lower.has_prefix(".git") && segment != ".github" {
    return true
  }
  let stem = match lower.find(".") {
    Some(i) => lower[:i]
    None => lower[:]
  }
  if stem.has_prefix("git~") && stem.length() > 4 {
    let suffix = stem[4:]
    if suffix.iter().all(c => c is ('0'..<='9')) {
      return true
    }
  }
  false
}

///|
/// A repository-relative path of a managed file, with `/` between its segments. It has no empty
/// segment, no segment `.` or `..`, no `/` at the start or at the end, no Windows-illegal,
/// control, bidi control, HFS+ ignorable, or line/paragraph separator characters, no trailing
/// space or dot in any segment, no Windows reserved device name, no `.git*` metadata segment other
/// than `.github`, and no `git~<digits>` NTFS 8.3 alias segment. So it is portable and rejects
/// path traversal and the guarded Git metadata forms.
#derive(Eq, Hash, Debug)
pub struct ManagedPath {
  priv text : String
}

///|
/// Paths compare by their text in lexical order, so `LICENSE` comes before `NOTICE` and
/// `schema.yaml` before `templates/design.md`.
pub impl Compare for ManagedPath with fn compare(self, other) {
  self.text.lexical_compare(other.text)
}

///|
/// Parse a managed path. Each path of a bundle and each key of a lock goes through this once.
pub fn ManagedPath::ManagedPath(text : String) -> ManagedPath raise PathError {
  guard !text.is_empty() else { raise EmptyPath }
  for c in text {
    guard !is_forbidden_char(c) else { raise ForbiddenCharacter(text) }
  }
  for segment in text.split("/") {
    guard !segment.is_empty() else { raise EmptySegment(text) }
    guard segment != "." && segment != ".." else { raise DotSegment(text) }
    guard !segment.has_suffix(" ") && !segment.has_suffix(".") else {
      raise TrailingSpaceOrDot(text)
    }
    guard !is_windows_reserved_name(segment) else {
      raise ReservedDeviceName(text)
    }
    guard !is_git_metadata_segment(segment) else { raise GitMetadata(text) }
  }
  { text, }
}

///|
/// The path with `/` between its segments.
pub fn ManagedPath::text(self : ManagedPath) -> String {
  self.text
}

///|
/// The segments of the path, from the repository root.
pub fn ManagedPath::segments(self : ManagedPath) -> Array[String] {
  self.text.split("/").map(s => s.to_owned()).collect()
}

///|
/// A sibling staging path for this path: `<path>.next` when valid, else `.mc-next-<leaf>` in the
/// same directory (for example when the leaf is `.github`). A host writes the lock there and then
/// renames it.
pub fn ManagedPath::next(self : ManagedPath) -> ManagedPath {
  ManagedPath(self.text + ".next") catch {
    _ => {
      let segments = self.segments()
      let last = segments.length() - 1
      segments[last] = ".mc-next-\{segments[last]}"
      ManagedPath(segments.join("/")) catch {
        error => abort("next path for \{self.text}: \{error}")
      }
    }
  }
}

///|
pub impl Show for ManagedPath with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The name of a managed bundle. The set is closed.
#derive(Eq, Hash, Compare, Debug)
pub(all) enum BundleName {
  HtmlDesign
  MoonrockzDesign
  Factory
}

///|
/// Each bundle name, in a fixed order.
fn BundleName::all() -> Array[BundleName] {
  [HtmlDesign, MoonrockzDesign, Factory]
}

///|
/// The name as it is in a lock and on the command line.
pub fn BundleName::text(self : BundleName) -> String {
  match self {
    HtmlDesign => "html-design"
    MoonrockzDesign => "moonrockz-design"
    Factory => "factory"
  }
}

///|
/// The bundle with this name, or `None` for a text that names no bundle.
pub fn BundleName::parse(text : String) -> BundleName? {
  BundleName::all().iter().find_first(name => name.text() == text)
}

///|
pub impl Show for BundleName with fn output(self, logger) {
  logger.write_string(self.text())
}
