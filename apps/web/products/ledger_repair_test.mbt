// Pure view tests for the repair screen and Roadmap ledger repair states
// (`repair-ledger-records` Task 4.2, UI-1).

///|
fn repair_view_test_project() -> @app.ProjectId {
  try! @app.ProjectId("urn:mc:proj:p-00000001")
}

///|
fn repair_view_damaged_check(project : @app.ProjectId) -> @app.WireLedgerCheck {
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
        choices: [SetAside],
      },
    ],
    copies: [],
    repairs: [],
    last_auto_repair: None,
  }
}

///|
fn repair_view_preview(
  project : @app.ProjectId,
) -> @app.WireLedgerRepairPreview {
  let check_before = repair_view_damaged_check(project)
  let check_after : @app.WireLedgerCheck = {
    project,
    records: 39,
    fault: None,
    findings: [],
    copies: [],
    repairs: [],
    last_auto_repair: None,
  }
  {
    project,
    recorded_as: try! @app.WireProducerRef("human:alex@acme.example"),
    preview_digest: try! @app.WirePreviewDigest(
      "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    ),
    can_confirm: true,
    check_before,
    check_after,
    items: [
      {
        target: StreamLine(file="g_links.jsonl", line=12),
        finding: check_before.findings[0],
        available_options: [SetAsideOption],
        selected: SetAside(reason=try! @app.WireRationale("Damaged record")),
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
test "Roadmap shows Repair records on damage, Undo on AUTO-1, and no repair button on NewerVersion" {
  let pid = repair_view_test_project()
  let damaged = roadmap_html(
    roadmap_report(
      [
        roadmap_milestone(
          "Beta",
          Some("beta"),
          "/beta.md",
          status=Unknown,
          work=Unknown("Record 12 is damaged."),
        ),
      ],
      ledger=Unread(fault=Damaged, reason="Record 12 is damaged."),
    ),
  )
  assert_true(damaged.contains("id=\"\{@state.ledger_repair_open_btn_id}\""))
  assert_true(damaged.contains("Repair records"))

  let newer = roadmap_html(
    roadmap_report(
      [
        roadmap_milestone(
          "Beta",
          Some("beta"),
          "/beta.md",
          status=Unknown,
          work=Unknown("Record 5 may be newer."),
        ),
      ],
      ledger=Unread(fault=NewerVersion, reason="Record 5 may be newer."),
    ),
  )
  assert_true(
    newer.contains("Update Mission Control to see the work and the results."),
  )
  assert_true(newer.contains("No record is damaged."))
  assert_true(newer.contains("The update did not help"))
  assert_false(newer.contains("id=\"\{@state.ledger_repair_open_btn_id}\""))

  // Automatic repair note with Undo.
  let start = products_test_model(Unavailable("not used"))
  let shown = @state.step(start, ActionChosen(SetProductsMode(Roadmap))).0
  let report = roadmap_report([
    roadmap_milestone("Beta", Some("beta"), "/beta.md"),
  ])
  let mut model = shown
  for read in shown.roadmap.reads {
    model = @state.step(
        model,
        Roadmap(
          PlanningListed(
            read.workspace,
            read.scope,
            read.request,
            Ok(Available(report)),
          ),
        ),
      ).0
  }
  let auto_check : @app.WireLedgerCheck = {
    project: pid,
    records: 10,
    fault: None,
    findings: [],
    copies: [],
    repairs: [],
    last_auto_repair: Some({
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
    }),
  }
  model = @state.step(model, LedgerCheckChanged(auto_check)).0
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let auto_html = @products.roadmap_view(model, emit).render_to_string()
  assert_true(
    auto_html.contains(
      "Mission Control restored 1 damaged record from the shared records. Nothing was lost.",
    ),
  )
  assert_true(
    auto_html.contains("id=\"\{@state.ledger_repair_auto_undo_btn_id}\""),
  )
}

///|
test "Repair screen renders damaged records, choices, After the repair, Why, CLI command, and Refused alert" {
  let pid = repair_view_test_project()
  let start = products_test_model(Unavailable("not used"))
  let shown = @state.step(start, ActionChosen(SetProductsMode(Roadmap))).0
  let (opened, open_fx) = @state.step(shown, LedgerRepair(OpenFromRoadmap(pid)))
  guard open_fx.iter().find_first(fx => fx is Call(PreviewLedgerRepair(_, _)))
    is Some(Call(PreviewLedgerRepair(req, _))) else {
    fail("expected PreviewLedgerRepair")
  }
  let preview = repair_view_preview(pid)
  let (ready, _) = @state.step(
    opened,
    LedgerRepair(PreviewLoaded(req, Ok(Ready(preview~)))),
  )
  let emit : @cmd.Emit[@state.Msg] = @cmd.Emit(_ => @cmd.none)
  let html = @products.roadmap_view(ready, emit).render_to_string()
  for
    expected in [
      "Repair records", "1 of 40 private records is damaged", "Links, record 12",
      "Set it aside", "After the repair", "Find what was lost with an agent", "Earlier versions of Mission Control",
      "Recorded as alex@acme.example", "Use the terminal", "mission-control ledger repair confirm",
      "Repair 1 record",
    ] {
    assert_true(html.contains(expected), msg=expected)
  }
  // DigestMismatch alert appears with role="alert".
  let (confirming, c_fx) = @state.step(ready, LedgerRepair(ConfirmRequested))
  guard c_fx.iter().find_first(fx => fx is Call(ConfirmLedgerRepair(_, _)))
    is Some(Call(ConfirmLedgerRepair(call, _))) else {
    fail("expected ConfirmLedgerRepair")
  }
  let (refused, _) = @state.step(
    confirming,
    LedgerRepair(
      ConfirmReplied(call, Ok(DigestMismatch(fresh_preview=preview))),
    ),
  )
  let refused_html = @products.roadmap_view(refused, emit).render_to_string()
  assert_true(refused_html.contains("role=\"alert\""))
  assert_true(refused_html.contains("Nothing was repaired."))
}
