///|
/// Coverage is a live observation, never reconstructed from a past verdict.
/// Losing the observer or restarting starts with unconfirmed coverage.
priv struct SourceProgress {
  state : @app.ObservationState
  checked : @app.UnixMillis?
  due : @app.UnixMillis?
  reported : @app.UnixMillis
  elapsed : Bool
}

///|
fn TriggerExecution::note_progress(
  self : TriggerExecution,
  binding : TriggerBinding,
  coverage : TriggerCoverage,
  due : @app.UnixMillis?,
) -> Unit {
  let s = binding.subscription
  let (state, checked) : (@app.ObservationState, @app.UnixMillis?) = match
    coverage {
    Current(at) => (Watching, at)
    Interrupted(at, _) | ScanFailed(_, at, _) => (Interrupted, at)
    AwaitingReceipt => (AwaitingReceipt, None)
    Reconcile => (Reconcile, None)
  }
  let progress : SourceProgress = {
    state,
    checked,
    due,
    reported: (self.locks.now)(),
    elapsed: s.source is After(_),
  }
  for r in s.recipients {
    self.observations[(s.project, s.run, r.rule, r.revision, s.generation)] = progress
  }
}

///|
fn source_event(rule : @execution.Rule) -> String {
  guard rule.canonical is Some(text) &&
    (@json.parse(text) catch { _ => Json::null() })
    is { "on": { "event": String(event), .. }, .. } else {
    return "unknown"
  }
  event
}

///|
fn TriggerExecution::overview(
  self : TriggerExecution,
  caller : @trigger_auth.Context,
  snapshot : @execution.Snapshot,
  rule : @execution.Rule,
  last : @execution.Attempt?,
  view : @execution.Ledger,
) -> @app.TriggerOverview {
  let permissions = caller.permissions(snapshot.run, rule.id)
  let generation = snapshot
    .origin(rule.id)
    .map(o => o.generation)
    .unwrap_or(-1L)
  let key = (
    caller.project,
    snapshot.run,
    rule.id.text,
    rule.revision.text,
    generation,
  )
  let now = caller.now.to_int64()
  let mut observation : @app.ObservationState = Unconfirmed
  let mut checked = None
  let mut due = None
  if !snapshot.live || snapshot.life != Active {
    observation = Inactive
  } else if self.observations.get(key) is Some(progress) &&
    now >= progress.reported.to_int64() &&
    now - progress.reported.to_int64() <= 90000L {
    checked = progress.checked
    observation = if progress.elapsed &&
      progress.checked is Some(at) &&
      now - at.to_int64() > 5000L {
      Interrupted
    } else {
      progress.state
    }
    if observation == Watching && progress.due is Some(at) && at > caller.now {
      due = Some(at)
    }
  }
  let effective = if permissions.evaluate &&
    snapshot.life == Active &&
    self.access is Some(access) &&
    access.for_grant(caller.project, snapshot, rule, caller.now) is Some(worker) &&
    worker.context.project == caller.project &&
    worker.context.now == caller.now {
    Some(policy_name(worker.preview(view, snapshot, rule).disposition)) catch {
      _ => None
    }
  } else {
    None
  }
  {
    effective,
    event: source_event(rule),
    policy: match rule.policy {
      Automatic => "automatic"
      Notify => "notify"
      Approval => "approval_required"
      Prohibited => "prohibited"
    },
    observation,
    checked,
    due,
    permissions,
    latest: if permissions.history {
      last.map(trigger_status)
    } else {
      None
    },
  }
}

///|
/// Evidence is ordered by journal append. Only return opaque identifiers.
/// Never put raw paths, provider replies, exception text or grant material on the wire.
fn decision_evidence(e : @execution.Evidence) -> @app.TriggerDecisionEvidence {
  {
    at: e.at,
    actor: e.actor,
    grantor: e.grantor,
    policy: e.policy,
    target: e.resource,
    operation: e.operation.text,
    reason: e.reason.text,
    outcome: match e.outcome {
      Automatic => "automatic"
      Notify => "notify"
      Preauthorized(_) => "preauthorized"
      Denied => "denied"
      Indeterminate => "indeterminate"
    },
  }
}

///|
fn TriggerExecution::trigger_audit(
  self : TriggerExecution,
  caller : @trigger_auth.Context,
  a : @execution.Attempt,
  evidence : Array[@app.TriggerDecisionEvidence],
) -> @app.TriggerAudit raise {
  let req = a.request
  let event = req.observation
  let outputs = []
  match a.status {
    Closed(Check(_, ref_) | Role(ref_, _) | Agent(ref_) | Item(ref_)) =>
      outputs.push(ref_)
    Closed(Issue(repo, id)) => {
      outputs.push(repo)
      outputs.push(id)
    }
    _ => ()
  }
  for write in a.writes {
    outputs.push(write.artifact)
  }
  // A stable project-local digest allows correlation without sharing the
  // original observation or making provider-controlled text clickable.
  let documents : Array[@app.TriggerDocumentLink] = []
  fn reference_id(ref_ : @execution.Reference) -> @app.RevisionId raise {
    let reference = edit_digest(
      ToJson::to_json((req.rule.id.text, ref_.text)).stringify(),
    )
    if (self.document)(caller, req, ref_) is Some(document) &&
      document.workspace.project == caller.project &&
      !document.item.is_empty() {
      let link : @app.TriggerDocumentLink = { reference, document, }
      if !documents.contains(link) {
        documents.push(link)
      }
    }
    reference
  }
  let inputs = event.inputs.map(reference_id)
  let results = outputs.map(reference_id)
  {
    documents: ReadOnlyArray::from_array(documents),
    observed: event.observed,
    event: source_event(req.rule),
    inputs,
    outputs: ReadOnlyArray::from_array(results),
    decisions: ReadOnlyArray::from_array(evidence),
  }
}
