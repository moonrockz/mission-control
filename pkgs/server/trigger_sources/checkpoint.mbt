///|
/// One source per group of pinned rules. Stream sequence numbers start at one.
pub(all) enum Source {
  Stream(Int64)
  Delivery(@app.LineName)
  PullRequest(@app.LineName)
  Files(Filter)
  After(Delay)
  Calendar(Schedule)
}

///|
/// The binding supplies all candidate rules and a pure selector for their
/// event arguments. Conditions on other facts belong to the execution layer.
pub struct Subscription {
  generation : Int64
  project : @app.ProjectId
  run : @app.LiveRunId
  source : Source
  // Only active rules may authorize observation or receive a handoff.
  recipients : ReadOnlyArray[Recipient]
  priv pinned : ReadOnlyArray[Recipient]
  key : String
  bound_at : @app.UnixMillis
  priv select : (Recipient, Event) -> Bool
}

///|
/// Derive a filesystem-safe identity from the scope and sorted pinned revisions.
/// A group must use the original binding timestamp after restart.
pub fn Subscription::Subscription(
  project : @app.ProjectId,
  run : @app.LiveRunId,
  source : Source,
  recipients : ReadOnlyArray[Recipient],
  bound_at : @app.UnixMillis,
  generation~ : Int64 = 1L,
  active~ : (Recipient) -> Bool = _ => true,
  select~ : (Recipient, Event) -> Bool = (_, _) => true,
) -> Subscription raise SourceError {
  guard !recipients.is_empty() else { raise MissingIdentity }
  if source is Stream(seq) && seq < 1 {
    raise BrokenStream(seq)
  }
  let sorted = recipients[:].to_owned()
  sorted.sort_by((a, b) => a.rule.compare(b.rule))
  for i in 1..<sorted.length() {
    if sorted[i].rule == sorted[i - 1].rule {
      raise MissingIdentity
    }
  }
  let identity = @json.ToJson::to_json(
    (
      project,
      run,
      bound_at,
      sorted.map(r => (r.rule, r.revision)),
      source_key(source),
    ),
  ).stringify()
  // Two adoptions can share a timestamp. A returning revision starts a
  // separate checkpoint even if the previous group remains subscribed.
  let scoped = if generation == 1L {
    identity
  } else {
    ToJson::to_json((generation, identity)).stringify()
  }
  let key = @runs.sha256_hex(@utf8.encode(scoped))
  let current = sorted.filter(active)
  guard !current.is_empty() else { raise MissingIdentity }
  {
    generation,
    project,
    run,
    source,
    recipients: ReadOnlyArray::from_array(current),
    pinned: ReadOnlyArray::from_array(sorted),
    bound_at,
    select,
    key,
  }
}

///|
/// Each successful pass supplies only the evidence for its source.
pub(all) enum Sample {
  Records(ReadOnlyArray[@runs.StoredLiveRunEvent])
  Metrics(Branch)
  Results(@app.RevisionId, Checks, @app.RevisionId)
  Complete(Snapshot)
  Condition(Evidence)
  Tick
  Unavailable
}

///|
#derive(Eq, Debug)
priv enum Cursor {
  Sequence(Int64)
  Metrics(Branch?)
  Results(Checks?)
  Files(FileState?)
  Elapsed(Timer?)
  Calendar(@app.UnixMillis)
}

///|
#derive(Eq, Debug)
priv struct DeliveryRecord {
  observation : Observation
  pinned : Array[Recipient]
  recipients : ReadOnlyArray[Recipient]
}

///|
/// Keep the original selection on disk so every restart can verify the
/// complete row, even across successive adoptions. Deliver only to survivors.
fn Subscription::delivery(
  self : Subscription,
  observation : Observation,
) -> DeliveryRecord {
  let pinned = self.pinned
    .iter()
    .filter(r => (self.select)(r, observation.event))
    .collect()
  let recipients = ReadOnlyArray::from_iter(
    pinned.iter().filter(r => self.recipients.contains(r)),
  )
  { observation, pinned, recipients, }
}

///|
/// The cursor and the unacknowledged handoffs form one atomic record.
#derive(Eq, Debug)
pub struct Checkpoint {
  priv version : Int32
  priv key : String
  priv cursor : Cursor
  priv transition : Int64
  priv queue : Array[DeliveryRecord]
  last_success : @app.UnixMillis?
  retry_at_ms : Int64
  failures : Int32
}

///|
/// Use only for the first binding. A lost existing checkpoint needs reconciliation.
pub fn Checkpoint::Checkpoint(sub : Subscription) -> Checkpoint {
  let cursor = match sub.source {
    Stream(seq) => Sequence(seq)
    Delivery(_) => Metrics(None)
    PullRequest(_) => Results(None)
    Files(_) => Files(None)
    After(_) => Elapsed(None)
    Calendar(_) => Calendar(sub.bound_at)
  }
  {
    version: 1,
    key: sub.key,
    cursor,
    transition: 0,
    queue: [],
    last_success: None,
    retry_at_ms: 0,
    failures: 0,
  }
}

///|
/// Inclusive lower bound for the committed stream read.
pub fn Checkpoint::next_sequence(self : Checkpoint) -> Int64? {
  if self.cursor is Sequence(n) {
    Some(n)
  } else {
    None
  }
}

///|
/// The first unacknowledged occurrence, with every still-active recipient.
pub fn Checkpoint::pending(self : Checkpoint) -> Handoff? {
  guard self.queue.get(0) is Some(record) else { return None }
  Some({ observation: record.observation, recipients: record.recipients, })
}

///|
/// Only acknowledge the head that was accepted.
pub fn Checkpoint::ack(
  self : Checkpoint,
  handoff : Handoff,
) -> Checkpoint raise SourceError {
  guard self.pending() == Some(handoff) else { raise InvalidCheckpoint }
  { ..self, queue: self.queue[1:].to_owned(), }
}

///|
/// Do not submit an elapsed deadline from a previous interval. On restart
/// a fresh poll proves the present condition only, not the missing history.
pub fn Checkpoint::deadline_current(
  self : Checkpoint,
  proof : Evidence,
  gap~ : Bool,
) -> Bool {
  guard self.cursor is Elapsed(Some(timer)) else { return false }
  match proof {
    Clear | Unknown => false
    Holding => !gap
    ContinuousSince(start) => start == timer.since
  }
}

///|
fn Checkpoint::interrupted(self : Checkpoint, ms : Int64) -> Checkpoint {
  let failures = if self.failures < 6 { self.failures + 1 } else { 6 }
  let cursor : Cursor = match self.cursor {
    Elapsed(_) => Elapsed(None)
    _ => self.cursor
  }
  { ..self, cursor, failures, retry_at_ms: ms + (10000L << (failures - 1)), }
}

///|
/// Advance only a drained checkpoint. An unavailable or stale sample retains
/// the previous baseline. A gap is a restart or a missed sampling interval.
pub fn Checkpoint::advance(
  self : Checkpoint,
  sub : Subscription,
  sample : Sample,
  now : @app.UnixMillis,
  gap~ : Bool = false,
) -> Checkpoint raise SourceError {
  guard self.key == sub.key && self.queue.is_empty() else {
    raise InvalidCheckpoint
  }
  let ms = now.to_int64()
  if sample is Unavailable {
    return self.interrupted(ms)
  }
  let queue : Array[DeliveryRecord] = []
  let mut counter = self.transition
  fn emit(
    event : Event,
    at : Int64,
    occurrence : String,
    fingerprint : String?,
  ) -> Unit {
    let delivery = sub.delivery({
      project: sub.project,
      run: sub.run,
      occurrence,
      at_ms: at,
      event,
      fingerprint,
    })
    if !delivery.recipients.is_empty() {
      queue.push(delivery)
    }
  }
  fn transition(event : Event, fingerprint : String?) -> Unit {
    counter += 1
    emit(event, ms, "\{sub.key}/\{counter}", fingerprint)
  }
  let cursor : Cursor = match (sub.source, self.cursor, sample) {
    (Stream(_), Sequence(start), Records(records)) => {
      let mut next = start
      for record in records {
        guard record.sequence == next else { raise BrokenStream(next) }
        if record.event is RunStarted(project~, run_id~, ..) &&
          (project != sub.project || run_id != sub.run) {
          raise BrokenStream(next)
        }
        if committed(record) is Some(event) {
          emit(event, record.recorded_at.to_int64(), "stream/\{next}", None)
        }
        next += 1
      }
      Sequence(next)
    }
    (Delivery(_), Metrics(old), Metrics(current)) => {
      for event in current.changes(old) {
        transition(event, None)
      }
      let retained = if current.health is None && old is Some(previous) {
        { ..current, health: previous.health, }
      } else {
        current
      }
      Metrics(Some(retained))
    }
    (PullRequest(_), Results(old), Results(head, result, current)) => {
      if head != current {
        return self.interrupted(ms)
      }
      if old is Some(previous) && previous != result {
        transition(ChecksChanged(previous, result, head), None)
      }
      Results(Some(result))
    }
    (Files(filter), Files(old), Complete(snapshot)) =>
      if old is Some(files) {
        guard files.baseline.location == snapshot.location else {
          raise InvalidCheckpoint
        }
        let (state, changes) = files.observe(filter, snapshot, now)
        let fingerprints = Map::from_array(snapshot.entries[:])
        for change in changes {
          let digest = match change {
            Created(path) | Modified(path) | Renamed(_, path) =>
              fingerprints[path]
            Deleted(_) => "deleted"
          }
          transition(FileChanged(filter.root, change), Some(digest))
        }
        Files(Some(state))
      } else {
        Files(Some(FileState(snapshot)))
      }
    (After(delay), Elapsed(old), Condition(proof)) => {
      if proof is Unknown {
        return self.interrupted(ms)
      }
      let (next, due) = delay.sample(old, sub.bound_evidence(proof), now, gap~)
      if due && next is Some(timer) {
        let since = timer.since.to_int64()
        emit(
          Elapsed(since),
          since + delay.ms,
          "\{sub.key}/elapsed/\{since}",
          None,
        )
      }
      Elapsed(next)
    }
    (Calendar(schedule), Calendar(after), Tick) => {
      if schedule.latest(after, now) is Some(due) {
        let zone = schedule.zone.name
        emit(
          Scheduled(zone, due.wall, due.skipped),
          due.at_ms,
          "\{sub.key}/\{zone}/\{due.wall}",
          None,
        )
      }
      Calendar(if now > after { now } else { after })
    }
    _ => raise InvalidCheckpoint
  }
  let interval = match sub.source {
    Delivery(_) | PullRequest(_) => 60000L
    Stream(_) => 0L
    _ => 2000L
  }
  {
    ..self,
    cursor,
    transition: counter,
    queue,
    last_success: Some(now),
    retry_at_ms: ms + interval,
    failures: 0,
  }
}

///|
/// Update evidence without removing an elapsed occurrence that has yet to
/// receive a durable receipt.
pub fn Checkpoint::confirm_deadline(
  self : Checkpoint,
  proof : Evidence,
  now : @app.UnixMillis,
  gap~ : Bool,
) -> Checkpoint raise SourceError {
  guard self.pending() is Some(handoff) &&
    handoff.observation.event is Elapsed(_) &&
    self.deadline_current(proof, gap~) else {
    raise InvalidCheckpoint
  }
  { ..self, last_success: Some(now), }
}

///|
/// Time before a rule became eligible cannot count towards its delay.
pub fn Subscription::bound_evidence(
  self : Subscription,
  proof : Evidence,
) -> Evidence {
  match proof {
    ContinuousSince(start) if start < self.bound_at =>
      ContinuousSince(self.bound_at)
    _ => proof
  }
}

///|
/// A queued file occurrence belongs to the same physical root as its baseline.
/// An absent location cannot establish that binding after recovery.
pub fn Checkpoint::matches_file_root(
  self : Checkpoint,
  location : String,
) -> Bool {
  self.cursor is Files(Some(state)) && state.baseline.location == Some(location)
}
