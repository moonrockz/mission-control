///|
/// A classifier entry in a plan or pack, with its origin and optional bundle
/// restriction (bundle-layer classifiers apply only to documents of that bundle).
priv enum PlannedClassifier {
  ProfileClassifiers(&@knowledge.Profile, @view.FactOrigin, @okf.BundleLabel?)
  /// A classifier rule of a rule pack, with the rule layer that has the pack.
  /// Its facts have the origin of that layer.
  PackClassifierRule(ClassifierRule, LayerOrigin, @okf.BundleLabel?)
  RegoPolicyClassifier(
    CompiledRegoClassifier,
    @view.FactOrigin,
    @okf.BundleLabel?,
  )
}

///|
fn to_okf_host_limits(
  limits : RegoClassifierLimits,
) -> @knowledge.ClassifierHostLimits {
  {
    per_classifier_steps: limits.per_classifier_steps,
    total_view_steps: limits.total_view_steps,
    max_fact_objects_base: limits.max_fact_objects_base,
    max_code_points_base: limits.max_code_points_base,
  }
}

///|
fn subject_of_doc(bundle : @okf.Bundle, doc : @okf.Document) -> @view.Subject {
  let raw = doc.store_path().to_string()
  let trimmed = if raw.has_prefix("/") { raw[1:].to_owned() } else { raw }
  let path = @resource.WorkspacePath(trimmed) catch {
    _ => {
      let fallback = "\{bundle.label()}/\{doc.path()}"
      @resource.WorkspacePath(fallback) catch {
        _ =>
          @resource.WorkspacePath("doc.md") catch {
            _ => abort("doc.md is a valid workspace path")
          }
      }
    }
  }
  Unbound(at=InWorkspace(path))
}

///|
fn build_document_view(
  bundle : @okf.Bundle,
  doc : @okf.Document,
  classifiers : ArrayView[PlannedClassifier],
  registry : @view.ProviderRegistry,
  caller_facts : (@okf.Bundle, @okf.Document) -> ReadOnlyArray[
    (@view.Fact, @view.FactOrigin),
  ],
  limits~ : RegoClassifierLimits = RegoClassifierLimits::default(),
  step_budget? : PackStepBudget,
  plan? : RulePlan,
) -> @knowledge.DocumentViewOutcome {
  let subject = subject_of_doc(bundle, doc)
  let view_budget = ViewStepBudget(limits)
  let okf_limits = to_okf_host_limits(limits)
  let active_classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = []
  for entry in classifiers {
    match entry {
      ProfileClassifiers(profile, origin, scope) =>
        if scope is None || scope == Some(bundle.label()) {
          for c in profile.classifiers_with_limits(okf_limits) {
            active_classifiers.push((without_classifier_problems(c), origin))
          }
        }
      PackClassifierRule(rule, layer, scope) =>
        if scope is None || scope == Some(bundle.label()) {
          let extension_call : ExtensionCall? = plan.map(plan => {
            plan,
            layer,
            bundle: Some(bundle.label()),
          })
          active_classifiers.push(
            (
              without_classifier_problems(
                rule.to_classifier_with_step_budget(
                  bundle~,
                  doc~,
                  view_budget~,
                  step_budget?,
                  extension_call?,
                ),
              ),
              layer.fact_origin(),
            ),
          )
        }
      RegoPolicyClassifier(compiled, origin, scope) =>
        if scope is None || scope == Some(bundle.label()) {
          active_classifiers.push(
            (
              without_classifier_problems(
                compiled.for_view(view_budget~).with_pack_budget(step_budget),
              ),
              origin,
            ),
          )
        }
    }
  }
  let extra = caller_facts(bundle, doc)
  @knowledge.document_view(
    doc,
    subject~,
    registry~,
    caller_facts=extra[:],
    classifiers=active_classifiers[:],
  ) catch {
    err => {
      let text = @text.document_text(doc.text())
      let outline = @view.Outline::empty_for(text)
      let fallback = @view.build_view(
        subject~,
        text~,
        outline~,
        metadata_facts=@knowledge.metadata_facts(doc)[:],
      ) catch {
        _ => abort("empty outline fallback view is valid by construction")
      }
      @knowledge.DocumentViewOutcome(
        view=fallback,
        problem=Some("invalid view: \{@debug.to_string(err)}"),
      )
    }
  }
}

///|
/// The single effective trust filter for a rule: full view when
/// `trusts_lower_facts` is true, else `view.trusted_by(defined_in.fact_origin())`.
fn counted_facts_for(
  defined_in : LayerOrigin,
  trusts_lower_facts : Bool,
  view : @view.ResourceView,
) -> @view.ResourceView {
  if trusts_lower_facts {
    view
  } else {
    view.trusted_by(defined_in.fact_origin())
  }
}

///|
/// The concepts that a selector picks using `counted_view`, in a fixed order.
fn selected_with_views(
  ctx : @knowledge.ValidationContext,
  selector : Selector,
  defined_in : LayerOrigin,
  trusts_lower_facts : Bool,
  view_of : (@okf.Bundle, @okf.Document) -> @view.ResourceView,
) -> Array[(@okf.Bundle, @okf.Document, @view.ResourceView, @view.ResourceView)] {
  let out : Array[
    (@okf.Bundle, @okf.Document, @view.ResourceView, @view.ResourceView),
  ] = []
  for pair in ctx.knowledge.concepts() {
    guard ctx.selected(pair.0, pair.1) else { continue }
    let (bundle, doc) = pair
    let full = view_of(bundle, doc)
    let counted = counted_facts_for(defined_in, trusts_lower_facts, full)
    if selector.matches_with_view(bundle, doc, counted) {
      out.push((bundle, doc, full, counted))
    }
  }
  out
}

///|
/// The loaded document and its bundle for a key.
fn document_of(
  ctx : @knowledge.ValidationContext,
  key : @okf.DocKey,
) -> (@okf.Bundle, @okf.Document)? {
  for bundle in ctx.knowledge.bundles() {
    if bundle.label() == key.bundle {
      return bundle.document(key.path).map(doc => (bundle, doc))
    }
  }
  None
}

///|
fn has_value(doc : @okf.Document, key : @okf.FieldKey) -> Bool {
  doc
  .metadata()
  .texts(key.to_string())
  .iter()
  .any(v => v.trim(chars=" \t").length() > 0)
}

///|
fn selector_bundle_scope(selector : Selector) -> @okf.BundleLabel? {
  for f in selector.filters {
    if f is @okf.Filter::InBundle(label) {
      return Some(label)
    }
  }
  None
}

///|
fn part_matches_all(
  view : @view.ResourceView,
  part_key : @view.PartKey,
  required : ReadOnlyArray[(@view.FactKey, String)],
) -> Bool {
  let target = @view.Target::Part(part_key)
  for pair in required {
    if !view.has_fact(target, pair.0, pair.1) {
      return false
    }
  }
  true
}

///|
fn describe_fact_origin(origin : @view.FactOrigin) -> String {
  match origin {
    OfResource => "the resource"
    BuiltIn => "built-in code"
    PolicyRoot => "the configuration"
    BundleLayer(label) => "the bundle \{label}"
    CommandLine => "the command line"
  }
}

///|
/// Formats the untrusted-parts note AFTER the `parts` check has already
/// decided to report a target. Reads the full view only to explain why extra
/// parts were not counted; never affects the decision.
fn untrusted_parts_note(
  full_view : @view.ResourceView,
  counted_view : @view.ResourceView,
  parent_key : @view.PartKey?,
  of : ReadOnlyArray[(@view.FactKey, String)],
) -> String {
  let mut extra = 0
  let origins : Array[@view.FactOrigin] = []
  for part in full_view.outline().all_parts() {
    if parent_key is Some(pk) && !pk.is_ancestor_of(part.key()) {
      continue
    }
    if part_matches_all(full_view, part.key(), of) &&
      !part_matches_all(counted_view, part.key(), of) {
      extra += 1
      let target = @view.Target::Part(part.key())
      for pair in of {
        if !counted_view.has_fact(target, pair.0, pair.1) {
          for o in full_view.origins_of(target, pair.0, pair.1) {
            if !origins.contains(o) {
              origins.push(o)
            }
          }
        }
      }
    }
  }
  if extra == 0 {
    return ""
  }
  origins.sort_by((a, b) => a.compare(b))
  let noun = if extra == 1 { "part has" } else { "parts have" }
  let from_list = origins.map(describe_fact_origin).join(", ")
  "; \{extra} more \{noun} these facts from \{from_list}, which this rule does not trust"
}

///|
fn format_count_range(min : Int32, max : Int32?) -> String {
  match max {
    Some(m) => if m == min { "\{min}" } else { "\{min} to \{m}" }
    None => "at least \{min}"
  }
}

///|
fn part_start_line(doc : @okf.Document, part : @view.Part) -> Int32? {
  part_start_line_in(@text.document_text(doc.text()), part)
}

///|
/// The line, from 1, where a part with a range of text starts in `text`. A
/// part with a selector in a named scheme has no line.
fn part_start_line_in(text : @text.DocumentText, part : @view.Part) -> Int32? {
  match part.selector() {
    TextSpan(range) =>
      try text.line_column_of(range.start()) catch {
        _ => None
      } noraise {
        lc => Some(lc.line + 1)
      }
    Scheme(_, _) => None
  }
}

///|
/// The name of a part in the message of a finding: the value of its fact
/// `name`, or its title, or its key.
///
/// A classifier decides the value of a fact and a structure provider decides
/// a title, and each can be an extension. So the name has U+FFFD in the place
/// of each control character: a line end in it does not start a line of a
/// report that looks like a second finding.
fn part_display_name(view : @view.ResourceView, part : @view.Part) -> String {
  let name_key = @view.FactKey("name") catch {
    _ => abort("'name' is a valid fact key")
  }
  match view.value_of(Part(part.key()), name_key) {
    Some(n) => "`\{@extension.without_control_characters(n)}`"
    None =>
      match part.title() {
        Some(t) if !t.is_empty() =>
          "`\{@extension.without_control_characters(t)}`"
        _ => "part `\{part.key()}`"
      }
  }
}

///|
fn run_check(
  ctx : @knowledge.ValidationContext,
  rule : PackRule,
  defined_in~ : LayerOrigin = PolicyRoot,
  trusts_lower_facts~ : Bool = rule.trust_lower_facts,
  origin_path~ : String = "rule-pack",
  step_budget? : PackStepBudget,
  plan? : RulePlan,
  view_of : (@okf.Bundle, @okf.Document) -> @view.ResourceView,
) -> Array[@knowledge.Issue] {
  let out = []
  let docs = selected_with_views(
    ctx,
    rule.selector,
    defined_in,
    trusts_lower_facts,
    view_of,
  )
  match rule.check {
    Require(fields) =>
      for entry in docs {
        let (bundle, doc, _, _) = entry
        for key in fields {
          if !has_value(doc, key) {
            out.push(
              @knowledge.Issue::at(
                bundle,
                doc,
                "the concept has no `\{key}`",
                hint="Add `\{key}` to the frontmatter.",
              ),
            )
          }
        }
      }
    OneOf(key, allowed) => {
      let lower = allowed.iter().map(v => v.to_lower()).collect()
      for entry in docs {
        let (bundle, doc, _, _) = entry
        let meta = doc.metadata()
        for value in meta.texts(key.to_string()) {
          if !lower.contains(value.to_lower()) {
            let line = meta.line_of(key.to_string())
            out.push(
              @knowledge.Issue::at(
                bundle,
                doc,
                "`\{key}` is `\{value}`, which is not one of \{allowed.iter().collect().join(", ")}",
                line?,
              ),
            )
          }
        }
      }
    }
    Links(to~, min~, max~) =>
      for entry in docs {
        let (bundle, doc, _, _) = entry
        let targets : Array[@okf.DocKey] = []
        for edge in ctx.graph.outbound(@okf.DocKey::of(bundle, doc)) {
          guard edge.target is Doc(key) && !targets.contains(key) else {
            continue
          }
          // `links.to` keeps Filter::matches on the destination document (RULE-1).
          if document_of(ctx, key) is Some((b, d)) && to.matches(b, d) {
            targets.push(key)
          }
        }
        let n = targets.length()
        let too_many = match max {
          Some(m) => n > m
          None => false
        }
        if n < min || too_many {
          let range = format_count_range(min, max)
          out.push(
            @knowledge.Issue::at(
              bundle,
              doc,
              "the concept links to \{n} matching documents, and the rule needs \{range}",
            ),
          )
        }
      }
    Unique(key) => {
      let groups : Map[String, Array[(@okf.Bundle, @okf.Document)]] = Map([])
      let same = (
        a : (@okf.Bundle, @okf.Document),
        b : (@okf.Bundle, @okf.Document),
      ) => a.0.label() == b.0.label() && a.1.path() == b.1.path()
      for entry in docs {
        let pair = (entry.0, entry.1)
        for value in pair.1.metadata().texts(key.to_string()) {
          let v = value.to_lower()
          match groups.get(v) {
            Some(list) =>
              if !list.iter().any(p => same(p, pair)) {
                list.push(pair)
              }
            None => groups[v] = [pair]
          }
        }
      }
      for value, group in groups {
        guard group.length() > 1 else { continue }
        for pair in group {
          let (bundle, doc) = pair
          let others = group
            .iter()
            .filter(p => !same(p, pair))
            .map(p => {
              if p.0.label() == bundle.label() {
                p.1.path().to_string()
              } else {
                "\{p.0.label()}:\{p.1.path()}"
              }
            })
            .collect()
          out.push(
            @knowledge.Issue::at(
              bundle,
              doc,
              "`\{key}` `\{value}` is also used by \{others.join(", ")}",
              line?=doc.metadata().line_of(key.to_string()),
            ),
          )
        }
      }
    }
    Section(heading) =>
      for entry in docs {
        let (bundle, doc, _, _) = entry
        if doc.section(heading) is None {
          out.push(
            @knowledge.Issue::at(
              bundle,
              doc,
              "the concept has no `\{heading}` section",
              hint="Add a heading `\{heading}`.",
            ),
          )
        }
      }
    Parts(of~, min~, max~) => {
      let range = format_count_range(min, max)
      for entry in docs {
        let (bundle, doc, full_view, counted) = entry
        match rule.selector.part {
          None => {
            let mut n = 0
            for p in counted.outline().all_parts() {
              if part_matches_all(counted, p.key(), of) {
                n += 1
              }
            }
            let too_many = match max {
              Some(m) => n > m
              None => false
            }
            if n < min || too_many {
              let note = untrusted_parts_note(full_view, counted, None, of)
              out.push(
                @knowledge.Issue::at(
                  bundle,
                  doc,
                  "the concept has \{n} matching parts, and the rule needs \{range}\{note}",
                ),
              )
            }
          }
          Some(part_facts) =>
            for target_part in counted.parts_matching(part_facts[:]) {
              let mut n = 0
              for p in counted.outline().all_parts() {
                if target_part.key().is_ancestor_of(p.key()) &&
                  part_matches_all(counted, p.key(), of) {
                  n += 1
                }
              }
              let too_many = match max {
                Some(m) => n > m
                None => false
              }
              if n < min || too_many {
                let label = part_display_name(counted, target_part)
                let note = untrusted_parts_note(
                  full_view,
                  counted,
                  Some(target_part.key()),
                  of,
                )
                let line = part_start_line(doc, target_part)
                out.push(
                  @knowledge.Issue::at(
                    bundle,
                    doc,
                    "\{label} has \{n} matching parts, and the rule needs \{range}\{note}",
                    line?,
                    part=target_part.key(),
                  ),
                )
              }
            }
        }
      }
    }
    Rego(rc) => {
      let bundle_scope = selector_bundle_scope(rule.selector)
      let (documents, bundles, links) = project_knowledge(ctx, bundle_scope?)
      let default_msg = rule.description.unwrap_or(
        "rego rule `\{rule.name}` failed",
      )
      for entry in docs {
        if step_budget is Some(sb) && sb.limit_reached {
          break
        }
        let (bundle, doc, _, _) = entry
        let input = embedded_rego_input(
          bundle,
          doc,
          ctx.graph,
          documents,
          bundles,
          links,
          markdown?=if rc.markdown {
            Some(ctx.fenced_body(bundle, doc))
          } else {
            None
          },
        )
        let issues = eval_rego_rule_issues(
          ctx,
          rc.policy,
          rc.rule_path[:],
          input,
          rc.budget,
          origin_path,
          rule.name.to_string(),
          Some((bundle, doc)),
          default_msg,
          bundle_scope?,
          step_budget?,
        )
        for issue in issues {
          out.push(issue)
        }
      }
    }
    Extension(name) => {
      // Only a rule of a rule plan has a call port. A rule that no plan made
      // calls nothing and reports nothing.
      guard plan is Some(plan) else { return out }
      // The calls have the order of the bundles and the paths (CALL-1), so
      // they do not depend on how a program read the knowledge.
      let ordered = docs.copy()
      ordered.sort_by((a, b) => {
        @okf.DocKey::of(a.0, a.1).compare(@okf.DocKey::of(b.0, b.1))
      })
      for entry in ordered {
        let (bundle, doc, _, counted) = entry
        let issues = run_extension_check(
          plan, rule, name, defined_in, origin_path, bundle, doc, counted,
        )
        for issue in issues {
          out.push(issue)
        }
      }
    }
  }
  out
}

///|
fn standalone_view_of(
  ctx : @knowledge.ValidationContext,
  pack_classifiers : ReadOnlyArray[ClassifierRule],
  step_budget? : PackStepBudget,
) -> (@okf.Bundle, @okf.Document) -> @view.ResourceView {
  let registry = @markdown.default_registry()
  let all_classifiers : Array[PlannedClassifier] = []
  for profile in ctx.profiles {
    all_classifiers.push(ProfileClassifiers(profile, BuiltIn, None))
  }
  for cr in pack_classifiers {
    all_classifiers.push(PackClassifierRule(cr, PolicyRoot, None))
  }
  let cache : Map[@okf.DocKey, @view.ResourceView] = Map([])
  (bundle, doc) => {
    let key = @okf.DocKey::of(bundle, doc)
    match cache.get(key) {
      Some(v) => v
      None => {
        let v = build_document_view(
          bundle,
          doc,
          all_classifiers[:],
          registry,
          (_, _) => [],
          step_budget?,
        ).view()
        cache[key] = v
        v
      }
    }
  }
}

///|
/// Raised when constructing a `PackStepBudget` with a negative step limit.
#derive(Eq, Debug)
pub(all) suberror PackStepBudgetError {
  NegativeSteps(value~ : Int64)
}

///|
pub extend PackStepBudgetError with Eq::{not_equal, equal}

///|
pub extend PackStepBudgetError with @debug.Debug::{to_repr}

///|
/// Shared remaining Rego VM step budget for running a YAML `RulePack`'s tests
/// under a request-wide step cap (SRV-6).
///
/// Tracks steps consumed across embedded Rego rule checks and Rego classifiers,
/// capping each Rego evaluation to `min(declared_budget, remaining)` and
/// recording `limit_reached` when the outer budget stops evaluation.
pub struct PackStepBudget {
  priv mut remaining : Int64
  priv mut limit_reached : Bool
}

///|
/// Constructs a validated `PackStepBudget`, rejecting negative step counts.
pub fn PackStepBudget::PackStepBudget(
  remaining : Int64,
) -> PackStepBudget raise PackStepBudgetError {
  guard remaining >= 0L else { raise NegativeSteps(value=remaining) }
  { remaining, limit_reached: false, }
}

///|
/// Returns the remaining Rego VM steps available in this budget.
pub fn PackStepBudget::remaining(self : PackStepBudget) -> Int64 {
  self.remaining
}

///|
/// Returns true when any Rego evaluation was halted by this outer step cap.
pub fn PackStepBudget::limit_reached(self : PackStepBudget) -> Bool {
  self.limit_reached
}

///|
fn PackStepBudget::effective_cap(
  self : PackStepBudget,
  declared : @vm.StepBudget,
) -> (@vm.StepBudget, Bool)? {
  if self.limit_reached || self.remaining <= 0L {
    self.limit_reached = true
    return None
  }
  let dec = declared.limit()
  if self.remaining < dec.to_int64() {
    let cap = self.remaining.to_int()
    let capped = @vm.StepBudget(cap) catch { _ => declared }
    Some((capped, true))
  } else {
    Some((declared, false))
  }
}

///|
fn PackStepBudget::record_usage(
  self : PackStepBudget,
  used : Int32,
  hit_budget : Bool,
  capped_by_outer : Bool,
) -> Bool {
  let next = self.remaining - used.to_int64()
  self.remaining = if next < 0L { 0L } else { next }
  if hit_budget && capped_by_outer {
    self.remaining = 0L
    self.limit_reached = true
    true
  } else {
    false
  }
}

///|
/// The pack rule as an okf rule with its default severity and weight.
pub fn PackRule::to_rule(self : PackRule) -> @knowledge.Rule {
  @knowledge.Rule::Rule(self.name, self.severity, ctx => {
    run_check(ctx, self, standalone_view_of(ctx, []))
  }).with_weight(self.weight)
}

///|
fn PackRule::to_rule_with_origin(
  self : PackRule,
  origin : PackOrigin,
  pack_classifiers : ReadOnlyArray[ClassifierRule],
  step_budget? : PackStepBudget,
) -> @knowledge.Rule {
  let path = origin.to_string()
  @knowledge.Rule::Rule(self.name, self.severity, ctx => {
    run_check(
      ctx,
      self,
      origin_path=path,
      step_budget?,
      standalone_view_of(ctx, pack_classifiers, step_budget?),
    )
  }).with_weight(self.weight)
}

///|
fn PackRule::to_planned_rule(
  self : PackRule,
  origin : PackOrigin,
  defined_in : LayerOrigin,
  trusts_lower_facts : Bool,
  plan : RulePlan,
  view_of : (@okf.Bundle, @okf.Document) -> @view.ResourceView,
  step_budget? : PackStepBudget,
) -> @knowledge.Rule {
  let path = origin.to_string()
  @knowledge.Rule::Rule(self.name, self.severity, ctx => {
    run_check(
      ctx,
      self,
      defined_in~,
      trusts_lower_facts~,
      origin_path=path,
      step_budget?,
      plan~,
      view_of,
    )
  }).with_weight(self.weight)
}

///|
/// The rule limited to the documents of one bundle: the rule of a bundle
/// layer selects only from its own bundle.
pub fn PackRule::in_bundle(
  self : PackRule,
  label : @okf.BundleLabel,
) -> PackRule {
  let filters = self.selector.filters.iter().collect()
  filters.push(@okf.Filter::InBundle(label))
  {
    ..self,
    selector: {
      filters: ReadOnlyArray::from_array(filters),
      part: self.selector.part,
    },
  }
}

///|
/// A rule pack as an okf profile.
priv struct PackProfile {
  pack : RulePack
  step_budget : PackStepBudget?
}

///|
impl @knowledge.Profile for PackProfile with fn name(self) {
  self.pack.name
}

///|
impl @knowledge.Profile for PackProfile with fn vocabulary(self) {
  self.pack.vocabulary.iter().collect()
}

///|
impl @knowledge.Profile for PackProfile with fn rule_sets(self) {
  let origin = self.pack.origin
  let classifiers = self.pack.classifiers
  let step_budget = self.step_budget
  [
    @knowledge.RuleSet(
      self.pack.name,
      self.pack.rules
      .iter()
      .map(r => r.to_rule_with_origin(origin, classifiers, step_budget?))
      .collect(),
    ),
  ]
}

///|
/// Returns whether this rule pack defines any embedded Rego rule check or Rego
/// classifier.
pub fn RulePack::has_rego(self : RulePack) -> Bool {
  self.rules.iter().any(r => r.check is Rego(_)) ||
  self.classifiers.iter().any(c => c.is_rego())
}

///|
/// The pack as an okf profile: its name, its vocabulary and one rule set with
/// its rules at their default severities. Validation runs it like any other
/// profile.
pub fn RulePack::profile(self : RulePack) -> &@knowledge.Profile {
  ({ pack: self, step_budget: None, } : PackProfile)
}

///|
/// The pack as an okf profile whose embedded Rego rule checks and Rego
/// classifiers share and decrement `budget` (SRV-6).
pub fn RulePack::profile_with_step_budget(
  self : RulePack,
  budget : PackStepBudget,
) -> &@knowledge.Profile {
  ({ pack: self, step_budget: Some(budget), } : PackProfile)
}

///|
/// The name of the rule that reports a rule pack that does not parse.
pub fn rule_pack_invalid() -> @knowledge.RuleName {
  @knowledge.RuleName::RuleName("rule-pack-invalid") catch {
    _ => panic()
  }
}

///|
/// A pack that did not parse, as a profile: it has no vocabulary and one rule,
/// `rule-pack-invalid`, that reports the problem with the pack path and line.
priv struct InvalidPackProfile {
  origin : PackOrigin
  error : PackError
}

///|
impl @knowledge.Profile for InvalidPackProfile with fn name(self) {
  self.origin.to_string()
}

///|
impl @knowledge.Profile for InvalidPackProfile with fn rule_sets(self) {
  let PackError(line~, problem~) = self.error
  let path = self.origin.to_string()
  let rule = @knowledge.Rule::Rule(rule_pack_invalid(), Error, _ => {
    match problem {
      AdmissionRefused(_) => [@knowledge.Issue::pack(path, problem.message())]
      _ => [@knowledge.Issue::pack(path, problem.message(), line~)]
    }
  })
  [@knowledge.RuleSet(path, [rule])]
}

///|
/// The result of reading one rule pack text.
pub(all) enum PackLoad {
  Loaded(RulePack)
  Invalid(PackOrigin, PackError)
}

///|
/// Reads a rule pack text. It never raises: a text that does not parse gives
/// `Invalid`.
pub fn PackLoad::read(origin : PackOrigin, source : String) -> PackLoad {
  try RulePack::RulePack(origin, source) catch {
    e => Invalid(origin, e)
  } noraise {
    pack => Loaded(pack)
  }
}

///|
/// The profile to validate with: the pack, or for a pack that did not parse, a
/// profile whose only rule reports `rule-pack-invalid` and runs no pack rule.
pub fn PackLoad::profile(self : PackLoad) -> &@knowledge.Profile {
  match self {
    Loaded(pack) => pack.profile()
    Invalid(origin, error) => ({ origin, error, } : InvalidPackProfile)
  }
}
