// Property-based domain laws for shown score formatting (UI-2, Task 7.1).

///|
#derive(Debug)
priv struct ScoreSample {
  micros : Int64 // 0 ..= 100_000_000 (represents 0.000000 ..= 100.000000)
}

///|
impl @quickcheck.Arbitrary for ScoreSample with fn arbitrary(_size, rs) {
  let raw = rs.split().next_uint64()
  // Bias 20% toward exact band boundaries and tricky decimals (89.99, 92.0, etc.).
  let mode = raw % 10UL
  let micros : Int64 = match mode {
    0UL => 89_990_000L
    1UL => 89_999_999L
    2UL => 79_999_999L
    3UL => 69_999_999L
    4UL => 59_999_999L
    5UL => 92_000_000L
    6UL => 97_170_000L
    7UL => 1L
    8UL => 100_000_000L
    _ => (raw % 100_000_001UL).reinterpret_as_int64()
  }
  { micros, }
}

///|
impl @shrink.Shrink for ScoreSample with fn shrink(self) {
  let m = self.micros
  if m <= 0L {
    return Iter::empty()
  }
  let candidates : Array[ScoreSample] = [{ micros: 0L, }]
  let half = m / 2L
  if half > 0L && half < m {
    candidates.push({ micros: half, })
  }
  let whole_floor = m / 1_000_000L * 1_000_000L
  if whole_floor > 0L && whole_floor < m && whole_floor != half {
    candidates.push({ micros: whole_floor, })
  }
  let dec_floor = m / 100_000L * 100_000L
  if dec_floor > 0L &&
    dec_floor < m &&
    dec_floor != half &&
    dec_floor != whole_floor {
    candidates.push({ micros: dec_floor, })
  }
  let pred = m - 1L
  if pred > 0L && pred != half && pred != whole_floor && pred != dec_floor {
    candidates.push({ micros: pred, })
  }
  candidates.iter()
}

///|
fn grade_rank(g : @scoring.Grade) -> Int32 {
  match g {
    F => 0
    D => 1
    C => 2
    B => 3
    A => 4
  }
}

///|
fn decimal_from_micros(micros : Int64) -> @numerics.Decimal {
  let whole = micros / 1_000_000L
  let frac = micros % 1_000_000L
  let frac_str = frac.to_string()
  let padded = "0".repeat(6 - frac_str.length()) + frac_str
  let text = if frac == 0L { whole.to_string() } else { "\{whole}.\{padded}" }
  try! @numerics.Decimal(text)
}

///|
test "law: format_shown_score is never above exact score and never in a higher grade band" {
  @expect.for_all(
    (sample : ScoreSample) => {
      let exact = decimal_from_micros(sample.micros)
      let shown_text = @state.format_shown_score(exact)
      let shown = try! @numerics.Decimal(shown_text)
      let exact_score = @scoring.Score::from_points(
        try! @knowledge.Points(exact.to_string()),
      )
      let shown_score = @scoring.Score::from_points(
        try! @knowledge.Points(shown_text),
      )
      let exact_grade = @scoring.Grade::of_score(exact_score)
      let shown_grade = @scoring.Grade::of_score(shown_score)
      @expect.expect_all(s => {
        s.expect(shown <= exact).to_equal(true)
        s
        .expect(grade_rank(shown_grade) <= grade_rank(exact_grade))
        .to_equal(true)
        s.expect(shown_text.has_suffix(".0")).to_equal(false)
        s.expect(shown == shown.trunc(places=1)).to_equal(true)
      })
    },
    count=200,
    max_size=20,
    max_shrinks=60,
    seed=2026120801UL,
  )
}

///|
test "format_shown_score concrete boundary cases match UI-2" {
  assert_eq(@state.format_shown_score(try! @numerics.Decimal("89.99")), "89.9")
  assert_eq(@state.format_shown_score(try! @numerics.Decimal("92")), "92")
  assert_eq(@state.format_shown_score(try! @numerics.Decimal("92.00")), "92")
  assert_eq(@state.format_shown_score(try! @numerics.Decimal("97.17")), "97.1")
  assert_eq(@state.format_shown_score(try! @numerics.Decimal("0.000001")), "0")
}
