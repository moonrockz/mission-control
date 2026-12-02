///|
/// The concepts that a selector picks, in a fixed order.
fn selected(
  ctx : @okf.ValidationContext,
  selector : Selector,
) -> Array[(@okf.Bundle, @okf.Document)] {
  ctx.knowledge
  .concepts()
  .iter()
  .filter(pair => selector.matches(pair.0, pair.1))
  .collect()
}

///|
/// The loaded document and its bundle for a key.
fn document_of(
  ctx : @okf.ValidationContext,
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
fn run_check(
  ctx : @okf.ValidationContext,
  rule : PackRule,
  origin_path~ : String = "rule-pack",
) -> Array[@okf.Issue] {
  let out = []
  let docs = selected(ctx, rule.selector)
  match rule.check {
    Require(fields) =>
      for pair in docs {
        let (bundle, doc) = pair
        for key in fields {
          if !has_value(doc, key) {
            out.push(
              @okf.Issue::at(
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
      for pair in docs {
        let (bundle, doc) = pair
        let meta = doc.metadata()
        for value in meta.texts(key.to_string()) {
          if !lower.contains(value.to_lower()) {
            let line = meta.line_of(key.to_string())
            out.push(
              @okf.Issue::at(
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
      for pair in docs {
        let (bundle, doc) = pair
        let targets : Array[@okf.DocKey] = []
        for edge in ctx.graph.outbound(@okf.DocKey::of(bundle, doc)) {
          guard edge.target is Doc(key) && !targets.contains(key) else {
            continue
          }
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
          let range = match max {
            Some(m) => if m == min { "\{min}" } else { "\{min} to \{m}" }
            None => "at least \{min}"
          }
          out.push(
            @okf.Issue::at(
              bundle,
              doc,
              "the concept links to \{n} matching documents, and the rule needs \{range}",
            ),
          )
        }
      }
    Unique(key) => {
      // Each value, without letter case, and the documents that have it. A
      // document is in a group one time, whatever its own list repeats.
      let groups : Map[String, Array[(@okf.Bundle, @okf.Document)]] = Map([])
      let same = (
        a : (@okf.Bundle, @okf.Document),
        b : (@okf.Bundle, @okf.Document),
      ) => a.0.label() == b.0.label() && a.1.path() == b.1.path()
      for pair in docs {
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
            @okf.Issue::at(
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
      for pair in docs {
        let (bundle, doc) = pair
        if doc.section(heading) is None {
          out.push(
            @okf.Issue::at(
              bundle,
              doc,
              "the concept has no `\{heading}` section",
              hint="Add a heading `\{heading}`.",
            ),
          )
        }
      }
    Rego(rc) => {
      let bundle_scope = selector_bundle_scope(rule.selector)
      let (documents, bundles, links) = project_knowledge(ctx, bundle_scope?)
      let default_msg = rule.description.unwrap_or(
        "rego rule `\{rule.name}` failed",
      )
      for pair in docs {
        let (bundle, doc) = pair
        let input = embedded_rego_input(
          bundle,
          doc,
          ctx.graph,
          documents,
          bundles,
          links,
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
/// The pack rule as an okf rule with its default severity.
pub fn PackRule::to_rule(self : PackRule) -> @okf.Rule {
  @okf.Rule::Rule(self.name, self.severity, ctx => run_check(ctx, self))
}

///|
fn PackRule::to_rule_with_origin(
  self : PackRule,
  origin : PackOrigin,
) -> @okf.Rule {
  let path = origin.to_string()
  @okf.Rule::Rule(self.name, self.severity, ctx => {
    run_check(ctx, self, origin_path=path)
  })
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
  { ..self, selector: { filters: ReadOnlyArray::from_array(filters), }, }
}

///|
/// A rule pack as an okf profile.
priv struct PackProfile {
  pack : RulePack
}

///|
impl @okf.Profile for PackProfile with fn name(self) {
  self.pack.name
}

///|
impl @okf.Profile for PackProfile with fn vocabulary(self) {
  self.pack.vocabulary.iter().collect()
}

///|
impl @okf.Profile for PackProfile with fn rule_sets(self) {
  let origin = self.pack.origin
  [
    @okf.RuleSet(
      self.pack.name,
      self.pack.rules.iter().map(r => r.to_rule_with_origin(origin)).collect(),
    ),
  ]
}

///|
/// The pack as an okf profile: its name, its vocabulary and one rule set with
/// its rules at their default severities. Validation runs it like any other
/// profile.
pub fn RulePack::profile(self : RulePack) -> &@okf.Profile {
  ({ pack: self, } : PackProfile)
}

///|
/// The name of the rule that reports a rule pack that does not parse.
pub fn rule_pack_invalid() -> @okf.RuleName {
  @okf.RuleName::RuleName("rule-pack-invalid") catch {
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
impl @okf.Profile for InvalidPackProfile with fn name(self) {
  self.origin.to_string()
}

///|
impl @okf.Profile for InvalidPackProfile with fn rule_sets(self) {
  let PackError(line~, problem~) = self.error
  let path = self.origin.to_string()
  let rule = @okf.Rule::Rule(rule_pack_invalid(), Error, _ => {
    [@okf.Issue::pack(path, problem.message(), line~)]
  })
  [@okf.RuleSet(path, [rule])]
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
pub fn PackLoad::profile(self : PackLoad) -> &@okf.Profile {
  match self {
    Loaded(pack) => pack.profile()
    Invalid(origin, error) => ({ origin, error, } : InvalidPackProfile)
  }
}
