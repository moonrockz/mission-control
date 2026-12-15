///|
/// Catch up committed events before restoring a subscription. At cancellation
/// the live writer fixes the sequence even for events sharing a timestamp.
/// After offline expiry retain every record at or after the exclusive end.
async fn TriggerExecution::before_stop(
  self : TriggerExecution,
  project : @app.ProjectId,
  view : @execution.Ledger,
  id : @app.RevisionId,
  reason : @execution.TrialStop,
  at : @app.UnixMillis,
) -> @execution.Event? {
  guard self.live_runs is Some(runs) &&
    view.trial(id) is Some(t) &&
    t.activated is Some(_) else {
    return None
  }
  for pin in t.selection.pins {
    let run = pin.participant.run
    guard view.participation(run) is Some(tag) &&
      tag.trial == id &&
      view.current(run) is Some(set) else {
      continue
    }
    let mut version = set.version
    let events = runs.store.val.read_stream_from(project, run, version + 1)
    for row in events {
      guard row.sequence == version + 1 else { raise CorruptJournal }
      if reason == Expired && row.recorded_at >= at {
        break
      }
      version = row.sequence
      match row.event {
        RunCompleted(completed_at~) =>
          return Some(Recorded(completed_at, Advanced(run, version, Completed)))
        RunCancelled(cancelled_at~, ..) =>
          return Some(Recorded(cancelled_at, Advanced(run, version, Cancelled)))
        _ => ()
      }
    }
    if version != set.version {
      return Some(Advanced(run, version, Active))
    }
  }
  None
}
