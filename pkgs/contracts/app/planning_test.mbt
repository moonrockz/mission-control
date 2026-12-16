///|
/// A reply with each optional field, as its JSON text.
let planning_reply_text : String =
  #|{"Available":{"workspace":{"project":"urn:mc:proj:plans-11223344","workspace":"urn:mc:ws:plans-11223344"},"scope":"Published","today":"2027-02-01","ledger":{"Read":{"missing":["one record"],"shared_has_records":false}},"roadmaps":[{"document":{"title":"Q1","name":"kb:/q1.md","bundle_label":"kb","document_path":"/q1.md","owner":"Product team"},"entries":[{"milestone":{"path":"/beta.md","target":{"title":"Beta","name":"kb:/beta.md","bundle_label":"kb","document_path":"/beta.md","archived":false}},"confidence":"high"},{"milestone":{"path":"/gone.md"}}]}],"milestones":[{"document":{"title":"Beta","name":"kb:/beta.md","bundle_label":"kb","document_path":"/beta.md","declared_type":{"iri":"https://acme.example/terms#Gate","label":"Release Gate"}},"conditions":["One team uses it."],"products":[{"path":"/product.md"}],"roadmaps":["kb:/q1.md"],"status":"reached","work":{"Counted":{"efforts":[{"id":"intake","kind":"Campaign","title":"Intake"},{"id":"triage","kind":"Epic"}],"work_items":2,"pull_requests":3,"merged_pull_requests":1}},"id":"beta","target":"2027-01","workstream":{"path":"/stream.md"},"outcome":{"status":"Achieved","producer":"pm:alex","recorded_at":"1801440000000","summary":"Done"}}],"workstreams":[{"title":"Care","work":{"Unknown":"The ledger is damaged."},"id":"care","kind":"Workstream"}],"subtypes":[{"declared":{"iri":"https://acme.example/terms#Gate","label":"Release Gate"},"builtin":"Milestone"}],"problems":["shared: not found"]}}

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
  let unread : @app.PlanningLedger = Unread("damaged")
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
