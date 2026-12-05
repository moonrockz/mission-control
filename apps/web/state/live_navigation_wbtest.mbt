// Whitebox tests for live Change & Gate Inspector and atomic Review navigation
// (live-change-navigation: UI-1, UI-3).

///|
test "LiveIntentOpened opens inspector, re-opens after close, and CloseLiveInspector restores trigger focus" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  let trigger = live_item_trigger_id(Plan, Board, "chg-audit")

  // First click opens live inspector and records trigger target.
  view.send(LiveIntentOpened("chg-audit", trigger))
  assert_true(view.model.is_live_inspector_open())
  assert_eq(view.model.live_inspector_item_id(), Some("chg-audit"))
  assert_eq(view.model.selected_live_intent, Some("chg-audit"))
  assert_eq(
    view.model.live_inspector,
    LiveInspectorOpen(item_id="chg-audit", trigger=LiveItemTrigger(trigger)),
  )

  // Escape resolves to CloseLiveInspector when no modal dialog or Settings is open.
  assert_true(
    view.model.shortcut_msg(DismissOverlay) is Some(CloseLiveInspector),
  )
  ignore(view.take_page())
  view.send(CloseLiveInspector)
  assert_false(view.model.is_live_inspector_open())
  assert_eq(view.model.live_inspector, LiveInspectorClosed)
  assert_eq(view.take_page(), [Focus(LiveItemTrigger(trigger))])

  // Re-clicking the already selected item re-opens the inspector.
  view.send(LiveIntentOpened("chg-audit", trigger))
  assert_true(view.model.is_live_inspector_open())
  assert_eq(view.model.selected_live_intent, Some("chg-audit"))
}

///|
test "LivePacketOpened and LiveSpecOpened jump to Review, record Back history, and close live inspector" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  // Opening a Main Specification from Plan pushes Back history and switches to Review.
  view.send(LiveSpecOpened(1))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.live_review_target, MainSpecifications)
  assert_true(view.model.history.can_go_back())
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.perspective, Plan)
  assert_false(view.model.is_live_inspector_open())

  // Re-enter Main Specifications, then jump from Build via LivePacketOpened to verify override.
  view.send(LiveSpecOpened(1))
  assert_eq(view.model.live_review_target, MainSpecifications)
  view.send(ActionChosen(SetPerspective(Build)))
  let trigger = live_item_trigger_id(Build, Board, "chg-payments")
  view.send(LiveIntentOpened("chg-payments", trigger))
  assert_true(view.model.is_live_inspector_open())

  // Selecting document index 2 (e.g., design.md) jumps atomically to Review.
  view.send(LivePacketOpened("chg-payments", 2))
  assert_false(view.model.is_live_inspector_open())
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.live_review_target, ActiveChangePacket)
  assert_eq(view.model.selected_live_intent, Some("chg-payments"))
  assert_eq(view.model.selected_live_doc, 2)
  assert_true(view.model.history.can_go_back())

  // Back returns cleanly to Build with live inspector closed.
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.perspective, Build)
  assert_false(view.model.is_live_inspector_open())
}

///|
test "live inspector clears on perspective switch, Settings open, workspace fallback, project removal, and disconnect" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  let trigger = live_item_trigger_id(Plan, Board, "chg-1")

  view.send(LiveIntentOpened("chg-1", trigger))
  view.send(ActionChosen(SetPerspective(Build)))
  assert_false(view.model.is_live_inspector_open())

  view.send(LiveIntentOpened("chg-1", trigger))
  view.send(ActionChosen(OpenSettings))
  assert_false(view.model.is_live_inspector_open())
  view.send(CloseSettings)

  // Workspace list becoming Empty clears any stale live inspector.
  view.send(LiveIntentOpened("chg-1", trigger))
  assert_true(view.model.is_live_inspector_open())
  view.send(WorkspacesListed(id(1), @app.ProjectWorkspaces::Empty))
  assert_false(view.model.is_live_inspector_open())

  // Removing the active project clears any stale live inspector.
  view.send(LiveIntentOpened("chg-1", trigger))
  assert_true(view.model.is_live_inspector_open())
  view.send(ProjectRemoved(id(1)))
  assert_false(view.model.is_live_inspector_open())

  view.send(HashChanged(ProjectRoute(id(2))))
  view.send(LiveIntentOpened("chg-1", trigger))
  view.send(ConnectionChanged(Restarted))
  assert_false(view.model.is_live_inspector_open())
}
