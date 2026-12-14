///|
struct GenReq {
  name : String
  has_shall : Bool
  has_scenario : Bool
}

///|
struct GenDelta {
  added : Array[GenReq]
  modified : Array[GenReq]
  removed : Array[GenReq]
  in_list : Bool
}

///|
fn render_gen_delta(g : GenDelta) -> String {
  let buf = StringBuilder()
  buf.write_string("# Spec Delta\n\n")
  let write_req = (r : GenReq) => {
    buf.write_string("### Requirement: \{r.name}\n")
    if r.has_shall {
      buf.write_string("The system SHALL satisfy \{r.name}.\n\n")
    } else {
      buf.write_string("The system satisfies \{r.name}.\n\n")
    }
    if r.has_scenario {
      buf.write_string(
        "#### Scenario: Check \{r.name}\n- **WHEN** tested\n- **THEN** ok\n\n",
      )
    }
  }
  if !g.added.is_empty() {
    buf.write_string("## ADDED Requirements\n\n")
    for r in g.added {
      write_req(r)
    }
  }
  if !g.modified.is_empty() {
    buf.write_string("## MODIFIED Requirements\n\n")
    for r in g.modified {
      write_req(r)
    }
  }
  if !g.removed.is_empty() {
    buf.write_string("## REMOVED Requirements\n\n")
    for r in g.removed {
      write_req(r)
    }
  }
  if g.in_list {
    buf.write_string(
      "## Notes\n\n- ### Requirement: InListExample\n  Not a section.\n",
    )
  }
  buf.to_string()
}

///|
fn gen_delta_of(seed : Int32) -> GenDelta {
  let mut s = if seed < 0 { -seed } else { seed }
  let next = (bound : Int32) => {
    s = (s * 1103515245 + 12345) & 0x7fffffff
    s % bound
  }
  let make_reqs = (prefix : String) => {
    let n = next(4)
    let out : Array[GenReq] = []
    for i in 0..<n {
      out.push({
        name: "\{prefix}-\{i}",
        has_shall: next(2) == 1,
        has_scenario: next(2) == 1,
      })
    }
    out
  }
  {
    added: make_reqs("Added"),
    modified: make_reqs("Modified"),
    removed: make_reqs("Removed"),
    in_list: next(2) == 1,
  }
}

///|
test "law: OpenSpec requirement findings are in declared scored parts and no removed requirement is a scored part" {
  let profile = @openspec.OpenSpecProfile()
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[ProfileSource(profile)]),
    [],
  )
  let clock = @okf.FixedClock(
    @okf.Instant::parse("2026-04-01T00:00:00Z").unwrap(),
  )
  @expect.for_all((seed : Int32) => {
    let g = gen_delta_of(seed)
    let md = render_gen_delta(g)
    let set = @okf.DocumentSet::of_texts([
      ("openspec/config.yaml", "schema: spec-driven\n"),
      ("openspec/changes/gen/specs/app/demo/spec.md", md),
    ])
    let bundle = @knowledge.load_bundle(set, root=@okf.StoreDir("openspec"), profiles=[
      profile,
    ])
    let knowledge = @okf.Knowledge([bundle])
    let validation = plan.validate_with_selections(knowledge, clock)
    let doc = bundle
      .documents()
      .iter()
      .find_first(d => {
        d.path().to_string() == "/changes/gen/specs/app/demo/spec.md"
      })
      .unwrap()
    let key = @okf.DocKey::of(bundle, doc)
    let selections = validation.selections_for(key)
    let view = plan.view_of(bundle, doc).view()
    let text = @text.document_text(doc.text())
    let card = @scoring.score_resource(
      plan,
      view,
      text,
      validation.report().findings(),
      selections,
    )
    // Expected number of scored parts is exactly added + modified (never removed or list items).
    let expected_parts = g.added.length() + g.modified.length()
    @expect.expect(card.entries.length()).to_equal(expected_parts)
    // Every finding of the two requirement rules has a part key in its rule's declared selection.
    for f in validation.report().findings() {
      let rname = f.rule.to_string()
      if rname == "openspec-requirement-no-shall" ||
        rname == "openspec-requirement-no-scenario" {
        guard f.part is Some(pk) else { fail("expected finding part key") }
        match selections.iter().find_first(s => s.rule == f.rule) {
          Some(rs) =>
            match rs.selection {
              Parts(pks) =>
                @expect.expect(pks.to_array().contains(pk)).to_equal(true)
              _ => fail("expected Parts selection")
            }
          None => fail("missing selection for OpenSpec requirement rule")
        }
      }
    }
  })
}
