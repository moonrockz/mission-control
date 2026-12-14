///|
/// A subscription from the pinned definition set. Only a first binding may
/// create a missing checkpoint. The worktree belongs to this run.
pub(all) struct TriggerBinding {
  subscription : @trigger_sources.Subscription
  worktree : @core.FolderPath
  fresh : Bool
}

///|
/// Health of one source pass. No absolute path or file data crosses this port.
#derive(Eq, Debug)
pub(all) enum TriggerCoverage {
  Current(@app.UnixMillis?)
  Interrupted(@app.UnixMillis?, Int64)
  ScanFailed(ScanError, @app.UnixMillis?, Int64)
  AwaitingReceipt
  Reconcile
}

///|
/// The host owns bindings, access decisions, continuity evidence and admission.
pub struct TriggerSourcePorts {
  priv recheck : async (TriggerBinding) -> Bool
  priv bindings : async () -> ReadOnlyArray[TriggerBinding]
  priv accept : async (@trigger_sources.Handoff) -> Bool
  priv permit : async (TriggerBinding, @trigger_sources.Root) -> @core.FolderPath?
  priv evidence : async (TriggerBinding) -> @trigger_sources.Evidence
  priv completed : (TriggerBinding, @app.UnixMillis, @app.UnixMillis?) -> Unit
  priv report : (TriggerBinding, TriggerCoverage) -> Unit
}

///|
/// No implicit subscriptions, file access, evidence or dispatch. Accept must
/// commit the entire recipient set idempotently before returning true.
pub fn TriggerSourcePorts::TriggerSourcePorts(
  bindings~ : async () -> ReadOnlyArray[TriggerBinding] = () => [],
  accept~ : async (@trigger_sources.Handoff) -> Bool = _ => false,
  permit~ : async (TriggerBinding, @trigger_sources.Root) -> @core.FolderPath? = (
    _,
    _,
  ) => None,
  evidence~ : async (TriggerBinding) -> @trigger_sources.Evidence = _ => Unknown,
  report~ : (TriggerBinding, TriggerCoverage) -> Unit = (_, _) => (),
) -> TriggerSourcePorts {
  {
    recheck: _ => true,
    bindings,
    accept,
    permit,
    evidence,
    report,
    completed: (_, _, _) => (),
  }
}

///|
/// One observer per server, protected by the instance lock. In-memory
/// membership distinguishes a new process from the next periodic pass.
pub struct TriggerObserver {
  priv ports : TriggerSourcePorts
  priv store : &LiveRunStore
  priv state : @core.FolderPath
  priv roots : () -> ReadOnlyArray[@core.FolderPath]
  priv machine : &Machine
  priv github : &@core.GitHubSource
  priv active : Map[String, Bool]
  priv disk : PrivateOsFileSystem
  priv gate : @async.Mutex
}

///|
/// Start an observer on the private instance folder, outside all worktrees.
pub fn TriggerObserver::TriggerObserver(
  ports : TriggerSourcePorts,
  store : &LiveRunStore,
  state : @core.FolderPath,
  machine : &Machine,
  roots~ : () -> ReadOnlyArray[@core.FolderPath],
  github~ : &@core.GitHubSource = @core.GhCliSource::{ },
) -> TriggerObserver {
  {
    ports,
    store,
    state,
    roots,
    machine,
    github,
    active: Map([]),
    disk: PrivateOsFileSystem(),
    gate: @async.Mutex(),
  }
}

///|
async fn TriggerObserver::checkpoint_path(
  self : TriggerObserver,
  binding : TriggerBinding,
) -> @jsonl_core.FsPath {
  let roots = (self.roots)()[:].to_owned()
  roots.push(binding.worktree)
  let paths = ReadOnlyArray::from_array(roots)
  let probe = os_containment_probe()
  let folder = self.state.child("trigger-sources")
  let target = folder.child(binding.subscription.key + ".json")
  for path in [self.state, folder, target] {
    let real = verify_folder_outside_git_with(path, paths, probe)
    guard real.same_folder(path) else { raise ScanError::Refused }
  }
  @jsonl_core.JsonlFileSystem::mkdir_all(
    self.disk,
    @jsonl_core.FsPath(folder.to_string()),
  )
  @jsonl_core.FsPath(target.to_string())
}

///|
async fn TriggerObserver::save(
  self : TriggerObserver,
  path : @jsonl_core.FsPath,
  checkpoint : @trigger_sources.Checkpoint,
) -> Unit {
  @jsonl_core.JsonlFileSystem::write_atomic(
    self.disk,
    path,
    @utf8.encode(checkpoint.encode()),
    sync=Full,
  )
}

///|
async fn TriggerObserver::read_checkpoint(
  self : TriggerObserver,
  binding : TriggerBinding,
  path : @jsonl_core.FsPath,
) -> @trigger_sources.Checkpoint {
  let sub = binding.subscription
  let raw = @jsonl_core.JsonlFileSystem::read_range(
    self.disk,
    path,
    offset=@jsonl_core.ByteOffset::zero(),
    length=None,
  ) catch {
    @jsonl_core.JsonlFsError::NotFound(..) if binding.fresh &&
      !self.active.contains(sub.key) => return @trigger_sources.Checkpoint(sub)
    err => raise err
  }
  @trigger_sources.Checkpoint::restore(sub, @utf8.decode(raw))
}

///|
async fn TriggerObserver::read_sample(
  self : TriggerObserver,
  binding : TriggerBinding,
  checkpoint : @trigger_sources.Checkpoint,
  polls : TriggerPolls,
  now : @app.UnixMillis,
) -> @trigger_sources.Sample {
  let sub = binding.subscription
  match sub.source {
    Stream(_) => {
      guard checkpoint.next_sequence() is Some(next) else {
        raise @trigger_sources.InvalidCheckpoint
      }
      guard self.store.stream_version(sub.project, sub.run) is Some(version) &&
        version >= next - 1 else {
        return Unavailable
      }
      if version < next {
        return Records([])
      }
      let records = self.store.read_stream_from(sub.project, sub.run, next)
      guard !records.is_empty() &&
        records[records.length() - 1].sequence >= version else {
        return Unavailable
      }
      Records(records)
    }
    Delivery(line) | PullRequest(line) => polls.sample(binding, line, now)
    Files(_) => Complete(scan_trigger_files(binding, self.ports, self.state))
    After(_) => Condition((self.ports.evidence)(binding))
    Calendar(_) => Tick
  }
}

///|
async fn TriggerObserver::one(
  self : TriggerObserver,
  binding : TriggerBinding,
  polls : TriggerPolls,
  now : @app.UnixMillis,
) -> TriggerCoverage {
  let sub = binding.subscription
  let path = self.checkpoint_path(binding)
  let mut checkpoint = self.read_checkpoint(binding, path)
  let mut gap = !self.active.contains(sub.key)
  if checkpoint.last_success is Some(last) &&
    now.to_int64() - last.to_int64() > 5000L {
    gap = true
  }
  let mut observed = false
  let mut failure = None
  while true {
    while checkpoint.pending() is Some(handoff) {
      if !observed && handoff.observation.event is Elapsed(_) {
        let proof = @async.with_timeout(5000, () => {
          (self.ports.evidence)(binding)
        })
        let proof = sub.bound_evidence(proof)
        if !checkpoint.deadline_current(proof, gap~) {
          checkpoint = checkpoint
            .ack(handoff)
            .advance(sub, Condition(proof), now, gap~)
          self.save(path, checkpoint)
          observed = true
          self.active[sub.key] = true
          continue
        }
        checkpoint = checkpoint.confirm_deadline(proof, now, gap~)
        self.save(path, checkpoint)
        self.active[sub.key] = true
        observed = true
      }
      if !@async.with_timeout(5000, () => {
          guard (self.ports.recheck)(binding) else { return false }
          if sub.source is Files(_) {
            let root = permitted_trigger_root(binding, self.ports, self.state) catch {
              _ => return false
            }
            guard checkpoint.matches_file_root(trigger_root_digest(root)) else {
              return false
            }
          }
          (self.ports.accept)(handoff)
        }) {
        return AwaitingReceipt
      }
      checkpoint = checkpoint.ack(handoff)
      self.save(path, checkpoint)
    }
    if observed || now.to_int64() < checkpoint.retry_at_ms {
      break
    }
    let sample = @async.with_timeout(15000, () => {
      guard (self.ports.recheck)(binding) else {
        return @trigger_sources.Sample::Unavailable
      }
      self.read_sample(binding, checkpoint, polls, now)
    }) catch {
      ScanError::_ as err => {
        failure = Some(err)
        @trigger_sources.Sample::Unavailable
      }
      _ => @trigger_sources.Sample::Unavailable
    }
    // A silent empty read does not need a disk write every two seconds.
    if sample is Records([]) &&
      checkpoint.last_success is Some(_) &&
      checkpoint.failures == 0 {
      (self.ports.completed)(binding, now, None)
      return Current(Some(now))
    }
    checkpoint = checkpoint.advance(sub, sample, now, gap~)
    self.save(path, checkpoint)
    self.active[sub.key] = true
    observed = true
  }
  if failure is Some(reason) {
    return ScanFailed(reason, checkpoint.last_success, checkpoint.retry_at_ms)
  }
  if checkpoint.failures > 0 {
    return Interrupted(checkpoint.last_success, checkpoint.retry_at_ms)
  }
  if checkpoint.last_success is Some(at) {
    (self.ports.completed)(binding, at, checkpoint.next_due(sub))
  }
  Current(checkpoint.last_success)
}

///|
/// Run one deterministic recovery pass. A failed source does not stop other runs.
pub async fn TriggerObserver::poll(
  self : TriggerObserver,
  now : @app.UnixMillis,
) -> Unit {
  self.gate.acquire()
  defer self.gate.release()
  let polls = TriggerPolls::{
    machine: self.machine,
    github: self.github,
    reports: Map([]),
    results: Map([]),
  }
  let bindings = @async.with_timeout(5000, () => (self.ports.bindings)())
  let seen = Map([])
  for binding in bindings {
    let key = binding.subscription.key
    if seen.contains(key) {
      continue
    }
    seen[key] = true
    let coverage = self.one(binding, polls, now) catch {
      _ => TriggerCoverage::Reconcile
    }
    (self.ports.report)(binding, coverage)
  }
  for key in self.active.keys().collect() {
    if !seen.contains(key) {
      self.active.remove(key)
    }
  }
}

///|
async fn App::observe_triggers(
  self : App,
  fallback : TriggerSourcePorts,
  runtime? : TriggerRuntime,
) -> Unit {
  let ports = match runtime {
    Some(r) => r.ports()
    None => fallback
  }
  let state = @core.FolderPath(self.folder.path(), self.folder.platform())
  let observer = TriggerObserver(
    ports,
    self.live_runs.store.val,
    state,
    self.machine,
    roots=() => self.registered_roots.val,
    github=self.github,
  )
  while !@async.is_being_cancelled() {
    observer.poll((self.now)()) catch {
      _ => ()
    }
    if runtime is Some(r) {
      r.wake.signal()
    }
    ignore(
      @async.with_timeout_opt(2000, () => self.live_runs.source_wake.wait()),
    )
  }
}
