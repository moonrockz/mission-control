///|
/// True when the expected text matches the actual output on a platform.
fn same(
  expected : String,
  actual : String,
  platform~ : @core.Platform = Linux,
) -> Bool {
  output_matches(expected_lines(expected), actual_lines(actual, platform))
}

///|
test "the comparison changes CRLF to LF and removes the spaces at the end of a line" {
  @expect.expect_all(s => {
    s.expect(normalize("a  \r\nb\t\r\n").iter().collect()).to_equal(["a", "b"])
    s.expect(same("a\nb", "a  \r\nb \r\n")).to_be_true()
  })
}

///|
test "a line `...` matches zero or more lines" {
  @expect.expect_all(s => {
    s.expect(same("first\n...\nlast", "first\na\nb\nc\nd\nlast")).to_be_true()
    s.expect(same("first\n...\nlast", "first\nlast")).to_be_true()
    s.expect(same("first\n...\nlast", "first\na\nother")).to_be_false()
  })
}

///|
test "a `...` in a line matches zero or more characters" {
  @expect.expect_all(s => {
    s.expect(same("mission-control ...", "mission-control 0.14.0")).to_be_true()
    s.expect(same("a...c", "abbbc")).to_be_true()
    s.expect(same("a...c", "ac")).to_be_true()
    s.expect(same("a...c", "abd")).to_be_false()
  })
}

///|
test "a line `...` before a repeated line takes the first of them" {
  // A first match gives `...` no line, then `B` takes the first `B`, and `C` does not
  // match the second `B`.
  @expect.expect(same("...\nB\nC", "B\nB\nC")).to_be_true()
}

///|
test "a changed line, a missing line and an added line do not match" {
  @expect.expect_all(s => {
    s.expect(same("a\nb", "a\nc")).to_be_false()
    s.expect(same("a\nb", "a")).to_be_false()
    s.expect(same("a", "a\nb")).to_be_false()
  })
}

///|
test "a backslash of the output is a slash only on Windows" {
  let expected = "docs/decisions/0001.md:6: warn ..."
  let actual = "docs\\decisions\\0001.md:6: warn link-broken"
  @expect.expect_all(s => {
    s.expect(same(expected, actual, platform=Windows)).to_be_true()
    s.expect(same(expected, actual, platform=Linux)).to_be_false()
    s.expect(same(expected, actual, platform=MacOs)).to_be_false()
  })
}
