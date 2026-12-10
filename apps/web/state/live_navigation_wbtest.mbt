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
  // Opening a current specification from Plan pushes Back history and switches to Review.
  view.send(LiveSpecOpened(1))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.live_review_target, CurrentSpecifications)
  assert_true(view.model.history.can_go_back())
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.perspective, Plan)
  assert_false(view.model.is_live_inspector_open())

  // Re-enter the current specifications, then jump from Build via LivePacketOpened to verify override.
  view.send(LiveSpecOpened(1))
  assert_eq(view.model.live_review_target, CurrentSpecifications)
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

///|
test "disconnect clears in-flight workspace loads and reconnect resumes them with accurate stage progress" {
  let git_proj = git_project(2, "/code/payments")
  let main_ws = git_ws(1, "payments", "/code/payments", "main")
  let set = @app.WorkspaceSet([main_ws], default_id=main_ws.id)

  let view = TestView()
  view.send(ConnectionChanged(Connected))
  view.send(ProjectsListed([git_proj]))
  view.send(ActionChosen(OpenProject(git_proj)))
  view.reply("list_workspaces", @app.ProjectWorkspaces::Populated(set))

  // All five workspace loading stages are actively in flight.
  assert_eq(view.model.sources_load(main_ws.id), Loading)
  assert_eq(view.model.intent_load(main_ws.id), Loading)
  assert_eq(view.model.sdlc_load(main_ws.id), Loading)
  assert_eq(view.model.dictionary_load(main_ws.id), Loading)
  assert_eq(view.model.knowledge_load(main_ws.id), Loading)
  let active_stages = view.model.workspace_loading_stages(main_ws.id)
  assert_eq(active_stages.length(), 5)
  assert_true(active_stages.iter().all(st => st.status is StageActive))

  // Connection drops while loads are in flight: none remain stuck in `Loading`.
  view.send(ConnectionChanged(Reconnecting))
  assert_eq(view.model.sources_load(main_ws.id), Idle)
  assert_eq(view.model.intent_load(main_ws.id), Idle)
  assert_eq(view.model.sdlc_load(main_ws.id), Idle)
  assert_eq(view.model.dictionary_load(main_ws.id), Idle)
  assert_eq(view.model.knowledge_load(main_ws.id), Idle)
  let paused_stages = view.model.workspace_loading_stages(main_ws.id)
  assert_true(paused_stages.iter().all(st => st.status is StagePending))

  // Reconnecting immediately resumes all five interrupted workspace loads.
  ignore(view.waiting())
  view.send(ConnectionChanged(Connected))
  let resumed = view.waiting()
  assert_true(resumed.contains("app:list_workspaces"))
  assert_true(resumed.contains("app:list_workspace_sources"))
  assert_true(resumed.contains("app:list_workspace_intent"))
  assert_true(resumed.contains("app:list_workspace_dictionary"))
  assert_true(resumed.contains("app:list_workspace_knowledge"))
  assert_true(resumed.contains("app:evaluate_workspace_sdlc"))
}

///|
test "InspectorDockToggled pins and unpins inspector and preserves pinned inspector across Plan and Build" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  let trigger = live_item_trigger_id(Plan, Board, "chg-audit")
  assert_eq(view.model.inspector_dock, Floating)

  view.send(LiveIntentOpened("chg-audit", trigger))
  assert_true(view.model.is_live_inspector_open())

  // Pinning docks the inspector and keeps it open when switching between Plan and Build.
  view.send(InspectorDockToggled)
  assert_eq(view.model.inspector_dock, Pinned)
  view.send(ActionChosen(SetPerspective(Build)))
  assert_true(view.model.is_live_inspector_open())
  assert_eq(view.model.live_inspector_item_id(), Some("chg-audit"))

  // Switching to Review closes it cleanly.
  view.send(ActionChosen(SetPerspective(Review)))
  assert_false(view.model.is_live_inspector_open())

  // Unpinning returns to Floating mode where Plan -> Build closes the floating sheet.
  view.send(ActionChosen(SetPerspective(Plan)))
  view.send(LiveIntentOpened("chg-audit", trigger))
  view.send(InspectorDockToggled)
  assert_eq(view.model.inspector_dock, Floating)
  view.send(ActionChosen(SetPerspective(Build)))
  assert_false(view.model.is_live_inspector_open())
}
