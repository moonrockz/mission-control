///|
/// The assisted path accepts claims and citations, never decisions.
pub(all) struct Suggestion {
  claim : @evidence.Reference
  citations : ReadOnlyArray[@evidence.Key]
}

///|
/// Each decision is replayed against the exact preceding state.
#derive(ToJson, FromJson)
priv enum ImprovementEntry {
  Submitted(WorkbenchReceipt)
  Confirmed(@evidence.Reference)
  NotAccepted(@evidence.Reference)
  Detection(@improvements.Pattern, @evidence.Author)
  Proposed(
    @evidence.Reference,
    @evidence.Reference,
    Array[@evidence.Key],
    @evidence.Author,
    @improvements.Origin,
  )
  Reviewed(
    @evidence.Reference,
    @improvements.Review,
    @evidence.Author,
    @evidence.Reference,
  )
  FeedbackEvent(FeedbackRecord)
  Reserved(PlanRecord)
}

///|
priv struct ReviewBook {
  feedback : FeedbackHistory
  decisions : Array[
    (
      @evidence.Reference,
      @improvements.Review,
      @evidence.Author,
      @evidence.Reference,
    ),
  ]
  receipts : Map[@evidence.Reference, WorkbenchReceipt]
  completed : Set[@evidence.Reference]
  refused : Set[@evidence.Reference]
  patterns : Array[(@improvements.Pattern, @evidence.Author)]
  claims : Array[@improvements.Learning]
  plans : Array[PlanRecord]
}

///|
fn ReviewBook::apply(self : ReviewBook, entry : ImprovementEntry) -> Unit raise {
  let prior = ReadOnlyArray::from_array(self.claims)
  match entry {
    Submitted(r) => {
      guard !self.receipts.contains(r.key) else { raise CorruptEvidence }
      self.receipts[r.key] = r
    }
    Confirmed(key) => {
      guard self.receipts.contains(key) &&
        !self.completed.contains(key) &&
        !self.refused.contains(key) else {
        raise CorruptEvidence
      }
      self.completed.insert(key)
    }
    NotAccepted(key) => {
      guard self.receipts.contains(key) &&
        !self.completed.contains(key) &&
        !self.refused.contains(key) else {
        raise CorruptEvidence
      }
      // Only the local preflight can refuse an already reserved feedback
      // packet. An interrupted or attempted send must keep its reservation.
      let h = self.feedback
      if h.authorizations.get(key) is Some(id) {
        guard h.batches.get(id) is Some(terms) &&
          !h.receipts.contains(id) &&
          h.events.iter().any(e => e.id == id && e.change is Unconfirmed(_)) else {
          raise CorruptEvidence
        }
        for outcome in terms.outcomes {
          h.handoff.remove(outcome)
          h.withdrawn[outcome] = id
        }
        h.authorizations.remove(key)
        h.batches.remove(id)
      }
      self.refused.insert(key)
    }
    Detection(pattern, owner) => self.patterns.push((pattern, owner))
    Proposed(id, claim, keys, actor, origin) => {
      guard !self.claims.iter().any(l => l.id == id) else {
        raise CorruptEvidence
      }
      self.claims.push(
        @improvements.propose(
          prior,
          id,
          claim,
          ReadOnlyArray::from_array(keys),
          actor,
          origin,
        ),
      )
    }
    FeedbackEvent(record) => self.apply_feedback(record)
    Reviewed(id, action, actor, next) => {
      self.decisions.push((id, action, actor, next))
      let changes = @improvements.decide(prior, id, action, Some(actor), next)
      for change in changes {
        for index, previous in self.claims {
          if previous.id == change.id {
            self.claims[index] = change
            break
          }
        } nobreak {
          self.claims.push(change)
        }
      }
    }
    Reserved(plan) => {
      guard !self.plans.iter().any(p => p.run == plan.run || p.key == plan.key) else {
        raise CorruptEvidence
      }
      self.plans.push(plan)
    }
  }
}

///|
async fn ImprovementService::edit_book(
  self : ImprovementService,
  project : @app.ProjectId,
  book : ReviewBook,
  edit : (ReviewBook) -> ImprovementEntry? raise,
) -> Unit {
  let store = self.locks.open_private_journal(project)
  defer @async.protect_from_cancel(() => store.close())
  let sid = @eventing.StreamId("improvement-reviews")
  let log = store.event_store()
  let mut version = 0L
  for event in log.read_stream(sid) {
    version += 1L
    guard event.schema_version().to_int() == 1 &&
      event.stream_version().to_int64() == version &&
      event.data() is Json(value) else {
      raise CorruptEvidence
    }
    book.apply(@json.from_json(value)) catch {
      _ => raise CorruptEvidence
    }
  }
  guard edit(book) is Some(entry) else { return }
  book.apply(entry)
  let expected : @eventing.ExpectedVersion = if version == 0L {
    NoStream
  } else {
    Exact(@eventing.StreamVersion(version))
  }
  let event = @eventing.ProposedEvent(
    event_id=@eventing.EventId("review-\{version+1L}"),
    event_type=@eventing.EventType("ImprovementReview"),
    schema_version=@eventing.SchemaVersion::first(),
    payload=Json(ToJson::to_json(entry)),
  )
  ignore(log.append(sid, expected, [event]))
}

///|
async fn ImprovementService::book(
  self : ImprovementService,
  project : @app.ProjectId,
  edit : (ReviewBook) -> ImprovementEntry? raise,
) -> ReviewBook {
  let book : ReviewBook = {
    feedback: FeedbackHistory(),
    decisions: [],
    claims: [],
    plans: [],
    receipts: Map([]),
    completed: Set([]),
    refused: Set([]),
    patterns: [],
  }
  let result : Ref[Error?] = Ref(None)
  LiveRunStore::with_project_lock(self.locks, project, () => {
    self.edit_book(project, book, edit) catch {
      err => result.val = Some(err)
    }
  })
  if result.val is Some(err) {
    raise err
  }
  book
}

///|
fn improvement_id(value : Json) -> @evidence.Reference raise {
  @evidence.Reference(@runs.sha256_hex(@utf8.encode(value.stringify())))
}

///|
fn ImprovementAccess::identity(
  self : ImprovementAccess,
) -> @evidence.Author raise {
  let actor = self.actor.actor()
  {
    issuer: @evidence.Reference(actor.issuer.text()),
    subject: @evidence.Reference(actor.subject.text()),
  }
}

///|
/// A citation must identify a stored observation the current actor can see.
fn ImprovementView::selection(
  self : ImprovementView,
  access : ImprovementAccess,
  keys : ReadOnlyArray[@evidence.Key],
  assist~ : Bool = false,
) -> ReadOnlyArray[@improvements.Observation] raise ImprovementError {
  guard !keys.is_empty() else { raise Denied }
  let rows = []
  for key in keys {
    guard self.observations.iter().find_first(o => o.record.key == key)
      is Some(o) &&
      (!assist || !self.unavailable.contains(key)) &&
      access.permits(Read, o.record) &&
      (!assist || access.permits(Assist, o.record)) else {
      raise Denied
    }
    rows.push(o)
  }
  ReadOnlyArray::from_array(rows)
}

///|
fn ImprovementService::require_available(
  self : ImprovementService,
  observations : ReadOnlyArray[@improvements.Observation],
) -> Unit raise ImprovementError {
  for observation in observations {
    let r = observation.record
    match r.fact {
      Reported(f) =>
        for link in f.supporting {
          guard (self.available)(r.key.project, link) else { raise Denied }
        }
      _ => if !(self.available)(r.key.project, r.evidence) { raise Denied }
    }
  }
}

///|
/// One review projection includes the actual evidence for each visible claim.
pub(all) struct CitedLearning {
  learning : @improvements.Learning
  evidence : ReadOnlyArray[@improvements.Observation]
}

///|
pub async fn ImprovementService::learnings(
  self : ImprovementService,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
) -> ReadOnlyArray[CitedLearning] {
  let initial = self.access(project, caller~)
  let view = self.review(project, caller)
  let book = self.book(project, _ => None)
  let access = self.access(project, caller~)
  guard initial.actor.actor() == access.actor.actor() &&
    access.allows(Read, Project) else {
    raise Denied
  }
  let visible = []
  for learning in book.claims {
    let evidence = view.selection(access, learning.citations) catch {
      _ => continue
    }
    visible.push(CitedLearning::{ learning, evidence, })
  }
  ReadOnlyArray::from_array(visible)
}

///|
/// A verified person groups observations directly or delegates a bounded selection.
pub async fn ImprovementService::suggest(
  self : ImprovementService,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  request : @evidence.Reference,
  selection : ReadOnlyArray[@evidence.Key],
  claim? : @evidence.Reference,
  agent? : async (ReadOnlyArray[@improvements.Observation]) -> Suggestion,
) -> @evidence.Reference {
  let view = self.review(project, caller)
  let initial = self.access(project, caller~)
  let author = initial.author()
  guard initial.allows(Propose, Project) else { raise Denied }
  let rows = view.selection(initial, selection, assist=agent is Some(_))
  if agent is Some(_) {
    self.require_available(rows)
  }
  let (suggestion, origin) : (Suggestion, @improvements.Origin) = match
    (claim, agent) {
    (Some(claim), None) => ({ claim, citations: selection, }, Person)
    (None, Some(call)) => (call(rows), Assisted)
    _ => raise Denied
  }
  guard suggestion.citations.iter().all(k => selection.contains(k)) else {
    raise Denied
  }
  let id = improvement_id(ToJson::to_json((project, author, origin, request)))
  ignore(
    self.book(project, book => {
      let access = self.access(project, caller~)
      guard access.author() == author && access.allows(Propose, Project) else {
        raise Denied
      }
      ignore(view.selection(access, selection, assist=agent is Some(_)))
      if agent is Some(_) {
        self.require_available(rows)
      }
      ignore(
        @improvements.propose(
          ReadOnlyArray::from_array(book.claims),
          id,
          suggestion.claim,
          suggestion.citations,
          author,
          origin,
        ),
      )
      if book.claims.iter().any(l => l.id == id) {
        return None
      }
      Some(
        Proposed(
          id,
          suggestion.claim,
          suggestion.citations.iter().collect(),
          author,
          origin,
        ),
      )
    }),
  )
  id
}

///|
/// Apply a host-configured pattern using only the worker's visible evidence.
pub async fn ImprovementService::detect(
  self : ImprovementService,
  project : @app.ProjectId,
  pattern : @improvements.Pattern,
) -> @evidence.Reference? {
  let initial = self.access(project)
  guard initial.allows(Propose, Project) else { raise Denied }
  let view = self.review(project, initial.policy.worker)
  let keys = pattern.matches(view.observations)
  guard !keys.is_empty() else { return None }
  let id = improvement_id(ToJson::to_json((project, pattern, keys)))
  ignore(
    self.book(project, book => {
      let access = self.access(project)
      guard access.actor.actor() == initial.actor.actor() &&
        access.allows(Propose, Project) else {
        raise Denied
      }
      ignore(view.selection(access, keys))
      if book.claims.iter().any(l => l.id == id) {
        return None
      }
      Some(
        Proposed(
          id,
          pattern.claim,
          keys.iter().collect(),
          access.identity(),
          Pattern(pattern.revision),
        ),
      )
    }),
  )
  Some(id)
}

///|
/// Only an authorized human can decide or supersede the reviewed revision.
pub async fn ImprovementService::decide_learning(
  self : ImprovementService,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  id : @evidence.Reference,
  action : @improvements.Review,
) -> @evidence.Reference {
  let initial = self.access(project, caller~).author()
  let view = self.review(project, caller)
  let next = improvement_id(ToJson::to_json((project, id, action, initial)))
  ignore(
    self.book(project, book => {
      let access = self.access(project, caller~)
      guard access.author() == initial && access.allows(Review, Project) else {
        raise Denied
      }
      let ids = match action {
        Merge(peer, _) => [id, peer]
        _ => [id]
      }
      for key in ids {
        guard book.claims.iter().find_first(l => l.id == key) is Some(old) else {
          raise Denied
        }
        if book.feedback.responsible.get(key) is Some(person) &&
          person != initial &&
          old.status is (Pending | Deferred) {
          raise Denied
        }
        let selected = view.selection(access, old.citations)
        if action is Accept {
          self.require_available(selected)
        }
      }
      Some(Reviewed(id, action, initial, next))
    }),
  )
  match action {
    Accept | Dismiss | Defer => id
    _ => next
  }
}
