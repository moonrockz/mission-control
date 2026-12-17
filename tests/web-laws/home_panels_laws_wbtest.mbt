///|
/// Desktop controls are independent. On narrow screens neither a reveal nor
/// a switch can overwrite the saved choices, including the perspective default.
test "law: narrow Home panels and the Setup tab preserve the desktop docks" {
  @expect.for_all(count=48U, max_size=12U, seed=202612175UL, (
    seed : ReviewLawSeed,
  ) => {
    let (start, _, _) = workbench_projects()
    let setup = @state.HomePanel::YourSetup
    let activity = @state.HomePanel::Activity
    let mut desktop = start
    for i in 0..<(seed.s % 8UL).to_int() {
      let (panel, peer) = if i % 3 == 0 {
        (setup, activity)
      } else {
        (activity, setup)
      }
      let (next, _) = @state.step(desktop, ActionChosen(panel.toggle(desktop)))
      assert_true(panel.shown(next) != panel.shown(desktop))
      assert_eq(peer.shown(next), peer.shown(desktop))
      desktop = next
    }
    let (small, _) = @state.step(desktop, WindowResized(Small))
    let (first, shown) = @state.step(small, ActionChosen(setup.toggle(small)))
    let (second, switched) = @state.step(
      first,
      ActionChosen(activity.toggle(first)),
    )
    let (wide, _) = @state.step(second, WindowResized(Wide))
    let (checklist, _) = @state.step(wide, HomeSubTabMoved(Setup))
    let (returned, _) = @state.step(checklist, HomeSubTabMoved(Today))
    @expect.expect_all(s => {
      s.expect(setup.shown(small) || activity.shown(small)).to_be_false()
      s.expect(setup.shown(first) && !activity.shown(first)).to_be_true()
      s.expect(activity.shown(second) && !setup.shown(second)).to_be_true()
      s
      .expect(shown.iter().any(f => f is StoreSecondarySidebar(_)))
      .to_be_false()
      s
      .expect(switched.iter().any(f => f is StoreCompanionPanel(_)))
      .to_be_false()
      s.expect(setup.available(checklist)).to_be_false()
      s.expect(activity.shown(checklist)).to_equal(activity.shown(desktop))
      s.expect(returned.secondary_sidebar).to_equal(desktop.secondary_sidebar)
      s.expect(returned.companion_panel).to_equal(desktop.companion_panel)
      s.expect(returned.panel_docks).to_equal(desktop.panel_docks)
    })
  })
}
