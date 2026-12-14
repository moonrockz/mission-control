///|
test "native_requirement_of_view and native_scenario_of_view project native concepts with fallback scenario names and ignore bundle facts" {
  // 1. Native Requirement concept with EARS sentence and embedded Scenario
  let req_src = [
      "---", "type: Requirement", "capability: billing", "requirement: Charge card",
      "---", "", "WHEN a payment is confirmed, the gateway SHALL charge the card.",
      "", "#### Scenario: Embedded check", "- **WHEN** amount is 10", "- **THEN** charge succeeds",
      "",
    ].join("\n") +
    "\n"
  let req_doc = @text.document_text(req_src)
  let req_subj = test_task_subject("reqs/charge.md")
  let req_outline = @markdown.MarkdownProvider().outline(req_doc)
  let req_profile = @openspec.OpenSpecProfile()
  let req_classifiers = req_profile
    .classifiers()
    .map(c => (c, @view.FactOrigin::BuiltIn))
  let req_view = @view.build_view(
    subject=req_subj,
    text=req_doc,
    outline=req_outline,
    metadata_facts=[
      (
        @view.Fact(
          target=Whole,
          key=@view.FactKey::type_key(),
          value="Requirement",
        ),
        @view.FactOrigin::OfResource,
      ),
    ],
    classifiers=req_classifiers[:],
  )
  let req = @openspec.native_requirement_of_view(
    req_view,
    req_doc,
    name=@openspec.RequirementName("Charge card"),
    line=4,
  )
  assert_eq(req.name.to_string(), "Charge card")
  assert_eq(req.line, 4)
  assert_eq(req.sentences.length(), 1)
  assert_eq(req.sentence_diagnostics.length(), 0)
  assert_eq(req.scenarios.length(), 1)
  assert_eq(req.scenarios[0].name, "Embedded check")
  assert_eq(req.scenarios[0].when_, ["amount is 10"])
  assert_eq(req.scenarios[0].then_, ["charge succeeds"])

  // 2. Native Scenario concept `reqs/fallback.md` without `scenario` field
  let scen_src = [
      "---", "type: Scenario", "capability: billing", "requirement: Charge card",
      "---", "", "- **WHEN** the card is expired", "- **AND** retries are exhausted",
      "- **THEN** the gateway declines the payment", "",
    ].join("\n") +
    "\n"
  let scen_doc = @text.document_text(scen_src)
  let scen_subj = test_task_subject("reqs/fallback.md")
  let scen_outline = @markdown.MarkdownProvider().outline(scen_doc)
  let scen_view = @view.build_view(
    subject=scen_subj,
    text=scen_doc,
    outline=scen_outline,
    metadata_facts=[
      (
        @view.Fact(
          target=Whole,
          key=@view.FactKey::type_key(),
          value="Scenario",
        ),
        @view.FactOrigin::OfResource,
      ),
    ],
    classifiers=req_classifiers[:],
  )
  let scen = @openspec.native_scenario_of_view(
    scen_view,
    scen_doc,
    name="fallback",
    line=4,
  )
  assert_eq(scen.name, "fallback")
  assert_eq(scen.line, 4)
  assert_eq(scen.when_, ["the card is expired", "retries are exhausted"])
  assert_eq(scen.then_, ["the gateway declines the payment"])
}
