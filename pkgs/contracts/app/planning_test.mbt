///|
/// A reply with each optional field, as its JSON text.
let planning_reply_text : String =
  #|{"Available":{"workspace":{"project":"urn:mc:proj:plans-11223344","workspace":"urn:mc:ws:plans-11223344"},"scope":"Published","today":"2027-02-01","ledger":{"Read":{"missing":["one record"],"shared_has_records":false,"set_aside_records":0,"set_aside_discoveries":0}},"roadmaps":[{"document":{"title":"Q1","name":"kb:/q1.md","bundle_label":"kb","document_path":"/q1.md","owner":"Product team"},"entries":[{"milestone":{"path":"/beta.md","target":{"title":"Beta","name":"kb:/beta.md","bundle_label":"kb","document_path":"/beta.md","archived":false}},"confidence":"high"},{"milestone":{"path":"/gone.md"}}]}],"milestones":[{"document":{"title":"Beta","name":"kb:/beta.md","bundle_label":"kb","document_path":"/beta.md","declared_type":{"iri":"https://acme.example/terms#Gate","label":"Release Gate"}},"conditions":["One team uses it."],"products":[{"path":"/product.md"}],"roadmaps":["kb:/q1.md"],"status":"reached","work":{"Counted":{"efforts":[{"id":"intake","kind":"Campaign","title":"Intake"},{"id":"triage","kind":"Epic"}],"work_items":2,"pull_requests":3,"merged_pull_requests":1}},"id":"beta","target":"2027-01","workstream":{"path":"/stream.md"},"outcome":{"status":"Achieved","producer":"pm:alex","recorded_at":"1801440000000","summary":"Done"}}],"workstreams":[{"title":"Care","work":{"Unknown":"The ledger is damaged."},"id":"care","kind":"Workstream"}],"subtypes":[{"declared":{"iri":"https://acme.example/terms#Gate","label":"Release Gate"},"builtin":"Milestone"}],"problems":["shared: not found"]}}

///|
test "the planning reply reads back as the same JSON" {
  let json = @json.parse(planning_reply_text)
  let reply : @app.WorkspacePlanning = @json.from_json(json)
  assert_eq(reply.to_json(), json)
  guard reply is Available(report) else { fail("not available") }
  assert_eq(
    report.milestone_of(report.roadmaps[0].entries[0].milestone),
    Some(report.milestones[0]),
  )
  assert_eq(report.milestone_of(report.roadmaps[0].entries[1].milestone), None)
  assert_eq(report.roadmaps[0].entries[1].milestone.label(), "/gone.md")
  let refused : @app.WorkspacePlanning = Unavailable("no folder")
  assert_eq(@json.from_json(refused.to_json()), refused)
  let unread : @app.PlanningLedger = Unread(
    fault=Damaged,
    reason="Record 3 is damaged.",
  )
  assert_eq(@json.from_json(unread.to_json()), unread)
}

///|
test "a planning request without a scope uses the private one" {
  let request : @app.ListPlanningRequest = @json.from_json({
    "workspace": {
      "project": "urn:mc:proj:plans-11223344",
      "workspace": "urn:mc:ws:plans-11223344",
    },
  })
  assert_eq(request.scope, Private)
  assert_eq(@json.from_json(request.to_json()), request)
}

///|
test "a planning reply with a negative count is refused" {
  let text = planning_reply_text.replace(
    old="\"work_items\":2",
    new="\"work_items\":-2",
  )
  let reply : Result[@app.WorkspacePlanning, Error] = Ok(
    @json.from_json(@json.parse(text)),
  ) catch {
    error => Err(error)
  }
  assert_true(reply is Err(_))
}

///|
test "the requests and the replies of the planning links read back" {
  let project = @app.ProjectId("urn:mc:proj:plans-11223344")
  let workspace : @app.WorkspaceRef = {
    project,
    workspace: @app.WorkspaceId("urn:mc:ws:plans-11223344"),
  }
  let milestone_id = @app.WireMilestoneId("beta")
  let work : @app.WireLedgerEntityRef = WorkItem(
    project~,
    work_item_id=@app.WireWorkItemKey("bead-1"),
  )
  let link = @app.WireLinkId("l-1")
  let change : @app.ChangeMilestoneWorkRequest = {
    workspace,
    milestone_id,
    add: [work],
    remove: [link],
    new_campaign: Some(@app.WireDiscoveryTitle("Intake")),
    rationale: @app.WireRationale("Part of the target"),
  }
  assert_eq(change.size(), 3)
  assert_eq(@json.from_json(change.to_json()), change)
  let empty = { ..change, add: [], remove: [], new_campaign: None, }
  assert_eq(empty.size(), 0)
  assert_eq(@json.from_json(empty.to_json()), empty)
  let changed : @app.ChangeMilestoneWorkReply = Changed({
    added: [link],
    removed: [work],
  })
  assert_eq(@json.from_json(changed.to_json()), changed)
  let refused : @app.ChangeMilestoneWorkReply = Refused("no")
  assert_eq(@json.from_json(refused.to_json()), refused)
  let ready : @app.MilestoneWorkReply = Ready({
    milestone_id,
    recorded_as: "human:alex@acme.example",
    candidates: [
      {
        entity: work,
        title: None,
        source: None,
        url: None,
        links: [link],
        other_milestones: [],
      },
      {
        entity: work,
        title: Some("One issue"),
        source: Some("GitHub issue"),
        url: Some("https://github.com/acme/platform/issues/7"),
        links: [],
        other_milestones: [milestone_id],
      },
    ],
    missing: ["GitHub: not available"],
  })
  assert_eq(@json.from_json(ready.to_json()), ready)
  guard ready is Ready(list) else { fail("not ready") }
  assert_eq(list.candidates[0].label(), "bead-1")
  assert_true(list.candidates[0].is_linked())
  assert_eq(list.candidates[1].label(), "One issue")
  assert_false(list.candidates[1].is_linked())
  let result : @app.RecordMilestoneResultRequest = {
    workspace,
    milestone_id,
    status: Achieved,
    summary: @app.WireRationale("One team uses it"),
  }
  assert_eq(@json.from_json(result.to_json()), result)
}

///|
test "a result without a summary is refused" {
  let request : Result[@app.RecordMilestoneResultRequest, Error] = Ok(
    @json.from_json({
      "workspace": {
        "project": "urn:mc:proj:plans-11223344",
        "workspace": "urn:mc:ws:plans-11223344",
      },
      "milestone_id": "beta",
      "status": "Achieved",
      "summary": "  ",
    }),
  ) catch {
    error => Err(error)
  }
  assert_true(request is Err(_))
}
