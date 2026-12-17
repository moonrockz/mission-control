///|
/// A refusal or a journal error that must prevent an unsafe read or write.
#derive(Eq, Debug)
pub(all) suberror ImprovementError {
  Denied
  CorruptEvidence
  UnsupportedEvidence(Int32)
}

///|
/// The host supplies a private directory outside all workspaces. Authority
/// and availability callbacks are local snapshots and perform no I/O.
pub struct ImprovementService {
  priv locks : JsonlLiveRunStore
  priv authority : (@app.ProjectId) -> TriggerAuthority?
  priv now : () -> @app.UnixMillis
  priv available : (@app.ProjectId, @evidence.Reference) -> Bool
}

///|
/// Open a project journal on demand using the host's current policy and clock.
pub fn ImprovementService::ImprovementService(
  dir~ : @core.FolderPath,
  workspace_roots~ : () -> ReadOnlyArray[@core.FolderPath],
  authority~ : (@app.ProjectId) -> TriggerAuthority?,
  now~ : () -> @app.UnixMillis,
  available~ : (@app.ProjectId, @evidence.Reference) -> Bool = (_, _) => false,
) -> ImprovementService {
  {
    locks: JsonlLiveRunStore(runs_dir=dir, workspace_roots~, now~),
    authority,
    now,
    available,
  }
}

///|
/// A committed batch includes every occurrence with its own source position.
/// An interrupted caller can resubmit the batch without a second cursor file.
async fn ImprovementService::locked(
  self : ImprovementService,
  project : @app.ProjectId,
  decide : (ReadOnlyArray[@improvements.Observation]) -> ReadOnlyArray[
    @improvements.Observation,
  ] raise,
) -> Unit {
  let store = self.locks.open_private_journal(project)
  defer @async.protect_from_cancel(() => store.close())
  let sid = @eventing.StreamId("improvement-evidence")
  let log = store.event_store()
  let prior = []
  let mut version = 0L
  for stored in log.read_stream(sid) {
    let schema = stored.schema_version().to_int()
    guard schema == 1 else { raise UnsupportedEvidence(schema) }
    version += 1L
    guard stored.stream_version().to_int64() == version &&
      stored.data() is Json(value) else {
      raise CorruptEvidence
    }
    let records : Array[@evidence.Record] = @json.from_json(value) catch {
      _ => raise CorruptEvidence
    }
    guard !records.is_empty() else { raise CorruptEvidence }
    for record in records {
      prior.push(@improvements.Observation::from_journal(record))
    }
  }
  let before = ReadOnlyArray::from_array(prior)
  let fresh = @improvements.additions(project, before, decide(before))
  if fresh.is_empty() {
    return
  }
  let expected : @eventing.ExpectedVersion = if version == 0L {
    NoStream
  } else {
    Exact(@eventing.StreamVersion(version))
  }
  let records = fresh.iter().map(o => o.record).collect()
  let proposed = @eventing.ProposedEvent(
    event_id=@eventing.EventId("evidence-\{version+1L}"),
    event_type=@eventing.EventType("ImprovementEvidence"),
    schema_version=@eventing.SchemaVersion::first(),
    payload=Json(ToJson::to_json(records)),
  )
  ignore(log.append(sid, expected, [proposed]))
}

///|
async fn ImprovementService::transact(
  self : ImprovementService,
  project : @app.ProjectId,
  decide : (ReadOnlyArray[@improvements.Observation]) -> ReadOnlyArray[
    @improvements.Observation,
  ] raise,
) -> Unit {
  let result : Ref[Error?] = Ref(None)
  LiveRunStore::with_project_lock(self.locks, project, () => {
    self.locked(project, decide) catch {
      err => result.val = Some(err)
    }
  })
  if result.val is Some(err) {
    raise err
  }
}

///|
/// Submit trusted provider reports. Run facts and people have separate paths.
pub async fn ImprovementService::collect(
  self : ImprovementService,
  project : @app.ProjectId,
  records : ReadOnlyArray[@evidence.Record],
) -> Unit {
  guard self.access(project).allows(Collect, Project) else { raise Denied }
  self.transact(project, _ => {
    let access = self.access(project)
    let observations = []
    for r in records {
      guard !(r.key.source is (Person(_) | Agent(_) | RunLog)) &&
        access.permits(Collect, r) else {
        raise Denied
      }
      observations.push(@improvements.Observation(r))
    }
    ReadOnlyArray::from_array(observations)
  })
}

///|
/// The author is always taken from verified evidence at the commit boundary.
pub async fn ImprovementService::feedback(
  self : ImprovementService,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  subject : @evidence.Subject,
  request : @evidence.Reference,
  feedback : @evidence.Feedback,
) -> Unit {
  let author = self.access(project, caller~).author()
  self.contribute(project, caller, Person(author), subject, request, feedback)
}

///|
async fn ImprovementService::contribute(
  self : ImprovementService,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
  source : @evidence.Source,
  subject : @evidence.Subject,
  request : @evidence.Reference,
  feedback : @evidence.Feedback,
) -> Unit {
  let initial = self.access(project, caller~)
  guard initial.allows(Contribute, Project) else { raise Denied }
  self.transact(project, prior => {
    if source is Agent(_) &&
      prior
      .iter()
      .any(o => {
        let key = o.record.key
        key.source == source &&
        key.occurrence == request &&
        key.subject != subject
      }) {
      raise @evidence.Conflict
    }
    let access = self.access(project, caller~)
    let r : @evidence.Record = {
      key: { project, source, subject, occurrence: request, },
      at: (self.now)(),
      evidence: request,
      fact: Reported(feedback),
      trial: None,
    }
    guard initial.actor.actor() == access.actor.actor() &&
      (
        (source is Person(a) && access.author() == a) ||
        (
          source is Agent(a) &&
          !(access.actor.actor().kind is Person) &&
          access.identity() == a
        )
      ) &&
      access.permits(Contribute, r) else {
      raise Denied
    }
    [@improvements.Observation(r)]
  })
}

///|
/// A reader-specific projection. Unavailable links still have visible records.
pub struct ImprovementView {
  observations : ReadOnlyArray[@improvements.Observation]
  unavailable : ReadOnlyArray[@evidence.Key]
  failed_checks : Int32
}

///|
/// Filter before any projection, including absence, counts and citations.
pub async fn ImprovementService::review(
  self : ImprovementService,
  project : @app.ProjectId,
  caller : &@host_auth.AccessProvider,
) -> ImprovementView {
  let initial = self.access(project, caller~)
  guard initial.allows(Read, Project) else { raise Denied }
  let records : Ref[ReadOnlyArray[@improvements.Observation]] = Ref([])
  self.transact(project, prior => {
    records.val = prior
    []
  })
  let access = self.access(project, caller~)
  guard access.actor.actor() == initial.actor.actor() &&
    access.allows(Read, Project) else {
    raise Denied
  }
  let visible = []
  let missing = []
  for o in records.val {
    let r = o.record
    guard access.permits(Read, r) else { continue }
    visible.push(o)
    let unavailable = match r.fact {
      Reported(f) =>
        f.supporting.iter().any(link => !(self.available)(project, link))
      _ => !(self.available)(project, r.evidence)
    }
    if unavailable {
      missing.push(r.key)
    }
  }
  let observations = ReadOnlyArray::from_array(visible)
  {
    observations,
    unavailable: ReadOnlyArray::from_array(missing),
    failed_checks: @improvements.failed_checks(observations),
  }
}
