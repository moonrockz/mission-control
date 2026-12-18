///|
/// The severity of a finding. Errors sort first.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Severity {
  Error
  Warning
  Info
}

///|
/// The short form of a severity, as reports print it: `error`, `warn` or `info`.
pub fn Severity::to_string(self : Severity) -> String {
  match self {
    Error => "error"
    Warning => "warn"
    Info => "info"
  }
}

///|
/// What a finding is about.
#derive(Eq, Debug)
pub(all) enum FindingSubject {
  /// A document of a bundle.
  InBundle(@okf.BundleLabel, @okf.BundlePath)
  /// A Markdown file outside every bundle.
  Stray(@okf.StorePath)
  /// A profile, by name, for a profile definition that breaks a rule.
  ProfileSubject(String)
  /// The validation config.
  ConfigSubject
  /// A rule pack, by the path that the caller gave for it. The path is display
  /// text: it can be relative and can point outside a store.
  PackSubject(String)
}

///|
/// The bundle label of the subject, when it is a document of a bundle.
pub fn FindingSubject::bundle(self : FindingSubject) -> @okf.BundleLabel? {
  match self {
    InBundle(label, _) => Some(label)
    _ => None
  }
}

///|
/// The path text of the subject: a bundle path or a store path. A profile or
/// the config has no path.
pub fn FindingSubject::path_text(self : FindingSubject) -> String? {
  match self {
    InBundle(_, path) => Some(path.to_string())
    Stray(path) => Some(path.to_string())
    PackSubject(path) => Some(path)
    ProfileSubject(_) | ConfigSubject => None
  }
}

///|
fn FindingSubject::sort_key(self : FindingSubject) -> (Int32, String, String) {
  match self {
    ConfigSubject => (0, "", "")
    PackSubject(path) => (1, "", path)
    ProfileSubject(name) => (2, name, "")
    InBundle(label, path) => (3, label.to_string(), path.to_string())
    Stray(path) => (4, "", path.to_string())
  }
}

///|
/// One validation result.
#derive(Eq, Debug)
pub struct Finding {
  severity : Severity
  rule : RuleName
  subject : FindingSubject
  line : Int32?
  part : @view.PartKey?
  message : String
  hint : String?
  /// The points that the check of the rule gave for this finding, or `None`
  /// for a check that gives no points. The scoring takes the lower of these
  /// points and the weight of the rule.
  points : Points?
}

///|
pub fn Finding::Finding(
  severity~ : Severity,
  rule~ : RuleName,
  subject~ : FindingSubject,
  line? : Int32,
  part? : @view.PartKey,
  message~ : String,
  hint? : String,
  points? : Points,
) -> Finding {
  { severity, rule, subject, line, part, message, hint, points, }
}

///|
/// What a rule reports. Validation adds the rule name and the severity unless
/// the issue sets an explicit severity override (for example, an `Error`
/// diagnostic when evaluating a rule fails at runtime).
#derive(Eq, Debug)
pub struct Issue {
  subject : FindingSubject
  line : Int32?
  part : @view.PartKey?
  message : String
  hint : String?
  severity : Severity?
  /// The points that the check gives for this issue, or `None`.
  points : Points?
}

///|
/// An issue about one document of a bundle (or one part of that document).
pub fn Issue::at(
  bundle : @okf.Bundle,
  doc : @okf.Document,
  message : String,
  line? : Int32,
  part? : @view.PartKey,
  hint? : String,
  points? : Points,
) -> Issue {
  {
    subject: InBundle(bundle.label(), doc.path()),
    line,
    part,
    message,
    hint,
    severity: None,
    points,
  }
}

///|
/// An issue about a document of a bundle, by its key.
pub fn Issue::in_bundle(
  key : @okf.DocKey,
  message : String,
  line? : Int32,
  part? : @view.PartKey,
  hint? : String,
  points? : Points,
) -> Issue {
  {
    subject: InBundle(key.bundle, key.path),
    line,
    part,
    message,
    hint,
    severity: None,
    points,
  }
}

///|
/// An issue about a Markdown file outside every bundle.
pub fn Issue::stray(
  path : @okf.StorePath,
  message : String,
  hint? : String,
) -> Issue {
  {
    subject: Stray(path),
    line: None,
    part: None,
    message,
    hint,
    severity: None,
    points: None,
  }
}

///|
/// An issue about the validation config.
pub fn Issue::config(message : String, hint? : String) -> Issue {
  {
    subject: ConfigSubject,
    line: None,
    part: None,
    message,
    hint,
    severity: None,
    points: None,
  }
}

///|
/// An issue about a rule pack, by the path that the caller gave for it.
/// Optional `severity` overrides the rule's configured severity (for example,
/// reporting a runtime evaluation failure at `Error` severity).
pub fn Issue::pack(
  path : String,
  message : String,
  line? : Int32,
  hint? : String,
  severity? : Severity,
) -> Issue {
  {
    subject: PackSubject(path),
    line,
    part: None,
    message,
    hint,
    severity,
    points: None,
  }
}

///|
/// The inputs that every rule can read.
pub struct ValidationContext {
  knowledge : @okf.Knowledge
  graph : @okf.Graph
  now : @okf.Instant
  options : @okf.Options
  vocabulary : Vocabulary
  profiles : ReadOnlyArray[&Profile]
  priv eligible : ((@okf.Bundle, @okf.Document) -> Bool)?
  priv views : ((@okf.Bundle, @okf.Document) -> @view.ResourceView)?
  priv fenced_bodies : Map[@okf.DocKey, (@okf.Document, @okf.FencedBody)]
}

///|
/// Get the Markdown segments of a selected document. All rule contexts
/// for this validation share the same analysis of each document.
pub fn ValidationContext::fenced_body(
  self : ValidationContext,
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> @okf.FencedBody {
  let key = @okf.DocKey::of(bundle, doc)
  if self.fenced_bodies.get(key) is Some((cached, body)) &&
    physical_equal(cached, doc) {
    return body
  }
  let body = doc.fenced_body()
  self.fenced_bodies[key] = (doc, body)
  body
}

///|
/// Returns a copy of this context with `vocabulary` in place of its vocabulary.
pub fn ValidationContext::with_vocabulary(
  self : ValidationContext,
  vocabulary : Vocabulary,
) -> ValidationContext {
  { ..self, vocabulary, }
}

///|
/// Returns a copy of this context with a cached view lookup for documents.
pub fn ValidationContext::with_views(
  self : ValidationContext,
  views : (@okf.Bundle, @okf.Document) -> @view.ResourceView,
) -> ValidationContext {
  { ..self, views: Some(views), }
}

///|
/// Looks up the cached resource view for `doc` in `bundle`, when the caller
/// supplied a view lookup.
pub fn ValidationContext::view_of(
  self : ValidationContext,
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> @view.ResourceView? {
  match self.views {
    Some(lookup) => Some(lookup(bundle, doc))
    None => None
  }
}

///|
/// One named check with a default severity, default weight, and optional
/// scored-part selector.
struct Rule {
  name : RuleName
  severity : Severity
  weight : Points
  check : (ValidationContext) -> Array[Issue]
  scored_parts_fn : ((@view.ResourceView, @text.DocumentText) -> Selection)?
}

///|
pub fn Rule::Rule(
  name : RuleName,
  severity : Severity,
  check : (ValidationContext) -> Array[Issue],
) -> Rule {
  { name, severity, weight: Points::zero(), check, scored_parts_fn: None, }
}

///|
pub fn Rule::name(self : Rule) -> RuleName {
  self.name
}

///|
pub fn Rule::severity(self : Rule) -> Severity {
  self.severity
}

///|
/// The default weight of this rule in points (zero when unset).
pub fn Rule::weight(self : Rule) -> Points {
  self.weight
}

///|
/// The same check with another default severity.
pub fn Rule::with_severity(self : Rule, severity : Severity) -> Rule {
  { ..self, severity, }
}

///|
/// The same check with another default weight.
pub fn Rule::with_weight(self : Rule, weight : Points) -> Rule {
  { ..self, weight, }
}

///|
/// Declares the targets that a rule in code looks at in one resource, for
/// scoring. Validation gives the function the resource view filtered to the
/// facts that the rule counts and the text of that view.
pub fn Rule::with_scored_parts(
  self : Rule,
  parts : (@view.ResourceView, @text.DocumentText) -> Selection,
) -> Rule {
  { ..self, scored_parts_fn: Some(parts), }
}

///|
/// Computes the scored selection of this rule for one resource view and text.
/// A rule without a declared scored-parts function selects the full `Resource`.
pub fn Rule::scored_parts(
  self : Rule,
  view : @view.ResourceView,
  text : @text.DocumentText,
) -> Selection {
  match self.scored_parts_fn {
    Some(f) => f(view, text)
    None => Resource
  }
}

///|
/// Reports whether `doc` inside `bundle` is selected by the active rule scope.
pub fn ValidationContext::selected(
  self : ValidationContext,
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> Bool {
  match self.eligible {
    None => true
    Some(f) => f(bundle, doc)
  }
}

///|
/// Wraps `self` so its findings and `ValidationContext::selected` queries are
/// restricted to subjects matched by `eligible` (bundled docs) or `stray`.
pub fn Rule::restricted(
  self : Rule,
  eligible : (@okf.Bundle, @okf.Document) -> Bool,
  stray : (@okf.StorePath) -> Bool,
) -> Rule {
  let check = self.check
  {
    ..self,
    check: ctx => {
      let issues = check({ ..ctx, eligible: Some(eligible), })
      issues.filter(issue => {
        match issue.subject {
          InBundle(label, path) =>
            match ctx.knowledge.bundle(label) {
              Found(bundle) =>
                match bundle.document(path) {
                  Some(doc) => eligible(bundle, doc)
                  None => false
                }
              _ => false
            }
          Stray(path) => stray(path)
          _ => true
        }
      })
    },
  }
}

///|
/// Runs the check of the rule and returns its issues.
pub fn Rule::run(self : Rule, context : ValidationContext) -> Array[Issue] {
  (self.check)(context)
}

///|
/// Returns a rule that transforms the validation context before running this
/// rule's check, keeping its name, severity, weight, and scored-parts function.
pub fn Rule::map_context(
  self : Rule,
  transform : (ValidationContext) -> ValidationContext,
) -> Rule {
  let inner = self.check
  { ..self, check: ctx => inner(transform(ctx)), }
}

///|
/// True when this rule declares an explicit scored-parts function.
pub fn Rule::has_scored_parts(self : Rule) -> Bool {
  self.scored_parts_fn is Some(_)
}

///|
/// A named group of rules. The name is a label for reports.
struct RuleSet {
  name : String
  rules : ReadOnlyArray[Rule]
}

///|
pub fn RuleSet::RuleSet(name : String, rules : ArrayView[Rule]) -> RuleSet {
  { name, rules: ReadOnlyArray::from_array(rules.to_owned()), }
}

///|
pub fn RuleSet::name(self : RuleSet) -> String {
  self.name
}

///|
pub fn RuleSet::rules(self : RuleSet) -> ReadOnlyArray[Rule] {
  self.rules
}

///|
/// How a caller adjusts validation. The config keeps its own copies, so later
/// changes to the arrays that built it do not change it.
struct ValidationConfig {
  overrides : ReadOnlyArray[(RuleName, Severity)]
  disabled : ReadOnlyArray[RuleName]
}

///|
pub fn ValidationConfig::ValidationConfig(
  overrides~ : ArrayView[(RuleName, Severity)] = [],
  disabled~ : ArrayView[RuleName] = [],
) -> ValidationConfig {
  {
    overrides: ReadOnlyArray::from_array(overrides.to_owned()),
    disabled: ReadOnlyArray::from_array(disabled.to_owned()),
  }
}

///|
/// The severity changes, by rule name.
pub fn ValidationConfig::overrides(
  self : ValidationConfig,
) -> ReadOnlyArray[(RuleName, Severity)] {
  self.overrides
}

///|
/// The rules that do not run.
pub fn ValidationConfig::disabled(
  self : ValidationConfig,
) -> ReadOnlyArray[RuleName] {
  self.disabled
}

///|
fn ValidationConfig::override_of(
  self : ValidationConfig,
  name : RuleName,
) -> Severity? {
  self.overrides.iter().find_first(p => p.0 == name).map(p => p.1)
}

///|
/// The sorted findings of one validation run.
struct Report {
  findings : ReadOnlyArray[Finding]
}

///|
fn severity_rank(s : Severity) -> Int32 {
  match s {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
fn compare_findings(a : Finding, b : Finding) -> Int32 {
  let c = severity_rank(a.severity).compare(severity_rank(b.severity))
  if c != 0 {
    return c
  }
  let (ka, kb) = (a.subject.sort_key(), b.subject.sort_key())
  let c = ka.0.compare(kb.0)
  if c != 0 {
    return c
  }
  let c = @okf.lexical_compare(ka.1, kb.1)
  if c != 0 {
    return c
  }
  let c = @okf.lexical_compare(ka.2, kb.2)
  if c != 0 {
    return c
  }
  let c = a.line.unwrap_or(0).compare(b.line.unwrap_or(0))
  if c != 0 {
    return c
  }
  let c = match (a.part, b.part) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(pa), Some(pb)) => pa.compare(pb)
  }
  if c != 0 {
    return c
  }
  let c = a.rule.compare(b.rule)
  if c != 0 {
    return c
  }
  let c = @okf.lexical_compare(a.message, b.message)
  if c != 0 {
    return c
  }
  // The hint and the points are the last keys, so two findings have a fixed
  // order unless each field is equal. A finding without the value is first.
  let c = match (a.hint, b.hint) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(ha), Some(hb)) => @okf.lexical_compare(ha, hb)
  }
  if c != 0 {
    return c
  }
  match (a.points, b.points) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(pa), Some(pb)) => pa.compare(pb)
  }
}

///|
/// A report from findings, sorted by severity, subject (bundle label, then
/// path), line and rule.
fn Report::of_findings(findings : ArrayView[Finding]) -> Report {
  let sorted = findings.to_owned()
  sorted.sort_by(compare_findings)
  { findings: ReadOnlyArray::from_array(sorted), }
}

///|
pub fn Report::findings(self : Report) -> ReadOnlyArray[Finding] {
  self.findings
}

///|
pub fn Report::count(self : Report, severity : Severity) -> Int32 {
  self.findings.iter().filter(f => f.severity == severity).count()
}

///|
/// True when the result fails: any error, or any warning in strict mode.
pub fn Report::fails(self : Report, strict~ : Bool = false) -> Bool {
  self.count(Error) > 0 || (strict && self.count(Warning) > 0)
}

///|
/// The report for a set of documents: the findings about those documents and
/// every finding whose subject is not a document of a bundle (the config, a
/// rule pack, a profile or a stray file). Counts and `fails` use the kept
/// findings only.
pub fn Report::restrict(
  self : Report,
  documents : ArrayView[@okf.DocKey],
) -> Report {
  let keep : Map[@okf.DocKey, Unit] = Map([])
  for key in documents {
    keep[key] = ()
  }
  let findings = self.findings
    .iter()
    .filter(f => {
      match f.subject {
        InBundle(bundle, path) => keep.contains({ bundle, path, })
        _ => true
      }
    })
    .collect()
  { findings: ReadOnlyArray::from_array(findings), }
}

///|
/// One report from several: every finding of each, without exact duplicates,
/// in the usual order. A caller that validates groups of bundles with
/// different rules merges the reports of the groups.
pub fn Report::merge(reports : ArrayView[Report]) -> Report {
  let findings : Array[Finding] = []
  for report in reports {
    for f in report.findings {
      if !findings.contains(f) {
        findings.push(f)
      }
    }
  }
  Report::of_findings(findings)
}

///|
/// The findings of one rule.
pub fn Report::of_rule(self : Report, rule : RuleName) -> Array[Finding] {
  self.findings.iter().filter(f => f.rule == rule).collect()
}

///|
/// A rule name that this library defines, written in code.
fn builtin_rule(text : String) -> RuleName {
  { text, }
}

///|
/// The rules that `validate` itself runs, with their default severities. The
/// validation config can disable them or change their severities.
let builtin_rules : ReadOnlyArray[(String, Severity)] = [
  ("profile-invalid", Error),
  ("validation-config-unknown-rule", Warning),
]

///|
/// Runs the rule sets over the knowledge and returns the sorted findings. A
/// profile whose definitions break a rule gives a `profile-invalid` error, and
/// a config that names a rule that no active rule set defines gives a
/// `validation-config-unknown-rule` warning.
pub fn validate(
  knowledge : @okf.Knowledge,
  rule_sets : ArrayView[RuleSet],
  clock : &@okf.Clock,
  config~ : ValidationConfig = ValidationConfig(),
  resolver? : &@okf.LinkResolver,
  profiles~ : ArrayView[&Profile] = [],
) -> Report {
  let graph = build_graph(knowledge, resolver?, profiles~)
  let context = {
    knowledge,
    graph,
    now: clock.now(),
    options: knowledge.options(),
    vocabulary: Vocabulary::of_profiles(profiles),
    profiles: ReadOnlyArray::from_array(profiles.to_owned()),
    eligible: None,
    views: None,
    fenced_bodies: Map([]),
  }
  let findings : Array[Finding] = []
  // The findings of the built-in rules, before the config applies.
  let builtin : Array[(RuleName, FindingSubject, String)] = []
  let sets = rule_sets.to_owned()
  let profile_severity : Array[(RuleName, Severity)] = []
  for profile in profiles {
    try {
      // Every method that can raise, so that each invalid profile is reported.
      profile.vocabulary() |> ignore
      profile.bundle_keys() |> ignore
      profile.registers() |> ignore
      profile.reference_fields() |> ignore
      profile.templates() |> ignore
      for set in profile.rule_sets() {
        sets.push(set)
      }
      for pair in profile.severities() {
        if !profile_severity.any(p => p.0 == pair.0) {
          profile_severity.push(pair)
        }
      }
    } catch {
      e =>
        builtin.push(
          (
            builtin_rule("profile-invalid"),
            ProfileSubject(profile.name()),
            "the profile \{profile.name()} has an invalid definition: \{@debug.to_string(e)}",
          ),
        )
    }
  }
  let known : Array[RuleName] = builtin_rules
    .iter()
    .map(p => builtin_rule(p.0))
    .collect()
  for set in sets {
    for rule in set.rules {
      known.push(rule.name)
      guard !config.disabled.contains(rule.name) else { continue }
      let severity = match config.override_of(rule.name) {
        Some(s) => s
        None =>
          profile_severity
          .iter()
          .find_first(p => p.0 == rule.name)
          .map(p => p.1)
          .unwrap_or(rule.severity)
      }
      for issue in (rule.check)(context) {
        findings.push({
          severity: issue.severity.unwrap_or(severity),
          rule: rule.name,
          subject: issue.subject,
          line: issue.line,
          part: issue.part,
          message: issue.message,
          hint: issue.hint,
          points: issue.points,
        })
      }
    }
  }
  let named = config.overrides.iter().map(p => p.0).collect()
  for name in config.disabled {
    named.push(name)
  }
  for name in named {
    if !known.contains(name) {
      builtin.push(
        (
          builtin_rule("validation-config-unknown-rule"),
          ConfigSubject,
          "the validation config names `\{name}`, which no active rule set defines",
        ),
      )
    }
  }
  for item in builtin {
    let (rule, subject, message) = item
    guard !config.disabled.contains(rule) else { continue }
    let severity = match config.override_of(rule) {
      Some(s) => s
      None =>
        builtin_rules
        .iter()
        .find_first(p => p.0 == rule.text)
        .map(p => p.1)
        .unwrap_or(Error)
    }
    findings.push({
      severity,
      rule,
      subject,
      line: None,
      part: None,
      message,
      hint: None,
      points: None,
    })
  }
  Report::of_findings(findings)
}

///|
/// The keys that validation treats as known: OKF keys and profile keys.
struct Vocabulary {
  concept_keys : Map[String, String]
  bundle_keys : Map[String, String]
}

///|
/// The OKF vocabulary plus the vocabulary of each profile. The value of each
/// key is the name of the profile that defines it, or `okf`. A profile whose
/// definitions break a rule adds no keys; `validate` reports it.
pub fn Vocabulary::of_profiles(profiles : ArrayView[&Profile]) -> Vocabulary {
  let concept_keys : Map[String, String] = Map([])
  for key in @okf.okf_concept_keys {
    concept_keys[key] = "okf"
  }
  let bundle_keys : Map[String, String] = Map([])
  for key in @okf.okf_bundle_keys {
    bundle_keys[key] = "okf"
  }
  for profile in profiles {
    let defs = profile.vocabulary() catch { _ => [] }
    for def in defs {
      let key = def.key.to_string()
      if !concept_keys.contains(key) {
        concept_keys[key] = profile.name()
      }
    }
    let defs = profile.bundle_keys() catch { _ => [] }
    for def in defs {
      let key = def.key.to_string()
      if !bundle_keys.contains(key) {
        bundle_keys[key] = profile.name()
      }
    }
  }
  { concept_keys, bundle_keys, }
}

///|
/// True when the key is an OKF key, a profile concept key or an `x-` extension
/// key (OKF v0.3, section 4.1).
pub fn Vocabulary::knows(self : Vocabulary, key : String) -> Bool {
  key.has_prefix("x-") || self.concept_keys.contains(key)
}

///|
/// True when the key is an OKF root index key, a profile bundle key or an `x-`
/// extension key (OKF v0.3, sections 4.1 and 8.1).
pub fn Vocabulary::knows_bundle_key(self : Vocabulary, key : String) -> Bool {
  key.has_prefix("x-") || self.bundle_keys.contains(key)
}

///|
pub extend Severity with Eq::{not_equal, equal}

///|
pub extend Severity with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend Severity with Hash::{hash, hash_combine}

///|
pub extend Severity with @debug.Debug::{to_repr}

///|
pub extend FindingSubject with Eq::{not_equal, equal}

///|
pub extend FindingSubject with @debug.Debug::{to_repr}

///|
pub extend Finding with Eq::{not_equal, equal}

///|
pub extend Finding with @debug.Debug::{to_repr}

///|
pub extend Issue with Eq::{not_equal, equal}

///|
pub extend Issue with @debug.Debug::{to_repr}
