///|
/// A mapping editor always belongs to one document in one workspace.
#derive(Eq, Debug)
pub struct MappingDraft {
  workspace : @app.WorkspaceRef
  document : String
  choices_request : Int32
  choices : @app.CounterpartChoices?
  current : ReadOnlyArray[String]
  selected : ReadOnlyArray[String]
  address : String
  phase : MappingPhase
}

///|
#derive(Eq, Debug)
pub(all) enum MappingPhase {
  Editing
  Checking(Int32, @app.MilestoneMappingRequest)
  Checked(@app.MilestoneMappingRequest, @app.MilestoneMapping, changed~ : Bool)
  Saving(Int32)
  LoadingFields(Int32)
  NewMilestone(String, @app.GitHubMilestoneFields, String?)
  Creating(Int32, @app.CreateGitHubMilestone, String?)
  Reviewed(@app.GitHubMilestoneReview)
  CreationFailed(String)
}

///|
/// The mapping panel and the independent read of the mapped work.
#derive(Eq, Debug)
pub(all) enum MappingMsg {
  Edit(@app.WorkspaceRef, String)
  StartCreation
  EditCreation(String, @app.GitHubMilestoneFields)
  ReviewCreation
  ConfirmCreation
  BackToMapping
  CreationReply(Int32, Result[@app.GitHubMilestoneReply, String])
  Toggle(String)
  Address(String)
  Cancel
  Preview
  Save
  Offered(Int32, Result[@app.CounterpartChoices, String])
  Previewed(Int32, Result[@app.MilestoneMapping, String])
  Saved(Int32, Result[@app.MilestoneMappingSaved, String])
  Refreshed(
    Int32,
    @app.WorkspaceRef,
    Result[@app.CounterpartsRefreshed, String],
  )
}

///|
fn MappingDraft::change(self : MappingDraft) -> @app.MilestoneMappingRequest {
  let address = self.address.trim().to_owned()
  let added = self.selected
    .iter()
    .filter(a => !self.current.contains(a))
    .collect()
  if address != "" &&
    !self.current.contains(address) &&
    !added.contains(address) {
    added.push(address)
  }
  {
    workspace: self.workspace,
    milestone: self.document,
    add: ReadOnlyArray::from_array(added),
    remove: ReadOnlyArray::from_array(
      self.current.iter().filter(a => !self.selected.contains(a)).collect(),
    ),
  }
}

///|
fn MappingDraft::interrupted(self : MappingDraft) -> MappingDraft {
  if self.phase is Creating(_, request, Some(_)) {
    return { ..self, phase: CreationFailed(creation_uncertain(request)), }
  }
  let reason = if self.phase is Saving(_) {
    lost_write_text
  } else {
    "The connection ended. Preview the change again."
  }
  {
    ..self,
    choices: Some(
      self.choices.unwrap_or(
        Unavailable("The connection ended. Reopen the panel for a new list."),
      ),
    ),
    phase: Checked(self.change(), Refused(reason), changed=false),
  }
}

///|
fn Model::step_mapping(
  self : Model,
  msg : MappingMsg,
) -> (Model, Array[Effect]) {
  let state = self.roadmap
  let call = state.next_request
  fn update(
    mapping : MappingDraft?,
    effects : Array[Effect],
  ) -> (Model, Array[Effect]) {
    (
      {
        ..self,
        roadmap: { ..state, mapping, mapped: None, next_request: call + 1, },
      },
      effects,
    )
  }
  if msg is Refreshed(id, ws, reply) {
    guard state.reads
      .iter()
      .find_first(r => {
        r.request == id && r.refreshing && r.workspace == ws.workspace
      })
      is Some(read) else {
      return (self, [])
    }
    let problem = match reply {
      Ok(Done) => None
      Ok(Unavailable(reason)) | Err(reason) => Some(reason)
    }
    let next = {
      ..self,
      roadmap: state.with_read({ ..read, refreshing: false, problem, }),
    }
    if problem is None &&
      read.scope == state.scope &&
      next.delivery_planning() &&
      next.delivery_reports().iter().any(r => r.workspace == ws) {
      return next.ensure_planning(
        ws.project,
        ws.workspace,
        force=true,
        refresh=None,
      )
    }
    return (next, [])
  }
  if msg is Edit(workspace, document) {
    guard !(state.mapping
      is Some({ phase: Saving(_) | Creating(_, _, Some(_)), .. })) &&
      self.connection is Connected &&
      self.active_workspace_ref() == Some(workspace) &&
      self.planning_report() is Some(report) &&
      report.workspace == workspace &&
      self.open_milestone(report) is Some(milestone) &&
      milestone.document.name == document else {
      return (self, [])
    }
    let current = milestone.counterparts.map(c => c.address)
    return update(
      Some({
        workspace,
        document,
        choices_request: call,
        choices: None,
        current,
        selected: current,
        address: "",
        phase: Editing,
      }),
      [
        Call(MappingChoices(call, { workspace, from: None, })),
        FocusElementId("mc-map-address"),
      ],
    )
  }
  guard state.mapping is Some(draft) else { return (self, []) }
  if msg is Saved(id, answer) && draft.phase is Saving(pending) && pending == id {
    match answer {
      Ok(Saved(file)) => {
        let ws = draft.workspace
        let next = {
          ..self,
          roadmap: {
            ..state,
            mapping: None,
            mapped: Some((ws, draft.document, file)),
            github_receipts: ReadOnlyArray::from_array(
              state.github_receipts
              .iter()
              .filter(entry => {
                let (source, doc, outcome) = entry
                source != ws ||
                doc != draft.document ||
                (outcome is Ok(url) && !draft.change().add.contains(url))
              })
              .collect(),
            ),
          },
        }
        let (next, effects) = next.ensure_planning(
          ws.project,
          ws.workspace,
          force=true,
        )
        return (next, [..effects, KeepFocus])
      }
      _ => {
        let reply : @app.MilestoneMapping = match answer {
          Ok(NotSaved(result)) => result
          _ =>
            Refused(
              "The save was not confirmed. Refresh the plan before trying again.",
            )
        }
        return update(
          Some({ ..draft, phase: Checked(draft.change(), reply, changed=true), }),
          [KeepFocus],
        )
      }
    }
  }
  if msg is CreationReply(id, reply) {
    let visible = self.delivery_planning() &&
      state.milestones_tab &&
      state.selected_workspace == Some(draft.workspace) &&
      state.milestone == Some(draft.document)
    let phase : MappingPhase = match (draft.phase, reply) {
      (LoadingFields(n), Ok(Draft(fields))) if id == n =>
        NewMilestone(draft.github_place(), fields, None)
      (LoadingFields(n), Ok(Refused(why)) | Err(why)) if id == n =>
        CreationFailed(why)
      (Creating(n, _, None), Ok(Review(review))) if id == n => Reviewed(review)
      (Creating(n, req, None), Ok(Refused(why)) | Err(why)) if id == n =>
        NewMilestone(
          req.repository.unwrap_or(""),
          {
            title: req.title.unwrap_or(""),
            description: req.description.unwrap_or(""),
            due: req.due.unwrap_or(""),
          },
          Some(why),
        )
      (Creating(n, _, Some(_)), Ok(Created(url))) if id == n => {
        let next = { ..draft, address: url, phase: Editing, }
        let (model, effects) = update(
          Some(next),
          if visible {
            [FocusElementId("mc-map-address")]
          } else {
            []
          },
        )
        return (
          {
            ..model,
            roadmap: {
              ..model.roadmap,
              github_receipts: state.record_creation(draft, Ok(url)),
            },
          },
          effects,
        )
      }
      (Creating(n, _, Some(_)), Ok(Refused(why) | Uncertain(why))) if id == n =>
        CreationFailed(why)
      (Creating(n, req, Some(_)), _) if id == n =>
        CreationFailed(creation_uncertain(req))
      _ => return (self, [])
    }
    let (model, effects) = update(
      Some({ ..draft, phase, }),
      if !visible {
        []
      } else if phase is NewMilestone(_, _, _) {
        [FocusElementId("mc-create-repo")]
      } else {
        [KeepFocus]
      },
    )
    if draft.phase is Creating(_, _, Some(_)) && phase is CreationFailed(why) {
      return (
        {
          ..model,
          roadmap: {
            ..model.roadmap,
            github_receipts: state.record_creation(draft, Err(why)),
          },
        },
        effects,
      )
    }
    return (model, effects)
  }
  guard !(draft.phase is (Saving(_) | Creating(_, _, Some(_)))) else {
    return (self, [])
  }
  if msg is Cancel {
    return update(None, [FocusElementId("mc-map-edit")])
  }
  let visible = self.delivery_planning() && state.milestones_tab
  guard (visible || msg is (Offered(_, _) | Previewed(_, _))) &&
    self.active_workspace_ref() == Some(draft.workspace) &&
    state.selected_workspace == Some(draft.workspace) &&
    state.milestone == Some(draft.document) else {
    return (self, [])
  }
  match msg {
    Offered(id, result) if draft.choices_request == id => {
      let choices = match result {
        Ok(v) => v
        Err(reason) => @app.CounterpartChoices::Unavailable(reason)
      }
      update(Some({ ..draft, choices: Some(choices), }), [])
    }
    StartCreation if self.connection is Connected &&
      draft.address.trim().is_empty() &&
      draft.phase is Editing => {
      let request : @app.CreateGitHubMilestone = {
        workspace: draft.workspace,
        milestone: draft.document,
        repository: None,
        title: None,
        description: None,
        due: None,
        confirm: None,
      }
      update(Some({ ..draft, phase: LoadingFields(call), }), [
        Call(CreateGitHubMilestone(call, request)),
      ])
    }
    EditCreation(repo, fields) if draft.phase
      is (NewMilestone(_, _, _) | Reviewed(_)) =>
      update(Some({ ..draft, phase: NewMilestone(repo, fields, None), }), [])
    ReviewCreation | ConfirmCreation if self.connection is Connected => {
      let (repository, fields, confirm) = match (msg, draft.phase) {
        (ReviewCreation, NewMilestone(repo, fields, _)) =>
          (repo.trim().to_owned(), fields, None)
        (ConfirmCreation, Reviewed(review)) =>
          (review.repository, review.fields, Some(review.confirmation))
        _ => return (self, [])
      }
      let request : @app.CreateGitHubMilestone = {
        workspace: draft.workspace,
        milestone: draft.document,
        repository: Some(repository),
        title: Some(fields.title),
        description: Some(fields.description),
        due: Some(fields.due),
        confirm,
      }
      update(Some({ ..draft, phase: Creating(call, request, confirm), }), [
        Call(CreateGitHubMilestone(call, request)),
      ])
    }
    BackToMapping =>
      update(Some({ ..draft, phase: Editing, }), [
        FocusElementId("mc-map-address"),
      ])
    Toggle(address) => {
      let selected = if draft.selected.contains(address) {
        draft.selected.iter().filter(a => a != address).collect()
      } else {
        [..draft.selected, address]
      }
      update(
        Some({
          ..draft,
          selected: ReadOnlyArray::from_array(selected),
          phase: Editing,
        }),
        [],
      )
    }
    Address(address) => update(Some({ ..draft, address, phase: Editing, }), [])
    Preview if self.connection is Connected => {
      let change = draft.change()
      update(Some({ ..draft, phase: Checking(call, change), }), [
        Call(PreviewMapping(call, change)),
      ])
    }
    Previewed(id, result) if draft.phase is Checking(pending, change) &&
      pending == id => {
      let reply = match result {
        Ok(v) => v
        Err(why) => @app.MilestoneMapping::Refused(why)
      }
      update(
        Some({ ..draft, phase: Checked(change, reply, changed=false), }),
        if visible {
          [KeepFocus]
        } else {
          []
        },
      )
    }
    Save if self.connection is Connected &&
      draft.phase is Checked(change, Ready(preview), ..) =>
      update(Some({ ..draft, phase: Saving(call), }), [
        Call(
          SaveMapping(call, {
            change,
            expected_fingerprint: preview.fingerprint,
          }),
        ),
      ])
    _ => (self, [])
  }
}
