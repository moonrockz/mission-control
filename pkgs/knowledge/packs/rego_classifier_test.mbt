///|
fn rc_origin(path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(path) catch {
    _ => abort("valid pack origin")
  }
}

///|
fn rc_file(path : String) -> @packs.RegoClassifierSource {
  @packs.RegoClassifierSource::rule_file(rc_origin(path))
}

///|
fn rc_builtin(name : String) -> @packs.RegoClassifierSource {
  @packs.RegoClassifierSource::built_in_profile(name) catch {
    _ => abort("valid built-in profile name")
  }
}

///|
fn rc_budget(n : Int32) -> @vm.StepBudget {
  @vm.StepBudget(n) catch {
    _ => abort("valid positive step budget: \{n}")
  }
}

///|
fn rc_rule_name(name : String) -> @knowledge.RuleName {
  @knowledge.RuleName(name) catch {
    _ => abort("valid rule name: \{name}")
  }
}

///|
fn rc_fkey(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("valid fact key: \{name}")
  }
}

///|
fn rc_layer(name : String) -> @view.FactOrigin {
  let label = @view.LayerLabel(name) catch { _ => abort("valid layer label") }
  @view.FactOrigin::BundleLayer(label)
}

///|
/// Profile wrapper that supplies arbitrary `@view.Classifier` instances through
/// `RulePlan::view_of` (giving us real `MarkdownProvider` or custom registries
/// without touching non-test package imports).
struct TestClassifierProfile {
  label : String
  classifiers_list : Array[&@view.Classifier]
}

///|
impl @knowledge.Profile for TestClassifierProfile with fn name(self) {
  self.label
}

///|
impl @knowledge.Profile for TestClassifierProfile with fn classifiers(self) {
  self.classifiers_list
}

///|
/// Builds a `ResourceView` for one Markdown (or custom-registry) document via
/// `RulePlan::merge`, running the given `(classifier, origin)` sequence directly
/// on the `ClassifierInput` captured from the real `MarkdownProvider` outline.
fn build_doc_view(
  doc_text : String,
  classifiers : Array[(&@view.Classifier, @view.FactOrigin)],
  doc_path~ : String = "doc.md",
  bundle_name~ : String = "docs",
  registry? : @view.ProviderRegistry,
  metadata_facts~ : Array[(@view.Fact, @view.FactOrigin)] = [],
  caller_facts~ : Array[(@view.Fact, @view.FactOrigin)] = [],
) -> @view.ResourceView raise {
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("\{bundle_name}/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("\{bundle_name}/\{doc_path}", doc_text),
    ]),
  )
  let bundle = kb.bundles()[0]
  let doc = bundle.document(@okf.BundlePath(doc_path)).unwrap()
  let captured : Ref[@view.ClassifierInput?] = { val: None, }
  let probe : TestClassifierProfile = {
    label: "capture",
    classifiers_list: [
      @view.FnClassifier(name="capture-input", run=inp => {
        captured.val = Some(inp)
        []
      }),
    ],
  }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[ProfileSource(probe)]),
    [],
    registry?,
  )
  ignore(plan.view_of(bundle, doc))
  guard captured.val is Some(base_input) else {
    fail("failed to capture base ClassifierInput")
  }
  let all_meta : Array[(@view.Fact, @view.FactOrigin)] = []
  for f in base_input.facts() {
    all_meta.push((f, @view.FactOrigin::OfResource))
  }
  for pair in metadata_facts {
    all_meta.push(pair)
  }
  @view.build_view(
    subject=base_input.subject(),
    text=base_input.text(),
    outline=base_input.outline(),
    metadata_facts=all_meta[:],
    caller_facts=caller_facts[:],
    classifiers=classifiers[:],
  )
}

///|
/// Captures the `ClassifierInput` seen after running `prior` classifiers on
/// `doc_text`.
fn capture_classifier_input(
  doc_text : String,
  prior~ : Array[(&@view.Classifier, @view.FactOrigin)] = [],
  observer_origin~ : @view.FactOrigin = @view.FactOrigin::PolicyRoot,
  registry? : @view.ProviderRegistry,
  metadata_facts~ : Array[(@view.Fact, @view.FactOrigin)] = [],
  caller_facts~ : Array[(@view.Fact, @view.FactOrigin)] = [],
) -> @view.ClassifierInput raise {
  let captured : Ref[@view.ClassifierInput?] = { val: None, }
  let all : Array[(&@view.Classifier, @view.FactOrigin)] = prior.copy()
  all.push(
    (
      @view.FnClassifier(name="observer", run=inp => {
        captured.val = Some(inp)
        []
      }),
      observer_origin,
    ),
  )
  ignore(
    build_doc_view(doc_text, all, registry?, metadata_facts~, caller_facts~),
  )
  guard captured.val is Some(inp) else { fail("observer did not run") }
  inp
}

///|
/// Custom provider producing a single part with a named `Scheme` selector
/// (`office.selector/1`) and no text range.
struct SchemeTestProvider {}

///|
impl @view.StructureProvider for SchemeTestProvider with fn media_type(_self) {
  @view.MediaType("application/x-office-rego-test") catch {
    _ => abort("valid media type")
  }
}

///|
impl @view.StructureProvider for SchemeTestProvider with fn extensions(_self) {
  ["md"]
}

///|
impl @view.StructureProvider for SchemeTestProvider with fn outline(_self, text) {
  let scheme = @view.SelectorScheme("office.selector/1") catch {
    _ => abort("valid scheme")
  }
  @view.Outline::from_drafts(text_length=text.length(), drafts=[
    @view.PartDraft(
      kind=Custom("slide"),
      selector=Scheme(scheme, "/deck/slide[1]"),
    ),
  ]) catch {
    err => raise @view.StructureError::InvalidOutline(err)
  }
}

///|
/// Binary-searches the exact least step budget `n >= 1` for which `compiled`
/// runs on `input` without emitting a `classifier-problem` fact.
fn find_min_passing_budget(
  compiled : @packs.CompiledRegoClassifier,
  input : @view.ClassifierInput,
  max_budget~ : Int32 = 100000,
) -> Int32 raise {
  let passes = (budget : Int32) => {
    let lim = @packs.RegoClassifierLimits(
      per_classifier_steps=budget,
      total_view_steps=budget.to_int64(),
    ) catch {
      _ => return false
    }
    let cls = compiled.for_view(view_budget=@packs.ViewStepBudget(lim))
    let facts = cls.classify(input)
    let prob_key = @packs.classifier_problem_key()
    !facts.iter().any(f => f.key() == prob_key)
  }
  if !passes(max_budget) {
    fail("classifier failed even at max_budget=\{max_budget}")
  }
  let mut lo = 1
  let mut hi = max_budget
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if passes(mid) {
      hi = mid
    } else {
      lo = mid + 1
    }
  }
  lo
}

///|
test "LIMIT-1 & ADMIT-1: RegoClassifierLimits defaults, validation, scaling, ViewStepBudget, and admission constants" {
  let defs = @packs.RegoClassifierLimits::default()
  let budget = @packs.ViewStepBudget(defs)
  @expect.expect_all(s => {
    s.expect(defs.per_classifier_steps()).to_equal(1000000)
    s.expect(defs.total_view_steps()).to_equal(4000000L)
    s.expect(defs.max_fact_objects_base()).to_equal(10000)
    s.expect(defs.max_code_points_base()).to_equal(1048576)
    s.expect(budget.limits()).to_equal(defs)
    s.expect(budget.total()).to_equal(4000000L)
    s.expect(budget.remaining()).to_equal(4000000L)
    s.expect(budget.used()).to_equal(0L)
    s.expect(@packs.admission_max_sources).to_equal(256)
    s.expect(@packs.admission_max_source_bytes).to_equal(262144L)
    s.expect(@packs.admission_max_rego_classifiers).to_equal(128)
    s
    .expect(@packs.classifier_problem_key().as_str())
    .to_equal("classifier-problem")
    // Scaling formulas
    s.expect(defs.fact_object_limit(2000)).to_equal(10000L)
    s.expect(defs.fact_object_limit(5001)).to_equal(20004L)
    s.expect(defs.code_point_limit(100000)).to_equal(1048576L)
    s.expect(defs.code_point_limit(300000)).to_equal(1200000L)
    s.expect(defs.code_point_limit(1035207)).to_equal(4140828L)
  })

  // Boundary value 1 passes for all four fields.
  let min_ok = @packs.RegoClassifierLimits(
    per_classifier_steps=1,
    total_view_steps=1L,
    max_fact_objects_base=1,
    max_code_points_base=1,
  )
  @expect.expect_all(s => {
    s.expect(min_ok.per_classifier_steps()).to_equal(1)
    s.expect(min_ok.total_view_steps()).to_equal(1L)
    s.expect(min_ok.max_fact_objects_base()).to_equal(1)
    s.expect(min_ok.max_code_points_base()).to_equal(1)
    s.expect(min_ok.fact_object_limit(2)).to_equal(8L)
  })

  // Non-positive values (0 and -1) rejected for every field.
  let bad_per_zero : Result[
    @packs.RegoClassifierLimits,
    @packs.RegoClassifierLimitsError,
  ] = Ok(@packs.RegoClassifierLimits(per_classifier_steps=0)) catch {
    e => Err(e)
  }
  let bad_per_neg : Result[
    @packs.RegoClassifierLimits,
    @packs.RegoClassifierLimitsError,
  ] = Ok(@packs.RegoClassifierLimits(per_classifier_steps=-1)) catch {
    e => Err(e)
  }
  let bad_tot_zero : Result[
    @packs.RegoClassifierLimits,
    @packs.RegoClassifierLimitsError,
  ] = Ok(@packs.RegoClassifierLimits(total_view_steps=0L)) catch { e => Err(e) }
  let bad_obj_zero : Result[
    @packs.RegoClassifierLimits,
    @packs.RegoClassifierLimitsError,
  ] = Ok(@packs.RegoClassifierLimits(max_fact_objects_base=0)) catch {
    e => Err(e)
  }
  let bad_cp_zero : Result[
    @packs.RegoClassifierLimits,
    @packs.RegoClassifierLimitsError,
  ] = Ok(@packs.RegoClassifierLimits(max_code_points_base=0)) catch {
    e => Err(e)
  }
  let bad_cp_neg : Result[
    @packs.RegoClassifierLimits,
    @packs.RegoClassifierLimitsError,
  ] = Ok(@packs.RegoClassifierLimits(max_code_points_base=-5)) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s
    .expect(bad_per_zero)
    .to_equal(Err(NonPositiveLimit(field=PerClassifierSteps, value=0L)))
    s
    .expect(bad_per_neg)
    .to_equal(Err(NonPositiveLimit(field=PerClassifierSteps, value=-1L)))
    s
    .expect(bad_tot_zero)
    .to_equal(Err(NonPositiveLimit(field=TotalViewSteps, value=0L)))
    s
    .expect(bad_obj_zero)
    .to_equal(Err(NonPositiveLimit(field=MaxFactObjectsBase, value=0L)))
    s
    .expect(bad_cp_zero)
    .to_equal(Err(NonPositiveLimit(field=MaxCodePointsBase, value=0L)))
    s
    .expect(bad_cp_neg)
    .to_equal(Err(NonPositiveLimit(field=MaxCodePointsBase, value=-5L)))
  })

  // Compile-time validation of Rego classifiers (and large 32-bit budget loads cleanly).
  let high_budget = @packs.CompiledRegoClassifier::compile(
    name=rc_rule_name("big-budget"),
    source=rc_file("rules/team.yaml"),
    module_source="package p\nfacts := []\n",
    own_budget=rc_budget(5000000),
  )
  @expect.expect_all(s => {
    s.expect(high_budget.own_budget().limit()).to_equal(5000000)
    s.expect(high_budget.is_built_in()).to_equal(false)
    s.expect(high_budget.source_label()).to_equal("rules/team.yaml")
  })

  let built_in_src = rc_builtin("openspec")
  let blank_profile : Result[
    @packs.RegoClassifierSource,
    @packs.ProfileNameError,
  ] = Ok(@packs.RegoClassifierSource::built_in_profile("   ")) catch {
    e => Err(e)
  }
  let multiline_profile : Result[
    @packs.RegoClassifierSource,
    @packs.ProfileNameError,
  ] = Ok(@packs.RegoClassifierSource::built_in_profile("a\nb")) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(built_in_src.is_built_in()).to_equal(true)
    s.expect(built_in_src.label()).to_equal("profile openspec")
    s.expect(blank_profile).to_equal(Err(BlankProfileName("   ")))
    s.expect(multiline_profile).to_equal(Err(MultilineProfileName("a\nb")))
  })

  let missing_rule : Result[@packs.CompiledRegoClassifier, @packs.PackError] = Ok(
    @packs.CompiledRegoClassifier::compile(
      name=rc_rule_name("no-facts"),
      source=rc_file("rules/team.yaml"),
      module_source="package p\nhelper := 1\n",
    ),
  ) catch {
    e => Err(e)
  }
  let bad_budget_zero : Result[@vm.StepBudget, Error] = Ok(@vm.StepBudget(0)) catch {
    e => Err(e)
  }
  // CompiledRegoClassifier::from_compiled validates empty path, missing rule, and function target.
  let compiled_for_check = @packs.CompiledRegoClassifier::compile(
    name=rc_rule_name("valid-base"),
    source=rc_file("rules/team.yaml"),
    module_source="package p\nfacts := []\nfn_rule(x) := x\n",
  )
  let from_empty : Result[@packs.CompiledRegoClassifier, @packs.PackError] = Ok(
    @packs.CompiledRegoClassifier::from_compiled(
      name=rc_rule_name("empty-path"),
      source=rc_file("rules/team.yaml"),
      policy=compiled_for_check.policy(),
      rule_path=[],
    ),
  ) catch {
    e => Err(e)
  }
  let from_missing : Result[@packs.CompiledRegoClassifier, @packs.PackError] = Ok(
    @packs.CompiledRegoClassifier::from_compiled(
      name=rc_rule_name("missing-path"),
      source=rc_file("rules/team.yaml"),
      policy=compiled_for_check.policy(),
      rule_path=["p", "does_not_exist"],
    ),
  ) catch {
    e => Err(e)
  }
  let from_fn : Result[@packs.CompiledRegoClassifier, @packs.PackError] = Ok(
    @packs.CompiledRegoClassifier::from_compiled(
      name=rc_rule_name("fn-path"),
      source=rc_file("rules/team.yaml"),
      policy=compiled_for_check.policy(),
      rule_path=["p", "fn_rule"],
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s
    .expect(
      missing_rule is Err(PackError(problem=InvalidRego("no-facts", _), ..)),
    )
    .to_equal(true)
    s.expect(bad_budget_zero is Err(_)).to_equal(true)
    s
    .expect(
      from_empty is Err(PackError(problem=InvalidRego("empty-path", _), ..)),
    )
    .to_equal(true)
    s
    .expect(
      from_missing is Err(PackError(problem=InvalidRego("missing-path", _), ..)),
    )
    .to_equal(true)
    s
    .expect(from_fn is Err(PackError(problem=InvalidRego("fn-path", _), ..)))
    .to_equal(true)
  })
}

///|
test "TIER-2: build_rego_classifier_input worked example, list-item deepest part, ranges, two origins, and no null/path/origin" {
  let doc_text =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|WHEN a push arrives, the gate SHALL pass.
    #|
    #|## RENAMED Requirements
    #|
    #|- FROM: Old name
    #|- FROM: Legacy export
    #|- TO: New export
    #|
  // Use a Rego classifier to emit a verified range fact on the paragraph,
  // plus BuiltIn + PolicyRoot facts on the same part to verify two origins.
  let seed_part_builtin = @view.FnClassifier(name="seed-part-bi", run=inp => {
    let out : Array[@view.Fact] = [
      @view.Fact(
        target=Whole,
        key=@view.FactKey::type_key(),
        value="Requirements Specification",
      ),
      @view.Fact(target=Whole, key=rc_fkey("baseline"), value="proposed"),
    ]
    for p in inp.outline().all_parts() {
      if p.title() == Some("RENAMED Requirements") {
        out.push(
          @view.Fact(
            target=Part(p.key()),
            key=@view.FactKey::type_key(),
            value="Delta Section",
          ),
        )
        out.push(
          @view.Fact(
            target=Part(p.key()),
            key=rc_fkey("operation"),
            value="RENAMED",
          ),
        )
        out.push(
          @view.Fact(target=Part(p.key()), key=rc_fkey("tag"), value="Step"),
        )
      }
    }
    ReadOnlyArray::from_array(out[:])
  })
  let seed_part_root = @view.FnClassifier(name="seed-part-root", run=inp => {
    let out : Array[@view.Fact] = []
    for p in inp.outline().all_parts() {
      if p.title() == Some("RENAMED Requirements") {
        out.push(
          @view.Fact(target=Part(p.key()), key=rc_fkey("tag"), value="Warning"),
        )
        // Duplicate of BuiltIn fact under PolicyRoot origin must deduplicate.
        out.push(
          @view.Fact(target=Part(p.key()), key=rc_fkey("tag"), value="Step"),
        )
      }
    }
    ReadOnlyArray::from_array(out[:])
  })
  // A first Rego classifier emits a range fact on line 5 so `input.ranges` is populated.
  let seed_range_rego = @packs.RegoClassifier::from_source(
    name=rc_rule_name("seed-range"),
    source=rc_file("rules/seed.yaml"),
    module_source=(
      #|package seed
      #|facts contains {"part": l.part, "start": l.start, "end": l.start + 19, "key": "ears-role", "value": "trigger"} if {
      #|  some l in input.lines
      #|  startswith(l.text, "WHEN a push arrives")
      #|}
      #|
    ),
  )

  let cls_input = capture_classifier_input(
    doc_text,
    prior=[
      (seed_part_builtin, @view.FactOrigin::BuiltIn),
      (seed_part_root, @view.FactOrigin::PolicyRoot),
      (seed_range_rego, @view.FactOrigin::PolicyRoot),
    ],
    observer_origin=rc_layer("ops"),
  )
  let encoded = @packs.build_rego_classifier_input(cls_input)
  let json = encoded.to_json_string()

  // Locate list and list-item keys from the real MarkdownProvider outline.
  let mut list_key = ""
  let mut first_item_key = ""
  let mut renamed_sec_key = ""
  for p in cls_input.outline().all_parts() {
    if p.title() == Some("RENAMED Requirements") {
      renamed_sec_key = p.key().as_str()
    }
    if p.kind() is List {
      list_key = p.key().as_str()
    }
    if p.kind() is ListItem && first_item_key.is_empty() {
      first_item_key = p.key().as_str()
    }
  }

  @expect.expect_all(s => {
    s.expect(renamed_sec_key).to_equal("0.1")
    s.expect(list_key).to_equal("0.1.0")
    s.expect(first_item_key).to_equal("0.1.0.0")
    // No null, no path, no identifier, no origin, no links/documents/bundles.
    s.expect(json.contains(":null")).to_equal(false)
    s.expect(json.contains("\"origin\"")).to_equal(false)
    s.expect(json.contains("\"path\"")).to_equal(false)
    s.expect(json.contains("\"documents\"")).to_equal(false)
    s.expect(json.contains("\"bundles\"")).to_equal(false)
    s.expect(json.contains("\"links\"")).to_equal(false)
    // Sorted, deduplicated two-origin facts on part 0.1.
    s.expect(json.contains("\"tag\":[\"Step\",\"Warning\"]")).to_equal(true)
    s
    .expect(
      json.contains(
        "\"operation\":[\"RENAMED\"],\"tag\":[\"Step\",\"Warning\"],\"type\":[\"Delta Section\"]",
      ),
    )
    .to_equal(true)
    // Ranges contains the ears-role trigger fact.
    s.expect(json.contains("\"ears-role\":[\"trigger\"]")).to_equal(true)
  })

  // Verify through a Rego classifier inspecting the encoded input directly:
  // - top-level part "0" has no `parent`
  // - section "0.1" has `parent == "0"`, `level == 2`, `title == "RENAMED Requirements"`, `first_line == 7`, `last_line == 11`
  // - line 9 (`- FROM: Old name`) has `part == "0.1.0"` (the List, NOT the ListItem "0.1.0.0")
  // - `time.now_ns() == 0`
  // - `input.ranges` has the `ears-role` trigger fact
  // - `input.resource.facts.type` contains "Requirements Specification", and
  //   `input.resource.facts.baseline` contains "proposed"
  let check_input_rego = @packs.RegoClassifier::from_source(
    name=rc_rule_name("inspect-input"),
    source=rc_file("rules/check.yaml"),
    module_source=(
      #|package inspect_in
      #|
      #|facts contains {"part": "0", "key": "epoch-zero", "value": "yes"} if {
      #|  time.now_ns() == 0
      #|}
      #|
      #|facts contains {"part": "0", "key": "root-no-parent", "value": "yes"} if {
      #|  some p in input.parts
      #|  p.key == "0"
      #|  not p.parent
      #|  p.kind == "section"
      #|  p.level == 1
      #|  p.title == "Spec Delta"
      #|}
      #|
      #|facts contains {"part": "0.1", "key": "renamed-ok", "value": "yes"} if {
      #|  "Requirements Specification" in input.resource.facts.type
      #|  "proposed" in input.resource.facts.baseline
      #|  some p in input.parts
      #|  p.key == "0.1"
      #|  p.parent == "0"
      #|  p.kind == "section"
      #|  p.level == 2
      #|  p.title == "RENAMED Requirements"
      #|  p.first_line == 7
      #|  p.last_line == 11
      #|  "Delta Section" in p.facts.type
      #|  "RENAMED" in p.facts.operation
      #|  p.facts.tag == ["Step", "Warning"]
      #|}
      #|
      #|facts contains {"part": l.part, "start": l.start, "end": l.end, "key": "rename-from", "value": "Old name"} if {
      #|  some l in input.lines
      #|  l.number == 9
      #|  l.part == "0.1.0"
      #|  l.text == "- FROM: Old name"
      #|}
      #|
      #|facts contains {"part": r.part, "key": "saw-range", "value": "yes"} if {
      #|  some r in input.ranges
      #|  "trigger" in r.facts["ears-role"]
      #|}
      #|
    ),
  )
  let view = build_doc_view(doc_text, [
    (seed_part_builtin, @view.FactOrigin::BuiltIn),
    (seed_part_root, @view.FactOrigin::PolicyRoot),
    (seed_range_rego, @view.FactOrigin::PolicyRoot),
    (check_input_rego, rc_layer("ops")),
  ])
  let p0 = @view.PartKey("0")
  let p01 = @view.PartKey("0.1")
  let p010 = @view.PartKey("0.1.0")
  @expect.expect_all(s => {
    s
    .expect(view.value_of(Part(p0), rc_fkey("epoch-zero")))
    .to_equal(Some("yes"))
    s
    .expect(view.value_of(Part(p0), rc_fkey("root-no-parent")))
    .to_equal(Some("yes"))
    s
    .expect(view.value_of(Part(p01), rc_fkey("renamed-ok")))
    .to_equal(Some("yes"))
    s.expect(view.ranges_in(p010, rc_fkey("rename-from")).length()).to_equal(1)
    s
    .expect(view.ranges_in(p010, rc_fkey("rename-from"))[0].1)
    .to_equal("Old name")
    s
    .expect(
      view
      .facts()
      .iter()
      .any(f => f.key() == rc_fkey("saw-range") && f.value() == "yes"),
    )
    .to_equal(true)
    s
    .expect(view.values_of(Whole, @packs.classifier_problem_key()).is_empty())
    .to_equal(true)
  })
}

///|
test "TIER-2: frontmatter-only document, frontmatter+heading, empty outline, and Scheme selector part" {
  // 1. Document with only frontmatter -> parts is [], lines 1..3 have no `part`.
  let fm_only = "---\ntype: Note\n---\n"
  let fm_input = capture_classifier_input(fm_only)
  let fm_json = @packs.build_rego_classifier_input(fm_input).to_json_string()
  let fm_rego = @packs.RegoClassifier::from_source(
    name=rc_rule_name("fm-only-check"),
    source=rc_file("rules/fm.yaml"),
    module_source=(
      #|package fm
      #|facts contains {"part": "0", "key": "bad", "value": "should-not-run"} if {
      #|  some l in input.lines
      #|  l.part
      #|}
      #|
    ),
  )
  let fm_view = build_doc_view(fm_only, [
    (fm_rego, @view.FactOrigin::PolicyRoot),
  ])
  @expect.expect_all(s => {
    s.expect(fm_input.outline().is_empty()).to_equal(true)
    s.expect(fm_json.contains("\"parts\":[]")).to_equal(true)
    s.expect(fm_json.contains("\"part\":")).to_equal(false)
    s.expect(fm_json.contains(":null")).to_equal(false)
    s.expect(fm_json.contains("\"number\":3")).to_equal(true)
    s.expect(fm_json.contains("\"number\":4")).to_equal(false)
    s
    .expect(
      fm_view.values_of(Whole, @packs.classifier_problem_key()).is_empty(),
    )
    .to_equal(true)
  })

  // 2. Frontmatter on lines 1..3 + heading `# Title` on line 4.
  let fm_heading = "---\ntype: Note\n---\n# Title\n"
  let fmh_rego = @packs.RegoClassifier::from_source(
    name=rc_rule_name("fm-heading"),
    source=rc_file("rules/fm.yaml"),
    module_source=(
      #|package fmh
      #|facts contains {"part": l4.part, "key": "fm-lines-unassigned", "value": "yes"} if {
      #|  count(input.lines) == 4
      #|  not input.lines[0].part
      #|  not input.lines[1].part
      #|  not input.lines[2].part
      #|  l4 := input.lines[3]
      #|  l4.number == 4
      #|  l4.part == "0"
      #|  l4.text == "# Title"
      #|}
      #|
    ),
  )
  let fmh_view = build_doc_view(fm_heading, [
    (fmh_rego, @view.FactOrigin::PolicyRoot),
  ])
  @expect.expect(
    fmh_view.value_of(Part(@view.PartKey("0")), rc_fkey("fm-lines-unassigned")),
  ).to_equal(Some("yes"))

  // 3. Empty outline (no structure provider) -> parts is [], lines have no `part`.
  let empty_reg = @view.ProviderRegistry::empty()
  let empty_inp = capture_classifier_input("hello\nworld\n", registry=empty_reg)
  let empty_json = @packs.build_rego_classifier_input(empty_inp).to_json_string()
  @expect.expect_all(s => {
    s.expect(empty_json.contains("\"parts\":[]")).to_equal(true)
    s.expect(empty_json.contains("\"part\":")).to_equal(false)
    s.expect(empty_json.contains("\"text\":\"hello\"")).to_equal(true)
    s.expect(empty_json.contains("\"text\":\"world\"")).to_equal(true)
    s.expect(empty_json.contains(":null")).to_equal(false)
  })

  // 3b. Empty document (0 bytes) -> parts is [], lines is [], runs cleanly.
  let blank_inp = capture_classifier_input("", registry=empty_reg)
  let blank_json = @packs.build_rego_classifier_input(blank_inp).to_json_string()
  @expect.expect_all(s => {
    s.expect(blank_json.contains("\"parts\":[]")).to_equal(true)
    s.expect(blank_json.contains("\"lines\":[]")).to_equal(true)
    s.expect(blank_json.contains(":null")).to_equal(false)
  })

  // 3c. Fenced code block & quote parts + line inside code block maps to code-block part,
  //     and caller_facts (e.g. `change` derived from location) appear in `resource.facts`.
  let cb_doc =
    #|# Guide
    #|
    #|> Warning: check first
    #|
    #|```sh
    #|echo hi
    #|```
    #|
  let cb_rego = @packs.RegoClassifier::from_source(
    name=rc_rule_name("cb-and-quote"),
    source=rc_file("rules/cb.yaml"),
    module_source=(
      #|package cb
      #|kind_of[p.key] := p.kind if some p in input.parts
      #|facts contains {"part": l.part, "key": "in-code", "value": "yes"} if {
      #|  some l in input.lines
      #|  l.text == "echo hi"
      #|  kind_of[l.part] == "code-block"
      #|}
      #|facts contains {"part": p.key, "key": "saw-quote", "value": c} if {
      #|  some p in input.parts
      #|  p.kind == "quote"
      #|  some c in input.resource.facts.change
      #|}
      #|
    ),
  )
  let cb_view_a = build_doc_view(
    cb_doc,
    [(cb_rego, @view.FactOrigin::PolicyRoot)],
    caller_facts=[
      (
        @view.Fact(target=Whole, key=rc_fkey("change"), value="add-thing"),
        @view.FactOrigin::BuiltIn,
      ),
    ],
  )
  let cb_view_b = build_doc_view(
    cb_doc,
    [(cb_rego, @view.FactOrigin::PolicyRoot)],
    caller_facts=[
      (
        @view.Fact(target=Whole, key=rc_fkey("change"), value="add-gate"),
        @view.FactOrigin::BuiltIn,
      ),
    ],
  )
  @expect.expect_all(s => {
    s
    .expect(
      cb_view_a
      .facts()
      .iter()
      .any(f => f.key() == rc_fkey("in-code") && f.value() == "yes"),
    )
    .to_equal(true)
    s
    .expect(
      cb_view_a
      .facts()
      .iter()
      .any(f => f.key() == rc_fkey("saw-quote") && f.value() == "add-thing"),
    )
    .to_equal(true)
    s
    .expect(
      cb_view_b
      .facts()
      .iter()
      .any(f => f.key() == rc_fkey("saw-quote") && f.value() == "add-gate"),
    )
    .to_equal(true)
  })

  // 4. Part with Scheme selector (`office.selector/1`) -> no start/end/first_line/last_line,
  //    and part fact (without range) succeeds while range fact fails.
  let scheme_reg = @view.ProviderRegistry::empty().with_provider(SchemeTestProvider::{
  })
  let scheme_inp = capture_classifier_input("Slide text\n", registry=scheme_reg)
  let scheme_json = @packs.build_rego_classifier_input(scheme_inp).to_json_string()
  let scheme_ok_rego = @packs.RegoClassifier::from_source(
    name=rc_rule_name("tag-slide"),
    source=rc_file("rules/office.yaml"),
    module_source=(
      #|package office
      #|facts contains {"part": p.key, "key": "type", "value": "Slide"} if {
      #|  some p in input.parts
      #|  p.kind == "slide"
      #|  not p.start
      #|  not p.end
      #|  not p.first_line
      #|  not p.last_line
      #|}
      #|
    ),
  )
  let scheme_bad_range_rego = @packs.RegoClassifier::from_source(
    name=rc_rule_name("bad-slide-range"),
    source=rc_file("rules/office.yaml"),
    module_source=(
      #|package office_bad
      #|facts := [{"part": "0", "start": 0, "end": 5, "key": "type", "value": "Slide"}]
      #|
    ),
  )
  let scheme_view = build_doc_view(
    "Slide text\n",
    [
      (scheme_ok_rego, @view.FactOrigin::PolicyRoot),
      (scheme_bad_range_rego, @view.FactOrigin::PolicyRoot),
    ],
    registry=scheme_reg,
  )
  let scheme_probs = scheme_view.values_of(
    Whole,
    @packs.classifier_problem_key(),
  )
  @expect.expect_all(s => {
    s.expect(scheme_json.contains("\"kind\":\"slide\"")).to_equal(true)
    s.expect(scheme_json.contains("\"first_line\"")).to_equal(false)
    s.expect(scheme_json.contains("\"last_line\"")).to_equal(false)
    s.expect(scheme_json.contains(":null")).to_equal(false)
    s
    .expect(
      scheme_view.value_of(Part(@view.PartKey("0")), @view.FactKey::type_key()),
    )
    .to_equal(Some("Slide"))
    s.expect(scheme_probs.length()).to_equal(1)
    s
    .expect(scheme_probs[0].has_prefix("bad-slide-range in rules/office.yaml:"))
    .to_equal(true)
    s.expect(scheme_probs[0].contains("no text range")).to_equal(true)
  })
}

///|
test "TIER-5 & A1: without_classifier_problems hides classifier-problem across all tiers while preserving original input and view" {
  let doc_text =
    #|---
    #|type: Runbook
    #|---
    #|# Restart
    #|
    #|## Step 1: Stop
    #|
    #|Body.
    #|
  // 1. Direct test outside pkgs/resource/view: ClassifierInput::without_key
  //    copies without classifier-problem and leaves original input unchanged.
  let failing_rego = @packs.RegoClassifier::from_source(
    name=rc_rule_name("broken-first"),
    source=rc_file("rules/team.yaml"),
    module_source=(
      #|package broken
      #|facts := [{"part": "0", "key": "type", "value": "X", "origin": "policy-root"}]
      #|
    ),
  )
  let raw_input_after_fail = capture_classifier_input(
    doc_text,
    prior=[(failing_rego, @view.FactOrigin::PolicyRoot)],
    observer_origin=@view.FactOrigin::PolicyRoot,
  )
  let prob_key = @packs.classifier_problem_key()
  let copied = raw_input_after_fail.without_key(prob_key)
  let saw_problem_in_copy : Ref[Bool] = { val: true, }
  let unchanged_code_cls = @view.FnClassifier(name="unchanged-code", run=inp => {
    saw_problem_in_copy.val = !inp.values_of(Whole, prob_key).is_empty()
    []
  })
  ignore(unchanged_code_cls.classify(copied))
  @expect.expect_all(s => {
    s.expect(saw_problem_in_copy.val).to_equal(false)
    // Original input STILL has the classifier-problem fact.
    s
    .expect(raw_input_after_fail.values_of(Whole, prob_key).length())
    .to_equal(1)
  })

  // 2. Sequence of failed Rego classifier -> pattern rule selecting on
  //    classifier-problem -> code classifier -> second Rego classifier,
  //    all wrapped with `without_classifier_problems`.
  let pack = @packs.RulePack(
    rc_origin("rules/pat.yaml"),
    (
      #|pack: pat
      #|classify:
      #|  - name: pat-on-problem
      #|    in: { classifier-problem: "broken-first in rules/team.yaml: unknown key `origin` in fact object" }
      #|    match: { kind: section, level: 2 }
      #|    assert: { type: SawProblem }
      #|  - name: pat-normal
      #|    in: { type: Runbook }
      #|    match: { kind: section, level: 2 }
      #|    assert: { type: Step }
      #|
    ),
  )
  let pat_on_prob = @packs.without_classifier_problems(
    pack.classifiers()[0].to_classifier(),
  )
  let pat_normal = @packs.without_classifier_problems(
    pack.classifiers()[1].to_classifier(),
  )
  let code_saw_problem : Ref[Bool] = { val: true, }
  let root_key = @view.PartKey("0")
  let code_after = @packs.without_classifier_problems(
    @view.FnClassifier(name="code-after", run=inp => {
      code_saw_problem.val = inp.facts().iter().any(f => f.key() == prob_key)
      [@view.Fact(target=Part(root_key), key=rc_fkey("code-ran"), value="yes")]
    }),
  )
  let rego_after = @packs.without_classifier_problems(
    @packs.RegoClassifier::from_source(
      name=rc_rule_name("rego-after"),
      source=rc_file("rules/team.yaml"),
      module_source=(
        #|package after
        #|facts contains {"part": "0", "key": "rego-saw-no-problem", "value": "yes"} if {
        #|  not input.resource.facts["classifier-problem"]
        #|}
        #|facts contains {"part": p.key, "key": "after-step", "value": "yes"} if {
        #|  some p in input.parts
        #|  "Step" in p.facts.type
        #|}
        #|
      ),
    ),
  )

  let wrapped_failing = @packs.without_classifier_problems(failing_rego)
  @expect.expect(wrapped_failing.name()).to_equal("broken-first")
  let view = build_doc_view(doc_text, [
    (wrapped_failing, @view.FactOrigin::PolicyRoot),
    (pat_on_prob, @view.FactOrigin::PolicyRoot),
    (pat_normal, @view.FactOrigin::PolicyRoot),
    (code_after, @view.FactOrigin::BuiltIn),
    (rego_after, @view.FactOrigin::PolicyRoot),
  ])
  let probs = view.values_of(Whole, prob_key)
  @expect.expect_all(s => {
    s.expect(code_saw_problem.val).to_equal(false)
    s.expect(view.parts_with(type_="SawProblem").is_empty()).to_equal(true)
    s.expect(view.parts_with(type_="Step").length()).to_equal(1)
    s
    .expect(view.value_of(Part(@view.PartKey("0")), rc_fkey("code-ran")))
    .to_equal(Some("yes"))
    s
    .expect(
      view.value_of(Part(@view.PartKey("0")), rc_fkey("rego-saw-no-problem")),
    )
    .to_equal(Some("yes"))
    s
    .expect(view.value_of(Part(@view.PartKey("0.0")), rc_fkey("after-step")))
    .to_equal(Some("yes"))
    // The view retains the classifier-problem fact with the failed classifier's origin.
    s.expect(probs.length()).to_equal(1)
    s.expect(probs[0].contains("origin")).to_equal(true)
    s
    .expect(view.origins_of(Whole, prob_key, probs[0]))
    .to_equal([@view.FactOrigin::PolicyRoot])
  })
}

///|
test "TIER-3 & TIER-5: output decoding valid/undefined/invalid cases, all-or-nothing, list-item range, and DecimalLimit" {
  let doc_text =
    #|# Title
    #|
    #|- FROM: Old name
    #|
  let base_input = capture_classifier_input(doc_text)
  let prob_key = @packs.classifier_problem_key()
  let limits = @packs.RegoClassifierLimits::default()

  // Direct call to decode_rego_classifier_output with a non-collection (object).
  let obj_val = @packs.build_rego_classifier_input(base_input)
  let decode_obj : Result[
    ReadOnlyArray[@view.Fact],
    @packs.RegoClassifierDecodeError,
  ] = Ok(
    @packs.decode_rego_classifier_output(
      obj_val,
      base_input.outline(),
      base_input.text(),
      limits,
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect(decode_obj).to_equal(Err(NotCollection(actual_type="object")))

  // Helper to run one Rego module on doc_text.
  let run_one = (cname : String, src : String) => {
    let cls = @packs.RegoClassifier::from_source(
      name=rc_rule_name(cname),
      source=rc_file("rules/team.yaml"),
      module_source=src,
    ) catch {
      PackError(problem~, ..) =>
        fail("compile failed for \{cname}: \{problem.message()}")
    }
    cls.classify(base_input)
  }

  // 1. Valid set and array outputs.
  let valid_set = run_one(
    "valid-set", "package p\nfacts contains {\"part\": \"0\", \"key\": \"tag\", \"value\": \"ok\"}\n",
  )
  let valid_arr = run_one(
    "valid-arr", "package p\nfacts := [{\"part\": \"0\", \"start\": 0, \"end\": 7, \"key\": \"title\", \"value\": \"# Title\"}]\n",
  )
  // 2. Undefined target rule -> empty facts, NO classifier-problem.
  let undef_out = run_one(
    "undef", "package p\nfacts contains {\"part\": \"0\", \"key\": \"k\", \"value\": \"v\"} if { false }\n",
  )
  @expect.expect_all(s => {
    s.expect(valid_set.length()).to_equal(1)
    s.expect(valid_set[0].key()).to_equal(rc_fkey("tag"))
    s.expect(valid_arr.length()).to_equal(1)
    s.expect(valid_arr[0].target() is Within(_, _)).to_equal(true)
    s.expect(undef_out.is_empty()).to_equal(true)
  })

  // 3. Invalid outputs: every case must return ONLY 1 classifier-problem and 0 normal facts.
  let bad_cases : Array[(String, String, String)] = [
    ("not-coll", "package p\nfacts := 42\n", "set or an array"),
    ("not-obj", "package p\nfacts := [\"bad\"]\n", "object"),
    (
      "unknown-origin", "package p\nfacts := [{\"part\": \"0\", \"key\": \"type\", \"value\": \"W\", \"origin\": \"policy-root\"}]\n",
      "origin",
    ),
    (
      "missing-part", "package p\nfacts := [{\"key\": \"type\", \"value\": \"W\"}]\n",
      "part",
    ),
    (
      "missing-key", "package p\nfacts := [{\"part\": \"0\", \"value\": \"W\"}]\n",
      "key",
    ),
    (
      "missing-value", "package p\nfacts := [{\"part\": \"0\", \"key\": \"type\"}]\n",
      "value",
    ),
    (
      "num-value", "package p\nfacts := [{\"part\": \"0\", \"key\": \"count\", \"value\": 2}]\n",
      "string",
    ),
    (
      "empty-value", "package p\nfacts := [{\"part\": \"0\", \"key\": \"type\", \"value\": \"\"}]\n",
      "at least one character",
    ),
    (
      "empty-key", "package p\nfacts := [{\"part\": \"0\", \"key\": \"\", \"value\": \"W\"}]\n",
      "fact key",
    ),
    (
      "unknown-part", "package p\nfacts := [{\"part\": \"9\", \"key\": \"type\", \"value\": \"W\"}]\n",
      "unknown part",
    ),
    (
      "half-start", "package p\nfacts := [{\"part\": \"0\", \"start\": 0, \"key\": \"k\", \"value\": \"v\"}]\n",
      "end",
    ),
    (
      "half-end", "package p\nfacts := [{\"part\": \"0\", \"end\": 5, \"key\": \"k\", \"value\": \"v\"}]\n",
      "start",
    ),
    (
      "float-start", "package p\nfacts := [{\"part\": \"0\", \"start\": 1.5, \"end\": 5, \"key\": \"k\", \"value\": \"v\"}]\n",
      "32-bit integer",
    ),
    (
      "negative-start", "package p\nfacts := [{\"part\": \"0\", \"start\": -1, \"end\": 2, \"key\": \"k\", \"value\": \"v\"}]\n",
      "invalid text range",
    ),
    (
      "string-start", "package p\nfacts := [{\"part\": \"0\", \"start\": \"0\", \"end\": 2, \"key\": \"k\", \"value\": \"v\"}]\n",
      "integer",
    ),
    (
      "whitespace-key", "package p\nfacts := [{\"part\": \"0\", \"key\": \" type \", \"value\": \"W\"}]\n",
      "fact key",
    ),
    (
      "reversed-range", "package p\nfacts := [{\"part\": \"0\", \"start\": 5, \"end\": 2, \"key\": \"k\", \"value\": \"v\"}]\n",
      "invalid text range",
    ),
    (
      "list-item-marker",
      // Full line `- FROM: Old name` starts at the `- ` marker, which is before
      // ListItem `0.0.0`'s TextSpan start.
      (
        #|package p
        #|facts := [{"part": "0.0.0", "start": l.start, "end": l.end, "key": "rename-from", "value": "Old name"} |
        #|  some l in input.lines
        #|  l.text == "- FROM: Old name"
        #|]
        #|
      ),
      "outside part",
    ),
    (
      "all-or-nothing",
      // First object is valid, second object is out of range -> zero facts!
      (
        #|package p
        #|facts := [
        #|  {"part": "0", "key": "type", "value": "Good"},
        #|  {"part": "0", "start": 0, "end": 9999, "key": "type", "value": "Bad"},
        #|]
        #|
      ),
      "outside part",
    ),
  ]

  for tc in bad_cases {
    let (cname, mod_src, expected_substr) = tc
    let res = run_one(cname, mod_src)
    @expect.expect_all(s => {
      s.expect(res.length()).to_equal(1)
      s.expect(res[0].target()).to_equal(@view.Target::Whole)
      s.expect(res[0].key()).to_equal(prob_key)
      s
      .expect(res[0].value().has_prefix("\{cname} in rules/team.yaml:"))
      .to_equal(true)
      s.expect(res[0].value().contains(expected_substr)).to_equal(true)
    })
  }

  // 4. DecimalLimit failure names the operator/built-in and digit count.
  let dec_add = run_one(
    "runbook-size",
    (
      #|package dec
      #|facts contains {"part": "0", "key": "x", "value": "y"} if {
      #|  p1 := 1e10
      #|  p2 := p1 * p1
      #|  p3 := p2 * p2
      #|  p4 := p3 * p3 * p2
      #|  q1 := p4 * p4
      #|  q2 := q1 * q1
      #|  q3 := q2 * q2 * q1
      #|  r1 := q3 * q3
      #|  r2 := r1 * r1
      #|  r3 := r2 * r2 * r1
      #|  s1 := r3 * r3
      #|  s2 := s1 * s1
      #|  s3 := s2 * s2 * s1
      #|  t1 := s3 * s3
      #|  t2 := t1 * t1
      #|  t3 := t2 * t2 * t1
      #|  u1 := t3 * t3
      #|  u2 := u1 * u1
      #|  u3 := u2 * u2 * u1
      #|  v := u3 + 1
      #|  v > 0
      #|}
      #|
    ),
  )
  let dec_lsh = run_one(
    "runbook-bits",
    (
      #|package dec2
      #|facts contains {"part": "0", "key": "x", "value": "y"} if {
      #|  v := bits.lsh(1, 33219282)
      #|  v > 0
      #|}
      #|
    ),
  )
  @expect.expect_all(s => {
    s.expect(dec_add.length()).to_equal(1)
    s.expect(dec_add[0].key()).to_equal(prob_key)
    s
    .expect(dec_add[0].value().has_prefix("runbook-size in rules/team.yaml:"))
    .to_equal(true)
    s.expect(dec_add[0].value().contains("plus")).to_equal(true)
    s.expect(dec_add[0].value().contains("10000001")).to_equal(true)

    s.expect(dec_lsh.length()).to_equal(1)
    s.expect(dec_lsh[0].key()).to_equal(prob_key)
    s
    .expect(dec_lsh[0].value().has_prefix("runbook-bits in rules/team.yaml:"))
    .to_equal(true)
    s.expect(dec_lsh[0].value().contains("bits.lsh")).to_equal(true)
    s.expect(dec_lsh[0].value().contains("10000001")).to_equal(true)
  })
}

///|
test "LIMIT-1: output fact-object and code-point limits at exact boundaries (low base, 5001 lines, and 5001 x 200-char lines)" {
  let prob_key = @packs.classifier_problem_key()

  // 1. Low caller base: base=4 on a 2-line document -> limit = max(4, 4*2) = 8.
  let two_lines = "# Heading\nBody\n"
  let two_inp = capture_classifier_input(two_lines)
  let low_lim = @packs.RegoClassifierLimits(max_fact_objects_base=4)
  let emit_n_objs = (
    n : Int32,
    lim : @packs.RegoClassifierLimits,
    inp : @view.ClassifierInput,
  ) => {
    let cls = @packs.RegoClassifier::from_source(
      name=rc_rule_name("emit-objs"),
      source=rc_file("rules/team.yaml"),
      module_source=(
        $|package objs
        $|facts := [{"part": "0", "key": "k", "value": "v"} | some _ in numbers.range(1, \{n})]
        $|
      ),
      own_budget=rc_budget(500000),
      view_budget=@packs.ViewStepBudget(lim),
    )
    cls.classify(inp)
  }
  let ok8 = emit_n_objs(8, low_lim, two_inp)
  let fail9 = emit_n_objs(9, low_lim, two_inp)
  @expect.expect_all(s => {
    s.expect(ok8.length()).to_equal(8)
    s.expect(fail9.length()).to_equal(1)
    s.expect(fail9[0].key()).to_equal(prob_key)
    s
    .expect(fail9[0].value())
    .to_equal(
      "emit-objs in rules/team.yaml: output has more than 8 fact objects",
    )
  })

  // 2. Code-point counting uses Unicode code points (emoji = 1 cp, not 2 UTF-16 units)
  //    at a small base=40 on a 4-char document -> limit = 40.
  let tiny_inp = capture_classifier_input("# A\n")
  let small_cp_lim = @packs.RegoClassifierLimits(max_code_points_base=40)
  // key "k" (1 cp) + value of 39 emoji/chars (39 cp) = 40 cp -> passes!
  // key "k" (1 cp) + value of 40 emoji/chars (40 cp) = 41 cp -> fails!
  let cp40 = @packs.RegoClassifier::from_source(
    name=rc_rule_name("cp-exact"),
    source=rc_file("rules/team.yaml"),
    module_source=(
      #|package cp
      #|facts := [{"part": "0", "key": "k", "value": "😀😀😀😀😀😀😀😀😀😀12345678901234567890123456789"}]
      #|
    ),
    view_budget=@packs.ViewStepBudget(small_cp_lim),
  ).classify(tiny_inp)
  let cp41 = @packs.RegoClassifier::from_source(
    name=rc_rule_name("cp-over"),
    source=rc_file("rules/team.yaml"),
    module_source=(
      #|package cp
      #|facts := [{"part": "0", "key": "k", "value": "😀😀😀😀😀😀😀😀😀😀123456789012345678901234567890"}]
      #|
    ),
    view_budget=@packs.ViewStepBudget(small_cp_lim),
  ).classify(tiny_inp)
  @expect.expect_all(s => {
    s.expect(cp40.length()).to_equal(1)
    s.expect(cp40[0].key()).to_equal(rc_fkey("k"))
    s.expect(cp41.length()).to_equal(1)
    s.expect(cp41[0].key()).to_equal(prob_key)
    s
    .expect(cp41[0].value())
    .to_equal("cp-over in rules/team.yaml: output has more than 40 code points")
  })

  // 3. 5,001 lines (`- [ ] Task\n` x 5001) with default limits:
  //    4 * 5001 = 20004 fact objects -> 20004 passes, 20005 fails.
  let buf5001 = StringBuilder(capacity=60000)
  for _ in 0..<5001 {
    buf5001.write_string("- [ ] Task\n")
  }
  let inp5001 = capture_classifier_input(buf5001.to_string())
  let defs = @packs.RegoClassifierLimits::default()
  let ok20004 = emit_n_objs(20004, defs, inp5001)
  let fail20005 = emit_n_objs(20005, defs, inp5001)
  @expect.expect_all(s => {
    s.expect(ok20004.length()).to_equal(20004)
    s.expect(fail20005.length()).to_equal(1)
    s.expect(fail20005[0].key()).to_equal(prob_key)
    s
    .expect(fail20005[0].value())
    .to_equal(
      "emit-objs in rules/team.yaml: output has more than 20004 fact objects",
    )
  })

  // 4. 5,001 lines x 200-char labels (`- [ ] ` + 200 'a' + `\n` = 207 chars/line;
  //    5001 * 207 = 1,035,207 code points -> limit = 4 * 1,035,207 = 4,140,828).
  //    Construct a 1,000,000-char string in O(log N) Rego steps and test
  //    exact 4,140,828 (passes) and 4,140,829 (fails).
  let label200 = String::make(200, 'a')
  let line207 = "- [ ] \{label200}\n"
  let buf_long = StringBuilder(capacity=1040000)
  for _ in 0..<5001 {
    buf_long.write_string(line207)
  }
  // Use a single-part heading outline (fast) or empty+section outline? Use
  // SchemeTestProvider so outline building is O(1) while text length is exact 1,035,207!
  let scheme_reg = @view.ProviderRegistry::empty().with_provider(SchemeTestProvider::{
  })
  let long_inp = capture_classifier_input(
    buf_long.to_string(),
    registry=scheme_reg,
  )
  @expect.expect(long_inp.text().length()).to_equal(1035207)

  // Build exact 4,140,828 code points across 5 fact objects (each key="k" = 1 cp):
  // 4 * (1 + 1_000_000) = 4,000,004
  // 5th object needs 140,824 cp total -> key="k" (1) + value of 140,823 chars!
  let cp_module = (extra : String) => {
    (
      $|package bigcp
      $|s10 := "aaaaaaaaaa"
      $|s100 := concat("", [s10, s10, s10, s10, s10, s10, s10, s10, s10, s10])
      $|s1k := concat("", [s100, s100, s100, s100, s100, s100, s100, s100, s100, s100])
      $|s10k := concat("", [s1k, s1k, s1k, s1k, s1k, s1k, s1k, s1k, s1k, s1k])
      $|s100k := concat("", [s10k, s10k, s10k, s10k, s10k, s10k, s10k, s10k, s10k, s10k])
      $|s1m := concat("", [s100k, s100k, s100k, s100k, s100k, s100k, s100k, s100k, s100k, s100k])
      $|s40k := concat("", [s10k, s10k, s10k, s10k])
      $|s800 := concat("", [s100, s100, s100, s100, s100, s100, s100, s100])
      $|s23 := "aaaaaaaaaaaaaaaaaaaaaaa"
      $|s_rem := concat("", [s100k, s40k, s800, s23, "\{extra}"])
      $|facts := [
      $|  {"part": "0", "key": "k", "value": s1m},
      $|  {"part": "0", "key": "k", "value": s1m},
      $|  {"part": "0", "key": "k", "value": s1m},
      $|  {"part": "0", "key": "k", "value": s1m},
      $|  {"part": "0", "key": "k", "value": s_rem},
      $|]
      $|
    )
  }
  let ok_big_cp = @packs.RegoClassifier::from_source(
    name=rc_rule_name("big-cp"),
    source=rc_file("rules/team.yaml"),
    module_source=cp_module(""),
    view_budget=@packs.ViewStepBudget(defs),
  ).classify(long_inp)
  let fail_big_cp = @packs.RegoClassifier::from_source(
    name=rc_rule_name("big-cp"),
    source=rc_file("rules/team.yaml"),
    module_source=cp_module("x"),
    view_budget=@packs.ViewStepBudget(defs),
  ).classify(long_inp)
  @expect.expect_all(s => {
    s.expect(ok_big_cp.length()).to_equal(5)
    s.expect(ok_big_cp[0].key()).to_equal(rc_fkey("k"))
    s.expect(fail_big_cp.length()).to_equal(1)
    s.expect(fail_big_cp[0].key()).to_equal(prob_key)
    s
    .expect(fail_big_cp[0].value())
    .to_equal(
      "big-cp in rules/team.yaml: output has more than 4140828 code points",
    )
  })
}

///|
test "LIMIT-1: step budgets at exact n and n - 1 for own budget, per-classifier host limit, per-view total, failed grant, next doc, and built-in exemption" {
  let doc_text = "# Doc\n\n## Section\n\nParagraph.\n"
  let inp = capture_classifier_input(doc_text)
  let prob_key = @packs.classifier_problem_key()

  let work_src =
    #|package work
    #|facts contains {"part": "0", "key": "sum", "value": sprintf("%d", [n])} if {
    #|  n := count([x | some x in numbers.range(1, 200)])
    #|}
    #|
  let work_compiled = @packs.CompiledRegoClassifier::compile(
    name=rc_rule_name("work-rule"),
    source=rc_file("rules/team.yaml"),
    module_source=work_src,
    own_budget=rc_budget(100000),
  )
  let min_n = find_min_passing_budget(work_compiled, inp)
  @expect.expect(min_n > 1).to_equal(true)

  // 1. Per-classifier host limit: n passes, n - 1 fails naming host limit for one classifier.
  let lim_exact = @packs.RegoClassifierLimits(
    per_classifier_steps=min_n,
    total_view_steps=min_n.to_int64() * 10L,
  )
  let lim_short = @packs.RegoClassifierLimits(
    per_classifier_steps=min_n - 1,
    total_view_steps=min_n.to_int64() * 10L,
  )
  let host_ok = work_compiled
    .for_view(view_budget=@packs.ViewStepBudget(lim_exact))
    .classify(inp)
  let host_fail = work_compiled
    .for_view(view_budget=@packs.ViewStepBudget(lim_short))
    .classify(inp)
  @expect.expect_all(s => {
    s.expect(host_ok.length()).to_equal(1)
    s.expect(host_ok[0].key()).to_equal(rc_fkey("sum"))
    s.expect(host_ok[0].value()).to_equal("200")
    s.expect(host_fail.length()).to_equal(1)
    s.expect(host_fail[0].key()).to_equal(prob_key)
    s
    .expect(host_fail[0].value())
    .to_equal(
      "work-rule in rules/team.yaml: host limit of \{min_n - 1} steps for one classifier exceeded",
    )
  })

  // 2. Own budget below host limit: n passes, n - 1 fails naming own step budget (no "host limit").
  let own_ok = @packs.RegoClassifier::from_source(
    name=rc_rule_name("work-rule"),
    source=rc_file("rules/team.yaml"),
    module_source=work_src,
    own_budget=rc_budget(min_n),
  ).classify(inp)
  let own_fail = @packs.RegoClassifier::from_source(
    name=rc_rule_name("work-rule"),
    source=rc_file("rules/team.yaml"),
    module_source=work_src,
    own_budget=rc_budget(min_n - 1),
  ).classify(inp)
  @expect.expect_all(s => {
    s.expect(own_ok.length()).to_equal(1)
    s.expect(own_ok[0].key()).to_equal(rc_fkey("sum"))
    s.expect(own_fail.length()).to_equal(1)
    s.expect(own_fail[0].key()).to_equal(prob_key)
    s
    .expect(own_fail[0].value())
    .to_equal(
      "work-rule in rules/team.yaml: step budget of \{min_n - 1} exceeded",
    )
    s.expect(own_fail[0].value().contains("host limit")).to_equal(false)
  })

  // 3. Per-view total: first classifier has own_budget = grant1 (needs few steps),
  //    second classifier needs min_n steps.
  let grant1 = 5000
  let grant1_64 = grant1.to_int64()
  let min_n_64 = min_n.to_int64()
  let tiny_first_compiled = @packs.CompiledRegoClassifier::compile(
    name=rc_rule_name("first-rule"),
    source=rc_file("rules/a.rego"),
    module_source="package a\nfacts := [{\"part\": \"0\", \"key\": \"first\", \"value\": \"ok\"}]\n",
    own_budget=rc_budget(grant1),
  )

  // 3a. total = grant1 + min_n -> rest is min_n -> second classifier PASSES.
  let lim_tot_ok = @packs.RegoClassifierLimits(
    per_classifier_steps=1000000,
    total_view_steps=grant1_64 + min_n_64,
  )
  let vb_ok = @packs.ViewStepBudget(lim_tot_ok)
  let r1_ok = tiny_first_compiled.for_view(view_budget=vb_ok).classify(inp)
  let r2_ok = work_compiled.for_view(view_budget=vb_ok).classify(inp)

  // 3b. total = grant1 + min_n - 1 -> rest is min_n - 1 -> second FAILS naming total.
  let lim_tot_short = @packs.RegoClassifierLimits(
    per_classifier_steps=1000000,
    total_view_steps=grant1_64 + min_n_64 - 1L,
  )
  let vb_short = @packs.ViewStepBudget(lim_tot_short)
  ignore(tiny_first_compiled.for_view(view_budget=vb_short).classify(inp))
  let r2_short = work_compiled.for_view(view_budget=vb_short).classify(inp)

  // 3c. total = grant1 -> rest is 0 -> second is not evaluated, fails naming total.
  let lim_tot_zero = @packs.RegoClassifierLimits(
    per_classifier_steps=1000000,
    total_view_steps=grant1_64,
  )
  let vb_zero = @packs.ViewStepBudget(lim_tot_zero)
  ignore(tiny_first_compiled.for_view(view_budget=vb_zero).classify(inp))
  let r2_zero = work_compiled.for_view(view_budget=vb_zero).classify(inp)

  @expect.expect_all(s => {
    s.expect(r1_ok.length()).to_equal(1)
    s.expect(r2_ok.length()).to_equal(1)
    s.expect(r2_ok[0].key()).to_equal(rc_fkey("sum"))
    s.expect(vb_ok.remaining()).to_equal(0L)

    s.expect(r2_short.length()).to_equal(1)
    s.expect(r2_short[0].key()).to_equal(prob_key)
    s
    .expect(r2_short[0].value())
    .to_equal(
      "work-rule in rules/team.yaml: host limit of \{grant1_64 + min_n_64 - 1L} steps for one view exceeded",
    )

    s.expect(r2_zero.length()).to_equal(1)
    s.expect(r2_zero[0].key()).to_equal(prob_key)
    s
    .expect(r2_zero[0].value())
    .to_equal(
      "work-rule in rules/team.yaml: host limit of \{grant1_64} steps for one view exceeded",
    )
  })

  // 4. Failed classifier keeps its grant: invalid output still consumes grant1,
  //    so second classifier fails at host limit for one view.
  let bad_first = @packs.CompiledRegoClassifier::compile(
    name=rc_rule_name("bad-first"),
    source=rc_file("rules/a.rego"),
    module_source="package bad\nfacts := [{\"part\": \"0\", \"key\": \"k\", \"value\": \"v\", \"origin\": \"x\"}]\n",
    own_budget=rc_budget(grant1),
  )
  let vb_fail_keep = @packs.ViewStepBudget(lim_tot_zero)
  let bf_res = bad_first.for_view(view_budget=vb_fail_keep).classify(inp)
  let after_bf = tiny_first_compiled
    .for_view(view_budget=vb_fail_keep)
    .classify(inp)
  @expect.expect_all(s => {
    s.expect(bf_res.length()).to_equal(1)
    s.expect(bf_res[0].key()).to_equal(prob_key)
    s.expect(vb_fail_keep.remaining()).to_equal(0L)
    s.expect(after_bf.length()).to_equal(1)
    s.expect(after_bf[0].key()).to_equal(prob_key)
    s
    .expect(after_bf[0].value())
    .to_equal(
      "first-rule in rules/a.rego: host limit of \{grant1_64} steps for one view exceeded",
    )
  })

  // 5. Next document gets a fresh ViewStepBudget and succeeds.
  let vb_next_doc = @packs.ViewStepBudget(lim_tot_zero)
  let next_doc_res = tiny_first_compiled
    .for_view(view_budget=vb_next_doc)
    .classify(inp)
  @expect.expect_all(s => {
    s.expect(next_doc_res.length()).to_equal(1)
    s.expect(next_doc_res[0].key()).to_equal(rc_fkey("first"))
    s.expect(next_doc_res[0].value()).to_equal("ok")
  })

  // 6. Built-in profile classifier takes 0 from ViewStepBudget and succeeds even
  //    after non-built-in classifiers exhaust the view total; pattern & code
  //    classifiers also continue normally.
  let builtin_compiled = @packs.CompiledRegoClassifier::compile(
    name=rc_rule_name("openspec-renames"),
    source=rc_builtin("openspec"),
    module_source="package os\nfacts := [{\"part\": \"0\", \"key\": \"builtin-ok\", \"value\": \"yes\"}]\n",
    own_budget=rc_budget(10000),
  )
  let vb_exhausted = @packs.ViewStepBudget(lim_tot_zero)
  let pat_pack = @packs.RulePack(
    rc_origin("rules/p.yaml"),
    (
      #|pack: p
      #|classify:
      #|  - name: sec-tag
      #|    match: { kind: section, level: 2 }
      #|    assert: { type: SectionTag }
      #|
    ),
  )
  let view_after_exhaust = build_doc_view(doc_text, [
    (
      tiny_first_compiled.for_view(view_budget=vb_exhausted),
      rc_layer("product"),
    ),
    (work_compiled.for_view(view_budget=vb_exhausted), rc_layer("product")),
    (
      builtin_compiled.for_view(view_budget=vb_exhausted),
      @view.FactOrigin::BuiltIn,
    ),
    (pat_pack.classifiers()[0].to_classifier(), @view.FactOrigin::PolicyRoot),
  ])
  let probs_exhaust = view_after_exhaust.values_of(Whole, prob_key)
  @expect.expect_all(s => {
    s.expect(vb_exhausted.remaining()).to_equal(0L)
    s
    .expect(
      view_after_exhaust.value_of(
        Part(@view.PartKey("0")),
        rc_fkey("builtin-ok"),
      ),
    )
    .to_equal(Some("yes"))
    s
    .expect(
      view_after_exhaust.origins_of(
        Part(@view.PartKey("0")),
        rc_fkey("builtin-ok"),
        "yes",
      ),
    )
    .to_equal([@view.FactOrigin::BuiltIn])
    s
    .expect(view_after_exhaust.parts_with(type_="SectionTag").length())
    .to_equal(1)
    // Only work-rule failed; openspec-renames has no classifier-problem.
    s.expect(probs_exhaust.length()).to_equal(1)
    s.expect(probs_exhaust[0].contains("openspec-renames")).to_equal(false)
    s.expect(probs_exhaust[0].contains("work-rule")).to_equal(true)
  })

  // 7. Built-in classifier failing formats `<name> in profile <profile>: ...`.
  let builtin_fail = @packs.RegoClassifier::from_source(
    name=rc_rule_name("openspec-renames"),
    source=rc_builtin("openspec"),
    module_source=work_src,
    own_budget=rc_budget(min_n - 1),
  ).classify(inp)
  @expect.expect_all(s => {
    s.expect(builtin_fail.length()).to_equal(1)
    s.expect(builtin_fail[0].key()).to_equal(prob_key)
    s
    .expect(builtin_fail[0].value())
    .to_equal(
      "openspec-renames in profile openspec: step budget of \{min_n - 1} exceeded",
    )
  })

  // 8. Document selector predicate returning false skips evaluation and takes 0 steps.
  let vb_skip = @packs.ViewStepBudget(lim_tot_zero)
  let skipped = tiny_first_compiled
    .for_view(view_budget=vb_skip, matches_document=_ => false)
    .classify(inp)
  @expect.expect_all(s => {
    s.expect(skipped.is_empty()).to_equal(true)
    s.expect(vb_skip.remaining()).to_equal(grant1_64)
    s.expect(vb_skip.used()).to_equal(0L)
  })
}

///|
struct TouchingSpanProvider {
  trailing_only : Bool
}

///|
impl @view.StructureProvider for TouchingSpanProvider with fn media_type(_self) {
  @view.MediaType("application/x-touching-span-test") catch {
    _ => abort("valid media type")
  }
}

///|
impl @view.StructureProvider for TouchingSpanProvider with fn extensions(_self) {
  ["md"]
}

///|
impl @view.StructureProvider for TouchingSpanProvider with fn outline(
  self,
  text,
) {
  let r0 = @text.TextRange(start=0, end=5) catch { _ => abort("valid range") }
  let drafts : Array[@view.PartDraft] = if self.trailing_only {
    [@view.PartDraft(kind=Paragraph, selector=TextSpan(r0))]
  } else {
    let r1 = @text.TextRange(start=5, end=10) catch {
      _ => abort("valid range")
    }
    [
      @view.PartDraft(kind=Paragraph, selector=TextSpan(r0)),
      @view.PartDraft(kind=Paragraph, selector=TextSpan(r1)),
    ]
  }
  @view.Outline::from_drafts(text_length=text.length(), drafts~) catch {
    err => raise @view.StructureError::InvalidOutline(err)
  }
}

///|
test "TIER-2: half-open TextSpan empty line attribution at touching sibling and trailing boundaries" {
  // Touching siblings: part "0" = [0, 5) ("abcd\n"), part "1" = [5, 10) ("\nefgh").
  // Line 2 is blank at offset 5 (empty range start=5, end=5) -> belongs to part "1", NOT "0".
  let reg_touch = @view.ProviderRegistry::empty().with_provider(TouchingSpanProvider::{
    trailing_only: false,
  })
  let inp_touch = capture_classifier_input("abcd\n\nefgh", registry=reg_touch)
  let touch_json = @packs.build_rego_classifier_input(inp_touch).to_json_string()

  // Single span [0, 5) ("abcd\n") followed by trailing blank line at offset 5 ("\n").
  // Line 2 is outside [0, 5) -> `part` must be omitted.
  let reg_trail = @view.ProviderRegistry::empty().with_provider(TouchingSpanProvider::{
    trailing_only: true,
  })
  let inp_trail = capture_classifier_input("abcd\n\n", registry=reg_trail)
  let trail_json = @packs.build_rego_classifier_input(inp_trail).to_json_string()

  @expect.expect_all(s => {
    s
    .expect(
      touch_json.contains(
        "{\"end\":5,\"number\":2,\"part\":\"1\",\"start\":5,\"text\":\"\"}",
      ),
    )
    .to_equal(true)
    s
    .expect(
      trail_json.contains("{\"end\":5,\"number\":2,\"start\":5,\"text\":\"\"}"),
    )
    .to_equal(true)
  })
}

///|
test "TIER-5 & LIMIT-1: inside classifier-problem hidden, mul DecimalLimit, and default-floor output boundaries" {
  let doc_text = "# Top\n\n## Child\n\nBody.\n"
  let prob_key = @packs.classifier_problem_key()
  let root_key = @view.PartKey("0")

  // 1. Pattern rule using `match: { inside: { classifier-problem: ... } }` cannot
  //    see a `classifier-problem` fact placed on an ancestor part when wrapped.
  let seed_part_prob = @view.FnClassifier(name="seed-part-prob", run=_inp => {
    [@view.Fact(target=Part(root_key), key=prob_key, value="seeded-problem")]
  })
  let inside_pack = @packs.RulePack(
    rc_origin("rules/inside.yaml"),
    (
      #|pack: inside-test
      #|classify:
      #|  - name: inside-prob
      #|    match: { kind: section, level: 2, inside: { classifier-problem: seeded-problem } }
      #|    assert: { type: SawInsideProblem }
      #|
    ),
  )
  let wrapped_inside = @packs.without_classifier_problems(
    inside_pack.classifiers()[0].to_classifier(),
  )
  let view_inside = build_doc_view(doc_text, [
    (seed_part_prob, @view.FactOrigin::PolicyRoot),
    (wrapped_inside, @view.FactOrigin::PolicyRoot),
  ])
  @expect.expect(view_inside.parts_with(type_="SawInsideProblem").length()).to_equal(
    0,
  )

  // 2. Multiplication DecimalLimit reports `mul` and digit count.
  let inp = capture_classifier_input(doc_text)
  let dec_mul = @packs.RegoClassifier::from_source(
    name=rc_rule_name("runbook-mul"),
    source=rc_file("rules/team.yaml"),
    module_source=(
      #|package decmul
      #|facts contains {"part": "0", "key": "x", "value": "y"} if {
      #|  p1 := 1e10
      #|  p2 := p1 * p1
      #|  p3 := p2 * p2
      #|  p4 := p3 * p3 * p2
      #|  q1 := p4 * p4
      #|  q2 := q1 * q1
      #|  q3 := q2 * q2 * q1
      #|  r1 := q3 * q3
      #|  r2 := r1 * r1
      #|  r3 := r2 * r2 * r1
      #|  s1 := r3 * r3
      #|  s2 := s1 * s1
      #|  s3 := s2 * s2 * s1
      #|  t1 := s3 * s3
      #|  t2 := t1 * t1
      #|  t3 := t2 * t2 * t1
      #|  u1 := t3 * t3
      #|  u2 := u1 * u1
      #|  u3 := u2 * t3
      #|  x := u3 + 1
      #|  v := x * x
      #|  v > 0
      #|}
      #|
    ),
  ).classify(inp)
  @expect.expect_all(s => {
    s.expect(dec_mul.length()).to_equal(1)
    s.expect(dec_mul[0].key()).to_equal(prob_key)
    s
    .expect(dec_mul[0].value().has_prefix("runbook-mul in rules/team.yaml:"))
    .to_equal(true)
    s.expect(dec_mul[0].value().contains("mul")).to_equal(true)
  })

  // 3. Default floors on small document: 10,000 vs 10,001 fact objects, and
  //    1,048,576 vs 1,048,577 code points.
  let defs = @packs.RegoClassifierLimits::default()
  let emit_default_objs = (n : Int32) => {
    @packs.RegoClassifier::from_source(
      name=rc_rule_name("floor-objs"),
      source=rc_file("rules/team.yaml"),
      module_source=(
        $|package floorobjs
        $|facts := [{"part": "0", "key": "k", "value": "v"} | some _ in numbers.range(1, \{n})]
        $|
      ),
      own_budget=rc_budget(500000),
      view_budget=@packs.ViewStepBudget(defs),
    ).classify(inp)
  }
  let ok10k = emit_default_objs(10000)
  let fail10k1 = emit_default_objs(10001)

  // key "k" (1 cp) + value of 1,048,575 chars = 1,048,576 (passes); +1 char = 1,048,577 (fails).
  let floor_cp_mod = (extra : String) => {
    (
      $|package floorcp
      $|s10 := "aaaaaaaaaa"
      $|s100 := concat("", [s10, s10, s10, s10, s10, s10, s10, s10, s10, s10])
      $|s1k := concat("", [s100, s100, s100, s100, s100, s100, s100, s100, s100, s100])
      $|s10k := concat("", [s1k, s1k, s1k, s1k, s1k, s1k, s1k, s1k, s1k, s1k])
      $|s100k := concat("", [s10k, s10k, s10k, s10k, s10k, s10k, s10k, s10k, s10k, s10k])
      $|s1m := concat("", [s100k, s100k, s100k, s100k, s100k, s100k, s100k, s100k, s100k, s100k])
      $|s40k := concat("", [s10k, s10k, s10k, s10k])
      $|s8k := concat("", [s1k, s1k, s1k, s1k, s1k, s1k, s1k, s1k])
      $|s500 := concat("", [s100, s100, s100, s100, s100])
      $|s75 := concat("", [s10, s10, s10, s10, s10, s10, s10, "aaaaa"])
      $|val := concat("", [s1m, s40k, s8k, s500, s75, "\{extra}"])
      $|facts := [{"part": "0", "key": "k", "value": val}]
      $|
    )
  }
  let ok_floor_cp = @packs.RegoClassifier::from_source(
    name=rc_rule_name("floor-cp"),
    source=rc_file("rules/team.yaml"),
    module_source=floor_cp_mod(""),
    view_budget=@packs.ViewStepBudget(defs),
  ).classify(inp)
  let fail_floor_cp = @packs.RegoClassifier::from_source(
    name=rc_rule_name("floor-cp"),
    source=rc_file("rules/team.yaml"),
    module_source=floor_cp_mod("x"),
    view_budget=@packs.ViewStepBudget(defs),
  ).classify(inp)

  @expect.expect_all(s => {
    s.expect(ok10k.length()).to_equal(10000)
    s.expect(fail10k1.length()).to_equal(1)
    s.expect(fail10k1[0].key()).to_equal(prob_key)
    s
    .expect(fail10k1[0].value())
    .to_equal(
      "floor-objs in rules/team.yaml: output has more than 10000 fact objects",
    )
    s.expect(ok_floor_cp.length()).to_equal(1)
    s.expect(ok_floor_cp[0].key()).to_equal(rc_fkey("k"))
    s.expect(fail_floor_cp.length()).to_equal(1)
    s.expect(fail_floor_cp[0].key()).to_equal(prob_key)
    s
    .expect(fail_floor_cp[0].value())
    .to_equal(
      "floor-cp in rules/team.yaml: output has more than 1048576 code points",
    )
  })
}
