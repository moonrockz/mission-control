///|
/// Each link names one accepted revision and a project-qualified intent.
#derive(Eq, ToJson, FromJson)
priv struct OutcomeLink {
  learning : @evidence.Reference
  scope : @app.ProjectId
  intent : @evidence.Reference
}

///|
#derive(ToJson, FromJson)
priv struct WaveMembers {
  wave : @evidence.Reference
  evidence : Array[@evidence.Reference]
  learnings : Array[@evidence.Reference]
}

///|
#derive(ToJson, FromJson)
priv struct HandoffTerms {
  outcomes : Array[@evidence.Reference]
  destination : @evidence.Reference
  attachments : Array[@evidence.Reference]
  steps : String
}

///|
/// These are independent external facts. Only a build identifies a revision to check.
#derive(Eq, Debug)
pub(all) enum DeliveryEvidence {
  Thread(@evidence.Reference)
  PullRequest(@evidence.Reference)
  Merge(@evidence.Reference)
  Build(@evidence.Reference, @evidence.Reference)
  BuildFor(@evidence.Reference, @evidence.Reference, @evidence.Reference)
}

///|
pub impl ToJson for DeliveryEvidence with fn to_json(self) {
  match self {
    Thread(x) => { "Thread": ToJson::to_json(x) }
    PullRequest(x) => { "PullRequest": ToJson::to_json(x) }
    Merge(x) => { "Merge": ToJson::to_json(x) }
    BuildFor(build, revision, outcome) =>
      { "BuildFor": ToJson::to_json((build, revision, outcome)) }
    Build(build, revision) =>
      {
        "Build": {
          "build": ToJson::to_json(build),
          "revision": ToJson::to_json(revision),
        },
      }
  }
}

///|
pub impl @json.FromJson for DeliveryEvidence with fn from_json(json, path) {
  guard json is Object(fields) && fields.length() == 1 else {
    raise path.error("invalid delivery evidence")
  }
  match json {
    { "Thread": x, .. } => Thread(@json.from_json(x, path~))
    { "PullRequest": x, .. } => PullRequest(@json.from_json(x, path~))
    { "Merge": x, .. } => Merge(@json.from_json(x, path~))
    { "BuildFor": x, .. } => {
      let (build, revision, outcome) = @json.from_json(x, path~)
      BuildFor(build, revision, outcome)
    }
    { "Build": { "build": b, "revision": r, .. }, .. } =>
      Build(@json.from_json(b, path~), @json.from_json(r, path~))
    _ => raise path.error("invalid delivery evidence")
  }
}

///|
fn DeliveryEvidence::reference(self : DeliveryEvidence) -> @evidence.Reference {
  match self {
    Thread(x) | PullRequest(x) | Merge(x) | Build(x, _) | BuildFor(x, _, _) => x
  }
}

///|
fn DeliveryEvidence::name(self : DeliveryEvidence) -> String {
  match self {
    Thread(_) => "thread"
    PullRequest(_) => "pr"
    Merge(_) => "merge"
    Build(_, _) | BuildFor(_, _, _) => "build"
  }
}

///|
#derive(Eq, ToJson, FromJson)
priv enum CheckDecision {
  Pass
  Fail
}

///|
#derive(ToJson, FromJson)
priv struct ReturnCheck {
  outcome : @evidence.Reference
  build : @evidence.Reference
  revision : @evidence.Reference
  environment : @evidence.Reference
  result : CheckDecision
  evidence : @evidence.Reference
  previous : @evidence.Reference?
}

///|
priv enum FeedbackChange {
  Group(WaveMembers)
  Assign(@evidence.Reference)
  Release(@evidence.Reference)
  Link(OutcomeLink)
  Prepared(HandoffTerms)
  Unconfirmed(HandoffTerms)
  Delivered(@evidence.Reference, DeliveryEvidence)
  Checked(ReturnCheck)
}

///|
impl ToJson for FeedbackChange with fn to_json(self) {
  match self {
    Group(x) => { "Group": ToJson::to_json(x) }
    Assign(x) => { "Assign": ToJson::to_json(x) }
    Release(x) => { "Release": ToJson::to_json(x) }
    Link(x) => { "Link": ToJson::to_json(x) }
    Prepared(x) => { "Prepared": ToJson::to_json(x) }
    Unconfirmed(x) => { "Unconfirmed": ToJson::to_json(x) }
    Delivered(handoff, evidence) =>
      {
        "Delivered": {
          "handoff": ToJson::to_json(handoff),
          "evidence": ToJson::to_json(evidence),
        },
      }
    Checked(x) => { "Checked": ToJson::to_json(x) }
  }
}

///|
impl @json.FromJson for FeedbackChange with fn from_json(json, path) {
  guard json is Object(fields) && fields.length() == 1 else {
    raise path.error("invalid feedback event")
  }
  match json {
    { "Group": x, .. } => Group(@json.from_json(x, path~))
    { "Assign": x, .. } => Assign(@json.from_json(x, path~))
    { "Release": x, .. } => Release(@json.from_json(x, path~))
    { "Link": x, .. } => Link(@json.from_json(x, path~))
    { "Prepared": x, .. } => Prepared(@json.from_json(x, path~))
    { "Unconfirmed": x, .. } => Unconfirmed(@json.from_json(x, path~))
    { "Delivered": { "handoff": h, "evidence": e, .. }, .. } =>
      Delivered(@json.from_json(h, path~), @json.from_json(e, path~))
    { "Checked": x, .. } => Checked(@json.from_json(x, path~))
    _ => raise path.error("invalid feedback event")
  }
}

///|
#derive(ToJson, FromJson)
priv struct FeedbackRecord {
  id : @evidence.Reference
  request : @evidence.Reference
  actor : @evidence.Author
  at : @app.UnixMillis
  change : FeedbackChange
}

///|
/// Indexes are rebuilt solely from the review stream under the project lock.
priv struct FeedbackHistory {
  events : Array[FeedbackRecord]
  ids : Set[@evidence.Reference]
  authorizations : Map[@evidence.Reference, @evidence.Reference]
  receipts : Map[@evidence.Reference, Array[DeliveryEvidence]]
  checks : Map[@evidence.Reference, Array[@evidence.Reference]]
  responsible : Map[@evidence.Reference, @evidence.Author]
  links : Map[@evidence.Reference, OutcomeLink]
  batches : Map[@evidence.Reference, HandoffTerms]
  handoff : Map[@evidence.Reference, @evidence.Reference]
  withdrawn : Map[@evidence.Reference, @evidence.Reference]
  builds : Map[@evidence.Reference, DeliveryEvidence]
  attempts : Map[@evidence.Reference, (@evidence.Reference, ReturnCheck)]
}

///|
fn FeedbackHistory::FeedbackHistory() -> FeedbackHistory {
  {
    events: [],
    ids: Set([]),
    authorizations: Map([]),
    receipts: Map([]),
    checks: Map([]),
    responsible: Map([]),
    links: Map([]),
    batches: Map([]),
    handoff: Map([]),
    withdrawn: Map([]),
    builds: Map([]),
    attempts: Map([]),
  }
}

///|
fn ReviewBook::current_claim(
  self : ReviewBook,
  id : @evidence.Reference,
) -> @improvements.Learning raise {
  guard self.claims.iter().find_first(l => l.id == id) is Some(l) &&
    !self.claims.iter().any(next => next.predecessors.contains(id)) else {
    raise ChangedPreview
  }
  l
}

///|
fn ReviewBook::apply_feedback(
  self : ReviewBook,
  record : FeedbackRecord,
) -> Unit raise {
  let h = self.feedback
  guard !h.ids.contains(record.id) else { raise ChangedPreview }
  match record.change {
    Group(m) => {
      guard !m.evidence.is_empty() || !m.learnings.is_empty() else {
        raise ChangedPreview
      }
    }
    Assign(item) => {
      guard !h.responsible.contains(item) &&
        (h.links.contains(item) || self.current_claim(item).status is Pending) else {
        raise ChangedPreview
      }
      h.responsible[item] = record.actor
    }
    Release(item) => {
      guard h.responsible.contains(item) else { raise ChangedPreview }
      h.responsible.remove(item)
    }
    Link(link) => {
      guard self.current_claim(link.learning).status is Accepted &&
        !h.links.values().any(other => other == link) else {
        raise ChangedPreview
      }
      h.links[record.id] = link
    }
    Prepared(terms) | Unconfirmed(terms) => {
      guard !terms.outcomes.is_empty() && !terms.steps.trim().is_empty() else {
        raise ChangedPreview
      }
      for outcome in terms.outcomes {
        guard h.links.get(outcome) is Some(link) &&
          self.current_claim(link.learning).status is Accepted &&
          !h.handoff.contains(outcome) else {
          raise ChangedPreview
        }
        h.handoff[outcome] = record.id
      }
      h.batches[record.id] = terms
      h.authorizations[record.request] = record.id
    }
    Delivered(id, fact) => {
      let facts = h.receipts.get(id).unwrap_or([])
      guard h.batches.contains(id) &&
        !facts
        .iter()
        .any(existing => {
          existing == fact ||
          (existing is Build(b, _) && fact is Build(other, _) && b == other)
        }) else {
        raise ChangedPreview
      }
      facts.push(fact)
      h.receipts[id] = facts
      guard h.batches.get(id) is Some(terms) else { raise CorruptEvidence }
      match fact {
        Build(_, _) =>
          for key in terms.outcomes {
            h.builds[key] = fact
          }
        BuildFor(build, revision, key) => {
          guard terms.outcomes.contains(key) else { raise ChangedPreview }
          h.builds[key] = Build(build, revision)
        }
        _ => ()
      }
    }
    Checked(check) => {
      guard h.responsible.get(check.outcome) == Some(record.actor) &&
        h.handoff.contains(check.outcome) &&
        h.builds.get(check.outcome) == Some(Build(check.build, check.revision)) else {
        raise ChangedPreview
      }
      match h.attempts.get(check.outcome) {
        None => {
          guard check.previous is None else { raise ChangedPreview }
        }
        Some((prior, old)) => {
          guard check.previous == Some(prior) && old.result == Fail else {
            raise ChangedPreview
          }
        }
      }
      let evidence = h.checks.get(check.outcome).unwrap_or([])
      evidence.push(check.evidence)
      h.checks[check.outcome] = evidence
      h.attempts[check.outcome] = (record.id, check)
    }
  }
  h.ids.insert(record.id)
  h.events.push(record)
}
