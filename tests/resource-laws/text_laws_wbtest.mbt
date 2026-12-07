///|
let scalars : ReadOnlyArray[(String, Int32)] = [
  ("a", 1),
  ("é", 1),
  ("界", 1),
  ("\u{0301}", 1),
  ("🚀", 2),
  ("𝄞", 2),
]

///|
test "law: BOM and CRLF leave document text and fingerprint unchanged" {
  @expect.for_all(
    (seed : UInt32) => {
      let count = pick(seed, 12) + 2
      let lines = Array::makei(count, i => {
        let (scalar, _) = scalars[pick(seed >> (i % 24), scalars.length())]
        repeat(scalar, pick(seed >> ((i + 4) % 24), 8))
      })
      let lf = "start\rinside\u{FEFF}\n" + lines.join("\n") + "\n"
      let crlf = "start\rinside\u{FEFF}\r\n" + lines.join("\r\n") + "\r\n"
      let normalized = @text.document_text(lf)
      let fingerprint = @text.fingerprint(normalized)
      @expect.expect_all(s => {
        s.expect(normalized.as_str()).to_equal(lf)
        for source in ["\u{FEFF}" + lf, crlf, "\u{FEFF}" + crlf] {
          let document = @text.document_text(source)
          s.expect(document).to_equal(normalized)
          s.expect(@text.fingerprint(document)).to_equal(fingerprint)
        }
      })
    },
    seed=0xa226_0001UL,
    count=48U,
    max_size=32U,
  )
}

///|
test "law: code point and UTF-16 offsets and line columns agree" {
  @expect.for_all(
    (seed : UInt32) => {
      let sample = Array::makei(pick(seed, 16) + 1, i => {
        scalars[pick(seed >> (i % 24), scalars.length())]
      })
      let characters = [("🚀", 2), ..sample, ("\n", 1), ("𝄞", 2), ..sample]
      let document = @text.document_text(characters.map(c => c.0).join(""))
      @expect.expect_all(s => {
        s.expect(document.length()).to_equal(characters.length())
        let mut offset = 0
        let mut line = 0
        let mut column = 0
        for i in 0..<=characters.length() {
          s.expect(document.utf16_offset(i)).to_equal(offset)
          s.expect(document.code_point_offset(offset)).to_equal(i)
          s
          .expect(document.line_column_of(i))
          .to_equal({ line, utf16_column: column, })
          s.expect(document.position_of(line~, utf16_column=column)).to_equal(i)
          if i < characters.length() {
            let (scalar, width) = characters[i]
            if width == 2 {
              let error = try document.code_point_offset(offset + 1) catch {
                InvalidRange(rule~, ..) => Some(rule)
              } noraise {
                _ => None
              }
              s
              .expect(error)
              .to_equal(Some(@text.RangeRule::InsideSurrogatePair))
            }
            offset += width
            if scalar == "\n" {
              line += 1
              column = 0
            } else {
              column += width
            }
          }
        }
      })
    },
    seed=0xa226_0002UL,
    count=64U,
    max_size=32U,
  )
}

///|
fn selection_error(
  document : @text.DocumentText,
  selection : @text.TextRange,
) -> (@text.TextRange, @text.SelectRule)? {
  try @text.select(document, selection) catch {
    CannotSelect(range~, rule~) => Some((range, rule))
  } noraise {
    _ => None
  }
}

///|
test "law: select round-trips ranges of 1 to 4096 code points and rejects invalid lengths" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let (character, _) = scalars[pick(seed.0, scalars.length())]
      let prefix_length = pick(seed.1, 40)
      let prefix = repeat("π", prefix_length)
      for length in [1, pick(seed.0, 4096) + 1, 4096] {
        let exact = repeat(character, length)
        let document = @text.document_text(prefix + exact + "界")
        let selection = range(prefix_length, prefix_length + length)
        let selected = @text.select(document, selection)
        @expect.expect_all(s => {
          s.expect(selected.position()).to_equal(Some(selection))
          s.expect(selected.quote().exact()).to_equal(exact)
          s
          .expect(@text.anchor(document, selected))
          .to_equal(Anchored(selection))
        })
      }
      let too_long = 4097 + pick(seed.1, 64)
      let document = @text.document_text(prefix + repeat(character, too_long))
      let empty = range(prefix_length, prefix_length)
      let over_limit = range(prefix_length, prefix_length + too_long)
      let outside = range(
        prefix_length + too_long,
        prefix_length + too_long + 1,
      )
      @expect.expect_all(s => {
        s
        .expect(selection_error(document, empty))
        .to_equal(Some((empty, EmptyRange)))
        s
        .expect(selection_error(document, over_limit))
        .to_equal(Some((over_limit, RangeTooLong)))
        s
        .expect(selection_error(document, outside))
        .to_equal(Some((outside, OutsideText)))
      })
    },
    seed=0xa226_0003UL,
    count=32U,
    max_size=128U,
  )
}

///|
test "law: edits outside unique quote context shift only ranges after the edit" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let exact = "⟦\{seed.0}🚀⟧"
      let length = 3 + seed.0.to_string().length()
      // Copies of exact lack the full prefix and suffix. The edited text
      // always has exactly one occurrence with both affixes.
      let prefix = repeat("π", 32)
      let suffix = repeat("界", 32)
      let edit_size = pick(seed.1, 48) + 1
      let edit = repeat("𝄞", edit_size)
      let left = exact + " left "
      let right = " right " + exact
      let middle = prefix + exact + suffix
      let start = length + 6 + edit_size + 32
      let original = @text.document_text(left + edit + middle + edit + right)
      let selectors = @text.select(original, range(start, start + length))
      @expect.expect_all(s => {
        s.expect(selectors.quote().prefix()).to_equal(prefix)
        s.expect(selectors.quote().suffix()).to_equal(suffix)
        for
          (changed, shift) in [
            (edit + left + edit + middle + edit + right, edit_size),
            (left + middle + edit + right, -edit_size),
            (left + edit + middle + edit + right + edit, 0),
            (left + edit + middle + right, 0),
          ] {
          let document = @text.document_text(changed)
          let expected = range(start + shift, start + shift + length)
          s
          .expect(@text.anchor(document, selectors))
          .to_equal(Anchored(expected))
          s.expect(document.slice(expected)).to_equal(exact)
        }
        let no_exact = @text.document_text(
          edit + prefix + "changed" + suffix + edit,
        )
        s.expect(@text.anchor(no_exact, selectors)).to_equal(Orphaned)
      })
    },
    seed=0xa226_0004UL,
    count=64U,
    max_size=64U,
  )
}
