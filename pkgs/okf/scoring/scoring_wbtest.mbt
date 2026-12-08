///|
test "mean_rounded avoids double rounding on 30x90 + (89.845 - 1e-60)" {
  let values : Array[@numerics.Decimal] = []
  let ninety = @numerics.Decimal::from_int(90)
  for _ in 0..<30 {
    values.push(ninety)
  }
  // 89.845 - 1e-60 = 89.844999...999 (57 nines after 89.844)
  let below_tie = @numerics.Decimal("89.845").sub(@numerics.Decimal("1e-60"))
  values.push(below_tie)
  let mean = mean_rounded("adversarial-spec", values[:])
  let score = Score::of_clamped(mean)
  @expect.expect_all(s => {
    s.expect(score.to_string()).to_equal("89.99")
    s.expect(Grade::of_score(score)).to_equal(Grade::B)
  })
}

///|
test "checked_decimal wraps DecimalError::TooManyDigits into ScoringError::Arithmetic" {
  let res : Result[@numerics.Decimal, ScoringError] = Ok(
    checked_decimal("huge-doc", () => {
      raise @numerics.DecimalError::TooManyDigits(digits=10000001L)
    }),
  ) catch {
    e => Err(e)
  }
  @expect.expect(
    res ==
    Err(
      ScoringError::Arithmetic(
        target="huge-doc",
        error=@numerics.DecimalError::TooManyDigits(digits=10000001L),
      ),
    ),
  ).to_equal(true)
}
