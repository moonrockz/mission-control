// The `requirement-change` facts of each spec delta below `openspec/` agree
// with the structured content of that spec delta (FACT-1), and a main
// specification of this repository has no such fact.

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
test "every spec and delta projects cleanly and its requirement-change facts agree with the content" {
  let tree = repository_tree()
  let profile = @openspec.OpenSpecProfile::of_tree(
    tree,
    @okf.StoreDir("openspec"),
  )
  let dialects = profile.dialects()
  let built_in = [@view.FactOrigin::BuiltIn]
  let mut deltas_checked = 0
  let mut changes_checked = 0
  let mut main_specs_checked = 0
  let problems : Array[String] = []
  for entry in tree.entries() {
    let store_path = entry.path.to_string()
    guard store_path.has_prefix("openspec/") else { continue }
    let rel = store_path["openspec/".length():].to_owned()
    let bundle_path = @okf.BundlePath("/" + rel) catch { _ => continue }
    let kind = @openspec.classify(bundle_path)
    let capability = match kind {
      Some(DeltaFile(capability~, ..)) | Some(SpecFile(capability~)) =>
        capability
      _ => continue
    }
    // Use one projection for both checks. Do not keep document views after
    // this iteration or stop collecting findings at the first failing file.
    let (text, view) = make_spec_view(
      store_path,
      entry.content.text(),
      dialects[:],
    )
    for problem in view.values_of(Whole, @packs.classifier_problem_key()) {
      problems.push("\{store_path}: \{problem}")
    }
    let model = @openspec.SpecModel::of_view(
      view,
      text,
      capability~,
      dialects=dialects[:],
    )
    let facts = requirement_changes_by_line(view, text)
    if kind is Some(SpecFile(_)) {
      if !facts.is_empty() {
        problems.push("\{store_path} is a main specification with a fact")
      }
      main_specs_checked += 1
      continue
    }
    for requirement in model.requirements {
      if facts.get(requirement.line) is Some(_) {
        problems.push(
          "\{store_path}:\{requirement.line} has a fact, and is in no delta section",
        )
      }
    }
    for section in model.deltas {
      for requirement in section.requirements {
        let expected = section.op
          .requirement_change()
          .map(value => [(value, built_in)])
        if facts.get(requirement.line) != expected {
          problems.push(
            "\{store_path}:\{requirement.line} does not agree with its delta section",
          )
        }
        if expected is Some(_) {
          changes_checked += 1
        }
      }
    }
    deltas_checked += 1
  }
  @expect.expect_all(check => {
    check.expect(problems, label=problems.join("\n")).to_equal([])
    check.expect(deltas_checked > 0).to_be_true()
    check.expect(changes_checked > 0).to_be_true()
    check.expect(main_specs_checked > 0).to_be_true()
  })
}
