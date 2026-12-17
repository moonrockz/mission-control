///|
test "Rgb smart constructor validates channel boundaries 0..=255" {
  let black = @theme.Rgb(0, 0, 0)
  let white = @theme.Rgb(255, 255, 255)
  assert_eq(black.hex(), "#000000")
  assert_eq(white.hex(), "#ffffff")
  assert_eq(black.r(), 0)
  assert_eq(white.g(), 255)
  assert_eq(white.b(), 255)
  let err_neg = try {
    let _ = @theme.Rgb(-1, 0, 0)
    None
  } catch {
    e => Some(e)
  }
  assert_true(
    match err_neg {
      Some(@theme.ChannelOutOfRange(channel="r", value=-1)) => true
      _ => false
    },
  )
  let err_hi = try {
    let _ = @theme.Rgb(0, 256, 0)
    None
  } catch {
    e => Some(e)
  }
  assert_true(
    match err_hi {
      Some(@theme.ChannelOutOfRange(channel="g", value=256)) => true
      _ => false
    },
  )
  let err_b = try {
    let _ = @theme.Rgb(0, 0, 300)
    None
  } catch {
    e => Some(e)
  }
  assert_true(
    match err_b {
      Some(@theme.ChannelOutOfRange(channel="b", value=300)) => true
      _ => false
    },
  )
}

///|
test "ColorScheme and Appearance storage codecs round-trip and default safely" {
  for scheme in @theme.ColorScheme::all() {
    assert_eq(@theme.ColorScheme::of_stored(scheme.stored()), scheme)
    assert_false(scheme.label().is_empty())
  }
  assert_eq(@theme.ColorScheme::of_stored("warm-editorial"), @theme.ClaudeCode)
  assert_eq(@theme.Contrast::of_stored("invalid"), @theme.Contrast::System)
  for value in [@theme.Contrast::System, Standard, High] {
    assert_eq(@theme.Contrast::of_stored(value.stored()), value)
  }
  assert_eq(@theme.ColorScheme::of_stored("unknown"), @theme.Moonrockz)
  assert_eq(@theme.ColorScheme::of_stored(""), @theme.Moonrockz)

  for appearance in @theme.Appearance::all() {
    assert_eq(@theme.Appearance::of_stored(appearance.stored()), appearance)
    assert_false(appearance.label().is_empty())
  }
  assert_eq(@theme.Appearance::of_stored("sepia"), @theme.System)
  assert_eq(@theme.Appearance::System.next(), @theme.Light)
  assert_eq(@theme.Appearance::Light.next(), @theme.Dark)
  assert_eq(@theme.Appearance::Dark.next(), @theme.System)
}

///|
test "all color schemes and appearances meet WCAG AA (>= 4.5:1) contrast" {
  for scheme in @theme.ColorScheme::all() {
    for dark in [false, true] {
      for high in [false, true] {
        let t = @theme.SchemeTokens::of(scheme, dark~, high~)
        let tag = "high=\{high}/\{scheme.stored()}/\{if dark { "dark" } else { "light" }}"
        assert_true(
          t.min_required_contrast() >= 4.5,
          msg="\{tag} min contrast was \{t.min_required_contrast()}",
        )
      }
    }
  }
}

///|
test "theme tokens and page styles emit CSS variables and scheme overrides" {
  assert_true(@theme.theme_tokens.contains("--mc-brand:"))
  assert_true(@theme.theme_tokens.contains("--rui-primary-foreground:"))
  assert_true(@theme.page_styles.contains("data-scheme=\"minimal\""))
  assert_true(@theme.page_styles.contains("data-scheme=\"halloween\""))
  assert_true(@theme.page_styles.contains("data-scheme=\"cobalt\""))
  assert_true(@theme.page_styles.contains("scrollbar-gutter:auto !important"))
}

///|
test "Rules view narrow main area uses named container query on mc-shell-main" {
  assert_true(@theme.page_styles.contains("container-name:mc-shell-main"))
  assert_true(
    @theme.page_styles.contains("@container mc-shell-main (max-width:48rem)"),
  )
  assert_true(
    @theme.page_styles.contains(".mc-rules-policy-listbox { display:none; }"),
  )
  assert_true(
    @theme.page_styles.contains(
      ".mc-rules-canvas { grid-template-columns:minmax(0,1fr); grid-auto-rows:max-content;",
    ),
  )
}

///|
/// A block with no end puts each later rule in it, and no tool says so.
test "each block of the page styles has its end" {
  let mut depth = 0
  for number, line in @theme.page_css.split("\n").collect() {
    for c in line {
      if c == '{' {
        depth += 1
      } else if c == '}' {
        depth -= 1
      }
    }
    assert_true(depth >= 0, msg="line \{number + 1} closes no block")
  }
  assert_eq(depth, 0)
}
