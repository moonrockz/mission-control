///|
/// Every proposal has a verified producer. Only a person may review one.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum Origin {
  Person
  Assisted
  Pattern(@evidence.Reference)
}

///|
/// A snapshot of one claim. Decisions refer to the exact immutable revision.
#derive(Eq, Debug)
pub struct Learning {
  id : @evidence.Reference
  claim : @evidence.Reference
  citations : ReadOnlyArray[@evidence.Key]
  actor : @evidence.Author
  origin : Origin
  predecessors : ReadOnlyArray[@evidence.Reference]
  status : ReviewStatus
  reviewer : @evidence.Author?
}

///|
/// Replacement retains the original claim and citations for audit.
#derive(Eq, Debug)
pub(all) enum ReviewStatus {
  Pending
  Accepted
  Deferred
  Dismissed
  Replaced(@evidence.Reference)
}

///|
/// Review always names a specific first revision. A merge also names its peer.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum Review {
  Accept
  Defer
  Dismiss
  Refine(@evidence.Reference)
  Merge(@evidence.Reference, @evidence.Reference)
}

///|
/// A proposal key survives a replay even when the reviewer has dismissed it.
pub fn propose(
  history : ReadOnlyArray[Learning],
  id : @evidence.Reference,
  claim : @evidence.Reference,
  citations : ReadOnlyArray[@evidence.Key],
  actor : @evidence.Author,
  origin : Origin,
) -> Learning raise @evidence.EvidenceError {
  guard citations.length() > 0 else { raise InvalidObservation }
  let seen = Set([])
  for key in citations {
    guard key.project == citations[0].project && !seen.contains(key) else {
      raise InvalidObservation
    }
    seen.insert(key)
  }
  if history.iter().find_first(l => l.id == id) is Some(old) {
    guard old.claim == claim &&
      old.citations == citations &&
      old.origin == origin else {
      raise Conflict
    }
    return old
  }
  {
    id,
    claim,
    citations,
    actor,
    origin,
    predecessors: [],
    status: Pending,
    reviewer: None,
  }
}

///|
/// Return only the changed revisions. Append these together or none of them.
pub fn decide(
  history : ReadOnlyArray[Learning],
  id : @evidence.Reference,
  review : Review,
  human : @evidence.Author?,
  next : @evidence.Reference,
) -> ReadOnlyArray[Learning] raise @evidence.EvidenceError {
  guard human is Some(actor) &&
    history.iter().find_first(l => l.id == id) is Some(old) &&
    (
      old.status is Pending ||
      (old.status is Deferred && !(review is Defer)) ||
      (old.status is Accepted && review is Refine(_))
    ) &&
    !history.iter().any(l => l.id == next || l.predecessors.contains(id)) else {
    raise Conflict
  }
  match review {
    Accept | Dismiss | Defer =>
      [
        {
          ..old,
          status: if review is Defer {
            Deferred
          } else if review is Accept {
            Accepted
          } else {
            Dismissed
          },
          reviewer: human,
        },
      ]
    Refine(claim) | Merge(_, claim) => {
      let changed = []
      let links = [id]
      let keys = old.citations.iter().collect()
      if old.status is (Pending | Deferred) {
        changed.push({ ..old, status: Replaced(next), reviewer: human, })
      }
      if review is Merge(peer, _) {
        guard peer != id &&
          history.iter().find_first(l => l.id == peer) is Some(other) &&
          other.status is (Pending | Deferred) else {
          raise Conflict
        }
        links.push(peer)
        changed.push({ ..other, status: Replaced(next), reviewer: human, })
        for key in other.citations {
          if !keys.contains(key) {
            keys.push(key)
          }
        }
      }
      let pending = propose(
        history,
        next,
        claim,
        ReadOnlyArray::from_array(keys),
        actor,
        Person,
      )
      changed.push({
        ..pending,
        predecessors: ReadOnlyArray::from_array(links),
      })
      ReadOnlyArray::from_array(changed)
    }
  }
}

///|
/// An explicit half-open time window over distinct failed provider attempts.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Pattern {
  revision : @evidence.Reference
  subject : @evidence.Subject
  start : @app.UnixMillis
  end : @app.UnixMillis
  minimum : Int32
  claim : @evidence.Reference
}

///|
/// Choose the first report of each attempt in committed order.
pub fn Pattern::matches(
  self : Pattern,
  visible : ReadOnlyArray[Observation],
) -> ReadOnlyArray[@evidence.Key] raise @evidence.EvidenceError {
  guard self.minimum > 0 && self.start.to_int64() < self.end.to_int64() else {
    raise InvalidObservation
  }
  let seen = Set([])
  let keys = []
  for o in visible {
    let r = o.record
    if r.key.subject == self.subject &&
      r.at.to_int64() >= self.start.to_int64() &&
      r.at.to_int64() < self.end.to_int64() &&
      r.fact is Check(c) &&
      !c.passed &&
      c.attempt is Some(attempt) &&
      !seen.contains(attempt) {
      seen.insert(attempt)
      keys.push(r.key)
    }
  }
  if keys.length() < self.minimum {
    []
  } else {
    ReadOnlyArray::from_array(keys)
  }
}
