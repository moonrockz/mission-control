///|
/// Immutable pair of a persisted `@eventing.EventId` and its decoded
/// `FactoryEvent`, used for policy-validated stream admission and offline
/// same-change merges.
#derive(Eq, @debug.Debug)
pub struct IdentifiedEvent {
  priv event_id : @eventing.EventId
  priv event : FactoryEvent
}

///|
/// Construct an `IdentifiedEvent`.
pub fn IdentifiedEvent::IdentifiedEvent(
  event_id~ : @eventing.EventId,
  event~ : FactoryEvent,
) -> IdentifiedEvent {
  { event_id, event, }
}

///|
/// Return the event identifier.
pub fn IdentifiedEvent::event_id(self : IdentifiedEvent) -> @eventing.EventId {
  self.event_id
}

///|
/// Return the domain event.
pub fn IdentifiedEvent::event(self : IdentifiedEvent) -> FactoryEvent {
  self.event
}

///|
/// Typed reason why a persisted stream or two offline histories for the same
/// change failed validation or could not be merged automatically.
#derive(Eq, @debug.Debug)
pub(all) enum StreamMergeConflict {
  DuplicateEventIdInInput(event_id~ : @eventing.EventId)
  ConflictingEventIdPayload(event_id~ : @eventing.EventId)
  OrderCycle(event_id~ : @eventing.EventId)
  InvariantViolation(
    event_id~ : @eventing.EventId,
    rejection~ : FactoryRejection,
  )
  LoopThresholdCrossedWithoutEscalation(
    event_id~ : @eventing.EventId,
    situation_id~ : SituationId,
    input_digest~ : InputDigest,
  )
}

///|
fn validate_unique_event_ids(
  stream : ReadOnlyArray[IdentifiedEvent],
) -> Result[Unit, StreamMergeConflict] {
  let seen : Map[@eventing.EventId, Unit] = Map([])
  for item in stream {
    if seen.get(item.event_id) is Some(_) {
      return Err(DuplicateEventIdInInput(event_id=item.event_id))
    }
    seen[item.event_id] = ()
  }
  Ok(())
}

///|
/// Build `CurrentInputs` for replaying a `FindingClosed` event so the decider's
/// shared closure and refresh rules apply:
/// - `evidence.check_name` is bound to `evidence.input_digest` (evaluating
///   whether `evidence` itself is non-superseded and whether a prior closure on
///   the same check became stale).
/// - If a prior closing evidence was recorded on a *different* check, that
///   check is bound to the prior evidence's own digest so a competing close on
///   a second check cannot silently overwrite a still-fresh closure.
fn replay_inputs_for_finding_close(
  active : ActiveChange,
  prev_ev_id : EvidenceId?,
  new_evidence : RecordedEvidence,
) -> CurrentInputs {
  let pairs : Array[(CheckName, InputDigest)] = [
    (new_evidence.check_name, new_evidence.input_digest),
  ]
  match prev_ev_id {
    Some(pid) =>
      match find_evidence(active.evidences, pid) {
        Some(prev_ev) if prev_ev.check_name != new_evidence.check_name =>
          pairs.push((prev_ev.check_name, prev_ev.input_digest))
        _ => ()
      }
    None => ()
  }
  CurrentInputs(ReadOnlyArray::from_array(pairs))
}

///|
/// Validate one persisted `FactoryEvent` against the current replayed
/// `ChangeState` and `OwnerPolicy`. Note that `SituationEscalated(NonConvergingLoop)`
/// is NOT valid as a standalone event here; it is only admitted as the immediate
/// atomic companion of a threshold-crossing `AttemptRecorded(Failed)` in
/// `validate_change_stream`.
fn validate_replayed_event(
  state : ChangeState,
  event : FactoryEvent,
  owner_policy : OwnerPolicy,
) -> Result[Unit, FactoryRejection] {
  match (state, event) {
    (Unopened, ChangeOpened(..)) => Ok(())
    (Unopened, _) => Err(ChangeNotOpen)
    (Closed(_, _), _) => Err(ChangeAlreadyClosed)
    (Open(_), ChangeOpened(..)) => Err(ChangeAlreadyOpen)
    (Open(_), ChangeClosed(..)) => Ok(())
    (Open(_), AdditionalReviewAuthorized(authorized_by~, ..)) =>
      if !owner_policy.permits(authorized_by) {
        Err(UnauthorizedOwner(owner=authorized_by))
      } else {
        Ok(())
      }
    (Open(active), ReviewRecorded(review_id~, kind~, scope_id~, findings~, ..)) => {
      if has_review_id(active.reviews, review_id) {
        return Err(DuplicateReviewId(review_id~))
      }
      if has_completed_review_for_scope(active.reviews, kind, scope_id) &&
        !has_unconsumed_authorization(active.authorizations, kind, scope_id) {
        return Err(ReviewBudgetReached(kind~, scope_id~))
      }
      let seen : Array[FindingId] = []
      for f in findings {
        let fid = f.finding_id()
        if find_finding(active.findings, fid) is Some(_) {
          return Err(DuplicateFindingId(finding_id=fid))
        }
        for existing in seen {
          if existing == fid {
            return Err(DuplicateFindingId(finding_id=fid))
          }
        }
        seen.push(fid)
      }
      Ok(())
    }
    (Open(active), EvidenceRecorded(evidence_id~, kind~, ..)) => {
      if find_evidence(active.evidences, evidence_id) is Some(_) {
        return Err(DuplicateEvidenceId(evidence_id~))
      }
      match kind {
        Behavioral(reproduced_before_fix=Some(repro_id)) =>
          match find_evidence(active.evidences, repro_id) {
            Some(repro) if repro.kind is Behavioral(..) &&
              repro.outcome is Failed(..) => Ok(())
            _ => Err(InvalidReproductionReference(reproduction_id=repro_id))
          }
        _ => Ok(())
      }
    }
    (Open(active), FindingClosed(finding_id~, evidence_id~, ..)) => {
      let tracked = match find_finding(active.findings, finding_id) {
        None => return Err(FindingNotFound(finding_id~))
        Some(f) => f
      }
      let evidence = match find_evidence(active.evidences, evidence_id) {
        None => return Err(EvidenceNotFound(evidence_id~))
        Some(ev) => ev
      }
      let prev_ev_id : EvidenceId? = match tracked.status {
        Open => None
        Closed(evidence_id=prev_id, ..) => Some(prev_id)
      }
      let replay_inputs = replay_inputs_for_finding_close(
        active, prev_ev_id, evidence,
      )
      match tracked.status {
        Open => ()
        Closed(evidence_id=prev_id, ..) =>
          // Share the decider's closure-refresh rule: accept a refresh only
          // when the prior closure evidence is stale or superseded.
          if has_fresh_closure_evidence(
              active,
              tracked.opened,
              prev_id,
              replay_inputs,
            ) {
            return Err(FindingAlreadyClosed(finding_id~))
          }
      }
      verify_evidence_closes_finding(
        active,
        tracked.opened,
        evidence,
        replay_inputs,
      )
    }
    (Open(active), SituationOpened(situation_id~, ..)) =>
      if find_situation(active.situations, situation_id) is Some(_) {
        Err(DuplicateSituationId(situation_id~))
      } else {
        Ok(())
      }
    (Open(active), AttemptRecorded(situation_id~, input_digest~, outcome~)) => {
      match can_attempt(Open(active), situation_id, input_digest) {
        Blocked(reason~) => return Err(reason)
        Allowed => ()
      }
      match outcome {
        Passed(evidence_id~) =>
          match find_evidence(active.evidences, evidence_id) {
            None => Err(EvidenceNotFound(evidence_id~))
            Some(ev) if !(ev.outcome is Passed) =>
              Err(EvidenceDidNotPass(evidence_id~))
            Some(_) => Ok(())
          }
        _ => Ok(())
      }
    }
    (Open(active), SituationEscalated(situation_id~, reason~)) => {
      let situation = match find_situation(active.situations, situation_id) {
        None => return Err(SituationNotFound(situation_id~))
        Some(s) => s
      }
      if situation.status is Resolved(_) {
        return Err(SituationAlreadyResolved(situation_id~))
      }
      match reason {
        // Standalone NonConvergingLoop is never allowed; valid threshold
        // escalations are consumed atomically with their AttemptRecorded.
        NonConvergingLoop(..) =>
          Err(ManualLoopEscalationNotAllowed(situation_id~))
        OwnerDecisionNeeded(..) | ExternalBlocked(..) => Ok(())
      }
    }
    (Open(active), SituationResolved(situation_id~, resolution~)) => {
      let situation = match find_situation(active.situations, situation_id) {
        None => return Err(SituationNotFound(situation_id~))
        Some(s) => s
      }
      if situation.status is Resolved(_) {
        return Err(SituationAlreadyResolved(situation_id~))
      }
      match resolution {
        ClosedByEvidence(evidence_id~) => {
          let evidence = match find_evidence(active.evidences, evidence_id) {
            None => return Err(EvidenceNotFound(evidence_id~))
            Some(ev) => ev
          }
          if situation.kind == Blocker &&
            !contains_situation_id(evidence.addresses_situations, situation_id) {
            return Err(
              EvidenceDoesNotAddressSituation(situation_id~, evidence_id~),
            )
          }
          match situation.check_name {
            Some(expected) if expected != evidence.check_name =>
              return Err(CheckMismatch(expected~, actual=evidence.check_name))
            _ => ()
          }
          // Share the decider's exact evidence-precedence rule so a later
          // failure on the same check supersedes an earlier pass.
          let replay_inputs = CurrentInputs([
            (evidence.check_name, evidence.input_digest),
          ])
          verify_fresh_passing_evidence(active, evidence, replay_inputs)
        }
        Mitigated(_) =>
          if situation.kind == Blocker {
            Err(BlockerRequiresEvidenceOrWaiver(situation_id~))
          } else {
            Ok(())
          }
        WaivedByOwner(authorized_by~, ..) =>
          if !owner_policy.permits(authorized_by) {
            Err(UnauthorizedOwner(owner=authorized_by))
          } else {
            Ok(())
          }
      }
    }
    (
      Open(active),
      ExceptionRecorded(
        exception_id~,
        finding_id~,
        authorized_by~,
        author_actor~,
        recorded_at_ms~,
        expires_at_ms~,
        ..
      ),
    ) =>
      validate_record_exception(
        active, owner_policy, exception_id, finding_id, authorized_by, author_actor,
        recorded_at_ms, expires_at_ms,
      )
    (Open(active), ExceptionInvalidated(exception_id~, reason~, ..)) =>
      validate_invalidate_exception(active, owner_policy, exception_id, reason)
  }
}

///|
/// Validate an entire persisted change stream against domain invariants and
/// `owner_policy`, returning the folded `ChangeState` only when every event
/// (including `AdditionalReviewAuthorized`, `WaivedByOwner`, evidence
/// precedence, and atomic threshold-escalation pairs) is admissible.
///
/// Hosts must run this admission gate before trusting any imported, adopted,
/// or externally modified ledger stream.
pub fn validate_change_stream(
  stream : ReadOnlyArray[IdentifiedEvent],
  owner_policy~ : OwnerPolicy = AnyParsedOwner,
) -> Result[ChangeState, StreamMergeConflict] {
  match validate_unique_event_ids(stream) {
    Err(c) => return Err(c)
    Ok(_) => ()
  }
  let mut state : ChangeState = Unopened
  let mut idx = 0
  while idx < stream.length() {
    let item = stream[idx]
    match validate_replayed_event(state, item.event, owner_policy) {
      Err(rejection) =>
        return Err(InvariantViolation(event_id=item.event_id, rejection~))
      Ok(_) => ()
    }
    state = evolve_state(state, item.event)
    // Threshold-crossing AttemptRecorded(Failed) and its matching
    // SituationEscalated(NonConvergingLoop) must appear as one atomic pair.
    match (state, item.event) {
      (
        Open(active),
        AttemptRecorded(situation_id~, input_digest~, outcome=Failed(..)),
      ) =>
        match find_situation(active.situations, situation_id) {
          Some(sit) => {
            let count = sit.consecutive_failures_on(input_digest)
            if count >= active.loop_threshold.to_int() {
              if idx + 1 >= stream.length() {
                return Err(
                  LoopThresholdCrossedWithoutEscalation(
                    event_id=item.event_id,
                    situation_id~,
                    input_digest~,
                  ),
                )
              }
              let next_item = stream[idx + 1]
              let matches_esc = next_item.event
                is SituationEscalated(
                  situation_id=esc_sid,
                  reason=NonConvergingLoop(failures=esc_f, input_digest=esc_d),
                ) &&
                esc_sid == situation_id &&
                esc_f == count &&
                esc_d == input_digest
              if !matches_esc {
                return Err(
                  LoopThresholdCrossedWithoutEscalation(
                    event_id=item.event_id,
                    situation_id~,
                    input_digest~,
                  ),
                )
              }
              state = evolve_state(state, next_item.event)
              idx += 2
              continue
            }
          }
          None => ()
        }
      _ => ()
    }
    idx += 1
  }
  Ok(state)
}

///|
/// Build an order-preserving deterministic merge of `remote_stream` and
/// `local_stream` (preferring remote when both streams' next dependencies are
/// satisfied) while strictly respecting every relative ordering edge `u -> v`
/// present in either input stream. Returns `OrderCycle` if the two streams
/// place shared events in contradictory order.
fn order_preserving_union(
  local_stream : ReadOnlyArray[IdentifiedEvent],
  remote_stream : ReadOnlyArray[IdentifiedEvent],
) -> Result[Array[IdentifiedEvent], StreamMergeConflict] {
  // Assign each unique EventId a dense node index in remote-first priority order.
  let nodes : Array[IdentifiedEvent] = []
  let index_of : Map[@eventing.EventId, Int32] = Map([])
  for item in remote_stream {
    index_of[item.event_id] = nodes.length()
    nodes.push(item)
  }
  for item in local_stream {
    match index_of.get(item.event_id) {
      Some(existing_idx) =>
        if nodes[existing_idx].event != item.event {
          return Err(ConflictingEventIdPayload(event_id=item.event_id))
        }
      None => {
        index_of[item.event_id] = nodes.length()
        nodes.push(item)
      }
    }
  }
  let n = nodes.length()
  let adj : Array[Array[Int32]] = []
  let indegree : Array[Int32] = []
  for _ in 0..<n {
    adj.push([])
    indegree.push(0)
  }
  let add_edge = (u : Int32, v : Int32) => {
    if !adj[u].contains(v) {
      adj[u].push(v)
      indegree[v] = indegree[v] + 1
    }
  }
  // Relative ordering edges from remote_stream
  for i in 1..<remote_stream.length() {
    let u = index_of[remote_stream[i - 1].event_id]
    let v = index_of[remote_stream[i].event_id]
    add_edge(u, v)
  }
  // Relative ordering edges from local_stream
  for i in 1..<local_stream.length() {
    let u = index_of[local_stream[i - 1].event_id]
    let v = index_of[local_stream[i].event_id]
    add_edge(u, v)
  }
  // Kahn's topological sort breaking ties by lowest dense index (remote-first).
  let emitted : Array[Bool] = []
  for _ in 0..<n {
    emitted.push(false)
  }
  let merged : Array[IdentifiedEvent] = []
  for _ in 0..<n {
    let mut picked = -1
    for candidate in 0..<n {
      if !emitted[candidate] && indegree[candidate] == 0 {
        picked = candidate
        break
      }
    }
    if picked < 0 {
      // Find first unemitted node to report a deterministic OrderCycle.
      for remaining in 0..<n {
        if !emitted[remaining] {
          return Err(OrderCycle(event_id=nodes[remaining].event_id))
        }
      }
    }
    emitted[picked] = true
    merged.push(nodes[picked])
    for next in adj[picked] {
      indegree[next] = indegree[next] - 1
    }
  }
  Ok(merged)
}

///|
fn has_internal_duplicate_exception_invalidation(
  stream : ReadOnlyArray[IdentifiedEvent],
  target : ExceptionId,
) -> Bool {
  let mut count = 0
  for item in stream {
    if item.event is ExceptionInvalidated(exception_id~, ..) &&
      exception_id == target {
      count += 1
      if count > 1 {
        return true
      }
    }
  }
  false
}

///|
/// Resolve competing valid offline `ExceptionInvalidated` events for the same
/// `exception_id` deterministically in remote-first topological order: keep the
/// first valid invalidation and drop redundant subsequent valid invalidations
/// produced concurrently on another clone, while never repairing internal
/// duplicate invalidations within a single stream or dropping unauthorized
/// `Revoked` events.
fn collapse_competing_exception_invalidations(
  local_stream : ReadOnlyArray[IdentifiedEvent],
  remote_stream : ReadOnlyArray[IdentifiedEvent],
  merged : Array[IdentifiedEvent],
  owner_policy : OwnerPolicy,
) -> ReadOnlyArray[IdentifiedEvent] {
  let invalidated_ids : Map[ExceptionId, Unit] = Map([])
  let out : Array[IdentifiedEvent] = []
  for item in merged {
    match item.event {
      ExceptionInvalidated(exception_id~, reason~, ..) => {
        let policy_ok = match reason {
          Revoked(by~, ..) => owner_policy.permits(by)
          Expired | ScopeChanged(..) => true
        }
        let internal_dup = has_internal_duplicate_exception_invalidation(
            local_stream, exception_id,
          ) ||
          has_internal_duplicate_exception_invalidation(
            remote_stream, exception_id,
          )
        if !internal_dup &&
          invalidated_ids.get(exception_id) is Some(_) &&
          policy_ok {
          continue
        }
        if policy_ok {
          invalidated_ids[exception_id] = ()
        }
        out.push(item)
      }
      _ => out.push(item)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Deterministically merge two offline event histories for the same change
/// preserving every relative order present in either stream (with remote-first
/// tie-breaking) ONLY when replaying the entire merged history satisfies every
/// ledger invariant and `owner_policy`.
///
/// Identical `EventId`s with identical payloads are deduplicated cleanly
/// without reversing known predecessor order. Competing valid offline
/// `ExceptionInvalidated` events for the same `exception_id` resolve
/// deterministically by keeping the first valid invalidation. Conflicting
/// orders, competing closes, competing reviews in the same scope, tampered
/// `EventId` payloads, duplicate automatic escalations, or combined failures
/// crossing `LoopThreshold` without an accompanying `NonConvergingLoop`
/// escalation return a typed `StreamMergeConflict` without mutating either
/// input.
pub fn merge_change_streams(
  local_stream : ReadOnlyArray[IdentifiedEvent],
  remote_stream : ReadOnlyArray[IdentifiedEvent],
  owner_policy~ : OwnerPolicy = AnyParsedOwner,
) -> Result[ReadOnlyArray[IdentifiedEvent], StreamMergeConflict] {
  match validate_unique_event_ids(local_stream) {
    Err(c) => return Err(c)
    Ok(_) => ()
  }
  match validate_unique_event_ids(remote_stream) {
    Err(c) => return Err(c)
    Ok(_) => ()
  }
  let raw_merged = match order_preserving_union(local_stream, remote_stream) {
    Err(c) => return Err(c)
    Ok(items) => items
  }
  let merged = collapse_competing_exception_invalidations(
    local_stream, remote_stream, raw_merged, owner_policy,
  )
  match validate_change_stream(merged, owner_policy~) {
    Err(c) => Err(c)
    Ok(_) => Ok(merged)
  }
}
