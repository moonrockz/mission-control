///|
/// The view and the text of a main spec with one requirement that has the name
/// `name`, at the path of the capability `okf/documents`.
fn kept_model_inputs(
  name : String,
  dialects : Array[&@ears.Dialect],
) -> (@view.ResourceView, @text.DocumentText) raise {
  let content = "# Spec\n\n## Requirements\n\n### Requirement: \{name}\nThe library SHALL read the file.\n\n#### Scenario: Read\n- **WHEN** a file is there\n- **THEN** the library reads it\n"
  let doc = @okf.Document(
    @okf.BundlePath("/specs/okf/documents/spec.md"),
    @okf.StorePath("openspec/specs/okf/documents/spec.md"),
    content,
  )
  let doc = match derived_fields(doc) {
    Some(fields) => doc.with_derived(fields)
    None => doc
  }
  standalone_view_and_text(doc, dialects[:])
}

///|
fn requirement_names(model : SpecModel) -> Array[String] {
  model.requirements.iter().map(r => r.name.to_string()).collect()
}

///|
test "the kept spec models give the model of a new projection for each view, text and capability" {
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let models = SpecModels(dialects)
  let documents = CapabilityPath("okf/documents")
  let bundles = CapabilityPath("okf/bundles")
  let (first_view, first_text) = kept_model_inputs("First name", dialects)
  let (second_view, second_text) = kept_model_inputs("Second name", dialects)
  let first = models.of_view(first_view, first_text, capability=documents)
  @expect.expect_all(s => {
    s
    .expect(first)
    .to_equal(
      SpecModel::of_view(
        first_view,
        first_text,
        capability=documents,
        dialects=dialects[:],
      ),
    )
    s.expect(requirement_names(first)).to_equal(["First name"])
    // The same inputs give the kept model, not a new projection.
    s
    .expect(
      physical_equal(
        models.of_view(first_view, first_text, capability=documents),
        first,
      ),
    )
    .to_equal(true)
    // A different text of the same file gives its own model.
    let second = models.of_view(second_view, second_text, capability=documents)
    s.expect(requirement_names(second)).to_equal(["Second name"])
    s
    .expect(second)
    .to_equal(
      SpecModel::of_view(
        second_view,
        second_text,
        capability=documents,
        dialects=dialects[:],
      ),
    )
    // A different capability gives its own model.
    s
    .expect(
      models.of_view(second_view, second_text, capability=bundles).capability,
    )
    .to_equal(bundles)
    // No capability gives the capability of the file.
    s
    .expect(models.of_view(second_view, second_text))
    .to_equal(
      SpecModel::of_view(second_view, second_text, dialects=dialects[:]),
    )
    // The model of the first text is still correct after the other ones.
    s
    .expect(models.of_view(first_view, first_text, capability=documents))
    .to_equal(first)
  })
}

///|
test "the kept spec models keep a fixed number of models for one document" {
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let models = SpecModels(dialects)
  let documents = CapabilityPath("okf/documents")
  @expect.expect_all(s => {
    for index in 0..<(kept_models_per_document + 3) {
      let name = "Name \{index}"
      let (view, text) = kept_model_inputs(name, dialects)
      s
      .expect(
        requirement_names(models.of_view(view, text, capability=documents)),
      )
      .to_equal([name])
    }
    // All the views are of one document, so the models have one path.
    s
    .expect(models.kept.values().map(kept => kept.length()).collect())
    .to_equal([kept_models_per_document])
  })
}
