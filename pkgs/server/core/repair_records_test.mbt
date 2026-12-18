///|
test "repair_records prompt includes damaged text, surrounding records, and work; context omits raw damaged text" {
  let project = @app.ProjectId("urn:mc:proj:demo-12345678")
  let known : Array[@core.RepairKnownEntity] = [
    {
      entity: WorkItem(project~, work_item_id=@app.WireWorkItemKey("bead-153")),
      label: "Issue 153",
      source: Some("Work item"),
    },
    {
      entity: Milestone(
        project~,
        milestone_id=@app.WireMilestoneId("traceable-intake"),
      ),
      label: "Traceable intake",
      source: Some("Milestone"),
    },
  ]
  let snippets : Array[@core.RepairDamagedSnippet] = [
    {
      label: "Links, record 12",
      status: Damaged,
      readable_text: "{\"path\":\"C:/Users/private/secret\",\"work\":\"bead-153\"}",
      surrounding_before: ["record 11: link l-11 -> milestone:traceable-intake"],
      surrounding_after: ["record 13: link l-13 -> milestone:traceable-intake"],
    },
  ]
  let prompt = @core.build_repair_records_prompt(
    project_title="Northwind",
    snippets=snippets[:],
    known_entities=known[:],
    ledger_damaged=true,
  )
  assert_true(prompt.contains("C:/Users/private/secret"))
  assert_true(prompt.contains("record 11: link l-11"))
  assert_true(prompt.contains("record 13: link l-13"))
  assert_true(prompt.contains("work:bead-153"))
  assert_true(prompt.contains("milestone:traceable-intake"))

  // System context MUST NOT leak raw damaged text (user redactions stay redacted).
  let ctx = @core.repair_records_context(
    project_title="Northwind",
    ledger_damaged=true,
    known_entities=known[:],
    active_links=[],
    declared_effort_kinds=["Platform Stream"],
  )
  assert_false(ctx.contains("C:/Users/private/secret"))
  assert_false(ctx.contains("FeaturePush"))
  assert_true(ctx.contains("Platform Stream"))
  assert_true(ctx.contains("NEVER suggest a milestone result"))
  assert_true(ctx.contains("work:bead-153"))
  assert_true(ctx.contains("milestone:traceable-intake"))
}

///|
test "read_repair_records_answer accepts valid effort/link/withdrawal and rejects invented refs and milestone results" {
  let project = @app.ProjectId("urn:mc:proj:demo-12345678")
  let work_153 : @app.WireLedgerEntityRef = WorkItem(
    project~,
    work_item_id=@app.WireWorkItemKey("bead-153"),
  )
  let ms_intake : @app.WireLedgerEntityRef = Milestone(
    project~,
    milestone_id=@app.WireMilestoneId("traceable-intake"),
  )
  let active_link_id = @app.WireLinkId("l-10")
  let known : Array[@core.RepairKnownEntity] = [
    { entity: work_153, label: "Issue 153", source: Some("Work item"), },
    { entity: ms_intake, label: "Traceable intake", source: Some("Milestone"), },
  ]
  let active_links : Array[@core.RepairActiveLink] = [
    {
      link_id: active_link_id,
      from_ref: work_153,
      to_ref: ms_intake,
      relation: ExecutesFor,
      summary: "work:bead-153 --ExecutesFor--> milestone:traceable-intake",
    },
  ]
  let answer =
    #|Record 12 looks like a link from issue 153 to traceable-intake. Record 15 looks like a milestone result, so record that in the milestone form instead.
    #|
    #|```repair-suggestions
    #|[
    #|  {"action":"add_link","from":"work:bead-153","to":"milestone:traceable-intake","relation":"contributes-to","damaged_record":"Links, record 12","reason":"Records 11 and 13 link to traceable-intake."},
    #|  {"action":"register_effort","effort_kind":"Campaign","title":"Intake hardening","damaged_record":"Links, record 9","reason":"Readable half named Intake hardening."},
    #|  {"action":"withdraw_link","link_id":"l-10","damaged_record":"Links, record 14","reason":"Readable half withdrew l-10."},
    #|  {"action":"add_link","from":"work:invented-999","to":"milestone:traceable-intake","relation":"contributes-to","damaged_record":"Links, record 12","reason":"Invented item."},
    #|  {"action":"record_outcome","milestone":"milestone:traceable-intake","status":"Achieved","damaged_record":"Links, record 15","reason":"Milestone result must be rejected."},
    #|  {"action":"add_link","from":"work:bead-153","to":"milestone:traceable-intake","relation":"executes-for","damaged_record":"Links, record 16","reason":"Duplicate of active link l-10."},
    #|  {"action":"withdraw_link","link_id":"l-missing","damaged_record":"Links, record 17","reason":"Unknown link."}
    #|]
    #|```
  let (prose, out) = @core.read_repair_records_answer(
    answer,
    project~,
    ledger_damaged=true,
    agent_name="claude",
    known_entities=known[:],
    active_links=active_links[:],
    writable_milestones=["traceable-intake"],
  )
  assert_true(prose.contains("milestone form"))
  assert_false(prose.contains("repair-suggestions"))
  assert_true(out.ledger_damaged)
  assert_eq(out.agent_name, "claude")
  assert_eq(out.suggestions.length(), 3)
  assert_eq(out.removed, 4)
  assert_false(out.unreadable)
}

///|
test "read_repair_records_answer enforces ledger milestone rules, effort kinds, canonical self-links, provenance, and duplicate counts" {
  let project = @app.ProjectId("urn:mc:proj:demo-12345678")
  let work_1 : @app.WireLedgerEntityRef = WorkItem(
    project~,
    work_item_id=@app.WireWorkItemKey("bead-1"),
  )
  let run_1 : @app.WireLedgerEntityRef = LiveRun(
    project~,
    run_id=@app.LiveRunId("run-1"),
  )
  let eff_cap : @app.WireLedgerEntityRef = Effort(
    project~,
    effort_kind=@app.WireEffortKind::of_text("campaign"),
    effort_id=@app.WireEffortId("alpha"),
  )
  let eff_low : @app.WireLedgerEntityRef = Effort(
    project~,
    effort_kind=Campaign,
    effort_id=@app.WireEffortId("alpha"),
  )
  let ms_open : @app.WireLedgerEntityRef = Milestone(
    project~,
    milestone_id=@app.WireMilestoneId("open-ms"),
  )
  let ms_arch : @app.WireLedgerEntityRef = Milestone(
    project~,
    milestone_id=@app.WireMilestoneId("archived-ms"),
  )
  let known : Array[@core.RepairKnownEntity] = [
    { entity: work_1, label: "Issue 1", source: Some("Work item"), },
    { entity: run_1, label: "Run 1", source: Some("Run"), },
    { entity: eff_cap, label: "Alpha", source: Some("Campaign"), },
    { entity: eff_low, label: "Alpha", source: Some("Campaign"), },
    { entity: ms_open, label: "Open milestone", source: Some("Milestone"), },
    { entity: ms_arch, label: "Archived milestone", source: Some("Milestone"), },
  ]
  let answer =
    #|Suggestions checked strictly.
    #|
    #|```repair-suggestions
    #|[
    #|  {"action":"register_effort","effort_kind":"Platform Stream","title":"Core stream","damaged_record":"Links, record 2","reason":"Declared RDF effort subclass."},
    #|  {"action":"register_effort","effort_kind":"Platform Stream","title":"Core stream","damaged_record":"Links, record 2","reason":"Duplicate effort suggestion must increment removed."},
    #|  {"action":"register_effort","effort_kind":"FeaturePush","title":"Old push","damaged_record":"Links, record 3","reason":"New feature push must be rejected."},
    #|  {"action":"add_link","from":"milestone:open-ms","to":"work:bead-1","relation":"contributes-to","damaged_record":"Links, record 4","reason":"Milestone cannot be source."},
    #|  {"action":"add_link","from":"work:bead-1","to":"milestone:open-ms","relation":"executes-for","damaged_record":"Links, record 5","reason":"Wrong relation to milestone."},
    #|  {"action":"add_link","from":"run:run-1","to":"milestone:open-ms","relation":"contributes-to","damaged_record":"Links, record 6","reason":"Run cannot link directly to milestone."},
    #|  {"action":"add_link","from":"work:bead-1","to":"milestone:archived-ms","relation":"contributes-to","damaged_record":"Links, record 7","reason":"Archived milestone is not writable."},
    #|  {"action":"add_link","from":"effort:campaign:alpha","to":"effort:Campaign:alpha","relation":"contributes-to","damaged_record":"Links, record 8","reason":"Case-variant self-link must be rejected."},
    #|  {"action":"add_link","from":"work:bead-1","to":"milestone:open-ms","relation":"contributes-to","reason":"Missing damaged_record must be rejected."}
    #|]
    #|```
  let (_, out) = @core.read_repair_records_answer(
    answer,
    project~,
    ledger_damaged=false,
    agent_name="claude",
    known_entities=known[:],
    active_links=[],
    declared_effort_kinds=["Platform Stream"],
    writable_milestones=["open-ms"],
  )
  assert_eq(out.suggestions.length(), 1)
  guard out.suggestions[0] is RegisterEffort(effort_kind~, ..) &&
    effort_kind.label() == "Platform Stream" else {
    fail("expected declared RDF effort kind")
  }
  assert_eq(out.removed, 8)
}

///|
test "repair_suggestion_rationale always names both damaged record and agent within 1024 chars" {
  let long_reason = String::make(1200, 'a')
  let rat = @core.repair_suggestion_rationale(
    reason=long_reason,
    damaged_record="Links, record 12",
    agent_name="claude",
  )
  let text = rat.to_string()
  assert_true(text.length() <= 1024)
  assert_true(text.contains("Links, record 12"))
  assert_true(text.contains("claude"))
}
