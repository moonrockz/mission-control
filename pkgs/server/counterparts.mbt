// The facts of the counterparts in memory, and their reads from the platforms
// (`map-github-milestones`, design SRV-1 and SRV-2). Nothing here knows a
// platform.

///|
/// The greatest number of reads that run at one time in the server.
let counterpart_parallel_reads : Int32 = 4

///|
/// The greatest number of counterparts of one refresh.
let counterpart_refresh_limit : Int32 = 50

///|
/// How long one refresh waits. The command waits at most 60 seconds for a reply.
let counterpart_refresh_budget : Duration = Duration(45000)

///|
/// The age in milliseconds after which facts are old.
let counterpart_old_millis : Int64 = 60_000L

///|
/// One read that somebody asked for.
priv struct CounterpartRequest {
  /// Wakes each refresh that waits for the read.
  end : @cond_var.Cond
  mut ended : Bool
  mut callers : Int32
}

///|
/// What the server knows about one counterpart.
priv struct KnownCounterpart {
  /// The latest read that worked, with its time.
  mut snapshot : (@core.CounterpartSnapshot, @app.UnixMillis)?
  /// Why a later read failed, or why the last refresh did not read it.
  mut problem : String?
  /// The time of the end of the latest read, also when it failed.
  mut tried_at : @app.UnixMillis?
  /// The read that did not start. A new request joins it.
  mut waiting : CounterpartRequest?
  /// True while a task reads this counterpart or waits to read it.
  mut active : Bool
}

///|
/// One counterpart to read.
priv struct CounterpartToRead {
  /// The standard form of the address.
  key : String
  read : async () -> Result[@core.CounterpartSnapshot, @core.CounterpartFailure] noraise
}

///|
/// The facts of the counterparts of all the projects. The facts depend only on
/// the address and on the login of this user, so two projects share them.
priv struct CounterpartStore {
  known : Map[String, KnownCounterpart]
  slots : @semaphore.Semaphore
  budget : Duration
}

///|
fn CounterpartStore::CounterpartStore(
  budget~ : Duration = counterpart_refresh_budget,
) -> CounterpartStore {
  {
    known: Map([]),
    slots: @semaphore.Semaphore(counterpart_parallel_reads),
    budget,
  }
}

///|
fn CounterpartStore::entry(
  self : CounterpartStore,
  key : String,
) -> KnownCounterpart {
  match self.known.get(key) {
    Some(entry) => entry
    None => {
      let entry = KnownCounterpart::{
        snapshot: None,
        problem: None,
        tried_at: None,
        waiting: None,
        active: false,
      }
      self.known[key] = entry
      entry
    }
  }
}

///|
/// The state of a counterpart for a person.
fn CounterpartStore::reading(
  self : CounterpartStore,
  key : String,
) -> @app.CounterpartReading {
  match self.known.get(key) {
    Some({ snapshot: Some((snapshot, read_at)), problem, .. }) =>
      Read({
        title: snapshot.title,
        address: snapshot.address.to_string(),
        state: snapshot.state,
        totals: snapshot.totals,
        read_at,
        uncounted: match snapshot.items {
          All(_) => None
          TooMany =>
            Some(
              "It has more than \{@core.counterpart_item_limit} items of one kind, which is the limit, so none of them are counted.",
            )
        },
        problem,
      })
    Some({ problem: Some(reason), .. }) => NotRead(reason)
    _ => NotReadYet
  }
}

///|
/// The items of a counterpart that count.
fn CounterpartStore::items(
  self : CounterpartStore,
  key : String,
) -> ReadOnlyArray[@core.CounterpartItem] {
  match self.known.get(key) {
    Some({ snapshot: Some(({ items: All(items), .. }, _)), .. }) => items
    _ => []
  }
}

///|
/// Asks for a read. A request joins a read that did not start, and never one that
/// runs, because the person possibly made a change after it started.
fn CounterpartStore::ask(
  self : CounterpartStore,
  item : CounterpartToRead,
  spawn~ : (async () -> Unit) -> Unit,
  now~ : () -> @app.UnixMillis,
) -> CounterpartRequest {
  let entry = self.entry(item.key)
  if entry.waiting is Some(request) {
    request.callers += 1
    return request
  }
  let request = CounterpartRequest::{
    end: @cond_var.Cond(),
    ended: false,
    callers: 1,
  }
  entry.waiting = Some(request)
  if !entry.active {
    entry.active = true
    spawn(() => {
      defer {
        entry.active = false
      }
      while entry.waiting is Some(_) {
        self.slots.acquire()
        defer self.slots.release()
        guard entry.waiting is Some(request) else { break }
        entry.waiting = None
        defer {
          request.ended = true
          request.end.broadcast()
        }
        if request.callers == 0 {
          continue
        }
        let result = (item.read)()
        let at = now()
        entry.tried_at = Some(at)
        match result {
          Ok(snapshot) => {
            entry.snapshot = Some((snapshot, at))
            entry.problem = None
          }
          Err(failure) => entry.problem = Some(failure.reason)
        }
      }
    })
  }
  request
}

///|
/// True when the facts are older than a minute, or when no read worked.
fn KnownCounterpart::is_old(
  self : KnownCounterpart,
  now : @app.UnixMillis,
) -> Bool {
  guard self.snapshot is Some((_, read_at)) && self.problem is None else {
    return true
  }
  let age = now.to_int64() - read_at.to_int64()
  age < 0L || age >= counterpart_old_millis
}

///|
/// Reads the counterparts and waits for their reads, at most for the time of one
/// refresh. A read that started goes on after that time. Each counterpart that
/// has no new answer keeps its earlier facts with the reason.
async fn CounterpartStore::refresh(
  self : CounterpartStore,
  items : ArrayView[CounterpartToRead],
  which~ : @app.CounterpartRefresh,
  spawn~ : (async () -> Unit) -> Unit,
  now~ : () -> @app.UnixMillis,
) -> Unit noraise {
  let at = now()
  let wanted = items
    .iter()
    .filter(item => which is Every || self.entry(item.key).is_old(at))
    .collect()
  // The ones with no read come first, then the longest time without a read.
  fn last_try(item : CounterpartToRead) -> Int64 {
    match self.entry(item.key).tried_at {
      Some(at) => at.to_int64()
      None => -1L
    }
  }

  wanted.sort_by((a, b) => {
    let order = last_try(a).compare(last_try(b))
    if order == 0 {
      a.key.lexical_compare(b.key)
    } else {
      order
    }
  })
  let requests : Array[(String, CounterpartRequest)] = []
  for i, item in wanted {
    if i < counterpart_refresh_limit {
      requests.push((item.key, self.ask(item, spawn~, now~)))
    } else {
      let entry = self.entry(item.key)
      if !entry.active {
        entry.problem = Some(
          "One refresh reads at most \{counterpart_refresh_limit} counterparts. Refresh again to read this one.",
        )
      }
    }
  }
  (@async.with_timeout_opt(self.budget.millis(), () => {
    for pair in requests {
      let (_, request) = pair
      while !request.ended {
        request.end.wait()
      }
    }
  })
  |> ignore) catch {
    _ => ()
  }
  for pair in requests {
    let (key, request) = pair
    request.callers -= 1
    if !request.ended {
      self.entry(key).problem = Some(
        "The platform did not answer in time. Refresh to try again.",
      )
    }
  }
}

///|
/// The counterparts of one milestone for the plan.
priv struct MilestoneCounterparts {
  details : Map[String, @app.AttachedWork]
  shown : ReadOnlyArray[@app.PlanningCounterpart]
  /// The items that count as work for the milestone.
  work : ReadOnlyArray[@workflow_ledger.OutsideWork]
}

///|
fn MilestoneCounterparts::none() -> MilestoneCounterparts {
  { shown: [], work: [], details: Map([]), }
}

///|
/// The reason that the example project gives. It never reads outside Mission
/// Control.
let demo_counterpart_reason = "The example project reads no outside platform."

///|
/// The addresses of a milestone, each counterpart one time.
fn distinct_counterparts(
  sources : @core.CounterpartSources,
  addresses : ReadOnlyArray[@planning.MappedAddress],
) -> Array[(String, @planning.MappedAddress)] {
  let found : Map[String, @planning.MappedAddress] = Map([])
  for address in addresses {
    let key = sources.key(address)
    if !found.contains(key) {
      found[key] = address
    }
  }
  found.iter().collect()
}

///|
/// One item as work of the ledger. An issue has a different work item in each
/// workspace of the project, and all of them are one item.
fn outside_work(
  project : @app.ProjectId,
  workspaces : ReadOnlyArray[@app.WorkspaceRef],
  source : &@core.CounterpartSource,
  item : @core.CounterpartItem,
) -> @workflow_ledger.OutsideWork? {
  match item {
    Described(inner, _) => outside_work(project, workspaces, source, inner)
    WorkItem(item) => {
      let names : Array[@workflow_ledger.LedgerEntityRef] = []
      for workspace in workspaces {
        guard source.work_item(workspace, item) is Some(work) else { continue }
        let id = @workflow_ledger.WorkItemKey(work.to_string()) catch {
          _ => continue
        }
        names.push(WorkItem(project~, work_item_id=id))
      }
      if names.is_empty() {
        // No workspace can track an item of this platform.
        let hash = @runs.sha256_hex(
          @utf8.encode("\{source.label()}\n\{item.to_string()}"),
        )
        let id = @workflow_ledger.WorkItemKey("outside-\{hash}") catch {
          _ => return None
        }
        names.push(WorkItem(project~, work_item_id=id))
      }
      Some(
        @workflow_ledger.OutsideWork(
          names[0],
          others=ReadOnlyArray::from_array(names[1:].to_owned()),
        ),
      )
    }
    PullRequest(forge~, repository~, number~, merged~) =>
      Some(
        @workflow_ledger.OutsideWork(
          PullRequest(
            project~,
            forge=@workflow_ledger.ForgeHost(forge.to_string()),
            repository=@workflow_ledger.RepositorySlug(repository.to_string()),
            number=@workflow_ledger.PullRequestNumber(number.to_int()),
          ),
          merged~,
        ),
      ) catch {
        _ => None
      }
  }
}

///|
/// The counterparts of a milestone with the latest known facts. The function
/// reads no platform.
fn App::milestone_counterparts(
  self : App,
  project : @app.ProjectId,
  workspaces : ReadOnlyArray[@app.WorkspaceRef],
  milestone : @core.MilestoneRecord,
) -> MilestoneCounterparts {
  if milestone.maps_to.is_empty() {
    return MilestoneCounterparts::none()
  }
  let sources = self.work_sources.counterparts
  let demo = self.is_demo(project)
  let shown : Array[@app.PlanningCounterpart] = []
  let details : Map[String, @app.AttachedWork] = Map([])
  let latest : Map[String, Int64] = Map([])
  let work : Array[@workflow_ledger.OutsideWork] = []
  for pair in distinct_counterparts(sources, milestone.maps_to) {
    let (key, address) = pair
    match sources.of(address) {
      None =>
        shown.push({
          address: address.to_string(),
          platform: None,
          reading: NoReader,
        })
      Some((source, _)) => {
        shown.push({
          address: key,
          platform: Some(source.label()),
          reading: if demo {
            NotRead(demo_counterpart_reason)
          } else {
            self.counterparts.reading(key)
          },
        })
        if !demo && self.counterparts.entry(key).snapshot is Some((_, at)) {
          for item in self.counterparts.items(key) {
            if outside_work(project, workspaces, source, item) is Some(found) {
              work.push(found)
              if item is Described(_, detail) {
                let name = found.first.work_key()
                if latest.get(name).unwrap_or(-1L) < at.to_int64() {
                  latest[name] = at.to_int64()
                  details[name] = detail
                }
              }
            }
          }
        }
      }
    }
  }
  {
    details,
    shown: ReadOnlyArray::from_array(shown),
    work: ReadOnlyArray::from_array(work),
  }
}

///|
/// The workspaces of a project in which a person can track an item.
async fn App::workspaces_of(
  self : App,
  workspace : @app.WorkspaceRef,
) -> ReadOnlyArray[@app.WorkspaceRef] noraise {
  let found = [workspace]
  for other in self.all_registered_workspaces() {
    if other.ws_ref.project == workspace.project &&
      !found.contains(other.ws_ref) {
      found.push(other.ws_ref)
    }
  }
  ReadOnlyArray::from_array(found)
}

///|
/// RPC `refresh_counterparts`: reads the counterparts of the active milestones of
/// a workspace. With no counterpart, it starts no tool.
async fn App::refresh_counterparts(
  self : App,
  request : @app.RefreshCounterpartsRequest,
) -> @app.CounterpartsRefreshed noraise {
  let project = request.workspace.project
  if self.ensure_project_registered(project) is Err(reason) {
    return Unavailable(reason)
  }
  if self.is_demo(project) {
    return Done
  }
  let documents = self
    .analysis_executor()
    .list_planning_documents(request.workspace) catch {
      Refusal(reason) => return Unavailable(reason)
    }
  let root = self.resolve_workspace_root(request.workspace) catch {
    Refusal(reason) => return Unavailable(reason)
  }
  let addresses : Array[@planning.MappedAddress] = []
  for milestone in documents.milestones {
    if !milestone.archived {
      addresses.append(milestone.maps_to.iter().collect())
    }
  }
  self.read_counterparts(
    root,
    ReadOnlyArray::from_array(addresses),
    which=request.which,
  )
  Done
}

///|
/// Reads the counterparts of the addresses, each one time. An address of no known
/// platform has no read.
async fn App::read_counterparts(
  self : App,
  root : @core.FolderPath,
  addresses : ReadOnlyArray[@planning.MappedAddress],
  which~ : @app.CounterpartRefresh,
) -> Unit noraise {
  let sources = self.work_sources.counterparts
  let found : Map[String, CounterpartToRead] = Map([])
  for address in addresses {
    guard sources.of(address) is Some((source, standard)) else { continue }
    let key = standard.to_string()
    found[key] = {
      key,
      read: () => answer(source.read(root, standard), self.machine),
    }
  }
  if found.is_empty() {
    return
  }
  self.counterparts.refresh(
    found.values().collect()[:],
    which~,
    spawn=self.states.spawn,
    now=self.now,
  )
}
