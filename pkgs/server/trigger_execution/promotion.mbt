///|
pub fn Ledger::promotion_batches(
  self : Ledger,
) -> ReadOnlyArray[PromotionBatch] {
  ReadOnlyArray::from_iter(self.batches.values())
}

///|
/// The branch and file are resolved by the trusted source owner.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SourceLocation {
  repository : @evidence.Reference
  branch : @app.LineName
  layer : TrialLayer
  path : @evidence.Reference
}

///|
/// Structural identity stays independent of the promoted trigger revision.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PromotionSource {
  location : SourceLocation
  workflow : @app.WireWorkflowName
  structure : @app.WorkflowDigest
  base : @app.RevisionId
  inputs : @app.RevisionId
  proposed : @app.RevisionId
  original : @app.WorkflowDigest
  replacement : @app.WorkflowDigest
}

///|
/// A verified human review may refer to a different commit than the squash.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct MergeReceipt {
  request : @app.RevisionId
  reviewer : @evidence.Author
  reviewed : @app.RevisionId
  merged : @app.RevisionId
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum TransitionReason {
  Excluded
  Inactive
  Incompatible
  Stale
  Unauthorized
  Superseded
  RolledBack
  ConflictingTrial
  AlreadyCurrent
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum Eligibility {
  Eligible
  Skip(TransitionReason)
}

///|
/// What the person reviewed for this run. Version and generation are independent.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RunImpact {
  run : @app.LiveRunId
  version : Int64
  generation : Int64
  stage : @app.WireStageId
  structure : @app.WorkflowDigest
  rule : @evidence.Reference
  revision : @app.WorkflowDigest?
  selected : Bool
  eligibility : Eligibility
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum TransitionMode {
  Automatic
  Selective(@app.RevisionId)
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PromotionDecision {
  project : @app.ProjectId
  plan : @app.LiveRunId
  plan_version : Int64
  trial : @app.RevisionId
  comparison : @app.RevisionId
  source : PromotionSource
  actor : @evidence.Author
  mode : TransitionMode
  head : @app.RevisionId
  previewed : @app.UnixMillis
}

///|
/// The ID is the digest of the decision and ordered run list.
#derive(Eq, Debug)
pub(all) struct PromotionBatch {
  id : @app.RevisionId
  decision : PromotionDecision
  runs : ReadOnlyArray[RunImpact]
  approved : @app.UnixMillis
}

///|
pub fn PromotionBatch::promotion(self : PromotionBatch) -> @app.RevisionId {
  match self.decision.mode {
    Automatic => self.id
    Selective(id) => id
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Delegation {
  issuer : @evidence.Reference
  subject : @evidence.Reference
  kind : @evidence.Reference
}

///|
/// Keep the distinct delegations even when only one target is delegated.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct TransitionGrants {
  project : Delegation?
  plan : Delegation?
  source : Delegation?
  run : Delegation?
  rule : Delegation?
}

///|
/// One durable result per run and decision. Before and after pins are
/// recoverable from the impact and approved source even for skipped runs.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Transition {
  batch : @app.RevisionId
  run : @app.LiveRunId
  actor : @evidence.Author
  grants : TransitionGrants?
  head : @app.RevisionId
  version : Int64
  generation : Int64
  at : @app.UnixMillis
  result : TransitionResult
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum TransitionResult {
  Applied
  Skipped(TransitionReason)
}

///|
#derive(Eq, Debug)
pub(all) enum PromotionEvent {
  Authorized(PromotionBatch)
  Verified(MergeReceipt)
  Evaluated(Transition, Rule?)
}

///|
pub fn Ledger::batch(self : Ledger, id : @app.RevisionId) -> PromotionBatch? {
  self.batches.get(id)
}

///|
pub fn Ledger::proof(self : Ledger, id : @app.RevisionId) -> MergeReceipt? {
  self.proofs.get(id)
}

///|
pub fn Ledger::transition(
  self : Ledger,
  id : @app.RevisionId,
  run : @app.LiveRunId,
) -> Transition? {
  self.transitions.get((id, run))
}

///|
pub fn Ledger::definition(
  self : Ledger,
  run : @app.LiveRunId,
) -> PromotionSource? {
  self.definitions.get(run)
}

///|
/// Recheck the exact reviewed generation against the writer's current view.
pub fn Ledger::eligibility(
  self : Ledger,
  batch : PromotionBatch,
  row : RunImpact,
  now : @app.UnixMillis,
) -> Eligibility {
  if !row.selected {
    return Skip(Excluded)
  }
  if row.eligibility is Skip(_) {
    return row.eligibility
  }
  let d = batch.decision
  guard self.current(row.run) is Some(set) && set.life == Active else {
    return Skip(Inactive)
  }
  match d.mode {
    Automatic => {
      guard self.trial(d.trial) is Some(t) &&
        t.activated is Some(start) &&
        now >= start &&
        now < t.selection.terms.window.end &&
        self.participation(row.run) ==
        Some({ trial: d.trial, participant: row.run, }) else {
        return Skip(RolledBack)
      }
    }
    Selective(_) =>
      if self.participation(row.run) is Some(_) {
        return Skip(ConflictingTrial)
      }
  }
  if set.version != row.version ||
    set.generation != row.generation ||
    now < batch.approved {
    return Skip(Stale)
  }
  if row.structure != d.source.structure ||
    set.workflow.text != d.source.workflow.to_string() {
    return Skip(Incompatible)
  }
  Eligible
}

///|
fn Ledger::apply_promotion(
  self : Ledger,
  event : PromotionEvent,
  sequence : Int64,
) -> Unit raise ExecutionError {
  match event {
    Authorized(batch) => {
      let d = batch.decision
      guard !self.batches.contains(batch.id) &&
        batch.approved >= d.previewed &&
        self.trial(d.trial) is Some(t) &&
        t.selection.terms.project == d.project &&
        t.selection.terms.plan == d.plan &&
        t.selection.terms.version == d.plan_version &&
        t.activated is Some(_) &&
        !batch.runs.is_empty() else {
        raise InvalidTransition
      }
      let seen = Set([])
      for row in batch.runs {
        guard !seen.contains(row.run) else { raise InvalidTransition }
        seen.insert(row.run)
      }
      match d.mode {
        Automatic => {
          guard d.head == d.source.base &&
            batch.runs.iter().filter(r => r.selected).count() ==
            t.selection.pins.length() &&
            t.selection.pins
            .iter()
            .any(p => p.original.revision.text == d.source.original.to_string()) &&
            t.selection.pins
            .iter()
            .all(p => {
              p.temporary.revision.text == d.source.replacement.to_string() &&
              batch.runs
              .iter()
              .any(row => {
                row.run == p.participant.run &&
                row.selected &&
                (
                  row.eligibility != Eligible ||
                  (
                    p.original.revision.text == d.source.original.to_string() &&
                    row.revision == Some(d.source.replacement) &&
                    p.participant.version == row.version
                  )
                )
              })
            }) else {
            raise InvalidTransition
          }
        }
        Selective(parent) => {
          guard self.batch(parent) is Some(prior) &&
            prior.decision.mode == Automatic &&
            prior.decision.trial == d.trial &&
            prior.decision.source == d.source &&
            self.proof(parent) is Some(_) &&
            batch.runs.iter().any(r => r.selected) else {
            raise InvalidTransition
          }
        }
      }
      self.batches[batch.id] = batch
    }
    Verified(proof) => {
      guard self.batch(proof.request) is Some(batch) &&
        batch.decision.mode == Automatic &&
        !self.proofs.contains(proof.request) else {
        raise InvalidTransition
      }
      self.proofs[proof.request] = proof
    }
    Evaluated(record, candidate) => {
      let run = record.run
      guard self.batch(record.batch) is Some(batch) &&
        self.proof(batch.promotion()) is Some(_) &&
        batch.decision.actor == record.actor &&
        self.transition(record.batch, run) is None &&
        batch.runs.iter().find_first(r => r.run == run) is Some(row) else {
        raise InvalidTransition
      }
      match (record.result, candidate) {
        (Skipped(_), None) => ()
        (Applied, Some(rule)) => {
          let d = batch.decision
          guard record.grants is Some(_) &&
            self.eligibility(batch, row, record.at) == Eligible &&
            record.version == row.version &&
            record.generation == row.generation &&
            rule.id.text == row.rule.text &&
            self.current(run) is Some(set) &&
            self.trial(d.trial) is Some(t) &&
            rule.revision.text == d.source.replacement.to_string() &&
            rule.canonical == t.selection.pins[0].temporary.canonical &&
            rule.action == t.selection.pins[0].temporary.action &&
            rule.cooldown_ms == t.selection.pins[0].temporary.cooldown_ms &&
            rule.policy == t.selection.pins[0].temporary.policy &&
            rule.source == rule.id else {
            raise InvalidTransition
          }
          match d.mode {
            Automatic => {
              self.boundary = Some(record.at)
              self.restore(
                { trial: d.trial, participant: run, },
                Promoted,
                Some(rule),
                sequence,
              )
              self.boundary = None
            }
            Selective(_) => {
              guard row.revision == Some(d.source.original) &&
                record.head == d.head &&
                set.rules
                .iter()
                .any(prior => {
                  prior.id == rule.id &&
                  prior.revision.text == d.source.original.to_string() &&
                  t.selection.pins
                  .iter()
                  .any(p => p.original.canonical == prior.canonical)
                }) else {
                raise InvalidTransition
              }
              self.replace(
                set,
                set.rules.map(r => if r.id == rule.id { rule } else { r }),
                record.at,
                sequence,
              )
            }
          }
          self.definitions[run] = d.source
        }
        _ => raise InvalidTransition
      }
      self.transitions[(record.batch, run)] = record
    }
  }
}
