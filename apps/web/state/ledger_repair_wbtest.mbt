// Pure state transitions for private workflow ledger checks, the repair screen,
// Today action items, automatic repair notes, DigestMismatch, and undo
// (`repair-ledger-records` Task 4.2, UI-1, SAFE-1, AUTO-1).

///|
fn lr_project_id() -> @app.ProjectId {
  (try! registered_project(1, "/code/northwind")).id
}

///|
fn lr_workspace_id() -> @app.WorkspaceId {
  (try! sample_workspace(1, "ws-1", "/code/northwind", branch="main")).id
}

///|
fn lr_project() -> @app.Project {
  try! registered_project(1, "/code/northwind")
}

///|
fn lr_damaged_check(
  project : @app.ProjectId,
  last_auto_repair~ : @app.WireLedgerRepairSummary? = None,
) -> @app.WireLedgerCheck {
  let pos12 = try! @app.WireStreamPosition(12L)
  {
    project,
    records: 39,
    fault: Some(Damaged),
    findings: [
      {
        problem: DamagedRecord,
        fault: Some(Damaged),
        file: "g_links.jsonl",
        stream: Some(Links),
        line: Some(12),
        positions: Some({ first: pos12, last: pos12, }),
        reason: "the line stops in the middle of the record",
        text: Some("{\"v\":1,\"stream_version\":12,\"cut"),
        choices: [Restore, SetAside],
      },
    ],
    copies: [],
    repairs: [],
    last_auto_repair,
  }
}

///|
fn lr_clean_check(
  project : @app.ProjectId,
  last_auto_repair~ : @app.WireLedgerRepairSummary? = None,
) -> @app.WireLedgerCheck {
  {
    project,
    records: 40,
    fault: None,
    findings: [],
    copies: [],
    repairs: match last_auto_repair {
      Some(r) => [r]
      None => []
    },
    last_auto_repair,
  }
}

///|
fn lr_preview(
  project : @app.ProjectId,
  digest_hex : String,
  selected~ : @app.WireRepairDecision = SetAside(
    reason=try! @app.WireRationale("Damaged record"),
  ),
) -> @app.WireLedgerRepairPreview {
  let check_before = lr_damaged_check(project)
  let check_after = lr_clean_check(project)
  {
    project,
    recorded_as: try! @app.WireProducerRef("human:alex@acme.example"),
    preview_digest: try! @app.WirePreviewDigest("sha256:\{digest_hex}"),
    can_confirm: true,
    check_before,
    check_after,
    items: [
      {
        target: StreamLine(file="g_links.jsonl", line=12),
        finding: check_before.findings[0],
        available_options: [
          RestoreOption(
            fact_id=try! @app.WireFactId("f-12"),
            missing_values=[],
            lossless=true,
          ),
          SetAsideOption,
        ],
        selected,
        needs_explicit_choice: false,
        notes: [],
      },
    ],
    files_changed: ["streams/g_links.jsonl"],
    result: {
      active_links: [],
      links_may_count_again: true,
      outcomes: [],
      discoveries: [],
      set_aside_discoveries: [],
      records_restored: 0,
      records_set_aside: 1,
      writes_markers: true,
      warnings: [],
    },
    blockers: [],
  }
}

///|
fn lr_connected_model() -> Model {
  let p = lr_project()
  let ws = try! sample_workspace(1, "ws-1", "/code/northwind", branch="main")
  let base = TestView(strip=Home).model
  let (m1, _) = step(base, ConnectionChanged(Connected))
  let (m2, _) = step(m1, ProjectsListed([p]))
  let set = try! @app.WorkspaceSet([ws], default_id=ws.id)
  let (m3, _) = step(m2, WorkspacesListed(p.id, Populated(set)))
  m3
}

///|
test "Today shows one RepairLedger action item for damaged records and opens the repair screen" {
  let base = lr_connected_model()
  let pid = lr_project_id()
  let (with_check, _) = step(
    base,
    LedgerRepair(CheckLoaded(1, pid, Ok(Ready(check=lr_damaged_check(pid))))),
  )
  let today = with_check.today()
  assert_true(
    today.action_items
    .iter()
    .any(item => item is RepairLedger(proj, _) && proj.id == pid),
  )
  let (opened, effects) = step(with_check, LedgerRepair(OpenFromToday(pid)))
  assert_true(opened.showing_repair_screen())
  assert_true(effects.contains(FocusElementId(ledger_repair_title_id)))
  assert_true(
    effects
    .iter()
    .any(fx => fx is Call(PreviewLedgerRepair(_, req)) && req.project == pid),
  )
  // Closing returns to Home/Today and restores TodaySelection focus.
  let (closed, close_fx) = step(opened, LedgerRepair(CloseScreen))
  assert_eq(closed.strip, Home)
  assert_eq(closed.ledger_repair.screen, None)
  assert_true(close_fx.contains(Focus(TodaySelection)))
}

///|
test "repair screen handles option changes, DigestMismatch keeping choices, confirmation, and undo" {
  let base = lr_connected_model()
  let pid = lr_project_id()
  let d1 = "1111111111111111111111111111111111111111111111111111111111111111"
  let d2 = "2222222222222222222222222222222222222222222222222222222222222222"
  let (opened, open_fx) = step(base, LedgerRepair(OpenFromRoadmap(pid)))
  guard open_fx.iter().find_first(fx => fx is Call(PreviewLedgerRepair(_, _)))
    is Some(Call(PreviewLedgerRepair(req1, _))) else {
    fail("expected initial PreviewLedgerRepair call")
  }
  let (ready, _) = step(
    opened,
    LedgerRepair(PreviewLoaded(req1, Ok(Ready(preview=lr_preview(pid, d1))))),
  )
  // Change choice to Restore -> refreshes preview and retains choice.
  let target : @app.WireRepairTarget = StreamLine(file="g_links.jsonl", line=12)
  let (changed, ch_fx) = step(
    ready,
    LedgerRepair(OptionChosen(target, Restore)),
  )
  guard ch_fx.iter().find_first(fx => fx is Call(PreviewLedgerRepair(_, _)))
    is Some(Call(PreviewLedgerRepair(req2, req_body))) else {
    fail("expected refreshed PreviewLedgerRepair call")
  }
  assert_eq(req_body.choices.length(), 1)
  assert_eq(req_body.choices[0].decision, Restore)
  let (ready2, _) = step(
    changed,
    LedgerRepair(
      PreviewLoaded(
        req2,
        Ok(Ready(preview=lr_preview(pid, d1, selected=Restore))),
      ),
    ),
  )
  // Confirm -> DigestMismatch keeps choices and surfaces alert with fresh digest.
  let (confirming, c_fx) = step(ready2, LedgerRepair(ConfirmRequested))
  guard c_fx.iter().find_first(fx => fx is Call(ConfirmLedgerRepair(_, _)))
    is Some(Call(ConfirmLedgerRepair(call1, confirm_req1))) else {
    fail("expected ConfirmLedgerRepair call")
  }
  assert_eq(confirm_req1.expected_digest.to_string(), "sha256:\{d1}")
  let (refused, ref_fx) = step(
    confirming,
    LedgerRepair(
      ConfirmReplied(
        call1,
        Ok(DigestMismatch(fresh_preview=lr_preview(pid, d2, selected=Restore))),
      ),
    ),
  )
  assert_true(refused.showing_repair_screen())
  guard refused.ledger_repair.screen is Some(s) else { fail("screen closed") }
  assert_eq(s.choices.length(), 1)
  assert_eq(s.choices[0].decision, Restore)
  assert_true(s.refused_notice.unwrap_or("").contains("Nothing was repaired."))
  assert_true(ref_fx.contains(FocusElementId(ledger_repair_confirm_id)))
  // Confirm again with fresh digest d2 -> Repaired!
  let (confirming2, c_fx2) = step(refused, LedgerRepair(ConfirmRequested))
  guard c_fx2.iter().find_first(fx => fx is Call(ConfirmLedgerRepair(_, _)))
    is Some(Call(ConfirmLedgerRepair(call2, confirm_req2))) else {
    fail("expected second ConfirmLedgerRepair call")
  }
  assert_eq(confirm_req2.expected_digest.to_string(), "sha256:\{d2}")
  let repair_id = try! @app.WireRepairId("rep-99")
  let confirmed : @app.WireLedgerRepairConfirmed = {
    project: pid,
    repair: {
      repair_id,
      producer: try! @app.WireProducerRef("human:alex@acme.example"),
      recorded_at: try! @app.UnixMillis(1_766_000_000_000L),
      automatic: false,
      records_restored: 1,
      records_set_aside: 0,
      set_aside_discoveries: 0,
      copy_folder: "repairs/rep-99",
      undone_at: None,
      undone_by: None,
    },
    preview_digest: try! @app.WirePreviewDigest("sha256:\{d2}"),
    check_after: lr_clean_check(pid),
  }
  let (repaired, rep_fx) = step(
    confirming2,
    LedgerRepair(ConfirmReplied(call2, Ok(Repaired(confirmed~)))),
  )
  assert_false(repaired.showing_repair_screen())
  assert_true(rep_fx.contains(FocusElementId(ledger_repair_undo_btn_id)))
  assert_true(
    repaired.ledger_repair.banner is Some(ManualRepaired(undone=false, ..)),
  )
  // Undo -> marks banner undone and focuses Repair records button because damage returned.
  let (undoing, u_fx) = step(repaired, LedgerRepair(UndoManualRequested))
  guard u_fx.iter().find_first(fx => fx is Call(UndoLedgerRepair(_, _)))
    is Some(Call(UndoLedgerRepair(ucall, ureq))) else {
    fail("expected UndoLedgerRepair call")
  }
  assert_eq(ureq.repair_id, repair_id)
  let (undone, undo_fx) = step(
    undoing,
    LedgerRepair(
      UndoReplied(
        ucall,
        Ok(
          Undone(undone={
            project: pid,
            repair_id,
            producer: try! @app.WireProducerRef("human:alex@acme.example"),
            undone_at: try! @app.UnixMillis(1_766_000_010_000L),
            check_after: lr_damaged_check(pid),
          }),
        ),
      ),
    ),
  )
  assert_true(
    undone.ledger_repair.banner is Some(ManualRepaired(undone=true, ..)),
  )
  assert_true(undo_fx.contains(FocusElementId(ledger_repair_open_btn_id)))
}

///|
test "LedgerCheckChanged refreshes Delivery planning when AUTO-1 clears a damaged report" {
  let base = lr_connected_model()
  let pid = lr_project_id()
  let ws_ref : @app.WorkspaceRef = {
    project: pid,
    workspace: lr_workspace_id(),
  }
  let (on_delivery, _) = step(base, Roadmap(DeliveryTabChosen(RoadmapsTab)))
  let req = on_delivery.roadmap.reads[0].request
  let damaged_report : @app.PlanningReport = {
    ..plan_report(ws_ref, Private),
    ledger: Unread(fault=Damaged, reason="Line 1 is damaged."),
  }
  let (showing_damaged, _) = step(
    on_delivery,
    Roadmap(
      PlanningListed(
        ws_ref.workspace,
        Private,
        req,
        Ok(Available(damaged_report)),
      ),
    ),
  )
  let auto_summary : @app.WireLedgerRepairSummary = {
    repair_id: try! @app.WireRepairId("rep-auto-1"),
    producer: try! @app.WireProducerRef("mission-control"),
    recorded_at: try! @app.UnixMillis(1_766_000_000_000L),
    automatic: true,
    records_restored: 1,
    records_set_aside: 0,
    set_aside_discoveries: 0,
    copy_folder: "repairs/rep-auto-1",
    undone_at: None,
    undone_by: None,
  }
  let (after_push, push_fx) = step(
    showing_damaged,
    LedgerCheckChanged(lr_clean_check(pid, last_auto_repair=Some(auto_summary))),
  )
  assert_true(
    push_fx.iter().any(fx => fx is Call(ReadPlanning(_, _))),
    msg="clearing a damaged report via AUTO-1 push must re-read Delivery planning",
  )
  assert_eq(
    after_push.ledger_repair.check_of(pid).bind(c => c.last_auto_repair),
    Some(auto_summary),
  )
}

///|
test "repair_confirm_cli_command produces the exact choice, digest, producer, and reason flags" {
  let pid = lr_project_id()
  let d1 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let preview = lr_preview(pid, d1)
  let cmd = repair_confirm_cli_command("northwind", preview, "Damaged record")
  assert_true(cmd.contains("mission-control ledger repair confirm"))
  assert_true(cmd.contains("--project northwind"))
  assert_true(cmd.contains("--digest sha256:\{d1}"))
  assert_true(cmd.contains("--choice g_links.jsonl:12=set-aside"))
  assert_true(cmd.contains("--producer human:alex@acme.example"))
  assert_true(cmd.contains("--reason 'Damaged record'"))
}

///|
test "AskAgentRequested prepares editable damaged text in ReadOnly composer before Send" {
  let base = lr_connected_model()
  let pid = lr_project_id()
  let (loading, fx1) = step(base, LedgerRepair(AskAgentRequested(pid)))
  guard fx1
    .iter()
    .find_first(fx => fx is Call(PrepareRepairRecordsPrompt(_, _, _, _)))
    is Some(Call(PrepareRepairRecordsPrompt(call, _, ws, _))) else {
    fail("expected PrepareRepairRecordsPrompt RPC")
  }
  // No agent session is started before the user inspects and selects Send.
  assert_false(fx1.iter().any(fx => fx is Call(StartAgentSession(_, _))))
  let secret_text = "Damaged line with C:/Users/private/secret.txt"
  let (opened, open_fx) = step(
    loading,
    LedgerRepair(
      AgentPromptLoaded(
        call,
        pid,
        ws,
        Ok(
          Ready(draft={
            project: pid,
            workspace: ws,
            target_label: "Damaged private records of Northwind",
            prompt: secret_text,
            ledger_damaged: true,
          }),
        ),
      ),
    ),
  )
  assert_true(opened.agents.open)
  assert_eq(opened.agents.composer.action, RepairRecords)
  assert_eq(opened.agents.composer.mutation_policy, ReadOnly)
  assert_eq(opened.agents.composer.prompt, secret_text)
  assert_false(AgentAuthoringAction::all().contains(RepairRecords))
  // Even on cold Home/Today (`open_place == NoRoute`), the composer resolves
  // the repair target's workspace, loads providers, and starts a session with
  // the user's edited (redacted) prompt!
  assert_true(opened.active_agent_workspace_id() is Some(_))
  assert_true(open_fx.iter().any(fx => fx is Call(ListAgentProviders(_, _))))
  // Policy stays locked to ReadOnly even if a caller attempts WorkspaceWrite.
  let (still_ro, _) = step(opened, AgentComposerPolicySelected(WorkspaceWrite))
  assert_eq(still_ro.agents.composer.mutation_policy, ReadOnly)
  // User redacts the secret path and submits -> starts session with redacted prompt.
  let (edited, _) = step(
    still_ro,
    AgentComposerPromptTyped("Damaged line with [redacted]"),
  )
  let with_provider = {
    ..edited,
    agents: {
      ..edited.agents,
      providers: [
        {
          id: "claude",
          display_name: "Claude Code",
          availability: Available(version="1.0.0"),
          declared_capabilities: {
            can_resume: true,
            structured_output: true,
            stream_granularity: TokenDeltas,
            allowed_mutations: [ReadOnly],
          },
          effective_allowed_mutations: [ReadOnly],
          is_default: true,
          models: [],
          default_efforts: [],
          is_preferred: true,
        },
      ],
      composer: { ..edited.agents.composer, provider_id: Some("claude"), },
    },
  }
  let (submitted, start_fx) = step(with_provider, AgentStartSubmitted)
  assert_eq(submitted.agents.composer.validation_error, None)
  guard start_fx.iter().find_first(fx => fx is Call(StartAgentSession(_, _)))
    is Some(Call(StartAgentSession(_, start_req))) else {
    fail("expected StartAgentSession RPC from cold Today")
  }
  assert_eq(start_req.prompt, "Damaged line with [redacted]")
  assert_eq(start_req.action, Some("repair-records"))
  assert_eq(start_req.mutation_policy, Some(ReadOnly))
}

///|
test "SuggestionApplyRequested updates suggestion card status and refreshes Delivery" {
  let base = lr_connected_model()
  let pid = lr_project_id()
  let (on_delivery, _) = step(base, Roadmap(DeliveryTabChosen(RoadmapsTab)))
  let key : RepairSuggestionKey = {
    session_id: "s-1",
    turn_id: "t-1",
    index: 0,
  }
  let (saving, fx1) = step(
    on_delivery,
    LedgerRepair(SuggestionApplyRequested(key, pid)),
  )
  assert_eq(saving.ledger_repair.suggestion_status(key), Saving)
  guard fx1.iter().find_first(fx => fx is Call(ApplyRepairSuggestion(_, _)))
    is Some(Call(ApplyRepairSuggestion(call, req))) else {
    fail("expected ApplyRepairSuggestion RPC")
  }
  assert_eq(req.session_id, "s-1")
  assert_eq(req.turn_id, "t-1")
  assert_eq(req.suggestion_index, 0)
  let (done, fx2) = step(
    saving,
    LedgerRepair(
      SuggestionApplied(call, Ok(Applied(summary="Added link repair-1."))),
    ),
  )
  assert_eq(
    done.ledger_repair.suggestion_status(key),
    Added("Added link repair-1."),
  )
  assert_true(fx2.iter().any(fx => fx is Call(ReadPlanning(_, _))))
}

///|
test "repair_confirm_cli_command emits valid CLI tokens for remove-line, correct-line, explicit leave, and force-set-aside" {
  let pid = lr_project_id()
  let d1 = "3333333333333333333333333333333333333333333333333333333333333333"
  let reason = try! @app.WireRationale("Damaged record")
  let t1 : @app.WireRepairTarget = StreamLine(file="g_links.jsonl", line=2)
  let t2 : @app.WireRepairTarget = StreamLine(file="g_links.jsonl", line=3)
  let t3 : @app.WireRepairTarget = StreamLine(file="g_links.jsonl", line=4)
  let t4 : @app.WireRepairTarget = StreamLine(file="g_links.jsonl", line=5)
  let base_preview = lr_preview(pid, d1)
  let finding = base_preview.items[0].finding
  let preview : @app.WireLedgerRepairPreview = {
    ..base_preview,
    items: [
      {
        target: t1,
        finding,
        available_options: [RemoveLineOption],
        selected: RemoveLine,
        needs_explicit_choice: false,
        notes: [],
      },
      {
        target: t2,
        finding,
        available_options: [CorrectLineOption],
        selected: CorrectLine,
        needs_explicit_choice: false,
        notes: [],
      },
      {
        target: t3,
        finding,
        available_options: [SetAsideOption, LeaveUnchangedOption],
        selected: LeaveUnchanged,
        needs_explicit_choice: false,
        notes: [],
      },
      {
        target: t4,
        finding,
        available_options: [SetAsideOption],
        selected: SetAside(reason~),
        needs_explicit_choice: false,
        notes: [],
      },
    ],
  }
  let choices : ReadOnlyArray[@app.WireRepairSelection] = [
    { target: t3, decision: LeaveUnchanged, treat_newer_as_damaged: false, },
    { target: t4, decision: SetAside(reason~), treat_newer_as_damaged: true, },
  ]
  let cmd = repair_confirm_cli_command("Northwind", preview, "Check", choices~)
  assert_true(cmd.contains("--choice g_links.jsonl:2=remove-line"), msg=cmd)
  assert_true(cmd.contains("--choice g_links.jsonl:3=correct-line"), msg=cmd)
  assert_true(cmd.contains("--choice g_links.jsonl:4=leave"), msg=cmd)
  assert_true(cmd.contains("--choice g_links.jsonl:5=force-set-aside"), msg=cmd)
}

///|
test "failed preview refresh marks preview stale and blocks confirmation; stale CheckLoaded never overwrites newer push" {
  let base = lr_connected_model()
  let pid = lr_project_id()
  let d1 = "4444444444444444444444444444444444444444444444444444444444444444"
  let (opened, open_fx) = step(base, LedgerRepair(OpenFromRoadmap(pid)))
  guard open_fx.iter().find_first(fx => fx is Call(PreviewLedgerRepair(_, _)))
    is Some(Call(PreviewLedgerRepair(req1, _))) else {
    fail("expected preview call")
  }
  let (ready, _) = step(
    opened,
    LedgerRepair(PreviewLoaded(req1, Ok(Ready(preview=lr_preview(pid, d1))))),
  )
  let target : @app.WireRepairTarget = StreamLine(file="g_links.jsonl", line=12)
  let (refreshing, ch_fx) = step(
    ready,
    LedgerRepair(OptionChosen(target, Restore)),
  )
  guard ch_fx.iter().find_first(fx => fx is Call(PreviewLedgerRepair(_, _)))
    is Some(Call(PreviewLedgerRepair(req2, _))) else {
    fail("expected refreshed preview call")
  }
  let (failed_refresh, _) = step(
    refreshing,
    LedgerRepair(PreviewLoaded(req2, Err("disconnected"))),
  )
  guard failed_refresh.ledger_repair.screen is Some(s) else {
    fail("expected repair screen")
  }
  assert_true(s.preview_stale)
  let (_, confirm_fx) = step(failed_refresh, LedgerRepair(ConfirmRequested))
  assert_false(
    confirm_fx.iter().any(fx => fx is Call(ConfirmLedgerRepair(_, _))),
  )

  // Stale CheckLoaded (gen 1) must not overwrite a newer pushed check.
  let clean_check : @app.WireLedgerCheck = {
    ..lr_damaged_check(pid),
    fault: None,
    findings: [],
  }
  let (after_push, _) = step(base, LedgerCheckChanged(clean_check))
  let (after_stale, _) = step(
    after_push,
    LedgerRepair(CheckLoaded(0, pid, Ok(Ready(check=lr_damaged_check(pid))))),
  )
  assert_eq(after_stale.ledger_repair.check_of(pid), Some(clean_check))
}
