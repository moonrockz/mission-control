///|
/// Wire data is private. Only restore may turn an untrusted record into a
/// checkpoint, after checking the binding, cursor, event and all recipients.
#derive(ToJson, FromJson)
priv struct SavedCheckpoint {
  version : Int32
  key : String
  cursor : Json
  transition : Int64
  queue : Array[SavedDelivery]
  last_success : @app.UnixMillis?
  retry_at_ms : Int64
  failures : Int32
}

///|
#derive(ToJson, FromJson)
priv struct SavedDelivery {
  occurrence : String
  at_ms : Int64
  event : Json
  fingerprint : String?
  recipients : Array[(String, String)]
}

///|
fn[T : ToJson] wire(value : T) -> Json {
  @json.ToJson::to_json(value)
}

///|
fn[T : FromJson] unpack(json : Json) -> T raise SourceError {
  @json.from_json(json) catch {
    _ => raise InvalidCheckpoint
  }
}

///|
fn root_key(root : Root) -> Json {
  match root {
    Worktree => "Worktree"
    External(name) => { "External": wire(name) }
  }
}

///|
fn source_key(source : Source) -> Json {
  match source {
    Stream(n) => { "Stream": wire(n) }
    Delivery(line) => { "Delivery": wire(line) }
    PullRequest(line) => { "PullRequest": wire(line) }
    Files(f) =>
      {
        "Files": wire((root_key(f.root), f.includes, f.excludes, f.debounce_ms)),
      }
    After(delay) => { "After": wire(delay.ms) }
    Calendar(s) => { "Calendar": wire((s.zone.name, s.minute, s.weekdays)) }
  }
}

///|
fn result_key(result : Checks) -> String {
  match result {
    Passed => "Passed"
    Failed => "Failed"
    Cancelled => "Cancelled"
    Skipped => "Skipped"
    Pending => "Pending"
  }
}

///|
fn read_result(text : String) -> Checks raise SourceError {
  match text {
    "Passed" => Passed
    "Failed" => Failed
    "Cancelled" => Cancelled
    "Skipped" => Skipped
    "Pending" => Pending
    _ => raise InvalidCheckpoint
  }
}

///|
fn change_key(change : Change) -> Json {
  match change {
    Created(path) => { "Created": wire(path) }
    Modified(path) => { "Modified": wire(path) }
    Deleted(path) => { "Deleted": wire(path) }
    Renamed(old, next) => { "Renamed": wire((old, next)) }
  }
}

///|
fn event_key(event : Event) -> Json {
  match event {
    Started => "Started"
    Blocked => "Blocked"
    Completed => "Completed"
    Cancelled => "Cancelled"
    StageEntered(id) => { "StageEntered": wire(id) }
    StepRecorded(id) => { "StepRecorded": wire(id) }
    HealthChanged(old, next) => { "HealthChanged": wire((old, next)) }
    BudgetExceeded(Commits) => { "BudgetExceeded": "Commits" }
    BudgetExceeded(RequirementLines) => { "BudgetExceeded": "RequirementLines" }
    ChecksChanged(old, next, head) =>
      { "ChecksChanged": wire((result_key(old), result_key(next), head)) }
    FileChanged(root, change) =>
      { "FileChanged": wire((root_key(root), change_key(change))) }
    Elapsed(n) => { "Elapsed": wire(n) }
    Scheduled(zone, slot, count) => { "Scheduled": wire((zone, slot, count)) }
  }
}

///|
fn cursor_key(cursor : Cursor) -> Json {
  match cursor {
    Sequence(n) => { "Sequence": wire(n) }
    Metrics(value) =>
      { "Metrics": wire(value.map(b => (b.health, b.commits, b.lines))) }
    Results(value) => { "Results": wire(value.map(result_key)) }
    Files(value) =>
      {
        "Files": wire(
          value.map(f => (f.baseline.location, f.baseline.entries, f.waiting)),
        ),
      }
    Elapsed(value) => { "Elapsed": wire(value.map(t => (t.since, t.fired))) }
    Calendar(at) => { "Calendar": wire(at) }
  }
}

///|
fn read_cursor(sub : Subscription, raw : Json) -> Cursor raise SourceError {
  guard raw is Object(fields) && fields.length() == 1 else {
    raise InvalidCheckpoint
  }
  match (sub.source, raw) {
    (Stream(first), { "Sequence": n, .. }) => {
      let next : Int64 = unpack(n)
      guard next >= first else { raise InvalidCheckpoint }
      Sequence(next)
    }
    (Delivery(_), { "Metrics": data, .. }) => {
      let sample : (@app.RunHealth?, Bool, Bool)? = unpack(data)
      Metrics(sample.map(t => { health: t.0, commits: t.1, lines: t.2, }))
    }
    (PullRequest(_), { "Results": data, .. }) => {
      let result : String? = unpack(data)
      Results(result.map(read_result))
    }
    (Files(filter), { "Files": data, .. }) => {
      let files : (
        String?,
        Array[(String, String)],
        Array[(String, String?, Int64)],
      )? = unpack(data)
      guard files is Some((location, entries, waiting)) else {
        return Files(None)
      }
      let baseline = Snapshot(filter, Map::from_array(entries[:]), location?)
      guard baseline.entries == entries &&
        waiting.iter().all(item => filter.includes(item.0) && item.2 >= 0L) else {
        raise InvalidCheckpoint
      }
      Files(Some({ baseline, waiting, }))
    }
    (After(_), { "Elapsed": data, .. }) => {
      let timer : (@app.UnixMillis, Bool)? = unpack(data)
      Elapsed(timer.map(t => { since: t.0, fired: t.1, }))
    }
    (Calendar(_), { "Calendar": data, .. }) => {
      let time : @app.UnixMillis = unpack(data)
      guard time >= sub.bound_at else { raise InvalidCheckpoint }
      Calendar(time)
    }
    _ => raise InvalidCheckpoint
  }
}

///|
fn read_change(
  raw : Json,
  filter : Filter,
  fingerprint : String?,
) -> Change raise SourceError {
  guard fingerprint is Some(digest) && !digest.is_empty() else {
    raise InvalidCheckpoint
  }
  let change : Change = match raw {
    { "Created": String(path), .. } => Created(path)
    { "Modified": String(path), .. } => Modified(path)
    { "Deleted": String(path), .. } => Deleted(path)
    { "Renamed": [String(old), String(path)], .. } => Renamed(old, path)
    _ => raise InvalidCheckpoint
  }
  let matches = match change {
    Deleted(path) => digest == "deleted" && filter.includes(path)
    Created(path) | Modified(path) =>
      digest != "deleted" && filter.includes(path)
    Renamed(old, path) =>
      digest != "deleted" && filter.includes(old) && filter.includes(path)
  }
  guard matches else { raise InvalidCheckpoint }
  change
}

///|
fn read_event(source : Source, row : SavedDelivery) -> Event raise SourceError {
  if !(source is Files(_)) && row.fingerprint is Some(_) {
    raise InvalidCheckpoint
  }
  match (source, row.event) {
    (Stream(_), "Started") => Started
    (Stream(_), "Blocked") => Blocked
    (Stream(_), "Completed") => Completed
    (Stream(_), "Cancelled") => Cancelled
    (Stream(_), { "StageEntered": String(id), .. }) => StageEntered(id)
    (Stream(_), { "StepRecorded": String(id), .. }) => StepRecorded(id)
    (Delivery(_), { "HealthChanged": [a, b], .. }) =>
      HealthChanged(unpack(a), unpack(b))
    (Delivery(_), { "BudgetExceeded": "Commits", .. }) =>
      BudgetExceeded(Commits)
    (Delivery(_), { "BudgetExceeded": "RequirementLines", .. }) =>
      BudgetExceeded(RequirementLines)
    (PullRequest(_), { "ChecksChanged": [String(a), String(b), head], .. }) =>
      ChecksChanged(read_result(a), read_result(b), unpack(head))
    (Files(filter), { "FileChanged": [root, change], .. }) if root ==
      root_key(filter.root) =>
      FileChanged(filter.root, read_change(change, filter, row.fingerprint))
    (After(_), { "Elapsed": value, .. }) => Elapsed(unpack(value))
    (
      Calendar(schedule),
      { "Scheduled": [String(zone), String(slot), count], .. },
    ) if zone == schedule.zone.name => Scheduled(zone, slot, unpack(count))
    _ => raise InvalidCheckpoint
  }
}

///|
/// Serialize all pending recipients with the same cursor.
pub fn Checkpoint::encode(self : Checkpoint) -> String {
  let saved : SavedCheckpoint = {
    version: self.version,
    key: self.key,
    cursor: cursor_key(self.cursor),
    transition: self.transition,
    last_success: self.last_success,
    retry_at_ms: self.retry_at_ms,
    failures: self.failures,
    queue: self.queue.map(r => SavedDelivery::{
      occurrence: r.observation.occurrence,
      at_ms: r.observation.at_ms,
      event: event_key(r.observation.event),
      fingerprint: r.observation.fingerprint,
      recipients: r.recipients.map(t => (t.rule, t.revision)),
    }),
  }
  wire(saved).stringify()
}

///|
/// Reconstruct only valid events and the complete group selected for each.
pub fn Checkpoint::restore(
  sub : Subscription,
  raw : String,
) -> Checkpoint raise SourceError {
  let saved : SavedCheckpoint = unpack(
    @json.parse(raw) catch {
      _ => raise InvalidCheckpoint
    },
  )
  guard saved.version == 1 &&
    saved.key == sub.key &&
    saved.transition >= 0 &&
    saved.retry_at_ms >= 0 &&
    saved.failures >= 0 &&
    saved.failures <= 6 else {
    raise InvalidCheckpoint
  }
  let cursor = read_cursor(sub, saved.cursor)
  let queue = []
  for row in saved.queue {
    let event = read_event(sub.source, row)
    let expected = sub.recipients
      .iter()
      .filter(r => (sub.select)(r, event))
      .collect()
    guard !row.occurrence.is_empty() &&
      row.at_ms >= 0 &&
      !expected.is_empty() &&
      row.event == event_key(event) &&
      row.recipients == expected.map(t => (t.rule, t.revision)) else {
      raise InvalidCheckpoint
    }
    let observation : Observation = {
      project: sub.project,
      run: sub.run,
      occurrence: row.occurrence,
      at_ms: row.at_ms,
      event,
      fingerprint: row.fingerprint,
    }
    queue.push(DeliveryRecord::{ observation, recipients: expected, })
  }
  {
    version: saved.version,
    key: sub.key,
    cursor,
    transition: saved.transition,
    queue,
    last_success: saved.last_success,
    retry_at_ms: saved.retry_at_ms,
    failures: saved.failures,
  }
}
