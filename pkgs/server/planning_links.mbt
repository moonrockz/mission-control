// The work that a person can link to a milestone, one change of its links, and
// its result (`add-planning-concepts`, design UI-2).

///|
/// The source that the ledger has for a record from the planning view.
let planning_view_source : String = "mission-control:planning"

///|
/// The name of the person at this machine, as a comment has it: the address of
/// the Git configuration, or else `human:local`.
async fn App::ledger_person(
  self : App,
  root : @core.FolderPath,
) -> @app.WireProducerRef noraise {
  let actor = answer(@core.comments_actor(root), self.machine)
  @app.WireProducerRef(actor.to_text()) catch {
    _ =>
      @app.WireProducerRef("human:local") catch {
        _ => abort("human:local is a valid producer")
      }
  }
}

///|
/// The provenance of one change from the planning view. Each change has its own
/// source revision, so the ledger never takes it for a repeated one.
async fn App::planning_provenance(
  self : App,
  root : @core.FolderPath,
  rationale : @app.WireRationale,
) -> @workflow_ledger.ObservationProvenance {
  let now = (self.now)()
  domain_provenance(
    self.ledger_person(root),
    @app.WireSourceAuthorityId(planning_view_source),
    @app.WireSourceRevision(now.to_int64().to_string()),
    now,
    None,
    rationale,
  )
}

///|
/// RPC `read_milestone_work`: the efforts, the work items and the pull requests
/// that the project knows, with their links to milestones.
async fn App::read_milestone_work(
  self : App,
  request : @app.ReadMilestoneWorkRequest,
) -> @app.MilestoneWorkReply noraise {
  let project = request.workspace.project
  if self.ensure_project_registered(project) is Err(reason) {
    return Unavailable(reason)
  }
  let workspace = match self.resolve_sync_workspace(request.workspace) {
    Ok(workspace) => workspace
    Err(reason) => return Unavailable(reason)
  }
  let milestone_id = @workflow_ledger.MilestoneId(
    request.milestone_id.to_string(),
  ) catch {
    err => return Unavailable(err.message())
  }
  let state = self.workflow_ledger.load_links_state(project) catch {
    err => return Unavailable(err.for_person().1)
  }
  let documents = self
    .analysis_executor()
    .list_planning_documents(request.workspace) catch {
      Refusal(reason) => return Unavailable(reason)
    }
  let missing : Array[String] = []
  let tracked = match
    self.query_work({ target: request.workspace, query: List, }, actions=true) {
    Items(items) => items
    Refused(reason) => {
      missing.push("The tracked work: \{reason}")
      []
    }
  }
  let today : Array[@app.WorkItem] = []
  try {
    let report = self.list_workspace_work(request.workspace)
    for source in report.sources {
      if source.status is Unavailable(reason~) {
        missing.push("\{source.label}: \{reason}")
      }
    }
    for item in report.items {
      today.push(item)
    }
  } catch {
    err => missing.push("The work of Today: \{reason_of(err)}")
  }
  Ready({
    milestone_id: request.milestone_id,
    recorded_as: self.ledger_person(workspace.root).to_string(),
    candidates: link_candidates(
      project,
      milestone_id,
      state,
      documents,
      tracked~,
      today~,
    ),
    missing: ReadOnlyArray::from_array(missing),
  })
}

///|
/// One item of the list before it has its final form.
priv struct FoundWork {
  entity : @app.WireLedgerEntityRef
  mut title : String?
  mut source : String?
  mut url : String?
  links : ReadOnlyArray[(@workflow_ledger.LinkId, @workflow_ledger.MilestoneId)]
}

///|
/// The work of the three sources, each item one time: the efforts, then the work
/// items, then the pull requests.
fn link_candidates(
  project : @app.ProjectId,
  milestone_id : @workflow_ledger.MilestoneId,
  state : @workflow_ledger.LedgerLinkState,
  documents : @core.PlanningDocuments,
  tracked~ : ArrayView[@app.WorkView],
  today~ : ArrayView[@app.WorkItem],
) -> ReadOnlyArray[@app.LinkCandidate] {
  let found : Map[String, FoundWork] = Map([])
  for work in state.linkable_work() {
    let entity = @workflow_ledger.entity_to_wire(work.entity) catch {
      _ => continue
    }
    found[work.entity.work_key()] = {
      entity,
      title: match work.entity {
        Effort(effort_id~, kind~, ..) =>
          effort_title(state, documents, effort_id, kind)
        _ => None
      },
      source: None,
      url: pull_request_url(entity),
      links: work.links,
    }
  }
  fn add(
    entity : @app.WireLedgerEntityRef,
    title : String,
    source : String,
    url : String?,
  ) {
    let key = domain_entity_ref(entity).work_key() catch { _ => return }
    match found.get(key) {
      Some(work) => {
        if work.title is None {
          work.title = Some(title)
        }
        if work.source is None {
          work.source = Some(source)
        }
        if url is Some(_) {
          work.url = url
        }
      }
      None =>
        found[key] = {
          entity,
          title: Some(title),
          source: Some(source),
          url,
          links: [],
        }
    }
  }
  for item in tracked {
    guard item.id is Some(id) else { continue }
    let key = @app.WireWorkItemKey(id.to_string()) catch { _ => continue }
    let source = match item.source {
      Issue(_) => "GitHub issue"
      Discussion(_) => "GitHub Discussion"
      Actions(_) => "Failed attempt"
    }
    add(
      WorkItem(project~, work_item_id=key),
      item.source.title(),
      source,
      Some(item.source.url()),
    )
  }
  for item in today {
    let source = "\{item.source_kind.label()} \{item.kind.label()}"
    match item.kind {
      PullRequest =>
        if pull_request_of(project, item) is Some(entity) {
          add(entity, item.title, source, item.url)
        }
      // An open GitHub issue gets a stable identifier when a person tracks it.
      _ =>
        if item_key(item.external_id) is Some(work_item_id) {
          add(WorkItem(project~, work_item_id~), item.title, source, item.url)
        }
    }
  }
  let groups : Array[Array[@app.LinkCandidate]] = [[], [], []]
  for _, work in found {
    let links : Array[@app.WireLinkId] = []
    let others : Array[@app.WireMilestoneId] = []
    for link in work.links {
      if link.1 == milestone_id {
        links.push(@app.WireLinkId(link.0.as_str()) catch { _ => continue })
      } else {
        let other = @app.WireMilestoneId(link.1.as_str()) catch {
          _ => continue
        }
        if !others.contains(other) {
          others.push(other)
        }
      }
    }
    let group = match work.entity {
      Effort(..) => 0
      PullRequest(..) => 2
      _ => 1
    }
    groups[group].push({
      entity: work.entity,
      title: work.title,
      source: work.source,
      url: work.url,
      links: ReadOnlyArray::from_array(links),
      other_milestones: ReadOnlyArray::from_array(others),
    })
  }
  ReadOnlyArray::from_array([..groups[0], ..groups[1], ..groups[2]])
}

///|
/// The identifier of a work item, when the ledger accepts the text.
fn item_key(text : String) -> @app.WireWorkItemKey? {
  Some(@app.WireWorkItemKey(text)) catch {
    _ => None
  }
}

///|
/// The pull request of an item of `Today`. Its identifier is
/// `<owner>/<repository>#<number>`, and its address has the host.
fn pull_request_of(
  project : @app.ProjectId,
  item : @app.WorkItem,
) -> @app.WireLedgerEntityRef? {
  guard item.external_id.rev_find("#") is Some(hash) else { return None }
  let repository = item.external_id[:hash].to_owned()
  let host = match item.url {
    Some(url) =>
      match url.split("/").collect() {
        [_, "", host, ..] => host.to_owned()
        _ => "github.com"
      }
    None => "github.com"
  }
  Some(
    PullRequest(
      project~,
      forge=@app.WireForgeHost(host),
      repository=@app.WireRepositorySlug(repository),
      number=@app.WirePullRequestNumber(
        @string.parse_int(item.external_id[hash + 1:]),
      ),
    ),
  ) catch {
    _ => None
  }
}

///|
/// The address of a pull request on GitHub. Other forges have other addresses.
fn pull_request_url(entity : @app.WireLedgerEntityRef) -> String? {
  guard entity is PullRequest(forge~, repository~, number~, ..) &&
    forge.to_string() == "github.com" else {
    return None
  }
  Some("https://github.com/\{repository.to_string()}/pull/\{number.to_int()}")
}

///|
/// RPC `change_milestone_work`: adds and removes links of one milestone in one
/// step. When one part is not possible, the ledger has no new record.
async fn App::change_milestone_work(
  self : App,
  request : @app.ChangeMilestoneWorkRequest,
) -> @app.ChangeMilestoneWorkReply noraise {
  let project = request.workspace.project
  if self.ensure_project_registered(project) is Err(reason) {
    return Refused(reason)
  }
  let size = request.size()
  if size == 0 {
    return Refused("The change has no work to link and no link to remove.")
  }
  if size > @app.max_milestone_work_changes {
    return Refused(
      "One change can have at most \{@app.max_milestone_work_changes} links. This change has \{size}.",
    )
  }
  let root = match self.resolve_sync_workspace(request.workspace) {
    Ok(workspace) => workspace.root
    Err(reason) => return Refused(reason)
  }
  let names : Array[String] = []
  let change = try {
    let add = request.add.map(entity => {
      let entity = domain_entity_ref(entity)
      if entity is Effort(kind~, ..) &&
        kind.name_to_resolve() is Some(name) &&
        !names.contains(name) {
        names.push(name)
      }
      entity
    })
    {
      milestone: Milestone(
        project~,
        milestone_id=@workflow_ledger.MilestoneId(
          request.milestone_id.to_string(),
        ),
      ),
      add,
      remove: request.remove.map(id => @workflow_ledger.LinkId(id.to_string())),
      new_campaign: match request.new_campaign {
        Some(title) => Some(domain_title(title))
        None => None
      },
      provenance: self.planning_provenance(root, request.rationale),
    }
  } catch {
    err => return Refused(reason_of(err))
  }
  let kinds = self.read_effort_kinds(project, ReadOnlyArray::from_array(names))
  let milestones = self.read_milestone_documents(project)
  let recorded : Ref[MilestoneChangeCommands] = Ref({
    commands: [],
    added: [],
    removed: [],
  })
  match
    self.commit_ledger_links(project, kinds~, milestones~, state => {
      match change.commands(state, self.workflow_ledger) {
        Ok(commands) => {
          recorded.val = commands
          Ok(ReadOnlyArray::from_array(commands.commands))
        }
        Err(refusal) => Err(refusal)
      }
    }) {
    Err((StorageFailure, reason)) =>
      // The same text as the view has for records that it cannot read.
      Refused(
        match self.ledger_fault(project) {
          Some(text) => text
          None => reason
        },
      )
    Err((_, reason)) => Refused(reason)
    Ok(_) => {
      let added : Array[@app.WireLinkId] = []
      let removed : Array[@app.WireLedgerEntityRef] = []
      try {
        for id in recorded.val.added {
          added.push(@app.WireLinkId(id.as_str()))
        }
        for entity in recorded.val.removed {
          removed.push(@workflow_ledger.entity_to_wire(entity))
        }
      } catch {
        err => return Refused(reason_of(err))
      }
      Changed({
        added: ReadOnlyArray::from_array(added),
        removed: ReadOnlyArray::from_array(removed),
      })
    }
  }
}

///|
/// The text for a person when the private links of the project cannot be read.
async fn App::ledger_fault(
  self : App,
  project : @app.ProjectId,
) -> String? noraise {
  ignore(
    self.workflow_ledger.load_links_state(project) catch {
      err => return Some(err.for_person().1)
    },
  )
  None
}

///|
/// A change of the links of one milestone, with the types of the ledger.
priv struct MilestoneChange {
  milestone : @workflow_ledger.LedgerEntityRef
  add : ReadOnlyArray[@workflow_ledger.LedgerEntityRef]
  remove : ReadOnlyArray[@workflow_ledger.LinkId]
  new_campaign : @workflow_ledger.DiscoveryTitle?
  provenance : @workflow_ledger.ObservationProvenance
}

///|
/// The commands for one change, and what the reply says about them.
priv struct MilestoneChangeCommands {
  commands : Array[@workflow_ledger.LedgerLinkCommand]
  added : Array[@workflow_ledger.LinkId]
  removed : Array[@workflow_ledger.LedgerEntityRef]
}

///|
/// The commands for the links as they are now. Work that already contributes to
/// the milestone gets no second link.
fn MilestoneChange::commands(
  self : MilestoneChange,
  state : @workflow_ledger.LedgerLinkState,
  ledger : WorkflowLedgerService,
) -> Result[MilestoneChangeCommands, LedgerRefusal] {
  let out : MilestoneChangeCommands = { commands: [], added: [], removed: [], }
  let removed_keys : Map[String, Unit] = Map([])
  for link_id in self.remove {
    guard state.find_link(link_id) is Some(link) &&
      link.to_ref() == self.milestone else {
      return Err(
        (
          LinkNotFound,
          "The link '\{link_id.as_str()}' does not go to this milestone. Read the work of the milestone again.",
        ),
      )
    }
    // Another person removed the link after this one read the list.
    guard link.lifecycle() is Active else { continue }
    out.commands.push(
      RemoveLink(
        fact_id=ledger.next_fact_id("unlink"),
        link_id~,
        provenance=self.provenance,
      ),
    )
    let key = link.from_ref().work_key()
    if !removed_keys.contains(key) {
      removed_keys[key] = ()
      out.removed.push(link.from_ref())
    }
  }
  let linked : Map[String, Unit] = Map([])
  for work in state.linkable_work() {
    let key = work.entity.work_key()
    if work.links
      .iter()
      .any(link => {
        self.milestone is Milestone(milestone_id~, ..) &&
        link.1 == milestone_id &&
        !self.remove.contains(link.0)
      }) {
      linked[key] = ()
    }
  }
  let add = self.add.iter().collect()
  if self.new_campaign is Some(title) {
    let effort_id = state.free_effort_id(title) catch {
      err => return Err((InvalidInput, err.message()))
    }
    out.commands.push(
      RegisterEffort(
        fact_id=ledger.next_fact_id("effort"),
        project=state.project(),
        effort_id~,
        kind=Campaign,
        title~,
        provenance=self.provenance,
      ),
    )
    add.push(Effort(project=state.project(), effort_id~, kind=Campaign))
  }
  for from_ref in add {
    let key = from_ref.work_key()
    guard !linked.contains(key) else { continue }
    linked[key] = ()
    let fact_id = ledger.next_fact_id("link")
    let link_id = @workflow_ledger.LinkId("plan-\{fact_id.as_str()}") catch {
      err => return Err((InvalidInput, err.message()))
    }
    out.commands.push(
      AddLink(
        fact_id~,
        link_id~,
        from_ref~,
        to_ref=self.milestone,
        relation=ContributesTo,
        provenance=self.provenance,
      ),
    )
    out.added.push(link_id)
  }
  Ok(out)
}

///|
/// RPC `record_milestone_result`: records an outcome for one milestone. Only the
/// outcome `Achieved` reaches it.
async fn App::record_milestone_result(
  self : App,
  request : @app.RecordMilestoneResultRequest,
) -> @app.RecordMilestoneResultReply noraise {
  let project = request.workspace.project
  if self.ensure_project_registered(project) is Err(reason) {
    return Refused(reason)
  }
  let root = match self.resolve_sync_workspace(request.workspace) {
    Ok(workspace) => workspace.root
    Err(reason) => return Refused(reason)
  }
  let (milestone, command) : (
    @workflow_ledger.LedgerEntityRef,
    @workflow_ledger.LedgerLinkCommand,
  ) = try {
    let milestone : @workflow_ledger.LedgerEntityRef = Milestone(
      project~,
      milestone_id=@workflow_ledger.MilestoneId(
        request.milestone_id.to_string(),
      ),
    )
    (
      milestone,
      RecordObservation(
        fact_id=self.workflow_ledger.next_fact_id("obs"),
        observation=domain_observation_payload(
          OutcomeAssessed(
            subject=Milestone(project~, milestone_id=request.milestone_id),
            status=request.status,
            summary=request.summary,
          ),
        ),
        provenance=self.planning_provenance(root, request.summary),
      ),
    )
  } catch {
    err => return Refused(reason_of(err))
  }
  let milestones = self.read_milestone_documents(project)
  match
    self.commit_ledger_links(
      project,
      kinds=@workflow_ledger.EffortKinds(),
      milestones~,
      _ => Ok([command]),
    ) {
    Err((StorageFailure, reason)) =>
      Refused(self.ledger_fault(project).unwrap_or(reason))
    Err((_, reason)) => Refused(reason)
    Ok(state) =>
      match state.latest_outcome(milestone) {
        Some(outcome) => Recorded(planning_outcome(outcome))
        None => Refused("The ledger did not keep the result.")
      }
  }
}
