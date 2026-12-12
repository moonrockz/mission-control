///|
test "PatternLimits defaults and validation boundaries" {
  let def = @pattern.PatternLimits::default()
  assert_eq(def.max_bytes(), 256)
  assert_eq(def.max_depth(), 16)
  assert_eq(def.max_instructions(), 2048)

  let custom = @pattern.PatternLimits(
    max_bytes=64,
    max_depth=4,
    max_instructions=128,
  )
  assert_eq(custom.max_bytes(), 64)
  assert_eq(custom.max_depth(), 4)
  assert_eq(custom.max_instructions(), 128)

  let min_ok = @pattern.PatternLimits(
    max_bytes=1,
    max_depth=1,
    max_instructions=1,
  )
  assert_eq(min_ok.max_bytes(), 1)
  assert_eq(min_ok.max_depth(), 1)
  assert_eq(min_ok.max_instructions(), 1)

  let max_ok = @pattern.PatternLimits(
    max_bytes=@pattern.max_pattern_bytes,
    max_depth=@pattern.max_nesting_depth,
    max_instructions=@pattern.max_nfa_instructions,
  )
  assert_eq(max_ok, def)

  try
    @pattern.PatternLimits(max_bytes=0, max_depth=4, max_instructions=128)
    |> ignore
  catch {
    @pattern.InvalidLimit(field="max_bytes", value=0) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected InvalidLimit for max_bytes=0")
  }
  try
    @pattern.PatternLimits(max_bytes=257, max_depth=16, max_instructions=2048)
    |> ignore
  catch {
    @pattern.InvalidLimit(field="max_bytes", value=257) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected InvalidLimit for max_bytes=257")
  }
  try
    @pattern.PatternLimits(max_bytes=64, max_depth=0, max_instructions=128)
    |> ignore
  catch {
    @pattern.InvalidLimit(field="max_depth", value=0) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected InvalidLimit for max_depth=0")
  }
  try
    @pattern.PatternLimits(max_bytes=256, max_depth=17, max_instructions=2048)
    |> ignore
  catch {
    @pattern.InvalidLimit(field="max_depth", value=17) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected InvalidLimit for max_depth=17")
  }
  try
    @pattern.PatternLimits(max_bytes=64, max_depth=4, max_instructions=-1)
    |> ignore
  catch {
    @pattern.InvalidLimit(field="max_instructions", value=-1) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected InvalidLimit for max_instructions=-1")
  }
  try
    @pattern.PatternLimits(max_bytes=256, max_depth=16, max_instructions=2049)
    |> ignore
  catch {
    @pattern.InvalidLimit(field="max_instructions", value=2049) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected InvalidLimit for max_instructions=2049")
  }
}

///|
test "GlobPattern compiles and matches with empty and custom delimiters" {
  let g = @pattern.GlobPattern::compile("claude-{sonnet,opus}-4.*")
  assert_true(g.matches("claude-sonnet-4.6"))
  assert_true(g.matches("claude-opus-4.5"))
  assert_false(g.matches("claude-haiku-4.5"))
  assert_eq(g.source(), "claude-{sonnet,opus}-4.*")

  let path_glob = @pattern.GlobPattern::compile("docs/*/*.md", delimiters=['/'])
  assert_true(path_glob.matches("docs/adr/001.md"))
  assert_false(path_glob.matches("docs/a/b/001.md"))

  let super_glob = @pattern.GlobPattern::compile("docs/**/*.md", delimiters=[
    '/',
  ])
  assert_true(super_glob.matches("docs/a/b/001.md"))
}

///|
test "RegexPattern matches pathological linear-time RE2 expressions" {
  let re = @pattern.RegexPattern::compile("(a?){25}a{25}")
  assert_true(re.is_match("a".repeat(25)))
  assert_false(re.is_match("a".repeat(24) + "b"))
}

///|
test "hostile pattern length exceeding 256 bytes fails closed" {
  let ok_pat = "a".repeat(256)
  assert_true(@pattern.GlobPattern::compile(ok_pat).matches(ok_pat))
  assert_true(@pattern.RegexPattern::compile(ok_pat).is_match(ok_pat))

  let too_long = "a".repeat(257)
  try @pattern.GlobPattern::compile(too_long) |> ignore catch {
    @pattern.PatternTooLong(max_bytes=256, actual_bytes=257) => ()
    err => fail("unexpected glob error: \{err}")
  } noraise {
    _ => fail("expected PatternTooLong for 257-byte glob")
  }
  try @pattern.RegexPattern::compile(too_long) |> ignore catch {
    @pattern.PatternTooLong(max_bytes=256, actual_bytes=257) => ()
    err => fail("unexpected regex error: \{err}")
  } noraise {
    _ => fail("expected PatternTooLong for 257-byte regex")
  }
}

///|
test "hostile nesting depth exceeding 16 fails closed without stack exhaustion" {
  let ok_glob = "{".repeat(16) + "a" + "}".repeat(16)
  assert_true(@pattern.GlobPattern::compile(ok_glob).matches("a"))

  let deep_glob = "{".repeat(17) + "a" + "}".repeat(17)
  try @pattern.GlobPattern::compile(deep_glob) |> ignore catch {
    @pattern.NestingTooDeep(max_depth=16) => ()
    err => fail("unexpected deep glob error: \{err}")
  } noraise {
    _ => fail("expected NestingTooDeep for depth-17 glob")
  }

  let ok_re = "(".repeat(16) + "a" + ")".repeat(16)
  assert_true(@pattern.RegexPattern::compile(ok_re).is_match("a"))

  let deep_re = "(".repeat(17) + "a" + ")".repeat(17)
  try @pattern.RegexPattern::compile(deep_re) |> ignore catch {
    @pattern.NestingTooDeep(max_depth=16) => ()
    err => fail("unexpected deep regex error: \{err}")
  } noraise {
    _ => fail("expected NestingTooDeep for depth-17 regex")
  }

  let deep_noncap = "(?:".repeat(17) + "a" + ")".repeat(17)
  try @pattern.RegexPattern::compile(deep_noncap) |> ignore catch {
    @pattern.NestingTooDeep(max_depth=16) => ()
    err => fail("unexpected deep non-capturing regex error: \{err}")
  } noraise {
    _ => fail("expected NestingTooDeep for depth-17 non-capturing regex")
  }
}

///|
test "hostile NFA program expansion exceeding 2048 instructions fails closed" {
  let explosive = "((a{20}){20}){20}"
  try @pattern.RegexPattern::compile(explosive) |> ignore catch {
    @pattern.ProgramTooLarge(max_instructions=2048) => ()
    err => fail("unexpected explosive regex error: \{err}")
  } noraise {
    _ => fail("expected ProgramTooLarge for explosive repeat regex")
  }

  let empty_explosive = "(((?:){20}){20}){20}"
  let compiled = @pattern.RegexPattern::compile(empty_explosive)
  assert_true(compiled.is_match(""))

  let tight_limits = @pattern.PatternLimits(
    max_bytes=256,
    max_depth=16,
    max_instructions=16,
  )
  try
    @pattern.GlobPattern::compile("{a,b,c,d,e,f,g,h,i,j}", limits=tight_limits)
    |> ignore
  catch {
    @pattern.ProgramTooLarge(max_instructions=16) => ()
    err => fail("unexpected tight glob error: \{err}")
  } noraise {
    _ => fail("expected ProgramTooLarge for tight glob limit")
  }
}

///|
test "invalid glob and regex syntax raises SyntaxError" {
  try @pattern.GlobPattern::compile("[a-z") |> ignore catch {
    @pattern.SyntaxError(..) => ()
    err => fail("unexpected glob syntax error: \{err}")
  } noraise {
    _ => fail("expected SyntaxError for unclosed glob class")
  }

  try @pattern.RegexPattern::compile("(unclosed") |> ignore catch {
    @pattern.SyntaxError(..) => ()
    err => fail("unexpected regex syntax error: \{err}")
  } noraise {
    _ => fail("expected SyntaxError for unclosed regex group")
  }
}
