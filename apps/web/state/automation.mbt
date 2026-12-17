///|
#derive(Eq, Debug)
pub(all) enum AutomationOperation {
  Inspect(@app.TriggerRead)
  Simulate(@app.TriggerSimulation)
  ReviewFile(@app.TriggerDraft)
  SaveFile(@app.TriggerSave)
  ReviewAdoption(@app.TriggerSelection)
  Control(@app.TriggerMutation)
}

///|
#derive(Eq, Debug)
pub(all) enum AutomationReply {
  Entries(@app.TriggerReport)
  Simulation(@app.TriggerEvaluation)
  Comparison(@app.TriggerDiff)
  Impact(@app.TriggerAdoption)
  Receipt(@app.TriggerReceipt)
  Failed(String)
}

///|
#derive(Eq, Debug)
pub(all) enum AutomationMsg {
  Refresh
  ReviewRequest(@app.TriggerEntry)
  Select(@app.TriggerEntry)
  New
  Edit
  Discard
  ResumeDraft
  Change(RuleField, String)
  AppendCondition
  RemoveCondition(Int32)
  Compare
  Save
  Simulate
  Example(ExampleField, String)
  SimulateSample
  Revision(String)
  PreviewAdoption
  Prepare(@app.TriggerEntry, @app.TriggerControl)
  Confirm
  Cancel
  Answer(@app.ActionItemId, String)
  Expiration(String)
  GrantId(String)
  Preauthorize
  Revoke
  Respond(@app.TriggerEntry)
  Retry
  Reply(Int32, AutomationReply)
}

///|
#derive(Eq, Debug)
pub struct AutomationState {
  /// Rules are read only once the user opens Automation.
  priv rules_requested : Bool
  serial : Int32
  pending : ReadOnlyArray[(Int32, AutomationOperation)]
  rows : ReadOnlyArray[@app.TriggerEntry]
  errors : ReadOnlyArray[(@app.ProjectId, String)]
  selected : @app.TriggerEntry?
  suspended : Bool
  receipt : (@app.ProjectId, @app.TriggerReceipt)?
  grants : ReadOnlyArray[(@app.TriggerSelection, @app.RevisionId)]
  saved : @app.TriggerDiff?
  draft : RuleForm?
  comparison : @app.TriggerDiff?
  sample : SimulationInput
  simulated_event : String?
  simulation : @app.TriggerEvaluation?
  impact : @app.TriggerAdoption?
  confirmation : (@app.TriggerEntry, @app.TriggerControl)?
  retry : AutomationOperation?
  answering : @app.ActionItemId?
  answer : String
  expiration : String
  revision : String
  grant_id : String
  notice : String?
}

///|
fn AutomationState::initial() -> AutomationState {
  {
    rules_requested: false,
    serial: 0,
    pending: [],
    rows: [],
    errors: [],
    selected: None,
    suspended: false,
    receipt: None,
    grants: [],
    saved: None,
    draft: None,
    sample: SimulationInput::initial(),
    simulated_event: None,
    comparison: None,
    simulation: None,
    impact: None,
    confirmation: None,
    retry: None,
    answering: None,
    answer: "",
    expiration: "",
    revision: "",
    grant_id: "",
    notice: None,
  }
}

///|
pub fn AutomationState::writing(self : AutomationState) -> Bool {
  self.pending.iter().any(p => p.1 is (SaveFile(_) | Control(_)))
}

///|
fn AutomationState::issue(
  self : AutomationState,
  op : AutomationOperation,
  effects : Array[Effect],
) -> AutomationState {
  let serial = self.serial + 1
  effects.push(Call(AutomationCall(serial, op)))
  {
    ..self,
    serial,
    pending: ReadOnlyArray::from_array([..self.pending, (serial, op)]),
  }
}

///|
/// Reads belong to the current view. A submitted mutation belongs to its
/// original project until a matching receipt or failure arrives.
fn AutomationState::reset_view(self : AutomationState) -> AutomationState {
  {
    ..AutomationState::initial(),
    serial: self.serial,
    draft: self.draft,
    receipt: self.receipt,
    grants: self.grants,
    pending: self.pending.filter(p => p.1 is (Control(_) | SaveFile(_))),
    retry: self.retry,
    notice: if self.retry is Some(_) {
      self.notice
    } else {
      None
    },
  }
}

///|
/// A refresh invalidates every outstanding read, including a preview that
/// started before a workspace switch. Keep the unsaved form with its owner.
fn Model::refresh_automation(
  self : Model,
  effects : Array[Effect],
) -> AutomationState {
  let mut state = {
    ..self.automation.reset_view(),
    rules_requested: true,
    suspended: self.automation.suspended,
  }
  for project in self.activity_projects() {
    for query in [@app.TriggerQuery::List, History(None), Approvals, Actions] {
      state = state.issue(
        Inspect({ project: project.id, run: None, query, }),
        effects,
      )
    }
  }
  if self.automation.selected is Some(previous) &&
    self.find(previous.project) is Some(_) {
    state = state.inspect_rule(previous, effects)
  }
  state
}

///|
/// Keep only the selection key while revalidating the pinned definition.
/// No previous declaration or decision survives the refresh.
fn AutomationState::inspect_rule(
  self : AutomationState,
  row : @app.TriggerEntry,
  effects : Array[Effect],
) -> AutomationState {
  let placeholder = match row.detail {
    Definition(d) =>
      { ..row, detail: Definition({ ..d, definition: None, overview: None, }), }
    _ => row
  }
  let next = { ..self, selected: Some(placeholder), }
  next.issue(
    Inspect({ project: row.project, run: Some(row.run), query: Show(row.rule), }),
    effects,
  )
}

///|
fn Model::sync_automation(
  self : Model,
  before : Model,
  msg : Msg,
) -> (Model, Array[Effect]) {
  if self.demo_project() is Some(_) {
    return ({ ..self, automation: self.automation.reset_view(), }, [])
  }
  if self.strip is (Home | Delivery) && self.connection is Connected {
    let effects = []
    let base = if before.strip != self.strip ||
      before.run_epoch != self.run_epoch ||
      before.connection != self.connection ||
      (self.strip is Delivery && before.open_id() != self.open_id()) {
      self.automation.reset_view()
    } else if before.projects != self.projects {
      // sync_runs only requests newly listed projects. Drop removed projects
      // and keep the current reads for all other visible runs.
      let state = self.automation
      let ids = self.project_ids()
      {
        ..state,
        rows: state.rows.filter(row => ids.contains(row.project)),
        pending: state.pending.filter(p => {
          match p.1 {
            Inspect(req) => ids.contains(req.project)
            _ => true
          }
        }),
        errors: state.errors.filter(e => ids.contains(e.0)),
        confirmation: match state.confirmation {
          Some((row, _)) if !ids.contains(row.project) => None
          other => other
        },
      }
    } else {
      self.automation
    }
    let state = match msg {
      // Opening a discovered run keeps its report without another RPC.
      RunShown(id, _) if self.strip is Delivery &&
        self.discovery == Some(id) &&
        self.open_id() == Some(id) =>
        self.refresh_run_automation(base, id, effects)
      TrackedListed(id, _) | RunsListed(id, _) | RunsFailed(id, _) if self.find(
          id,
        )
        is Some(_) &&
        (self.strip is Home || self.open_id() == Some(id)) =>
        self.refresh_run_automation(base, id, effects)
      _ => base
    }
    return ({ ..self, automation: state, }, effects)
  }
  if msg is Automation(ReviewRequest(row)) &&
    self.strip is Process &&
    before.automation.rows.contains(row) {
    let effects = []
    let base = self.refresh_automation(effects)
    effects.push(FocusElementId("automation-detail"))
    let selected = base.inspect_rule(row, effects)
    return (
      { ..self, automation: { ..selected, suspended: base.draft is Some(_), }, },
      effects,
    )
  }
  let needs_rules = self.strip is Process &&
    self.process_view is Automation &&
    self.connection is Connected
  if self.strip != before.strip ||
    self.connection != before.connection ||
    (needs_rules && !self.automation.rules_requested) {
    let effects = []
    let state = if needs_rules {
      self.refresh_automation(effects)
    } else {
      self.automation.reset_view()
    }
    return ({ ..self, automation: state, }, effects)
  }
  if self.strip is Process &&
    self.connection is Connected &&
    self.automation.rules_requested {
    let workspace_changed = self.active_workspace_ref() !=
      before.active_workspace_ref() ||
      self.open_id() != before.open_id()
    let projects_changed = self.projects != before.projects
    if workspace_changed || projects_changed {
      let effects = []
      let mut state = self.automation
      if workspace_changed {
        // Switching workspaces invalidates any file-edit preview for the
        // previous workspace while keeping the inspected rule and typed inputs.
        state = {
          ..state,
          comparison: None,
          pending: state.pending.filter(p => !(p.1 is ReviewFile(_))),
        }
      }
      if projects_changed {
        let ids = self.project_ids()
        let before_ids = before.project_ids()
        let removed_selected = state.selected is Some(row) &&
          !ids.contains(row.project)
        state = {
          ..state,
          rows: state.rows.filter(row => ids.contains(row.project)),
          errors: state.errors.filter(e => ids.contains(e.0)),
          pending: state.pending.filter(p => {
            match p.1 {
              Inspect(req) => ids.contains(req.project)
              Simulate(req) => ids.contains(req.selection.project)
              ReviewAdoption(req) => ids.contains(req.project)
              _ => true
            }
          }),
          confirmation: match state.confirmation {
            Some((row, _)) if !ids.contains(row.project) => None
            other => other
          },
        }
        if removed_selected {
          state = {
            ..state,
            selected: None,
            sample: SimulationInput::initial(),
            simulated_event: None,
            simulation: None,
            impact: None,
            answering: None,
            answer: "",
            expiration: "",
            revision: "",
            grant_id: "",
          }
        }
        for project in self.activity_projects() {
          let unchanged = before_ids.contains(project.id) &&
            before.find(project.id) is Some(prev) &&
            prev.folder == project.folder
          if !unchanged {
            state = {
              ..state,
              rows: state.rows.filter(row => row.project != project.id),
              errors: state.errors.filter(e => e.0 != project.id),
              pending: state.pending.filter(p => {
                match p.1 {
                  Inspect(req) => req.project != project.id
                  _ => true
                }
              }),
            }
            for
              query in [
                @app.TriggerQuery::List,
                History(None),
                Approvals,
                Actions,
              ] {
              state = state.issue(
                Inspect({ project: project.id, run: None, query, }),
                effects,
              )
            }
            if state.selected is Some(previous) &&
              previous.project == project.id {
              state = state.inspect_rule(previous, effects)
            }
          }
        }
      }
      return ({ ..self, automation: state, }, effects)
    }
  }
  (self, [])
}

///|
fn AutomationState::clear_review(self : AutomationState) -> AutomationState {
  {
    ..self,
    pending: self.pending
    .iter()
    .filter(p => {
      p.1 is Inspect({ query: List | History(_) | Approvals | Actions, .. })
    })
    .collect()
    |> ReadOnlyArray::from_array,
    sample: SimulationInput::initial(),
    simulated_event: None,
    comparison: None,
    simulation: None,
    impact: None,
    confirmation: None,
    retry: None,
    answering: None,
    answer: "",
    expiration: "",
    revision: "",
    grant_id: "",
    notice: None,
  }
}

///|
fn AutomationState::warn(
  self : AutomationState,
  message : String,
) -> AutomationState {
  { ..self, notice: Some(message), }
}

///|
fn automation_selection(row : @app.TriggerEntry) -> @app.TriggerSelection {
  {
    project: row.project,
    run: row.run,
    rule: row.rule,
    revision: row.revision,
  }
}

///|
fn Model::automation_reply(
  self : Model,
  seq : Int32,
  reply : AutomationReply,
  effects : Array[Effect],
) -> AutomationState {
  let state = self.automation
  guard state.pending.iter().find_first(p => p.0 == seq) is Some((_, op)) else {
    return state
  }
  let next = {
    ..state,
    pending: ReadOnlyArray::from_array(
      state.pending.iter().filter(p => p.0 != seq).collect(),
    ),
  }
  match (op, reply) {
    (Inspect({ project, query: Show(_), .. }), Entries(report)) => {
      guard next.selected is Some(row) &&
        row.project == project &&
        report.entries is [only] &&
        row.run == only.run &&
        row.project == only.project &&
        row.rule == only.rule &&
        only.detail is Definition(_) else {
        return {
          ..next,
          selected: None,
          notice: Some("This rule is no longer available."),
        }
      }
      { ..next, selected: Some(only), }
    }
    (Inspect(request), Entries(report)) => {
      let rows = report.entries
        .iter()
        .filter(row => {
          row.project == request.project &&
          (match (request.query, row.detail) {
            (List, Definition(_))
            | (History(_), Activity(_))
            | (Approvals, Approval(_))
            | (Actions, Action(_)) => true
            _ => false
          })
        })
        .collect()
      { ..next, rows: ReadOnlyArray::from_array([..next.rows, ..rows]), }
    }
    (ReviewFile(draft), Comparison(diff)) if draft == diff.draft => {
      effects.push(FocusElementId("automation-comparison"))
      { ..next, comparison: Some(diff), }
    }
    (ReviewAdoption(_), Impact(impact)) => { ..next, impact: Some(impact), }
    (Simulate(input), Simulation(result)) => {
      let event = match input.sample {
        Some(sample) => ToJson::to_json(sample.event).stringify()
        None => "Current observation"
      }
      { ..next, simulation: Some(result), simulated_event: Some(event), }
    }
    (SaveFile(_) | Control(_), Receipt(receipt)) => {
      let project = match op {
        SaveFile(save) => save.draft.workspace.project
        Control(input) => input.project
        _ => return next
      }
      let grants = match op {
        Control(input) => {
          let key : @app.TriggerSelection = {
            project,
            run: input.run,
            rule: input.rule,
            revision: input.revision,
          }
          match input.control {
            Grant(_) if !next.grants.contains((key, receipt.reference)) =>
              ReadOnlyArray::from_array(
                [..next.grants, (key, receipt.reference)],
              )
            Revoke(id) => next.grants.filter(g => g != (key, id))
            _ => next.grants
          }
        }
        _ => next.grants
      }
      let recorded = {
        ..next,
        grants,
        receipt: Some((project, receipt)),
        retry: None,
      }
      let updated = if self.connection != Connected {
        recorded
      } else if (
          self.strip is Home ||
          (self.strip is Delivery && self.open_id() == Some(project))
        ) &&
        self.find(project) is Some(_) {
        self.refresh_run_automation(recorded, project, effects)
      } else if self.strip is Process {
        let model = { ..self, automation: recorded, }
        model.refresh_automation(effects)
      } else {
        recorded
      }
      if op is SaveFile(req) &&
        updated.draft is Some(form) &&
        form.draft() == Ok(req.draft) {
        if self.strip is Process {
          effects.push(FocusElementId("automation-new"))
        }
        {
          ..updated,
          saved: if next.comparison is Some(diff) && req.review == diff.review {
            Some(diff)
          } else {
            None
          },
          draft: None,
          suspended: false,
          notice: Some(
            "Saved for future runs. Active runs keep their current revisions.",
          ),
        }
      } else {
        updated.warn("Change recorded.")
      }
    }
    (
      Inspect({ project, query: List | History(_) | Approvals | Actions, .. }),
      Failed(reason),
    ) =>
      {
        ..next,
        errors: ReadOnlyArray::from_array([..next.errors, (project, reason)]),
      }
    (Inspect({ query: Show(_), .. }), Failed(reason)) =>
      { ..next, selected: None, notice: Some(reason), }
    (_, Failed(reason)) => {
      let retry = if op is (SaveFile(_) | Control(_)) { Some(op) } else { None }
      { ..next, notice: Some(reason), comparison: None, impact: None, retry, }
    }
    _ =>
      next.warn(
        "The server returned a different review. Refresh before continuing.",
      )
  }
}

///|
fn Model::automation_mutation(self : Model) -> @app.RevisionId? {
  let key = "automation/\{self.agents.client_nonce}/\{self.automation.serial + 1}"
  let digest = @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(key)))
  let value = @app.RevisionId(digest) catch { _ => return None }
  Some(value)
}
