///|
/// The path of a file or directory that the host gives after it follows every
/// link, from `@fs.realpath`. It is absolute and has no `.` and `..` segments.
///
/// The text shows its own separator, so the rules do not depend on the platform
/// that runs the code. A Unix path starts with `/`. Any other real path is a
/// Windows path, such as `C:\kb` or `\\server\share`. The other separator does
/// not count, because `\` can be part of a file name on Unix.
priv struct RealPath {
  text : String
}

///|
/// Windows keeps the prefix `\\?\` on some real paths, such as long ones, and
/// removes it from others. The value never has it, so that two paths compare.
fn RealPath::RealPath(text : String) -> RealPath {
  let text = if text.strip_prefix("\\\\?\\UNC\\") is Some(share) {
    "\\\\" + share.to_owned()
  } else if text.strip_prefix("\\\\?\\") is Some(path) {
    path.to_owned()
  } else {
    text
  }
  { text, }
}

///|
fn RealPath::separator(self : RealPath) -> String {
  if self.text.has_prefix("/") {
    "/"
  } else {
    "\\"
  }
}

///|
/// True when `self` is `root` or is below it.
fn RealPath::is_inside(self : RealPath, root : RealPath) -> Bool {
  let separator = root.separator()
  // Only the root of a file system, such as `/` or `C:\`, ends in a separator.
  let below = if root.text.has_suffix(separator) {
    root.text
  } else {
    root.text + separator
  }
  self.text == root.text || self.text.has_prefix(below)
}
