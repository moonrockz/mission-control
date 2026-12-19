// The planning data of a workspace (`add-planning-concepts`, design SRV-1 and
// LED-2): the documents of the analysis worker with the work and the results
// of one scope of the workflow ledger.

///|
/// What the selected scope of the ledger says about the plan. `Err` has the
/// reason why the server cannot read it.
type PlanningFactsResult = Result[
  @workflow_ledger.PlanningFacts,
  (@app.LedgerFault, String),
]

///|
/// RPC `list_planning`: the roadmaps, the milestones and the workstreams with
/// their work and their results. When the ledger cannot be read, the reply has
/// the documents and the reason.
async fn App::list_planning(
  self : App,
  request : @app.ListPlanningRequest,
) -> @app.WorkspacePlanning noraise {
  let project = request.workspace.project
  if self.ensure_project_registered(project) is Err(reason) {
    return Unavailable(reason)
  }
  let documents = self
    .analysis_executor()
    .list_planning_documents(request.workspace) catch {
      Refusal(reason) => return Unavailable(reason)
    }
  let facts : PlanningFactsResult = if self.is_demo(project) {
    // The example has no private or shared ledger. Never look up peers.
    @workflow_ledger.ReportSourceBundle::PrivateSources(
      project~,
      discoveries=[],
      links=[],
      published_commit_id=None,
      published_history=None,
      pending_conflicts=[],
      repair_state=@workflow_ledger.PrivateRepairState::none(),
    )
    .planning_facts()
    .map_err(reason => (NotAvailable, reason))
  } else {
    if request.scope is Private {
      self.maybe_schedule_first_open_ledger_check(project)
    }
    match
      self.load_report_sources(project, Some(request.workspace), request.scope) {
      Ok(sources) =>
        sources.planning_facts().map_err(reason => (NotAvailable, reason))
      Err(Refused(_, reason)) => Err((NotAvailable, reason))
      Err(Unread(err)) => Err(err.for_person())
    }
  }
  let workspaces = if documents.milestones
    .iter()
    .any(item => !item.maps_to.is_empty()) {
    self.workspaces_of(request.workspace)
  } else {
    []
  }
  let tracked : Map[String, @app.WorkView] = Map([])
  if request.attached &&
    request.scope is Private &&
    !self.is_demo(project) &&
    facts is Ok(_) &&
    !documents.milestones.is_empty() {
    if self.query_work(
        { target: request.workspace, query: List, },
        actions=true,
      )
      is Items(items) {
      for item in items {
        if item.id is Some(id) {
          tracked[id.to_string()] = item
        }
      }
    }
  }
  Available(
    planning_report(
      tracked~,
      request,
      documents,
      facts,
      today=iso_date_from_unix_millis((self.now)()),
      counterparts=milestone => {
        self.milestone_counterparts(project, workspaces, milestone)
      },
    ),
  )
}

///|
/// The planning data from the documents and the facts. `today` is the current
/// date as `YYYY-MM-DD`. `counterparts` gives the latest known facts of the
/// counterparts of a milestone.
fn planning_report(
  request : @app.ListPlanningRequest,
  documents : @core.PlanningDocuments,
  facts : PlanningFactsResult,
  today~ : String,
  tracked~ : Map[String, @app.WorkView] = Map([]),
  counterparts~ : (@core.MilestoneRecord) -> MilestoneCounterparts = _ => {
    MilestoneCounterparts::none()
  },
) -> @app.PlanningReport {
  let project = request.workspace.project
  let roadmaps_of : Map[String, Array[String]] = Map([])
  let order : Array[String] = []
  for roadmap in documents.roadmaps {
    for entry in roadmap.entries {
      guard entry.milestone.target is Some(target) else { continue }
      match roadmaps_of.get(target.name) {
        Some(names) =>
          if !names.contains(roadmap.document.name) {
            names.push(roadmap.document.name)
          }
        None => {
          roadmaps_of[target.name] = [roadmap.document.name]
          order.push(target.name)
        }
      }
    }
  }
  let active = documents.milestones
    .iter()
    .filter(milestone => !milestone.archived)
    .collect()
  let ordered : Array[@core.MilestoneRecord] = []
  for name in order {
    if active.iter().find_first(item => item.document.name == name)
      is Some(milestone) {
      ordered.push(milestone)
    }
  }
  for milestone in active {
    if !roadmaps_of.contains(milestone.document.name) {
      ordered.push(milestone)
    }
  }
  let milestones = ordered.map(milestone => {
    planning_milestone(
      project,
      milestone,
      documents,
      facts,
      roadmaps=roadmaps_of.get(milestone.document.name).unwrap_or([]),
      today~,
      tracked=if request.attached { Some(tracked) } else { None },
      counterparts=counterparts(milestone),
    )
  })
  {
    workspace: request.workspace,
    scope: request.scope,
    today,
    ledger: match facts {
      Ok(facts) =>
        Read(
          missing=facts.missing,
          shared_has_records=facts.shared_has_records,
          set_aside_records=facts.set_aside_records,
          set_aside_discoveries=facts.set_aside_discoveries,
        )
      Err((fault, reason)) => Unread(fault~, reason~)
    },
    roadmaps: documents.roadmaps,
    milestones: ReadOnlyArray::from_array(milestones),
    workstreams: planning_workstreams(documents, facts),
    subtypes: documents.subtypes,
    problems: documents.problems,
  }
}

///|
/// The reason why two documents with one identifier have no work.
fn shared_id_reason(id : String, others : ReadOnlyArray[String]) -> String {
  "The id \"\{id}\" is also the id of \{others.iter().join(", ")}, so the records of the ledger can be for a different document."
}

///|
fn planning_milestone(
  project : @app.ProjectId,
  milestone : @core.MilestoneRecord,
  documents : @core.PlanningDocuments,
  facts : PlanningFactsResult,
  roadmaps~ : Array[String],
  today~ : String,
  tracked~ : Map[String, @app.WorkView]?,
  counterparts~ : MilestoneCounterparts,
) -> @app.PlanningMilestone {
  let others = documents.same_milestones(milestone)
  let entity : @workflow_ledger.LedgerEntityRef? = milestone.id.bind(id => {
    Some(
      @workflow_ledger.LedgerEntityRef::Milestone(
        project~,
        milestone_id=@workflow_ledger.MilestoneId(id.to_string()),
      ),
    ) catch {
      _ => None
    }
  })
  let open : @app.MilestoneStatus = if milestone.is_target_passed(today) {
    Overdue
  } else {
    Open
  }
  let attached : Array[@app.AttachedWork] = []
  let (status, outcome, work) : (
    @app.MilestoneStatus,
    @app.PlanningOutcome?,
    @app.PlanningWork,
  ) = match (entity, facts) {
    // No record can name a milestone with no identifier, so it is not reached.
    (None, _) =>
      (
        open,
        None,
        Unknown(
          "The document has no valid id, so the ledger cannot link work to it.",
        ),
      )
    (Some(_), _) if !others.is_empty() =>
      (
        Unknown,
        None,
        Unknown(
          shared_id_reason(
            milestone.id.map(id => id.to_string()).unwrap_or(""),
            others,
          ),
        ),
      )
    (Some(_), Err((_, reason))) => (Unknown, None, Unknown(reason))
    (Some(entity), Ok(facts)) => {
      let outcome = facts.state.latest_outcome(entity)
      (
        if outcome is Some({ status: Achieved, .. }) {
          Reached
        } else {
          open
        },
        outcome.map(planning_outcome),
        Counted(
          work_counts(
            facts.state,
            documents,
            entity,
            outside=counterparts.work,
            on_work=work => {
              if tracked is Some(known) {
                collect_attachments(work, known, counterparts.details, attached)
              }
            },
          ),
        ),
      )
    }
  }
  {
    document: milestone.document,
    id: milestone.id.map(id => id.to_string()),
    target: milestone.target,
    conditions: milestone.conditions,
    workstream: milestone.workstream,
    products: milestone.products,
    roadmaps: ReadOnlyArray::from_array(roadmaps),
    status,
    outcome,
    work,
    attached: ReadOnlyArray::from_array(attached),
    counterparts: counterparts.shown,
  }
}

///|
fn planning_outcome(
  outcome : @workflow_ledger.RecordedOutcome,
) -> @app.PlanningOutcome {
  {
    status: match outcome.status {
      Unknown => Unknown
      Achieved => Achieved
      PartiallyAchieved => PartiallyAchieved
      NotAchieved => NotAchieved
    },
    producer: outcome.provenance.producer().as_str(),
    recorded_at: outcome.provenance.observed_at(),
    summary: outcome.summary,
  }
}

///|
/// The title of an effort for a person. The document of a workstream names it,
/// also when nobody registered the workstream in the ledger.
fn effort_title(
  state : @workflow_ledger.LedgerLinkState,
  documents : @core.PlanningDocuments,
  effort_id : @workflow_ledger.EffortId,
  kind : @workflow_ledger.EffortKind,
) -> String? {
  if kind.is_workstream() &&
    documents.workstreams
    .iter()
    .find_first(item => {
      !item.archived &&
      item.id is Some(id) &&
      id.to_string() == effort_id.as_str() &&
      documents.same_workstreams(item).is_empty()
    })
    is Some(workstream) {
    Some(workstream.document.title)
  } else {
    state.find_effort(effort_id).map(record => record.title().as_str())
  }
}

///|
/// The distinct work of one entity, with the efforts in the order in which the
/// ledger finds them.
fn work_counts(
  state : @workflow_ledger.LedgerLinkState,
  documents : @core.PlanningDocuments,
  entity : @workflow_ledger.LedgerEntityRef,
  outside~ : ReadOnlyArray[@workflow_ledger.OutsideWork] = [],
  on_work~ : (@workflow_ledger.ContributingWork) -> Unit = _ => (),
) -> @app.PlanningWorkCounts {
  let work = state.contributing_work_with([(entity, outside)])[0]
  on_work(work)
  let efforts : Array[@app.PlanningEffort] = []
  for effort in work.efforts {
    guard effort is Effort(effort_id~, kind~, ..) else { continue }
    let id = @app.WireEffortId(effort_id.as_str()) catch { _ => continue }
    efforts.push({
      id,
      kind: kind.to_wire(),
      title: effort_title(state, documents, effort_id, kind),
    })
  }
  {
    efforts: ReadOnlyArray::from_array(efforts),
    work_items: work.work_items.length(),
    pull_requests: work.pull_requests.length(),
    merged_pull_requests: work.merged_pull_requests.length(),
  }
}

///|
/// The workstreams of the documents, then the ones that only the ledger has. A
/// document and an effort with the same identifier are one workstream.
fn planning_workstreams(
  documents : @core.PlanningDocuments,
  facts : PlanningFactsResult,
) -> ReadOnlyArray[@app.PlanningWorkstream] {
  let efforts : Map[String, @workflow_ledger.LedgerEntityRef] = Map([])
  if facts is Ok(facts) {
    for entity in facts.state.workstreams() {
      if entity is Effort(effort_id~, ..) {
        efforts[effort_id.as_str()] = entity
      }
    }
  }
  let kind_of = (entity : @workflow_ledger.LedgerEntityRef) => {
    match entity {
      Effort(kind~, ..) => Some(kind.to_wire())
      _ => None
    }
  }
  let out : Array[@app.PlanningWorkstream] = []
  for workstream in documents.workstreams {
    guard !workstream.archived else { continue }
    let others = documents.same_workstreams(workstream)
    let effort = workstream.id.bind(id => efforts.get(id.to_string()))
    let (kind, work) : (@app.WireEffortKind?, @app.PlanningWork) = match
      (workstream.id, facts) {
      (None, _) =>
        (
          None,
          Unknown(
            "The document has no valid id, so the ledger cannot link work to it.",
          ),
        )
      (Some(id), _) if !others.is_empty() =>
        (None, Unknown(shared_id_reason(id.to_string(), others)))
      (Some(_), Err((_, reason))) => (None, Unknown(reason))
      (Some(_), Ok(facts)) =>
        match effort {
          Some(entity) =>
            (
              kind_of(entity),
              Counted(work_counts(facts.state, documents, entity)),
            )
          None =>
            (
              None,
              Counted({
                efforts: [],
                work_items: 0,
                pull_requests: 0,
                merged_pull_requests: 0,
              }),
            )
        }
    }
    out.push({
      title: workstream.document.title,
      id: workstream.id.map(id => id.to_string()),
      document: Some(workstream.document),
      kind,
      work,
    })
  }
  if facts is Ok(facts) {
    for id, entity in efforts {
      // An archived document hides its effort, as it hides itself.
      if documents.workstreams
        .iter()
        .any(item => item.id is Some(own) && own.to_string() == id) {
        continue
      }
      guard entity is Effort(effort_id~, ..) else { continue }
      out.push({
        title: facts.state
        .find_effort(effort_id)
        .map(record => record.title().as_str())
        .unwrap_or(id),
        id: Some(id),
        document: None,
        kind: kind_of(entity),
        work: Counted(work_counts(facts.state, documents, entity)),
      })
    }
  }
  ReadOnlyArray::from_array(out)
}
