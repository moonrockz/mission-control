///|
test "Points accepts valid decimal values and formats canonically" {
  @expect.expect_all(s => {
    let p8 = @okf.Points("8")
    let p05 = @okf.Points("0.5")
    let p0125 = @okf.Points("0.125")
    let pmin = @okf.Points("0.000001")
    let p100 = @okf.Points("100")
    let p050 = @okf.Points("0.50")
    s.expect(p8.to_string()).to_equal("8")
    s.expect(p05.to_string()).to_equal("0.5")
    s.expect(p0125.to_string()).to_equal("0.125")
    s.expect(pmin.to_string()).to_equal("0.000001")
    s.expect(p100.to_string()).to_equal("100")
    s.expect(p050 == p05).to_equal(true)
    s.expect(p050.to_string()).to_equal("0.5")
    s.expect(@okf.Points::zero().to_string()).to_equal("0")
    s.expect(@okf.Points::zero().is_zero()).to_equal(true)
    s.expect(pmin.is_positive()).to_equal(true)
    s.expect(p0125 < p05).to_equal(true)
    s.expect(p8 < p100).to_equal(true)
  })
}

///|
test "Points refuses signs, exponents, leading/trailing dots, >6 decimals, >100, and empty" {
  let cases : Array[(String, @okf.PointsRule)] = [
    ("-1", SignNotAllowed),
    ("+1", SignNotAllowed),
    ("1e2", ExponentNotAllowed),
    ("1E0", ExponentNotAllowed),
    ("101", ExceedsMaximum),
    ("100.000001", ExceedsMaximum),
    ("0.1234567", TooManyDecimalPlaces),
    (".5", LeadingOrTrailingDot),
    ("5.", LeadingOrTrailingDot),
    ("", Empty),
    ("1.2.3", InvalidSyntax),
    ("abc", InvalidSyntax),
  ]
  @expect.expect_all(s => {
    for c in cases {
      let (input, expected_rule) = c
      let got : Result[@okf.Points, @okf.PointsError] = Ok(@okf.Points(input)) catch {
        e => Err(e)
      }
      match got {
        Err(@okf.InvalidPoints(text~, rule~)) => {
          s.expect(text).to_equal(input)
          s.expect(rule).to_equal(expected_rule)
        }
        Ok(_) => s.expect("expected error for `\{input}`").to_equal("")
      }
    }
  })
}

///|
test "Points raises PointsError (not DecimalError) for 10000001 zero digits" {
  let huge = String::make(10000001, '0')
  let got : Result[@okf.Points, @okf.PointsError] = Ok(@okf.Points(huge)) catch {
    e => Err(e)
  }
  match got {
    Err(@okf.InvalidPoints(text~, rule~)) => {
      @expect.expect(text.length()).to_equal(10000001)
      @expect.expect(rule).to_equal(@okf.PointsRule::TooManyDigits)
    }
    Ok(_) => fail("expected PointsError for 10000001 digits")
  }
}

///|
test "PartKeys copies rest array so caller mutation does not alias" {
  let k0 = @view.PartKey("0")
  let k1 = @view.PartKey("1")
  let k2 = @view.PartKey("2")
  let rest = [k1]
  let keys = @okf.PartKeys(k0, rest=rest[:])
  rest[0] = k2
  rest.push(k2)
  @expect.expect_all(s => {
    s.expect(keys.first()).to_equal(k0)
    s.expect(keys.length()).to_equal(2)
    s.expect(keys.to_array()).to_equal([k0, k1])
    s.expect(keys.contains(k1)).to_equal(true)
    s.expect(keys.contains(k2)).to_equal(false)
  })
}

///|
test "Rule weight and scored_parts defaults and overrides" {
  let name = @okf.RuleName("example-rule")
  let base = @okf.Rule(name, Warning, _ => [])
  let text = @text.document_text("# Title\n\nBody\n")
  let outline = @view.Outline::empty_for(text)
  let path = @resource.WorkspacePath("doc.md")
  let view = @view.build_view(
    subject=@view.Subject::Unbound(at=@resource.Location::InWorkspace(path)),
    text~,
    outline~,
  )
  let k0 = @view.PartKey("0")
  let weighted = base
    .with_weight(@okf.Points("8"))
    .with_scored_parts((_, _) => @okf.Selection::Parts(@okf.PartKeys(k0)))
  @expect.expect_all(s => {
    s.expect(base.weight()).to_equal(@okf.Points::zero())
    s.expect(base.scored_parts(view, text)).to_equal(@okf.Selection::Resource)
    s.expect(weighted.weight().to_string()).to_equal("8")
    s
    .expect(weighted.scored_parts(view, text))
    .to_equal(@okf.Selection::Parts(@okf.PartKeys(k0)))
  })
}
