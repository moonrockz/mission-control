///|
test "AccessibleLabel smart constructor enforces boundaries" {
  let ok = @assets.AccessibleLabel("  Search workspace  ")
  assert_eq(ok.as_str(), "Search workspace")
  let max_text = "a".repeat(120)
  let ok_max = @assets.AccessibleLabel(max_text)
  assert_eq(ok_max.as_str().length(), 120)

  let err_empty = try {
    let _ = @assets.AccessibleLabel("   ")
    None
  } catch {
    e => Some(e)
  }
  assert_true(
    match err_empty {
      Some(@assets.Empty) => true
      _ => false
    },
  )

  let err_long = try {
    let _ = @assets.AccessibleLabel("a".repeat(121))
    None
  } catch {
    e => Some(e)
  }
  assert_true(
    match err_long {
      Some(@assets.TooLong(121)) => true
      _ => false
    },
  )

  let err_ctrl = try {
    let _ = @assets.AccessibleLabel("Bad\u{0007}Label")
    None
  } catch {
    e => Some(e)
  }
  assert_true(
    match err_ctrl {
      Some(@assets.ContainsControlChar(_)) => true
      _ => false
    },
  )
}

///|
test "every Icon variant embeds a valid SVG source with non-empty path data and renders cleanly" {
  for icon in @assets.Icon::all() {
    let source = icon.svg_source()
    assert_true(source.contains("<svg "))
    assert_true(source.contains("viewBox=\"0 0 24 24\""))
    let d = icon.path_data()
    assert_false(d.is_empty())
    assert_true(d.has_prefix("M"))
    let spec = @assets.IconSpec::decorative(icon, size=@assets.Icon)
    assert_eq(spec.view_box(), "0 0 24 24")
    assert_eq(spec.px(), 16)
    assert_eq(spec.aria_hidden(), Some("true"))
    assert_eq(spec.role(), None)
    assert_eq(spec.aria_label(), None)
    let _ = spec.render()
  }
}

///|
test "moonrockz_emblem embeds a valid SVG source with rect, circle, and path primitives" {
  let source = @assets.moonrockz_emblem_source()
  assert_true(source.contains("<svg "))
  assert_true(source.contains("viewBox=\"0 0 24 24\""))
  assert_true(source.contains("<rect "))
  assert_true(source.contains("<circle "))
  assert_true(source.contains("<path "))
  let _ = @assets.moonrockz_emblem()
}

///|
test "labeled IconSpec emits role=img and aria-label without aria-hidden" {
  let label = @assets.AccessibleLabel("Warning indicator")
  let spec = @assets.IconSpec::labeled(@assets.Warning, label, size=@assets.Sm)
  assert_eq(spec.px(), 12)
  assert_eq(spec.aria_hidden(), None)
  assert_eq(spec.role(), Some("img"))
  assert_eq(spec.aria_label(), Some("Warning indicator"))
  let _ = @assets.labeled_icon(@assets.Warning, label, size=@assets.Sm)
  let _ = @assets.decorative_icon(@assets.Search)
  let _ = @assets.moonrockz_emblem()
}

///|
test "IconSize pixel scale increases monotonically" {
  let sizes : Array[@assets.IconSize] = [Xs, Sm, Md, Lg, Icon, Xl]
  let mut prev = 0
  for s in sizes {
    let px = s.px()
    assert_true(px > prev)
    prev = px
  }
}
