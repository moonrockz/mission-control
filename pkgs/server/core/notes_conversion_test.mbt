///|
test "notes_log_lines drops a byte order mark, CR and empty lines, and keeps an unterminated last line" {
  assert_eq(@core.notes_log_lines("\u{FEFF}a\r\n\n  \t\nb\r\nc"), [
    "a", "b", "c",
  ])
  assert_eq(@core.notes_log_lines(""), [])
  assert_eq(@core.notes_log_lines("a\n"), ["a"])
  // A byte order mark only counts at the start.
  assert_eq(@core.notes_log_lines("a\n\u{FEFF}b"), ["a", "\u{FEFF}b"])
}

///|
test "lines_to_append keeps the lines that are not complete lines of the log" {
  // A complete line with CR counts, and an unterminated last line does not.
  assert_eq(
    @core.lines_to_append("\u{FEFF}a\r\nb\nc", ["a", "b", "c", "d"][:]),
    ["c", "d"],
  )
  assert_eq(@core.lines_to_append("", ["a", "a"][:]), ["a", "a"])
  assert_eq(@core.lines_to_append("a\nb\n", ["b", "a"][:]), [])
}
