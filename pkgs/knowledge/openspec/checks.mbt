///|
fn spec_docs(
  ctx : @knowledge.ValidationContext,
) -> Array[(@okf.Bundle, @okf.Document)] {
  ctx.knowledge
  .concepts()
  .iter()
  .filter(p => type_of(p.1) is Some(Specification | SpecDelta))
  .collect()
}

///|
/// Whether the spec document belongs to an archived change. An archived change is history: the
/// main specs have moved on since it was archived, so the checks that OpenSpec runs when it
/// archives a change do not apply to it again.
fn in_archived_change(doc : @okf.Document) -> Bool {
  doc.metadata().text("state").bind(ChangeState::parse) is Some(Archived)
}

///|
fn all_requirements(model : SpecModel) -> Array[Requirement] {
  let out = model.requirements.iter().collect()
  for d in model.deltas {
    if d.op is (Added | Modified) {
      for r in d.requirements {
        out.push(r)
      }
    }
  }
  out
}

///|
/// The model of a spec document, when its capability is a valid name.
fn model_of(
  ctx : @knowledge.ValidationContext,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  models : SpecModels,
) -> SpecModel? {
  capability_of(doc).map(cap => {
    let (view, text) = view_and_text_of(ctx, bundle, doc, models.dialects())
    models.of_view(view, text, capability=cap)
  })
}

///|
fn standalone_view_and_text(
  doc : @okf.Document,
  dialects : ArrayView[&@ears.Dialect],
) -> (@view.ResourceView, @text.DocumentText) {
  let text = @text.document_text(doc.text())
  let ws_path = @resource.WorkspacePath(doc.store_path().to_string()) catch {
    _ =>
      @resource.WorkspacePath("openspec/spec.md") catch {
        _ => abort("fallback workspace path is invalid")
      }
  }
  let subject = @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(ws_path),
  )
  let classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = []
  for c in openspec_classifiers(dialects~) {
    classifiers.push((c, @view.FactOrigin::BuiltIn))
  }
  let view = (@knowledge.document_view(
    doc,
    subject~,
    registry=@markdown.default_registry(),
    classifiers=classifiers[:],
  ) catch {
    _ => {
      let empty_outline = @view.Outline::empty_for(text)
      let empty_view = @view.build_view(subject~, text~, outline=empty_outline) catch {
        _ => abort("empty resource view failed")
      }
      @knowledge.DocumentViewOutcome(view=empty_view)
    }
  }).view()
  (view, text)
}

///|
fn view_and_text_of(
  ctx : @knowledge.ValidationContext,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  dialects : ArrayView[&@ears.Dialect],
) -> (@view.ResourceView, @text.DocumentText) {
  let text = @text.document_text(doc.text())
  match ctx.view_of(bundle, doc) {
    Some(view) => (view, text)
    None => standalone_view_and_text(doc, dialects)
  }
}

///|
fn requirement_parts_of(
  view : @view.ResourceView,
  text : @text.DocumentText,
  capability? : CapabilityPath,
  models : SpecModels,
) -> Array[(Requirement, @view.PartKey)] {
  let trusted = view.trusted_by(BuiltIn)
  guard OpenSpecType::of_view(view) is Some(Specification | SpecDelta) else {
    return []
  }
  let cap : CapabilityPath = match capability {
    Some(c) => c
    None =>
      match trusted.value_of(Whole, openspec_fact_key("capability")) {
        Some(s) =>
          try CapabilityPath(s) catch {
            _ => return []
          } noraise {
            c => c
          }
        None => return []
      }
  }
  let model = models.of_view(view, text, capability=cap)
  let type_key = @view.FactKey::type_key()
  let by_line : Map[Int32, @view.PartKey] = Map([])
  for part in trusted.outline().all_parts() {
    if trusted.has_fact(Part(part.key()), type_key, "Requirement") {
      let line = part_start_line(text, part)
      if !by_line.contains(line) {
        by_line[line] = part.key()
      }
    }
  }
  let out : Array[(Requirement, @view.PartKey)] = []
  for r in all_requirements(model) {
    if by_line.get(r.line) is Some(pk) {
      out.push((r, pk))
    }
  }
  out
}

///|
fn openspec_requirement_scored_parts(
  models : SpecModels,
) -> (@view.ResourceView, @text.DocumentText) -> @knowledge.Selection {
  (view, text) => {
    let pairs = requirement_parts_of(view, text, models)
    if pairs.is_empty() {
      NotSelected
    } else {
      let rest : Array[@view.PartKey] = []
      for i in 1..<pairs.length() {
        rest.push(pairs[i].1)
      }
      Parts(@knowledge.PartKeys(pairs[0].1, rest=rest[:]))
    }
  }
}

///|
fn check_no_scenario(
  ctx : @knowledge.ValidationContext,
  models : SpecModels,
) -> Array[@knowledge.Issue] {
  let out = []
  for pair in spec_docs(ctx) {
    guard capability_of(pair.1) is Some(cap) else { continue }
    let (view, text) = view_and_text_of(ctx, pair.0, pair.1, models.dialects())
    for item in requirement_parts_of(view, text, capability=cap, models) {
      let (r, part_key) = item
      if r.scenarios.is_empty() {
        out.push(
          @knowledge.Issue::at(
            pair.0,
            pair.1,
            "the requirement `\{r.name}` has no scenario",
            line=r.line,
            part=part_key,
          ),
        )
      }
    }
  }
  out
}

///|
fn check_no_shall(
  ctx : @knowledge.ValidationContext,
  models : SpecModels,
) -> Array[@knowledge.Issue] {
  let out = []
  for pair in spec_docs(ctx) {
    guard capability_of(pair.1) is Some(cap) else { continue }
    let (view, text) = view_and_text_of(ctx, pair.0, pair.1, models.dialects())
    for item in requirement_parts_of(view, text, capability=cap, models) {
      let (r, part_key) = item
      if !r.text.contains("SHALL") && !r.text.contains("MUST") {
        out.push(
          @knowledge.Issue::at(
            pair.0,
            pair.1,
            "the requirement `\{r.name}` has no SHALL or MUST",
            line=r.line,
            part=part_key,
          ),
        )
      }
    }
  }
  out
}

///|
fn first_line_of_part(part : @view.Part, text : @text.DocumentText) -> String {
  match part.selector() {
    TextSpan(range) => {
      let raw = text.slice(range) catch { _ => "" }
      raw.split("\n").next().map(v => v.to_owned()).unwrap_or("")
    }
    _ => ""
  }
}

///|
fn scenario_heading_violation(
  part : @view.Part,
  text : @text.DocumentText,
) -> Bool {
  match part.kind() {
    Section(level~) =>
      level != 4 &&
      part.title().unwrap_or("").trim(chars=" \t").has_prefix("Scenario:")
    Heading(level~) =>
      if level == 4 {
        false
      } else {
        let title = match part.title() {
          Some(t) => t.trim(chars=" \t").to_owned()
          None => {
            let trimmed = first_line_of_part(part, text).trim(chars=" \t")
            let mut i = 0
            let n = trimmed.length()
            while i < n && trimmed[i] == '#' {
              i += 1
            }
            trimmed[i:].trim(chars=" \t").to_owned()
          }
        }
        title.has_prefix("Scenario:")
      }
    ListItem =>
      first_line_of_part(part, text).trim(chars=" \t").has_prefix("Scenario:")
    Paragraph =>
      first_line_of_part(part, text).trim(chars=" \t").has_prefix("**Scenario")
    _ => false
  }
}

///|
fn check_scenario_headings(
  ctx : @knowledge.ValidationContext,
  dialects : ArrayView[&@ears.Dialect],
) -> Array[@knowledge.Issue] {
  let out = []
  for pair in spec_docs(ctx) {
    let (view, text) = view_and_text_of(ctx, pair.0, pair.1, dialects)
    for part in view.trusted_by(BuiltIn).outline().all_parts() {
      if scenario_heading_violation(part, text) {
        out.push(
          @knowledge.Issue::at(
            pair.0,
            pair.1,
            "a scenario must use a `####` heading",
            line=part_start_line(text, part),
            hint="Write `#### Scenario: <name>`.",
          ),
        )
      }
    }
  }
  out
}

///|
/// The main spec of each capability.
fn main_specs(
  ctx : @knowledge.ValidationContext,
  models : SpecModels,
) -> Map[CapabilityPath, SpecModel] {
  let out : Map[CapabilityPath, SpecModel] = Map([])
  for pair in spec_docs(ctx) {
    if type_of(pair.1) is Some(Specification) {
      match model_of(ctx, pair.0, pair.1, models) {
        Some(m) => out[m.capability] = m
        None => ()
      }
    }
  }
  out
}

///|
fn check_modified_unknown(
  ctx : @knowledge.ValidationContext,
  models : SpecModels,
) -> Array[@knowledge.Issue] {
  let mains = main_specs(ctx, models)
  let out = []
  for pair in spec_docs(ctx) {
    guard type_of(pair.1) is Some(SpecDelta) else { continue }
    guard !in_archived_change(pair.1) else { continue }
    guard model_of(ctx, pair.0, pair.1, models) is Some(m) else { continue }
    guard mains.get(m.capability) is Some(main) else { continue }
    for d in m.deltas {
      if d.op is (Modified | Removed) {
        for r in d.requirements {
          if !main.requirements.iter().any(x => x.name == r.name) {
            out.push(
              @knowledge.Issue::at(
                pair.0,
                pair.1,
                "`\{r.name}` matches no requirement of `\{m.capability}`",
                line=r.line,
              ),
            )
          }
        }
      }
    }
  }
  out
}

///|
fn check_unknown_capability(
  ctx : @knowledge.ValidationContext,
  models : SpecModels,
) -> Array[@knowledge.Issue] {
  let mains = main_specs(ctx, models)
  let out = []
  for pair in spec_docs(ctx) {
    guard type_of(pair.1) is Some(SpecDelta) else { continue }
    guard !in_archived_change(pair.1) else { continue }
    guard model_of(ctx, pair.0, pair.1, models) is Some(m) else { continue }
    if !mains.contains(m.capability) &&
      m.deltas.iter().any(d => !(d.op is Added)) {
      out.push(
        @knowledge.Issue::at(
          pair.0,
          pair.1,
          "the capability `\{m.capability}` does not exist, and the delta does not only add requirements",
        ),
      )
    }
  }
  out
}

///|
fn check_incomplete_renames(
  ctx : @knowledge.ValidationContext,
  models : SpecModels,
) -> Array[@knowledge.Issue] {
  let out = []
  for pair in spec_docs(ctx) {
    guard model_of(ctx, pair.0, pair.1, models) is Some(m) else { continue }
    for d in m.deltas {
      for r in d.incomplete_renames {
        let issue = match r {
          MissingTo(from~, line~) =>
            @knowledge.Issue::at(
              pair.0,
              pair.1,
              "the rename of `\{from}` has no `TO:` line",
              line~,
              hint="Write `- TO: ### Requirement: <new name>` after the `FROM:` line.",
            )
          MissingFrom(to~, line~) =>
            @knowledge.Issue::at(
              pair.0,
              pair.1,
              "the rename to `\{to}` has no `FROM:` line",
              line~,
              hint="Write `- FROM: ### Requirement: <old name>` before the `TO:` line.",
            )
        }
        out.push(issue)
      }
    }
  }
  out
}

///|
/// The name keys that each OpenSpec type needs.
fn name_keys(t : OpenSpecType) -> Array[String] {
  match t {
    Specification => ["capability"]
    ChangeProposal | Design | TaskList => ["change"]
    SpecDelta => ["change", "capability"]
    RequirementConcept => ["capability", "requirement"]
    ScenarioConcept => ["capability", "requirement"]
  }
}

///|
/// Whether the concept type has the name `name`, compared as concept types.
fn concept_type_is(t : @okf.ConceptType, name : String) -> Bool {
  try @okf.ConceptType(name) catch {
    _ => false
  } noraise {
    other => other == t
  }
}

///|
/// The finding for the type and the baseline of a concept, when the profile
/// cannot find the kind of a requirements specification: a type name of an
/// earlier version (`Specification` or `Spec Delta`), or the type
/// `Requirements Specification` without a valid `baseline`.
fn specification_kind_issue(
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> @knowledge.Issue? {
  guard SpecificationKindProblem::of_document(doc) is Some(problem) else {
    return None
  }
  let meta = doc.metadata()
  // A concept with no `baseline` has no line for that key.
  let line = match meta.line_of(problem.key()) {
    Some(line) => Some(line)
    None => meta.line_of("type")
  }
  Some(
    @knowledge.Issue::at(
      bundle,
      doc,
      problem.message(),
      line?,
      hint?=problem.hint(),
    ),
  )
}

///|
fn check_invalid_names(
  ctx : @knowledge.ValidationContext,
  models : SpecModels,
) -> Array[@knowledge.Issue] {
  let out = []
  for pair in ctx.knowledge.concepts() {
    guard ctx.selected(pair.0, pair.1) else { continue }
    let (bundle, doc) = pair
    if specification_kind_issue(bundle, doc) is Some(issue) {
      out.push(issue)
    }
    guard type_of(doc) is Some(t) else { continue }
    for key in name_keys(t) {
      let valid = match key {
        "capability" => capability_of(doc) is Some(_)
        "change" => change_of(doc) is Some(_)
        _ => requirement_of(doc, key) is Some(_)
      }
      guard !valid else { continue }
      let message = match doc.metadata().text(key) {
        Some(value) => "the `\{key}` value `\{value}` is not a valid name"
        None => "the \{t} concept has no `\{key}`"
      }
      out.push(
        @knowledge.Issue::at(
          bundle,
          doc,
          message,
          line?=doc.metadata().line_of(key),
        ),
      )
    }
    match doc.metadata().text("state") {
      Some(value) if ChangeState::parse(value) is None =>
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "the `state` value `\{value}` is not `active` or `archived`",
            line?=doc.metadata().line_of("state"),
          ),
        )
      _ => ()
    }
  }
  for pair in spec_docs(ctx) {
    guard model_of(ctx, pair.0, pair.1, models) is Some(model) else { continue }
    for line in model.unnamed_requirements {
      out.push(
        @knowledge.Issue::at(
          pair.0,
          pair.1,
          "a requirement heading has no name",
          line~,
          hint="Write `### Requirement: <name>`.",
        ),
      )
    }
  }
  out
}

///|
fn points_literal(text : String) -> @knowledge.Points {
  @knowledge.Points(text) catch {
    _ => abort("an OpenSpec default weight is invalid: \{text}")
  }
}

///|
/// A rule with a name that this package writes in code.
fn rule(
  name : String,
  check : (@knowledge.ValidationContext) -> Array[@knowledge.Issue],
  severity~ : @knowledge.Severity = Error,
  weight? : String,
) -> @knowledge.Rule {
  let name = @knowledge.RuleName(name) catch {
    _ => abort("an OpenSpec rule name is not kebab case: \{name}")
  }
  let base = @knowledge.Rule(name, severity, check)
  match weight {
    Some(w) => base.with_weight(points_literal(w))
    None => base
  }
}

///|
/// The OpenSpec checks: the three that `openspec validate --strict` runs, the
/// two that OpenSpec runs only when it archives a change, two for content
/// that the view leaves out (incomplete renames and invalid names), and two
/// for EARS: a requirement sentence that is not EARS (a warning) and a lexicon
/// file that does not parse. Requirement texts are parsed with the dialects of
/// `profile`.
pub fn openspec_checks(
  profile~ : OpenSpecProfile = OpenSpecProfile(),
) -> @knowledge.RuleSet {
  let dialects = profile.dialects()
  let models = SpecModels(dialects)
  let req_parts = openspec_requirement_scored_parts(models)
  @knowledge.RuleSet("openspec", [
    rule(
      "openspec-requirement-no-scenario",
      ctx => check_no_scenario(ctx, models),
      weight="8",
    ).with_scored_parts(req_parts),
    rule(
      "openspec-requirement-no-shall",
      ctx => check_no_shall(ctx, models),
      weight="12",
    ).with_scored_parts(req_parts),
    rule("openspec-scenario-heading", ctx => {
      check_scenario_headings(ctx, dialects)
    }),
    rule("openspec-modified-unknown", ctx => check_modified_unknown(ctx, models)),
    rule("openspec-delta-unknown-capability", ctx => {
      check_unknown_capability(ctx, models)
    }),
    rule("openspec-rename-incomplete", ctx => {
      check_incomplete_renames(ctx, models)
    }),
    rule("openspec-invalid-name", ctx => check_invalid_names(ctx, models)),
    rule(
      "openspec-requirement-not-ears",
      ctx => check_not_ears(ctx, models),
      severity=Warning,
    ),
    rule("openspec-lexicon-invalid", ctx => check_lexicon(ctx, profile)),
  ])
}

///|
fn active_openspec_docs(
  ctx : @knowledge.ValidationContext,
) -> Array[(@okf.Bundle, @okf.Document)] {
  ctx.knowledge
  .concepts()
  .iter()
  .filter(p => type_of(p.1) is Some(_) && !in_archived_change(p.1))
  .collect()
}

///|
fn view_openspec_type(view : @view.ResourceView) -> (OpenSpecType, Bool)? {
  let trusted = view.trusted_by(BuiltIn)
  match OpenSpecType::of_view(view) {
    Some(t) => {
      let archived = trusted
        .value_of(Whole, openspec_fact_key("state"))
        .bind(ChangeState::parse)
        is Some(Archived)
      Some((t, archived))
    }
    None => None
  }
}

///|
fn select_active_openspec_doc(
  view : @view.ResourceView,
  _text : @text.DocumentText,
) -> @knowledge.Selection {
  match view_openspec_type(view) {
    Some((_, false)) => Resource
    _ => NotSelected
  }
}

///|
fn select_active_spec_delta(
  view : @view.ResourceView,
  _text : @text.DocumentText,
) -> @knowledge.Selection {
  match view_openspec_type(view) {
    Some((SpecDelta, false)) => Resource
    _ => NotSelected
  }
}

///|
fn select_active_tasks(
  view : @view.ResourceView,
  _text : @text.DocumentText,
) -> @knowledge.Selection {
  match view_openspec_type(view) {
    Some((TaskList, false)) => Resource
    _ => NotSelected
  }
}

///|
fn has_prose_paragraph_in_parts(parts : ReadOnlyArray[@view.Part]) -> Bool {
  for part in parts {
    match part.kind() {
      Paragraph => return true
      Section(..) =>
        if has_prose_paragraph_in_parts(part.parts()) {
          return true
        }
      _ => ()
    }
  }
  false
}

///|
fn check_document_too_short(
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in active_openspec_docs(ctx) {
    let text = @text.document_text(pair.1.text())
    let lines = slice_numbered_lines(text, 0, text.as_str().length())
    if lines.length() < 3 {
      out.push(
        @knowledge.Issue::at(
          pair.0,
          pair.1,
          "Document has fewer than 3 lines of content.",
        ),
      )
    }
  }
  out
}

///|
fn check_document_no_summary(
  ctx : @knowledge.ValidationContext,
  dialects : ArrayView[&@ears.Dialect],
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in active_openspec_docs(ctx) {
    let (view, _) = view_and_text_of(ctx, pair.0, pair.1, dialects)
    if !has_prose_paragraph_in_parts(view.trusted_by(BuiltIn).outline().parts()) {
      out.push(
        @knowledge.Issue::at(
          pair.0,
          pair.1,
          "Document is missing a leading prose summary paragraph.",
        ),
      )
    }
  }
  out
}

///|
fn is_empty_spec_delta(model : SpecModel) -> Bool {
  model.requirements.is_empty() &&
  model.deltas
  .iter()
  .all(d => {
    d.requirements.is_empty() &&
    d.renames.is_empty() &&
    d.incomplete_renames.is_empty()
  })
}

///|
fn check_spec_no_requirements(
  ctx : @knowledge.ValidationContext,
  models : SpecModels,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in active_openspec_docs(ctx) {
    guard type_of(pair.1) is Some(SpecDelta) else { continue }
    let (view, text) = view_and_text_of(ctx, pair.0, pair.1, models.dialects())
    let model = models.of_view(view, text, capability?=capability_of(pair.1))
    if is_empty_spec_delta(model) {
      out.push(
        @knowledge.Issue::at(
          pair.0,
          pair.1,
          "Spec delta declares no structured requirements.",
        ),
      )
    }
  }
  out
}

///|
fn check_tasks_no_items(
  ctx : @knowledge.ValidationContext,
  dialects : ArrayView[&@ears.Dialect],
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in active_openspec_docs(ctx) {
    guard type_of(pair.1) is Some(TaskList) else { continue }
    let (view, text) = view_and_text_of(ctx, pair.0, pair.1, dialects)
    let groups = task_groups_of_view(view, text)
    if groups.iter().all(g => g.tasks.iter().all(t => t.text.is_empty())) {
      out.push(
        @knowledge.Issue::at(
          pair.0,
          pair.1,
          "Tasks document contains no checklist items.",
        ),
      )
    }
  }
  out
}

///|
/// The OpenSpec quality rule set: structural completeness checks on non-archived
/// OpenSpec documents. Kept separate from `openspec_checks` so `kb validate`
/// without `openspec-quality` keeps the archive-time and EARS checks only.
pub fn openspec_quality(
  profile~ : OpenSpecProfile = OpenSpecProfile(),
) -> @knowledge.RuleSet {
  let dialects = profile.dialects()
  let models = SpecModels(dialects)
  @knowledge.RuleSet("openspec-quality", [
    rule(
      "openspec-document-too-short",
      check_document_too_short,
      severity=Warning,
      weight="15",
    ).with_scored_parts(select_active_openspec_doc),
    rule(
      "openspec-document-no-summary",
      ctx => check_document_no_summary(ctx, dialects),
      severity=Warning,
      weight="8",
    ).with_scored_parts(select_active_openspec_doc),
    rule(
      "openspec-spec-no-requirements",
      ctx => check_spec_no_requirements(ctx, models),
      severity=Error,
      weight="25",
    ).with_scored_parts(select_active_spec_delta),
    rule(
      "openspec-tasks-no-items",
      ctx => check_tasks_no_items(ctx, dialects),
      severity=Warning,
      weight="20",
    ).with_scored_parts(select_active_tasks),
  ])
}
