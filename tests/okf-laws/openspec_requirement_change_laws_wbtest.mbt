// Law of the `requirement-change` fact of the OpenSpec profile: the facts
// agree with the structured content of a spec delta. The classifier and the
// structured content read the same delta sections with separate code.

///|
/// A generated spec delta: requirements before the first section, and then
/// sections in a generated order. A section is a delta section with one of the
/// four operations, or the section `Notes`. Some delta section headings are in
/// lower case, and a `RENAMED Requirements` section can have rename lines and
/// requirement headings.
fn render_change_case(seed : Int32) -> String {
  let mut state = seed & 0x7fffffff
  let next = (bound : Int32) => {
    state = (state * 1103515245 + 12345) & 0x7fffffff
    state % bound
  }
  let buf = StringBuilder()
  buf.write_string("# Spec Delta\n\n")
  let mut id = 0
  let write_requirement = () => {
    id += 1
    buf.write_string(
      "### Requirement: R\{id}\nThe system SHALL do the work R\{id}.\n\n",
    )
    if next(2) == 1 {
      buf.write_string(
        "#### Scenario: Check R\{id}\n- **WHEN** tested\n- **THEN** ok\n\n",
      )
    }
  }
  for _ in 0..<next(3) {
    write_requirement()
  }
  let headings = [
    "ADDED Requirements", "MODIFIED Requirements", "REMOVED Requirements", "RENAMED Requirements",
    "Notes",
  ]
  for _ in 0..<next(6) {
    let heading = headings[next(headings.length())]
    let shown = if next(3) == 0 { heading.to_lower() } else { heading }
    buf.write_string("## \{shown}\n\n")
    if heading == "RENAMED Requirements" && next(2) == 1 {
      id += 1
      buf.write_string(
        "- FROM: `### Requirement: Old R\{id}`\n- TO: `### Requirement: New R\{id}`\n\n",
      )
    }
    for _ in 0..<next(3) {
      write_requirement()
    }
  }
  buf.to_string()
}

///|
/// The `requirement-change` values of a view by the line of the part, with
/// the origins of each value.
fn requirement_changes_by_line(
  view : @view.ResourceView,
  text : @text.DocumentText,
) -> Map[Int32, Array[(String, Array[@view.FactOrigin])]] raise {
  let key = @view.FactKey(@openspec.requirement_change_key)
  let out : Map[Int32, Array[(String, Array[@view.FactOrigin])]] = Map([])
  for part in view.outline().all_parts() {
    let target = @view.Target::Part(part.key())
    let values = view.values_of(target, key)
    guard !values.is_empty() else { continue }
    guard part.selector() is TextSpan(range) else {
      fail("a part with a requirement-change fact has no text span")
    }
    let line = text.line_column_of(range.start()).line + 1
    out[line] = values
      .iter()
      .map(value => {
        (value, view.origins_of(target, key, value).iter().collect())
      })
      .collect()
  }
  out
}

///|
test "law: requirement-change facts agree with the structured content of a spec delta" {
  let profile = @openspec.OpenSpecProfile()
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[ProfileSource(profile)]),
    [],
  )
  let built_in = [@view.FactOrigin::BuiltIn]
  let mut with_change = 0
  let mut without_change = 0
  @expect.for_all((seed : Int32) => {
    let markdown = render_change_case(seed)
    let set = @okf.DocumentSet::of_texts([
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/changes/gen/specs/app/demo/spec.md", markdown),
    ])
    let bundle = @knowledge.load_bundle(set, root=@okf.StoreDir("openspec"), profiles=[
      profile,
    ])
    let doc = bundle
      .documents()
      .iter()
      .find_first(d => {
        d.path().to_string() == "/changes/gen/specs/app/demo/spec.md"
      })
      .unwrap()
    let view = plan.view_of(bundle, doc).view()
    let text = @text.document_text(doc.text())
    let model = @openspec.SpecModel::of_view(view, text)
    let facts = requirement_changes_by_line(view, text)
    let mut expected_facts = 0
    // A requirement in no delta section has no fact.
    for requirement in model.requirements {
      @expect.expect(facts.get(requirement.line), label=markdown).to_equal(None)
      without_change += 1
    }
    for section in model.deltas {
      for requirement in section.requirements {
        match section.op.requirement_change() {
          // The fact has the operation of the section in lower case.
          Some(value) => {
            @expect.expect(facts.get(requirement.line), label=markdown).to_equal(
              Some([(value, built_in)]),
            )
            expected_facts += 1
            with_change += 1
          }
          // A requirement heading in a rename section has no fact.
          None => {
            @expect.expect(facts.get(requirement.line), label=markdown).to_equal(
              None,
            )
            without_change += 1
          }
        }
      }
    }
    // Each generated requirement has a name, thus no other part has the fact.
    @expect.expect(facts.length(), label=markdown).to_equal(expected_facts)
  })
  // The generator gives the two classes of requirement.
  @expect.expect_all(check => {
    check.expect(with_change > 0).to_be_true()
    check.expect(without_change > 0).to_be_true()
  })
}
