///|
test "repair agent wire contracts round-trip through JSON" {
  let project = @app.ProjectId("urn:mc:proj:demo-12345678")
  let workspace : @app.WorkspaceRef = {
    project,
    workspace: @app.WorkspaceId("urn:mc:ws:demo-12345678"),
  }
  let prep_req : @app.PrepareRepairRecordsPromptRequest = {
    project,
    workspace: Some(workspace),
  }
  assert_eq(@json.from_json(prep_req.to_json()), prep_req)

  let prep_reply : @app.PrepareRepairRecordsPromptReply = Ready(draft={
    project,
    workspace: Some(workspace),
    target_label: "Damaged private records of demo",
    prompt: "Links, record 2: truncated",
    ledger_damaged: true,
  })
  assert_eq(@json.from_json(prep_reply.to_json()), prep_reply)

  let add_link : @app.RepairLedgerSuggestion = AddLink(
    from_ref=WorkItem(project~, work_item_id=@app.WireWorkItemKey("bead-153")),
    to_ref=Milestone(
      project~,
      milestone_id=@app.WireMilestoneId("traceable-intake"),
    ),
    relation=ContributesTo,
    from_label="bead-153",
    to_label="traceable-intake",
    damaged_record="Links, record 12",
    reason="Records 11 and 13 target traceable-intake.",
  )
  let reg_effort : @app.RepairLedgerSuggestion = RegisterEffort(
    effort_kind=Campaign,
    title=@app.WireDiscoveryTitle("Intake hardening"),
    damaged_record="Links, record 9",
    reason="Readable half named Intake hardening.",
  )
  let withdraw : @app.RepairLedgerSuggestion = WithdrawLink(
    link_id=@app.WireLinkId("l-7"),
    link_summary="work:bead-7 --ContributesTo--> milestone:m-1",
    damaged_record="Links, record 14",
    reason="Readable half withdrew l-7.",
  )
  let suggestions : @app.RepairRecordsSuggestions = {
    project,
    ledger_damaged: false,
    agent_name: "claude",
    suggestions: [add_link, reg_effort, withdraw],
    removed: 2,
    unreadable: false,
  }
  assert_eq(@json.from_json(suggestions.to_json()), suggestions)

  let apply_req : @app.ApplyRepairSuggestionRequest = {
    project,
    workspace: Some(workspace),
    session_id: "sess-1",
    turn_id: "turn-1",
    suggestion_index: 0,
  }
  assert_eq(@json.from_json(apply_req.to_json()), apply_req)

  let applied : @app.ApplyRepairSuggestionReply = Applied(
    summary="Added link l-1 to milestone traceable-intake.",
  )
  assert_eq(@json.from_json(applied.to_json()), applied)
  let refused : @app.ApplyRepairSuggestionReply = Refused(
    reason="Confirm the repair first before adding this record.",
  )
  assert_eq(@json.from_json(refused.to_json()), refused)
}

///|
test "split_repair_answer separates prose and repair-suggestions blocks" {
  let answer =
    #|Record 12 looks like a link from issue 153 to traceable-intake.
    #|
    #|```repair-suggestions
    #|[{"action":"add_link","from":"work:bead-153","to":"milestone:traceable-intake","relation":"contributes-to","damaged_record":"Links, record 12","reason":"Surrounding records link to traceable-intake."}]
    #|```
  let (prose, blocks) = @app.split_repair_answer(answer)
  assert_eq(
    prose, "Record 12 looks like a link from issue 153 to traceable-intake.",
  )
  assert_eq(blocks.length(), 1)
  assert_true(blocks[0].contains("\"add_link\""))

  // Unclosed streaming block stays hidden from prose.
  let partial = "Checking record 12.\n```repair-suggestions\n[{\"action\":\"add_link\""
  let (partial_prose, partial_blocks) = @app.split_repair_answer(partial)
  assert_eq(partial_prose, "Checking record 12.")
  assert_eq(partial_blocks.length(), 1)
}
