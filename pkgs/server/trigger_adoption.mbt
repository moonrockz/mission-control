///|
/// The host resolves the saved effective rule and a digest of all layer
/// inputs. This lookup must be local to the current project transaction.
pub(open) trait TriggerProposals {
  fn saved(Self, @app.ProjectId, @app.LiveRunId, @execution.Reference) -> (
    @workflows.Trigger,
    @app.RevisionId,
  )?
}

///|
priv struct AdoptionPlan {
  report : @app.TriggerAdoption
  preview : @execution.Preview
}

///|
fn TriggerExecution::adoption_plan(
  self : TriggerExecution,
  view : @execution.Ledger,
  pinned : PinnedRun?,
  caller : @trigger_auth.Context,
  selection : @app.TriggerSelection,
  issued : @app.UnixMillis,
) -> AdoptionPlan raise {
  let id = @execution.Reference(selection.rule.text)
  let run = selection.run
  let age = caller.now.to_int64() - issued.to_int64()
  guard age >= 0L &&
    age < 300000L &&
    caller.project == selection.project &&
    may_read_trigger(caller, run, id, Inspect) &&
    may_read_trigger(caller, run, id, ReadAudit) &&
    pinned is Some(live) &&
    view.current(run) is Some(before) &&
    before.live &&
    before.life == Active &&
    self.proposals is Some(host) &&
    host.saved(selection.project, run, id) is Some((rule, layers)) else {
    raise ControlRefused
  }
  if rule.enabled && rule.source is TimeSchedule(schedule) {
    ignore(@trigger_sources.Zone::named(schedule.zone.to_string()))
  }
  let next = live.execution_rule(rule)
  guard next.id == id && next.revision.text == selection.revision.to_string() else {
    raise StaleReview
  }
  let old = before.rules.iter().find_first(r => r.id == id)
  guard old != Some(next) && (rule.enabled || old is Some(_)) else {
    raise StaleReview
  }
  let rules = before.rules.iter().filter(r => r.id != id).collect()
  if rule.enabled {
    rules.push(next)
  }
  let after = ReadOnlyArray::from_array(rules)
  guard live.valid_candidate(after) else { raise ControlRefused }
  let queued = view
    .awaiting_reservation(run, id)
    .iter()
    .map(item => item.text)
    .collect()
  let started = []
  for item in view.history() {
    if item.request.run == run && item.request.rule.id == id {
      match item.status {
        Pending | Reserved => queued.push(item.request.id.text)
        Started | Uncertain => started.push(item.request.id.text)
        _ => ()
      }
    }
  }
  queued.sort()
  started.sort()
  let previous = old.map(r => r.revision.text).unwrap_or("unbound")
  let (review, permitted) = caller.review_adoption(selection, [
    before.workflow.text,
    before.version.to_string(),
    before.generation.to_string(),
    issued.to_int64().to_string(),
    layers.to_string(),
    previous,
    rule.canonical(),
    ToJson::to_json(queued).stringify(),
    ToJson::to_json(started).stringify(),
  ])
  let report : @app.TriggerAdoption = {
    previous,
    definition: rule.canonical(),
    issued,
    review,
    permitted,
    obsolete: ReadOnlyArray::from_array(queued.map(id => @app.ActionItemId(id))),
    in_flight: ReadOnlyArray::from_array(
      started.map(id => @app.ActionItemId(id)),
    ),
  }
  { report, preview: { before, after, }, }
}

///|
pub async fn TriggerExecution::preview_adoption(
  self : TriggerExecution,
  selection : @app.TriggerSelection,
) -> @app.TriggerAdoption {
  guard self.access is Some(access) else { raise ControlRefused }
  let reply : Ref[@app.TriggerAdoption?] = Ref(None)
  ignore(
    self.live_transaction(selection.project, selection.run, (view, pinned) => {
      let now = (self.locks.now)()
      guard access.caller(selection.project, now) is Some(caller) &&
        caller.now == now else {
        raise ControlRefused
      }
      reply.val = Some(
        self.adoption_plan(view, pinned, caller, selection, now).report,
      )
      None
    }),
  )
  guard reply.val is Some(result) else { raise ControlRefused }
  result
}

///|
async fn App::preview_adoption(
  self : App,
  input : @app.TriggerSelection,
) -> @app.TriggerAdoption raise Refusal {
  let service = self.trigger_service()
  ignore(self.entry_of(input.project))
  service.preview_adoption(input) catch {
    _ =>
      raise Refusal(
        "Cannot preview adoption. Check access and refresh the selected rule.",
      )
  }
}
