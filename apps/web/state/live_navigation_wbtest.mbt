// Whitebox tests for live Change & Gate Inspector and atomic Review navigation
// (live-change-navigation: UI-1, UI-3).

///|
test "LiveIntentOpened opens inspector, re-opens after close, and CloseLiveInspector restores trigger focus" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  let trigger = live_item_trigger_id(Plan, Board, "chg-audit")

  // First click opens live inspector and records trigger ID.
  view.send(LiveIntentOpened("chg-audit", trigger))
  assert_true(view.model.live_inspector_open)
  assert_eq(view.model.selected_live_intent, Some("chg-audit"))
  assert_eq(view.model.live_inspector_trigger, Some(trigger))

  // Escape resolves to CloseLiveInspector when no modal dialog or Settings is open.
  assert_true(
    view.model.shortcut_msg(DismissOverlay) is Some(CloseLiveInspector),
  )
  ignore(view.take_page())
  view.send(CloseLiveInspector)
  assert_false(view.model.live_inspector_open)
  assert_eq(view.model.live_inspector_trigger, None)
  assert_eq(view.take_page(), [Focus(LiveItemTrigger(trigger))])

  // Re-clicking the already selected item re-opens the inspector.
  view.send(LiveIntentOpened("chg-audit", trigger))
  assert_true(view.model.live_inspector_open)
  assert_eq(view.model.selected_live_intent, Some("chg-audit"))
}

///|
test "LivePacketOpened jumps to Review at chosen document, records Back history, and overrides MainSpecifications" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  // Suppose Review previously viewed Main Specifications.
  view.send(LiveSpecOpened(1))
  assert_eq(view.model.live_review_target, MainSpecifications)
  // Switch to Build and open live inspector for a change.
  view.send(ActionChosen(SetPerspective(Build)))
  let trigger = live_item_trigger_id(Build, Board, "chg-payments")
  view.send(LiveIntentOpened("chg-payments", trigger))
  assert_true(view.model.live_inspector_open)

  // Selecting document index 2 (e.g., design.md) jumps atomically to Review.
  view.send(LivePacketOpened("chg-payments", 2))
  assert_false(view.model.live_inspector_open)
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.live_review_target, ActiveChangePacket)
  assert_eq(view.model.selected_live_intent, Some("chg-payments"))
  assert_eq(view.model.selected_live_doc, 2)
  assert_true(view.model.history.can_go_back())

  // Back returns cleanly to Build with live inspector closed.
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.perspective, Build)
  assert_false(view.model.live_inspector_open)
}

///|
test "live inspector clears on perspective switch, Settings open, and terminal disconnect" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  let trigger = live_item_trigger_id(Plan, Board, "chg-1")

  view.send(LiveIntentOpened("chg-1", trigger))
  view.send(ActionChosen(SetPerspective(Build)))
  assert_false(view.model.live_inspector_open)

  view.send(LiveIntentOpened("chg-1", trigger))
  view.send(ActionChosen(OpenSettings))
  assert_false(view.model.live_inspector_open)
  view.send(CloseSettings)

  view.send(LiveIntentOpened("chg-1", trigger))
  view.send(ConnectionChanged(Restarted))
  assert_false(view.model.live_inspector_open)
}
