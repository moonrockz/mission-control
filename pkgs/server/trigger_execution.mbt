///|
/// One private journal per project. The production constructor installs no
/// providers and grants no authority. The directory must be outside Git.
pub struct TriggerExecution {
  priv workbench : (async (@app.ImprovementRequest) -> @app.ImprovementReport)?
  priv drafts : DraftHost?
  priv observations : Map[
    (@app.ProjectId, @app.LiveRunId, String, String, Int64),
    SourceProgress,
  ]
  priv locks : JsonlLiveRunStore
  priv proposals : &TriggerProposals?
  // Resolve only packet documents this caller can currently read for the
  // exact request. This local lookup must not perform I/O under the lock.
  priv document : (
    @trigger_auth.Context,
    @execution.Request,
    @execution.Reference,
  ) -> @app.TriggerDocument?
  priv access : &TriggerAccess?
  priv decision : &TriggerDecisionPort
  priv providers : &TriggerProviders?
  priv provider_timeout_ms : Int32
  priv hosted : HostAccess?
  priv live_runs : LiveRunService?
}

///|
/// The caller supplies a dedicated instance directory and the registered roots.
pub fn TriggerExecution::TriggerExecution(
  dir~ : @core.FolderPath,
  workspace_roots~ : () -> ReadOnlyArray[@core.FolderPath],
  now~ : () -> @app.UnixMillis,
  decision~ : &TriggerDecisionPort = NoTriggerAuthority,
  proposals? : &TriggerProposals,
  document~ : (@trigger_auth.Context, @execution.Request, @execution.Reference) -> @app.TriggerDocument? = (
    _,
    _,
    _,
  ) => None,
  access? : &TriggerAccess,
  providers? : &TriggerProviders,
  live_runs? : LiveRunService,
) -> TriggerExecution {
  {
    workbench: None,
    document,
    drafts: None,
    observations: Map([]),
    hosted: None,
    locks: JsonlLiveRunStore(runs_dir=dir, workspace_roots~, now~),
    decision,
    proposals,
    access,
    providers,
    provider_timeout_ms: 30_000,
    live_runs,
  }
}

///|
/// Keep storage faults distinct from malformed or refused transitions.
#derive(Debug)
pub(all) suberror TriggerExecutionError {
  UnsupportedJournal(Int32)
  CorruptJournal
  ControlRefused
}

///|
/// Use the live store's physical checks and project lock in a dedicated tree.
/// A single log has no unverified per-stream paths to discover on open.
async fn JsonlLiveRunStore::open_private_journal(
  self : JsonlLiveRunStore,
  project : @app.ProjectId,
) -> @jsonl_core.JsonlStore[PrivateOsFileSystem] {
  let (_, root) = self.verify_project_subtree(project)
  for name in ["events.jsonl", "store.lock", "snapshots", "checkpoints"] {
    let target = verify_folder_outside_git_with(
      root.child(name),
      (self.workspace_roots_fn)(),
      self.probe.val,
    )
    if !root.contains(target) || target != root.child(name) {
      raise LiveRunStoreError::StorePathEscapesRoot(
        store_path=target.to_string(),
        expected_root=root.to_string(),
      )
    }
  }
  let config = @jsonl_core.JsonlConfig::directory(
      @jsonl_core.JsonlRootDir(root.to_string()),
      clock=self.clock(),
      layout=SingleLog,
    )
    .with_recovery_policy(RepairTornTail)
    .with_sync_policy(Data)
  @jsonl_core.JsonlStore::open(PrivateOsFileSystem(), config)
}

///|
priv struct Transaction {
  result_times : Map[@execution.Reference, @app.UnixMillis]
  view : @execution.Ledger
  event : @execution.Event?
}

///|
async fn TriggerExecution::locked(
  self : TriggerExecution,
  project : @app.ProjectId,
  decide : (@execution.Ledger, (@execution.Reference) -> @app.UnixMillis?) -> @execution.Event? raise,
) -> Transaction {
  let store = self.locks.open_private_journal(project)
  defer @async.protect_from_cancel(() => store.close())
  let sid = @eventing.StreamId("trigger-execution")
  let log = store.event_store()
  let events : Array[@execution.Event] = []
  let result_times = Map([])
  let mut latest = @app.UnixMillis::zero()
  for stored in log.read_stream(sid) {
    let recorded = @app.UnixMillis(stored.recorded_at().epoch_millis())
    if recorded > latest {
      latest = recorded
    }
    let version = stored.schema_version().to_int()
    if version != 1 {
      raise UnsupportedJournal(version)
    }
    guard stored.stream_version().to_int64() == events.length().to_int64() + 1L &&
      stored.data() is Json(value) else {
      raise CorruptJournal
    }
    let event = @execution.decode(value)
    if event is Promotion(Authorized(b)) &&
      (
        b.decision.project != project ||
        trial_digest(@execution.promotion_payload(b.decision, b.runs)) != b.id
      ) {
      raise CorruptJournal
    }
    if event is Trial(Approve(id, selection, _)) &&
      (
        selection.terms.project != project ||
        trial_digest(selection.json()) != id
      ) {
      raise CorruptJournal
    }
    match event {
      Finished(id, _, _) | Decided(id, _) =>
        result_times[id] = @app.UnixMillis(stored.recorded_at().epoch_millis())
      _ => ()
    }
    events.push(event)
  }
  let mut prior = @execution.replay(events[:])
  while true {
    let now = (self.locks.now)()
    let expiry = if now < latest &&
      prior.trials().iter().find_first(t => t.stopped is None) is Some(t) {
      Some(@execution.Event::Trial(Stop(t.id, Invalidated, latest)))
    } else {
      prior.expiry(now)
    }
    let event = match expiry {
      Some(_) => expiry
      None => decide(prior, id => result_times.get(id))
    }
    guard event is Some(change) else {
      return { view: prior, event, result_times, }
    }
    let pending = match change {
      Trial(Stop(id, reason, at)) =>
        self.before_stop(project, prior, id, reason, at)
      _ => None
    }
    let expected : @eventing.ExpectedVersion = if events.is_empty() {
      NoStream
    } else {
      Exact(@eventing.StreamVersion(events.length().to_int64()))
    }
    let record : @execution.Event = match pending.unwrap_or(change) {
      Advanced(run, _, Completed | Cancelled) if prior.participation(run)
        is Some(_) => Recorded((self.locks.now)(), change)
      other => other
    }
    events.push(record)
    let view = @execution.replay(events[:])
    let proposed = @eventing.ProposedEvent(
      event_id=@eventing.EventId("trigger-\{events.length()}"),
      event_type=@eventing.EventType("TriggerExecution"),
      schema_version=@eventing.SchemaVersion::first(),
      payload=Json(@execution.encode(record)),
    )
    ignore(log.append(sid, expected, [proposed]))
    if expiry is None && pending is None {
      return { view, event, result_times, }
    }
    prior = view
  }
  raise CorruptJournal
}

///|
/// Competing services re-read under the OS lock. Never await a provider here.
async fn TriggerExecution::transact(
  self : TriggerExecution,
  project : @app.ProjectId,
  decide : (@execution.Ledger) -> @execution.Event? raise,
  entered? : async (Transaction) -> Unit,
) -> Transaction {
  self.transact_with_results(project, (view, _) => decide(view), entered?)
}

///|
/// Read completion times from the same locked journal as the attempts.
async fn TriggerExecution::transact_with_results(
  self : TriggerExecution,
  project : @app.ProjectId,
  decide : (@execution.Ledger, (@execution.Reference) -> @app.UnixMillis?) -> @execution.Event? raise,
  entered? : async (Transaction) -> Unit,
) -> Transaction {
  let out : Ref[Result[Transaction, Error]?] = Ref(None)
  LiveRunStore::with_project_lock(self.locks, project, () => {
    let result : Result[Transaction, Error] = try {
      let tx = self.locked(project, decide)
      if entered is Some(start) {
        start(tx)
      }
      Ok(tx)
    } catch {
      err => Err(err)
    }
    out.val = Some(result)
  })
  match out.val {
    Some(Ok(v)) => v
    Some(Err(e)) => raise e
    None => raise CorruptJournal
  }
}

///|
/// Initialize only from the snapshot of a committed start. This is idempotent.
pub async fn TriggerExecution::bind(
  self : TriggerExecution,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  workflow : @execution.Reference,
  version : Int64,
  snapshot : @execution.StartSnapshot,
) -> Unit {
  ignore(
    self.transact(project, view => view.bind(run, workflow, version, snapshot)),
  )
}

///|
/// Apply a later committed run version and invalidate obsolete queued work.
pub async fn TriggerExecution::advance(
  self : TriggerExecution,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  version : Int64,
  life : @execution.Life,
  terminal_at? : @app.UnixMillis,
) -> Unit {
  ignore(
    self.transact(project, view => {
      if view.current(run) is Some(set) &&
        set.version == version &&
        set.life == life {
        None
      } else if life != Active &&
        view.participation(run) is Some(_) &&
        terminal_at is Some(at) {
        Some(Recorded(at, Advanced(run, version, life)))
      } else {
        Some(Advanced(run, version, life))
      }
    }),
  )
}

///|
/// Read the current snapshot and subscription boundaries for this run.
pub async fn TriggerExecution::current(
  self : TriggerExecution,
  project : @app.ProjectId,
  run : @app.LiveRunId,
) -> @execution.Snapshot? {
  self.transact(project, _ => None).view.current(run)
}

///|
/// Commit all recipients in one record. A source can advance its checkpoint
/// only after success. Lost acknowledgments return the original request ids.
pub async fn TriggerExecution::handoff(
  self : TriggerExecution,
  project : @app.ProjectId,
  observation : @execution.Observation,
  recipients : ReadOnlyArray[@execution.Recipient],
) -> ReadOnlyArray[@execution.Reference] {
  let view = self.transact(project, v => v.handoff(observation, recipients)).view
  recipients.map(r => {
    guard view.lookup(r, observation.occurrence) is Some(id) else {
      raise CorruptJournal
    }
    id
  })
}

///|
/// Consume one outstanding recipient. Restart this loop after interruption.
pub async fn TriggerExecution::reserve_next(
  self : TriggerExecution,
  project : @app.ProjectId,
) -> @execution.Attempt? {
  let tx = self.transact(project, view => {
    guard view.next() is Some(req) else { return None }
    Some(Evaluated(req.id, (self.locks.now)()))
  })
  guard tx.event is Some(Evaluated(id, _)) else { return None }
  tx.view.attempt(id)
}

///|
/// The run and Home projections read the same durable results and decisions.
pub async fn TriggerExecution::history(
  self : TriggerExecution,
  project : @app.ProjectId,
) -> ReadOnlyArray[@execution.Attempt] {
  self.transact(project, _ => None).view.history()
}

///|
/// Adopt only selected runs. Read the current proposal inside each transaction.
/// The result order follows the selection order, including stale targets.
pub async fn TriggerExecution::adopt(
  self : TriggerExecution,
  project : @app.ProjectId,
  selected : ReadOnlyArray[@execution.Preview],
  candidate : (@execution.Snapshot) -> ReadOnlyArray[@execution.Rule],
) -> ReadOnlyArray[@execution.Adoption] {
  let results = []
  for preview in selected {
    let tx = self.live_transaction(project, preview.before.run, (view, pinned) => {
      let current = candidate(preview.before)
      let auth = self.decision.decide(project, Adopt(preview))
      let evidence = match auth {
        Allow(e) | Deny(e) | Wait(e) => e
        Unavailable | Obsolete => @execution.Reference("authority-unavailable")
      }
      let valid = match pinned {
        None => true
        Some(run) => run.valid_candidate(current)
      }
      let result = view.adoption(preview, current, valid && auth is Allow(_))
      Some(
        Changed(
          preview.before.run,
          result,
          if result == Adopted {
            current
          } else {
            []
          },
          evidence,
          (self.locks.now)(),
        ),
      )
    })
    guard tx.event is Some(Changed(_, result, _, _, _)) else {
      raise CorruptJournal
    }
    results.push(result)
  }
  ReadOnlyArray::from_array(results)
}

///|
/// Pause or resume across revisions. Return in-flight and uncertain requests.
/// A resume has no effect on the decision required for the next start.
pub async fn TriggerExecution::control(
  self : TriggerExecution,
  project : @app.ProjectId,
  scope : @execution.Scope,
  pause~ : Bool,
) -> ReadOnlyArray[@execution.Attempt] {
  let tx = self.transact(project, _ => {
    guard self.decision.decide(project, Control(scope, pause)) is Allow(e) else {
      raise ControlRefused
    }
    Some(Controlled(scope, pause, e))
  })
  tx.view
  .history()
  .filter(a => a.request.scope() == scope && a.status is (Started | Uncertain))
}

///|
/// Read the effective pause state, including after a restart.
pub async fn TriggerExecution::paused(
  self : TriggerExecution,
  project : @app.ProjectId,
  scope : @execution.Scope,
) -> Bool {
  self.transact(project, _ => None).view.paused(scope)
}

///|
/// Close a pending action item or owner question with a reference to its resolution.
pub async fn TriggerExecution::resolve(
  self : TriggerExecution,
  project : @app.ProjectId,
  id : @execution.Reference,
  resolution : @execution.Reference,
) -> Unit {
  ignore(
    self.transact(project, view => {
      guard view.attempt(id) is Some(a) &&
        self.decision.decide(project, Resolve(a, resolution)) is Allow(_) else {
        raise ControlRefused
      }
      Some(Resolved(id, resolution))
    }),
  )
}
