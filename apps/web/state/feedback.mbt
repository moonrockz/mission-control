///|
/// Unsubmitted text lives only in the dialog. Keep the receiving project
/// distinct from the editable context where the user noticed the problem.
#derive(Eq, Debug)
pub struct FeedbackDraft {
  project : @app.ProjectId?
  fields : ReadOnlyArray[@app.ImprovementField]
  pending : @app.ImprovementRequest?
  error : String?
}

///|
pub fn FeedbackDraft::value(self : FeedbackDraft, key : String) -> String {
  self.fields
  .iter()
  .find_first(f => f.name == key)
  .map(f => f.value)
  .unwrap_or("")
}

///|
fn Model::feedback_context(self : Model) -> String {
  let place = []
  let project = if self.strip is Process && self.process_view is Improvements {
    self.improvements.project
  } else {
    self.open_id()
  }
  if project.bind(id => self.find(id)) is Some(p) {
    place.push(p.title.to_string())
  }
  let workspace = self.active_workspace_value()
  if project == self.open_id() &&
    workspace is Some(ws) &&
    !place.contains(ws.name.to_string()) {
    place.push(ws.name.to_string())
  }
  place.push(
    if self.shows_perspective() {
      self.perspective.label()
    } else {
      self.strip.label()
    },
  )
  if self.strip is Process {
    match self.process_view {
      Automation => place.push("Automation")
      Improvements => place.push("Improvements")
      Workflow => {
        place.push("Workflow")
        if self.open_project() is Some(_) &&
          workspace is Some({ folder: Present, .. }) &&
          self.active_live_sdlc() is Some(reply) {
          let workflow = reply.effective_workflow
          place.push(workflow.title)
          if self.inspected_stage() is Some(id) &&
            workflow.stage(id) is Some(stage) {
            place.push(stage.label)
          }
        }
      }
    }
  } else if self.strip is (Intent | Delivery) &&
    self.active_live_intent() is Some(intent) &&
    self.selected_live_intent_item(intent) is Some(item) {
    place.push(item.slug)
    place.push(item.stage)
  }
  place.join(" · ")
}

///|
fn Model::feedback_draft(self : Model) -> FeedbackDraft {
  let projects = self.projects.unwrap_or([])
  let project = match
    (if self.strip == Process && self.improvements.project is Some(_) {
      self.improvements.project
    } else {
      self.open_id()
    }) {
    Some(id) => Some(id)
    None =>
      if projects.length() == 1 {
        projects.get(0).map(p => p.id)
      } else {
        None
      }
  }
  let target = if self.strip == Products &&
    self.selected_product() is Some(prod) {
    "product:" + prod.document_path
  } else if self.strip == Products &&
    self.selected_standalone_component() is Some(component) {
    "component:" + component.document_path
  } else {
    "general"
  }
  let fields : Array[@app.ImprovementField] = [
    { name: "context", value: self.feedback_context(), },
    { name: "target", value: target, },
    {
      name: "environment",
      value: if self.surface is Desktop {
        "Desktop"
      } else {
        "Browser"
      },
    },
  ]
  if self.info is Some(info) {
    fields.push({ name: "build", value: info.version.to_string(), })
  }
  {
    project,
    fields: ReadOnlyArray::from_array(fields),
    pending: None,
    error: None,
  }
}

///|
fn Model::capture_step(
  self : Model,
  draft : FeedbackDraft,
  action : WorkbenchMsg,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && draft.pending is None else {
    return (self, [])
  }
  let revised = match action {
    CaptureProject(p) if self.find(p) is Some(_) => {
      let fields = draft.fields.filter(f => f.name != "scope").iter().collect()
      {
        ..draft,
        project: Some(p),
        fields: ReadOnlyArray::from_array(fields),
        error: None,
      }
    }
    CaptureEdit(name, value) => {
      let fields = draft.fields.filter(f => f.name != name).iter().collect()
      if !value.is_empty() {
        fields.push({ name, value, })
      }
      { ..draft, fields: ReadOnlyArray::from_array(fields), error: None, }
    }
    CaptureSend => {
      let state = self.improvements
      let serial = state.serial + 1
      let key = "workbench/\{self.agents.client_nonce}/\{serial}"
      guard !draft.value("target").has_suffix(":") &&
        draft.project is Some(p) &&
        self.find(p) is Some(_) &&
        @app.improvement_request(p, key, Feedback, draft.fields) is Some(input) else {
        return (
          {
            ..self,
            dialog: FeedbackDialog({
              ..draft,
              error: Some("Select a project and enter feedback and a subject."),
            }),
          },
          [],
        )
      }
      return (
        {
          ..self,
          improvements: {
            ..state,
            serial,
            recovery: ReadOnlyArray::from_array(
              [(p, key), ..state.recovery.iter().take(15).collect()],
            ),
          },
          dialog: FeedbackDialog({ ..draft, pending: Some(input), error: None, }),
        },
        [Call(ImprovementCall(input))],
      )
    }
    _ => draft
  }
  ({ ..self, dialog: FeedbackDialog(revised), }, [])
}

///|
fn Model::capture_reply(
  self : Model,
  draft : FeedbackDraft,
  input : @app.ImprovementRequest,
  answer : Result[@app.ImprovementReport, String],
) -> (Model, Array[Effect]) {
  if answer is Ok(report) &&
    report.project == input.project &&
    report.request == input.request &&
    report.operation is Feedback &&
    self.find(input.project) is Some(_) {
    let (closed, effects) = self.close_dialog()
    let state = closed.improvements
    let reports = state.reports.filter(r => r.project != input.project)
    return (
      {
        ..closed,
        improvements: {
          ..state,
          saved: state.project is None,
          notice: if state.project is Some(_) {
            Some("Feedback saved.")
          } else {
            state.notice
          },
          recovery: state.recovery.filter(pair => {
            pair != (input.project, input.request)
          }),
          pending: state.pending.filter(r => r.project != input.project),
          reports: ReadOnlyArray::from_array([..reports, report]),
        },
      },
      effects,
    )
  }
  let reason = match answer {
    Err(message) => message
    _ => "No matching receipt."
  }
  let error = Some(
    reason +
    " Check request " +
    input.request +
    " in Improvements before retrying.",
  )
  (
    { ..self, dialog: FeedbackDialog({ ..draft, pending: None, error, }), },
    [FocusElementId("feedback-error")],
  )
}
