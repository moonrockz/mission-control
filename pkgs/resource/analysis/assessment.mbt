///|
priv enum Recommendation {
  ConsiderReuse
  PreserveParity
  ReviewDifferences
}

///|
fn Recommendation::description(self : Recommendation) -> String {
  match self {
    ConsiderReuse => "consider reuse"
    PreserveParity => "preserve intentional parity"
    ReviewDifferences => "review differences"
  }
}

///|
priv struct Comparison {
  match_points : Int32
  reuse_points : Int32
  facts : Json
  action : Recommendation
  target : Implementation
}

///|
fn compare_reuse(
  r : Rubric,
  copy : Implementation,
  target : Implementation,
) -> Comparison {
  let same = copy.key == target.key
  let types = copy.source.language == target.source.language &&
    !copy.signature.is_empty() &&
    copy.signature == target.signature
  let visible = target.definition.visible
  let targets = copy.source.targets
    .iter()
    .all(t => target.source.targets.contains(t))
  let dependency = match
    (copy.source.dependencies)(target.source.package_name) {
    None if copy.source.repo == target.source.repo &&
      copy.source.package_name == target.source.package_name =>
      Some(Allowed("same package"))
    decision => decision
  }
  let (direction, citation) = match dependency {
    Some(Allowed(cite)) => ("allowed", Some(cite))
    Some(Forbidden(cite)) => ("forbidden", Some(cite))
    None => ("unknown", None)
  }
  let allowed = dependency is Some(Allowed(_))
  let parity = copy.tag is Some(tag) && tag.has_prefix("parity:")
  let body_points = if same { r.body } else { 0 }
  let type_points = if types { r.signature } else { 0 }
  let access = if visible { r.visibility } else { 0 }
  let edge = if allowed { r.dependency } else { 0 }
  let builds = if targets { r.targets } else { 0 }
  let compatible = if types { r.compatible } else { 0 }
  let action : Recommendation = if parity {
    PreserveParity
  } else if same && visible && allowed && targets && types {
    ConsiderReuse
  } else {
    ReviewDifferences
  }
  {
    match_points: body_points + type_points,
    reuse_points: access + edge + builds + compatible,
    action,
    target,
    facts: {
      "equal_tokens": same,
      "equal_signature": types,
      "visible": visible,
      "targets_covered": targets,
      "dependency": direction,
      "citation": nullable(citation),
      "behavior_tests": "unknown",
      "substitution": "unknown",
      "contributions": {
        "body": body_points,
        "signature": type_points,
        "visibility": access,
        "dependency": edge,
        "targets": builds,
        "compatible": compatible,
      },
    },
  }
}

///|
fn best_target(
  r : Rubric,
  focus : Implementation,
  options : Array[Implementation],
) -> Comparison raise Problem {
  let mut best : Comparison? = None
  for option in options {
    if focus.definition.file == option.definition.file &&
      focus.definition.range == option.definition.range {
      continue
    }
    let candidate = compare_reuse(r, focus, option)
    if best is Some(current) {
      let priority = (
        candidate.action is ConsiderReuse,
        candidate.reuse_points,
        candidate.match_points,
      )
      if priority <=
        (
          current.action is ConsiderReuse,
          current.reuse_points,
          current.match_points,
        ) {
        continue
      }
    }
    best = Some(candidate)
  }
  guard best is Some(value) else {
    raise Invalid("no distinct source to compare")
  }
  value
}

///|
fn Implementation::location(self : Implementation) -> Json {
  let d = self.definition
  {
    "file": d.file,
    "name": d.name,
    "start": d.range.start(),
    "end": d.range.end(),
  }
}

///|
fn Implementation::observation(self : Implementation) -> Json {
  let d = self.definition
  let uses : Array[Json] = []
  for call in d.uses {
    uses.push({
      "file": call.file,
      "start": call.range.start(),
      "end": call.range.end(),
    })
  }
  let count = if d.complete { Some(uses.length()) } else { None }
  {
    "definition": self.location(),
    "body_start": d.body_start,
    "visible": d.visible,
    "provider": d.provider,
    "uses": uses,
    "caller_count": nullable(count),
    "tag": nullable(self.tag),
    "reference_coverage": if d.complete {
      "complete"
    } else {
      "partial"
    },
  }
}

///|
fn Rubric::description(self : Rubric) -> Json {
  {
    "version": self.version,
    "body": self.body,
    "signature": self.signature,
    "visibility": self.visibility,
    "dependency": self.dependency,
    "targets": self.targets,
    "compatible": self.compatible,
    "debit": self.debit,
    "require_references": self.require_references,
  }
}

///|
/// Return one deterministic, report-only assessment. Confidence scores
/// describe the evidence in this scope. A missing required check has no
/// numeric change score. The result contains no source text.
pub fn Collection::assess(
  self : Collection,
  provider? : &Provider,
) -> Json raise Problem {
  let inventory = self.index(provider)
  let r = self.rubric
  let findings : Array[Json] = []
  let incomplete = inventory.gaps
  let partial = inventory.symbols.iter().any(s => !s.definition.complete)
  if r.require_references &&
    (partial || inventory.diagnostic is Some(_) || self.withheld > 0) {
    incomplete.push({ "reason": "required references unavailable" })
  }
  if self.sources.is_empty() || self.withheld > 0 {
    incomplete.push({ "reason": "limited source scope" })
  }
  let scope = (side : Side) => {
    self.sources
    .iter()
    .filter(s => s.side == side)
    .map(s => (s.id, s.targets))
    .to_array()
  }
  let same_scope = self.withheld == 0 && scope(Base) == scope(Candidate)
  let mut score = 100
  for pair in group_changes(inventory.symbols) {
    let (behavior, group) = pair
    let diff = differences(group, same_scope)
    let options = if diff.change is Removed {
      group.before
    } else {
      group.after
    }
    let comparison = best_target(r, diff.focus, options)
    let key = @text.fingerprint(@text.document_text(behavior)).as_str()
    let charge = match diff.change {
      Added | Expanded => !(comparison.action is PreserveParity)
      Uncertain => {
        incomplete.push({ "reason": "ambiguous correspondence", "finding": key })
        false
      }
      _ => false
    }
    let debit = if charge { score.min(r.debit) } else { 0 }
    score -= debit
    findings.push({
      "id": key,
      "status": diff.change.name(),
      "focus": diff.focus.location(),
      "target": comparison.target.location(),
      "action": match diff.change {
        Uncertain => "resolve ambiguous move"
        Removed => "no action"
        _ => comparison.action.description()
      },
      "before": group.before.map(item => item.location()),
      "after": group.after.map(item => item.location()),
      "gained_uses": nullable(diff.gained),
      "match_confidence": comparison.match_points,
      "reuse_confidence": comparison.reuse_points,
      "evidence": comparison.facts,
      "debit": debit,
    })
  }
  let excluded : Array[Json] = []
  for skip in self.excluded {
    excluded.push({
      "id": skip.id.to_text(),
      "side": skip.side.name(),
      "reason": skip.reason,
    })
  }
  let quality = if incomplete.is_empty() { Some(score) } else { None }
  let coverage = if partial ||
    !incomplete.is_empty() ||
    inventory.diagnostic is Some(_) {
    "partial"
  } else {
    "complete"
  }
  {
    "format": 1,
    "mode": "report",
    "scope": self.scope(),
    "rubric": r.description(),
    "files": self.sources.iter().map(s => s.identity()).to_array(),
    "symbols": inventory.symbols.map(s => s.observation()),
    "findings": findings,
    "coverage": coverage,
    "withheld": self.withheld,
    "provider": nullable(self.provider),
    "diagnostic": nullable(inventory.diagnostic),
    "excluded": excluded,
    "missing": incomplete,
    "change_score": nullable(quality),
  }
}
