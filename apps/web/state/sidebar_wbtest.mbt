// Unit tests for primary and secondary sidebar widths, collapse states, and
// storage round-trips.

///|
test "SidebarWidth clamps bounds and parses stored values safely" {
  assert_eq(SidebarWidth::default().pixels(), 272)
  assert_eq(SidebarWidth::clamped(100).pixels(), 200)
  assert_eq(SidebarWidth::clamped(900).pixels(), 520)
  assert_eq(SidebarWidth::clamped(340).pixels(), 340)

  assert_eq(SidebarWidth::of_stored(""), SidebarWidth::default())
  assert_eq(SidebarWidth::of_stored("not-a-number"), SidebarWidth::default())
  assert_eq(SidebarWidth::of_stored(" 360 "), SidebarWidth::clamped(360))
  assert_eq(SidebarWidth::of_stored("50"), SidebarWidth::clamped(200))
  assert_eq(SidebarWidth::of_stored("9999"), SidebarWidth::clamped(520))
  assert_eq(SidebarWidth::clamped(340).stored(), "340")
}

///|
test "SidebarWidth step_by respects min and max bounds" {
  let w = SidebarWidth::clamped(210)
  assert_eq(w.step_by(-16).pixels(), 200)
  assert_eq(w.step_by(48).pixels(), 258)
  assert_eq(SidebarWidth::clamped(510).step_by(48).pixels(), 520)
}

///|
test "SecondarySidebarWidth and collapse states round-trip cleanly" {
  assert_eq(SecondarySidebarWidth::default().pixels(), 248)
  assert_eq(SecondarySidebarWidth::clamped(120).pixels(), 190)
  assert_eq(SecondarySidebarWidth::clamped(800).pixels(), 440)
  assert_eq(
    SecondarySidebarWidth::of_stored("310"),
    SecondarySidebarWidth::clamped(310),
  )
  assert_eq(
    SecondarySidebarWidth::of_stored("bad"),
    SecondarySidebarWidth::default(),
  )
  assert_eq(SecondarySidebarWidth::clamped(310).stored(), "310")

  assert_eq(SecondarySidebar::of_stored("hidden"), SecondaryHidden)
  assert_eq(SecondarySidebar::of_stored("shown"), SecondaryShown)
  assert_eq(SecondarySidebar::of_stored(""), SecondaryShown)
  assert_eq(SecondaryShown.other(), SecondaryHidden)

  assert_eq(CompanionPanel::of_stored("hidden"), CompanionHidden)
  assert_eq(CompanionPanel::of_stored("shown"), CompanionShown)
  assert_eq(CompanionShown.other(), CompanionHidden)
}
