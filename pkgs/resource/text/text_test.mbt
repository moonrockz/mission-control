// Unit and boundary tests for `moonrockz/resource/text`.

///|
#derive(Eq, Debug)
priv enum Outcome[T] {
  Value(T)
  Refused(@text.RangeRule)
}

///|
fn[T] attempt(f : () -> T raise @text.RangeError) -> Outcome[T] {
  Value(f()) catch {
    InvalidRange(rule~, ..) => Refused(rule)
  }
}

///|
fn range(start : Int32, end : Int32) -> @text.TextRange {
  @text.TextRange(start~, end~) catch {
    _ => abort("a valid test range")
  }
}

///|
fn quote_rule(
  exact : String,
  prefix~ : String = "",
  suffix~ : String = "",
) -> (@text.QuotePart, @text.QuoteRule)? {
  try {
    ignore(@text.TextQuote(exact~, prefix~, suffix~))
    None
  } catch {
    InvalidQuote(part~, rule~) => Some((part, rule))
  }
}

///|
fn select_rule(text : String, start : Int32, end : Int32) -> @text.SelectRule? {
  try {
    ignore(@text.select(@text.document_text(text), range(start, end)))
    None
  } catch {
    CannotSelect(rule~, ..) => Some(rule)
  }
}

///|
fn repeat(text : String, count : Int32) -> String {
  let buf = StringBuilder()
  for _ in 0..<count {
    buf.write_string(text)
  }
  buf.to_string()
}

///|
test "document_text removes a byte order mark and changes CRLF to LF" {
  let windows = @text.document_text(
    "\u{FEFF}# Proposal\r\n\r\nThe score SHALL be at least 80.\r\n",
  )
  let unix = @text.document_text(
    "# Proposal\n\nThe score SHALL be at least 80.\n",
  )
  @expect.expect_all(s => {
    s
    .expect(windows.as_str())
    .to_equal("# Proposal\n\nThe score SHALL be at least 80.\n")
    s.expect(windows).to_equal(unix)
    s.expect(@text.fingerprint(windows)).to_equal(@text.fingerprint(unix))
    s.expect(@text.document_text("a\rb\r\r\n").as_str()).to_equal("a\rb\r\n")
    s.expect(@text.document_text("").as_str()).to_equal("")
    s.expect(@text.document_text("\u{FEFF}").as_str()).to_equal("")
    s.expect(@text.document_text("a\u{FEFF}").as_str()).to_equal("a\u{FEFF}")
  })
}

///|
test "fingerprint is 64-bit FNV-1a of the UTF-8 bytes" {
  @expect.expect_all(s => {
    // Reference values of 64-bit FNV-1a.
    s
    .expect(@text.fingerprint(@text.document_text("")).as_str())
    .to_equal("fnv1a64:cbf29ce484222325")
    s
    .expect(@text.fingerprint(@text.document_text("a")).as_str())
    .to_equal("fnv1a64:af63dc4c8601ec8c")
    s
    .expect(@text.fingerprint(@text.document_text("foobar")).as_str())
    .to_equal("fnv1a64:85944171f73967e8")
    s
    .expect(
      @text.fingerprint(@text.document_text("é")) !=
      @text.fingerprint(@text.document_text("e")),
    )
    .to_equal(true)
  })
}

///|
test "fingerprint reads a character of two, three and four UTF-8 bytes" {
  @expect.expect_all(s => {
    // Reference values of 64-bit FNV-1a over the UTF-8 bytes of each text.
    s
    .expect(@text.fingerprint(@text.document_text("é")).as_str())
    .to_equal("fnv1a64:0ac21707b7181e01")
    s
    .expect(@text.fingerprint(@text.document_text("界")).as_str())
    .to_equal("fnv1a64:27b62b1b6d0972df")
    s
    .expect(@text.fingerprint(@text.document_text("🚀")).as_str())
    .to_equal("fnv1a64:ff06d33875097bda")
    s
    .expect(@text.fingerprint(@text.document_text("aé界🚀z")).as_str())
    .to_equal("fnv1a64:d7e4629c343afc4f")
    // A surrogate that is not in a pair has the bytes of `U+FFFD`.
    for
      lone in [
        "🚀".unsafe_substring(start=0, end=1),
        "🚀".unsafe_substring(start=1, end=2),
      ] {
      s
      .expect(@text.fingerprint(@text.document_text(lone)).as_str())
      .to_equal("fnv1a64:6f6d661b9658624a")
    }
  })
}

///|
test "Fingerprint parses its text form" {
  let rule = (text : String) => {
    try {
      ignore(@text.Fingerprint(text))
      None
    } catch {
      InvalidFingerprint(rule~, ..) => Some(rule)
    }
  }
  @expect.expect_all(s => {
    s.expect(rule("fnv1a64:9f3c0a17b2d44e01")).to_equal(None)
    s.expect(rule("sha256:00ff")).to_equal(None)
    s.expect(rule("fnv1a64")).to_equal(Some(MissingSeparator))
    s.expect(rule(":00")).to_equal(Some(InvalidAlgorithm))
    s.expect(rule("FNV:00")).to_equal(Some(InvalidAlgorithm))
    s.expect(rule("fnv1a64:")).to_equal(Some(InvalidDigest))
    s.expect(rule("fnv1a64:9F3C0A17B2D44E01")).to_equal(Some(InvalidDigest))
    s.expect(rule("fnv1a64:9f3c")).to_equal(Some(WrongDigestLength))
  })
}

///|
test "code point and UTF-16 positions change into each other" {
  let text = @text.document_text("🚀 score SHALL be at least 80")
  @expect.expect_all(s => {
    s.expect(text.length()).to_equal(28)
    s.expect(attempt(() => text.utf16_offset(2))).to_equal(Value(3))
    s.expect(attempt(() => text.code_point_offset(3))).to_equal(Value(2))
    s.expect(attempt(() => text.slice(range(2, 7)))).to_equal(Value("score"))
    s.expect(attempt(() => text.utf16_offset(28))).to_equal(Value(29))
    s
    .expect(attempt(() => text.utf16_offset(29)))
    .to_equal(Refused(OutsideText))
    s
    .expect(attempt(() => text.code_point_offset(1)))
    .to_equal(Refused(InsideSurrogatePair))
    s
    .expect(attempt(() => text.slice(range(27, 29))))
    .to_equal(Refused(OutsideText))
  })
}

///|
test "TextRange refuses a negative start and an end before the start" {
  @expect.expect_all(s => {
    s
    .expect(attempt(() => @text.TextRange(start=-1, end=2)))
    .to_equal(Refused(NegativeStart))
    s
    .expect(attempt(() => @text.TextRange(start=3, end=2)))
    .to_equal(Refused(EndBeforeStart))
    s.expect(range(2, 2).length()).to_equal(0)
  })
}

///|
test "TextQuote has limits for each part" {
  @expect.expect_all(s => {
    s.expect(quote_rule("x")).to_equal(None)
    s.expect(quote_rule(repeat("x", 4096))).to_equal(None)
    s.expect(quote_rule(repeat("🚀", 4096))).to_equal(None)
    s.expect(quote_rule("")).to_equal(Some((Exact, EmptyExact)))
    s.expect(quote_rule(repeat("x", 4097))).to_equal(Some((Exact, TooLong)))
    s.expect(quote_rule("x", prefix=repeat("p", 32))).to_equal(None)
    s
    .expect(quote_rule("x", prefix=repeat("p", 33)))
    .to_equal(Some((Prefix, TooLong)))
    s
    .expect(quote_rule("x", suffix=repeat("s", 33)))
    .to_equal(Some((Suffix, TooLong)))
  })
}

///|
test "select makes the quote, the context and the position" {
  let text = @text.document_text(
    "The score of a proposal SHALL be at least 80 before the gate passes.",
  )
  let selectors = @text.select(text, range(24, 44))
  @expect.expect_all(s => {
    s.expect(selectors.quote().exact()).to_equal("SHALL be at least 80")
    s.expect(selectors.quote().prefix()).to_equal("The score of a proposal ")
    s.expect(selectors.quote().suffix()).to_equal(" before the gate passes.")
    s.expect(selectors.position()).to_equal(Some(range(24, 44)))
  })
}

///|
test "select gives an empty prefix at the start of a document" {
  let selectors = @text.select(@text.document_text("Hello world"), range(0, 5))
  @expect.expect_all(s => {
    s.expect(selectors.quote().prefix()).to_equal("")
    s.expect(selectors.quote().suffix()).to_equal(" world")
  })
}

///|
test "select refuses an empty, a too long and an outside range" {
  let long = repeat("x", 5000)
  @expect.expect_all(s => {
    s.expect(select_rule("abc", 1, 1)).to_equal(Some(EmptyRange))
    s.expect(select_rule(long, 0, 4097)).to_equal(Some(RangeTooLong))
    s.expect(select_rule(long, 0, 4096)).to_equal(None)
    s.expect(select_rule("abc", 1, 4)).to_equal(Some(OutsideText))
  })
}

///|
test "anchor finds a range again after an edit before it" {
  let before = @text.document_text(
    "Intro.\nThe score of a proposal SHALL be at least 80 before the gate passes.\n",
  )
  let selectors = @text.select(before, range(31, 51))
  let after = @text.document_text(
    "A longer intro.\nThe score of a proposal SHALL be at least 80 before the gate passes.\n",
  )
  @expect.expect_all(s => {
    s.expect(@text.anchor(before, selectors)).to_equal(Anchored(range(31, 51)))
    s.expect(@text.anchor(after, selectors)).to_equal(Anchored(range(40, 60)))
  })
}

///|
test "anchor gives Orphaned when the quote changed" {
  let before = @text.document_text("The score SHALL be at least 80.")
  let selectors = @text.select(before, range(10, 30))
  let after = @text.document_text("The score SHALL be at least 85.")
  @expect.expect(@text.anchor(after, selectors)).to_equal(Orphaned)
}

///|
test "anchor never anchors by the position alone" {
  let lines = "# Tasks\n" + repeat("- TODO\n", 6) + "## Done\n"
  let text = @text.document_text(lines)
  // The sixth `- TODO` line starts at 8 + 5 * 7.
  let sixth = 8 + 5 * 7
  let selectors = @text.select(text, range(sixth, sixth + 6))
  let edited = @text.document_text("- TODO\n" + lines)
  @expect.expect_all(s => {
    s.expect(selectors.quote().suffix().has_prefix("\n## Done")).to_equal(true)
    s
    .expect(@text.anchor(edited, selectors))
    .to_equal(Anchored(range(sixth + 7, sixth + 13)))
  })
}

///|
test "anchor includes places that overlap" {
  let quote = @text.TextQuote(exact="aa", prefix="ba", suffix="b")
  let selectors = @text.RangeSelectors(quote~)
  @expect.expect(@text.anchor(@text.document_text("baaab"), selectors)).to_equal(
    Anchored(range(2, 4)),
  )
}

///|
test "anchor uses all places and the nearest position when no context matches" {
  let text = @text.document_text(
    repeat(".", 10) + "80" + repeat(".", 38) + "80" + repeat(".", 10),
  )
  let quote = @text.TextQuote(exact="80", prefix="none", suffix="none")
  @expect.expect_all(s => {
    s
    .expect(
      @text.anchor(text, @text.RangeSelectors(quote~, position=range(48, 50))),
    )
    .to_equal(Anchored(range(50, 52)))
    s
    .expect(@text.anchor(text, @text.RangeSelectors(quote~)))
    .to_equal(Anchored(range(10, 12)))
    s
    .expect(
      @text.anchor(text, @text.RangeSelectors(quote~, position=range(30, 31))),
    )
    .to_equal(Anchored(range(10, 12)))
  })
}

///|
test "anchor selects the nearest of equal places" {
  let text = @text.document_text(repeat("same\n", 5))
  let quote = @text.TextQuote(exact="same", prefix="\n", suffix="\n")
  @expect.expect_all(s => {
    s
    .expect(
      @text.anchor(text, @text.RangeSelectors(quote~, position=range(15, 19))),
    )
    .to_equal(Anchored(range(15, 19)))
    s
    .expect(@text.anchor(text, @text.RangeSelectors(quote~)))
    .to_equal(Anchored(range(5, 9)))
  })
}

///|
test "anchor counts code points outside the Basic Multilingual Plane" {
  let text = @text.document_text("🚀 score 🚀 score")
  let selectors = @text.select(text, range(10, 15))
  @expect.expect_all(s => {
    s.expect(selectors.quote().exact()).to_equal("score")
    s.expect(@text.anchor(text, selectors)).to_equal(Anchored(range(10, 15)))
  })
}

///|
test "lines and columns change into code point positions" {
  let text = @text.document_text("ab\n🚀c\n")
  @expect.expect_all(s => {
    s.expect(text.lines()).to_equal(["ab", "🚀c", ""])
    s.expect(@text.document_text("").lines()).to_equal([""])
    s
    .expect(attempt(() => text.position_of(line=1, utf16_column=2)))
    .to_equal(Value(4))
    s
    .expect(attempt(() => text.position_of(line=2, utf16_column=0)))
    .to_equal(Value(6))
    s
    .expect(attempt(() => text.position_of(line=0, utf16_column=3)))
    .to_equal(Refused(OutsideText))
    s
    .expect(attempt(() => text.position_of(line=3, utf16_column=0)))
    .to_equal(Refused(OutsideText))
    s
    .expect(attempt(() => text.line_column_of(4)))
    .to_equal(Value({ line: 1, utf16_column: 2, }))
    s
    .expect(attempt(() => text.line_column_of(6)))
    .to_equal(Value({ line: 2, utf16_column: 0, }))
  })
}
