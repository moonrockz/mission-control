// Property-based domain laws for Products Studio `Assist form` (`UI-1`,
// Tasks 4.1 & 4.2):
// - Unselected suggestions NEVER mutate any draft field across arbitrary subsets
// - Complex custom attributes NEVER appear in replaceable locked fields or
//   captured `requested_fields`
// - Workspace switches (A->B->A) strictly advance `workspace_generation`

///|
test "law: apply_selected_form_suggestions_to_draft never mutates unselected fields" {
  @expect.for_all(count=64U, max_size=64, seed=2026121341, (raw_seed : Int32) => {
    let mask = raw_seed.abs() % 64
    let draft = @state.ProductStudioDraft::new_create(
      kind=Product,
      report=None,
      suite=None,
      parent_product=None,
      default_bundle=None,
      return_to=LandscapeGraph,
    )
    let base : @state.ProductStudioDraft = {
      ..draft,
      title: "Keep Title",
      description: "Keep Desc",
      owner: "keep-owner",
      version: "1.0.0",
      tags_text: "alpha",
      repositories_text: "https://example.com/keep",
    }
    let suggestions : ReadOnlyArray[@app.ProductFormSuggestion] = [
      {
        field: Title,
        value: TextValue("New Title"),
        rationale: "r",
        source_ids: ["src-1"],
        grounded: true,
      },
      {
        field: Description,
        value: TextValue("New Desc"),
        rationale: "r",
        source_ids: ["src-1"],
        grounded: true,
      },
      {
        field: Owner,
        value: TextValue("new-owner"),
        rationale: "r",
        source_ids: ["src-1"],
        grounded: true,
      },
      {
        field: Version,
        value: TextValue("2.0.0"),
        rationale: "r",
        source_ids: ["src-1"],
        grounded: true,
      },
      {
        field: Tags,
        value: StringListValue(["beta"]),
        rationale: "r",
        source_ids: ["src-1"],
        grounded: true,
      },
      {
        field: Repositories,
        value: StringListValue(["https://example.com/new"]),
        rationale: "r",
        source_ids: ["src-1"],
        grounded: true,
      },
    ]
    let selected : Array[@app.ProductFormFieldId] = []
    for i = 0; i < suggestions.length(); i = i + 1 {
      if ((mask >> i) & 1) == 1 {
        selected.push(suggestions[i].field)
      }
    }
    let sel_ro = ReadOnlyArray::from_array(selected)
    let merged = @state.apply_selected_form_suggestions_to_draft(
      base,
      suggestions,
      sel_ro,
      ["kb"],
    )
    let has = (f : @app.ProductFormFieldId) => sel_ro.iter().any(x => x == f)
    @expect.expect_all(s => {
      s
      .expect(merged.title)
      .to_equal(if has(Title) { "New Title" } else { "Keep Title" })
      s
      .expect(merged.description)
      .to_equal(if has(Description) { "New Desc" } else { "Keep Desc" })
      s
      .expect(merged.owner)
      .to_equal(if has(Owner) { "new-owner" } else { "keep-owner" })
      s
      .expect(merged.version)
      .to_equal(if has(Version) { "2.0.0" } else { "1.0.0" })
      s
      .expect(merged.tags_text)
      .to_equal(if has(Tags) { "beta" } else { "alpha" })
      s
      .expect(merged.repositories_text)
      .to_equal(
        if has(Repositories) {
          "https://example.com/new"
        } else {
          "https://example.com/keep"
        },
      )
    })
  })
}

///|
test "law: complex attributes never unlock and workspace switch generations are strictly monotonic" {
  @expect.for_all(count=40U, max_size=32, seed=2026121342, (raw_n : Int32) => {
    let switches = raw_n.abs() % 20 + 1
    let mut pa = @state.ProductsAuthoringState::initial()
    let mut prev_gen = pa.workspace_generation
    let mut strictly_monotonic = true
    for _ in 0..<switches {
      pa = pa.reset_for_workspace_switch()
      if !(pa.workspace_generation > prev_gen) {
        strictly_monotonic = false
      }
      prev_gen = pa.workspace_generation
    }
    let base = @state.ProductStudioDraft::new_create(
      kind=Product,
      report=None,
      suite=None,
      parent_product=None,
      default_bundle=None,
      return_to=LandscapeGraph,
    )
    let with_attrs : @state.ProductStudioDraft = {
      ..base,
      title: "Demo",
      attributes: [
        { key: "x-tier", value: "gold", is_scalar: true, original_key: None, },
        {
          key: "x-complex",
          value: "{a: 1}",
          is_scalar: false,
          original_key: None,
        },
      ],
    }
    let replaceable = @state.draft_replaceable_locked_fields(with_attrs)
    let ws_ref : @app.WorkspaceRef = {
      project: try! @app.ProjectId("urn:mc:proj:p-1"),
      workspace: try! @app.WorkspaceId("urn:mc:ws:w-1"),
    }
    let cap = with_attrs.capture_form_target(
      workspace=ws_ref,
      form_id="f-1",
      revision=1L,
      requested_fields=[
        CustomAttribute(key="x-tier"),
        CustomAttribute(key="x-complex"),
      ],
      writable_bundles=["kb"],
    )
    guard cap is Ok(form) else { fail("expected Ok capture") }
    @expect.expect_all(s => {
      s.expect(strictly_monotonic).to_be_true()
      s
      .expect(replaceable.iter().any(f => f == CustomAttribute(key="x-tier")))
      .to_be_true()
      s
      .expect(
        replaceable.iter().any(f => f == CustomAttribute(key="x-complex")),
      )
      .to_be_false()
      s.expect(form.requested_fields).to_equal([CustomAttribute(key="x-tier")])
    })
  })
}
