///|
fn Model::automation_step(
  self : Model,
  action : AutomationMsg,
) -> (Model, Array[Effect]) {
  let effects = []
  let state = self.automation
  if action is Reply(seq, reply) {
    let next = self.automation_reply(seq, reply, effects)
    return ({ ..self, automation: next, }, effects)
  }
  if action is ReviewRequest(row) &&
    self.strip is (Home | Delivery) &&
    state.rows.contains(row) {
    return self.do_action(SelectStripItem(Process))
  }
  let inbox = self.strip is Home &&
    action
    is (Prepare(_, Approve(_, _) | Reject(_, _)) | Confirm | Cancel | Retry)
  guard (self.strip is Process || inbox) && !state.writing() else {
    return (self, [])
  }
  let source = if action is Retry {
    self
  } else {
    { ..self, automation: { ..state, retry: None, notice: None, }, }
  }
  let updated = source.automation_action(action, effects)
  if self.strip is Process &&
    updated.confirmation is Some(_) &&
    state.confirmation != updated.confirmation {
    effects.push(FocusElementId("automation-confirm"))
  }
  ({ ..self, automation: updated, }, effects)
}

///|
fn Model::automation_action(
  self : Model,
  action : AutomationMsg,
  effects : Array[Effect],
) -> AutomationState {
  let state = self.automation
  let fresh = state.clear_review()
  let workspace = self.active_workspace_ref()
  match action {
    Refresh => self.refresh_automation(effects)
    Reply(_, _) | ReviewRequest(_) => state
    New | Edit => {
      guard state.draft is None else {
        return state.warn("Finish or discard the open draft first.")
      }
      guard workspace is Some(ws) else {
        return state.warn("Open a project workspace first.")
      }
      let draft = if action is New {
        RuleForm::new(ws)
      } else {
        guard state.selected is Some(row) &&
          row.project == ws.project &&
          row.detail is Definition({ definition: Some(text), workflow, .. }) &&
          RuleForm::edit(ws, workflow, text) is Some(form) else {
          return state.warn(
            "This rule cannot be edited safely in this workspace.",
          )
        }
        form
      }
      effects.push(FocusElementId("automation-file"))
      { ..fresh, draft: Some(draft), }
    }
    ResumeDraft => {
      guard state.draft is Some(_) else { return state }
      effects.push(FocusElementId("automation-file"))
      { ..fresh, suspended: false, selected: None, }
    }
    Discard => {
      effects.push(FocusElementId("automation-new"))
      { ..fresh, draft: None, }
    }
    Select(row) => {
      guard state.rows.contains(row) &&
        (state.draft is None || state.suspended) &&
        row.detail is Definition(_) else {
        return state
      }
      let revision = match state.saved {
        Some(diff) if row.project == diff.draft.workspace.project &&
          diff.rule == row.rule => diff.revision.to_string()
        _ => ""
      }
      // Keep the detail panel stable while the current rights and definition
      // load. A list row must not expose an input that the reply will replace.
      let new_state = { ..fresh, revision, }
      effects.push(FocusElementId("automation-detail"))
      new_state.inspect_rule(row, effects)
    }
    Change(_, _) | AppendCondition | RemoveCondition(_) | Compare | Save => {
      guard !state.suspended &&
        state.draft is Some(form) &&
        workspace == Some(form.workspace) else {
        return state
      }
      match action {
        Change(field, value) =>
          { ..fresh, draft: Some(form.change(field, value)), }
        AppendCondition => { ..fresh, draft: Some(form.append_condition()), }
        RemoveCondition(index) =>
          { ..fresh, draft: Some(form.remove_condition(index)), }
        Compare =>
          match form.draft() {
            Err(reason) => {
              effects.push(
                FocusElementId(
                  form
                  .duration_error()
                  .map(p => p.0)
                  .unwrap_or("automation-notice"),
                ),
              )
              fresh.warn(reason)
            }
            Ok(draft) => fresh.issue(ReviewFile(draft), effects)
          }
        Save => {
          guard state.comparison is Some(diff) &&
            diff.permitted &&
            form.draft() == Ok(diff.draft) &&
            self.automation_mutation() is Some(mutation) else {
            return state
          }
          state.issue(
            SaveFile({
              draft: diff.draft,
              review: diff.review,
              issued: diff.issued,
              mutation,
            }),
            effects,
          )
        }
        _ => state
      }
    }
    Example(key, value) =>
      {
        ..state,
        sample: state.sample.change(key, value),
        simulation: None,
        simulated_event: None,
        pending: state.pending.filter(p => !(p.1 is Simulate(_))),
      }
    SimulateSample => {
      guard state.selected is Some(row) else { return state }
      match state.sample.sample() {
        Err(reason) => state.warn(reason)
        Ok(sample) => {
          let next = { ..fresh, sample: state.sample, }
          next.issue(
            Simulate({
              selection: automation_selection(row),
              sample: Some(sample),
            }),
            effects,
          )
        }
      }
    }
    Simulate => {
      guard state.selected is Some(row) else { return state }
      fresh.issue(
        Simulate({ selection: automation_selection(row), sample: None, }),
        effects,
      )
    }
    Revision(value) =>
      {
        ..state,
        revision: value,
        impact: None,
        confirmation: None,
        pending: ReadOnlyArray::from_array(
          state.pending
          .iter()
          .filter(p => !(p.1 is ReviewAdoption(_)))
          .collect(),
        ),
      }
    PreviewAdoption => {
      guard state.selected is Some(row) else { return state }
      let revision = @app.WorkflowDigest(state.revision) catch {
        _ => return state.warn("Enter the saved revision, including sha256:.")
      }
      let next = { ..fresh, revision: state.revision, }
      next.issue(
        ReviewAdoption({ ..automation_selection(row), revision, }),
        effects,
      )
    }
    Answer(id, value) =>
      { ..state, answering: Some(id), answer: value, confirmation: None, }
    Expiration(value) => { ..state, expiration: value, confirmation: None, }
    GrantId(value) => { ..state, grant_id: value, confirmation: None, }
    Preauthorize => {
      guard state.selected is Some(row) else { return state }
      let at = @app.UnixMillis(@string.parse_int64(state.expiration)) catch {
        _ => return state.warn("Enter an expiry time in Unix milliseconds.")
      }
      { ..state, confirmation: Some((row, Grant(at))), }
    }
    Revoke => {
      guard state.selected is Some(row) else { return state }
      let id = @app.RevisionId(state.grant_id) catch {
        _ => return state.warn("Enter the full grant reference.")
      }
      { ..state, confirmation: Some((row, Revoke(id))), }
    }
    Respond(row) => {
      guard state.rows.contains(row) &&
        row.detail is Action(item) &&
        state.answering == Some(item.request) else {
        return state
      }
      let answer = @app.TriggerAnswer(state.answer) catch {
        _ => return state.warn("Enter a response before confirming.")
      }
      { ..state, confirmation: Some((row, Respond(item.request, answer))), }
    }
    Prepare(row, control) => {
      guard state.rows.contains(row) || state.selected == Some(row) else {
        return state
      }
      match control {
        Adopt(review, issued) => {
          guard state.selected == Some(row) &&
            state.impact is Some(diff) &&
            diff.permitted &&
            diff.review == review &&
            diff.issued == issued else {
            return state
          }
          let revision = @app.WorkflowDigest(state.revision) catch {
            _ => return state
          }
          { ..state, confirmation: Some(({ ..row, revision, }, control)), }
        }
        Pause | Resume | Approve(_, _) | Reject(_, _) =>
          { ..state, confirmation: Some((row, control)), }
        _ => state
      }
    }
    Cancel => { ..state, confirmation: None, }
    Confirm => {
      guard state.confirmation is Some((row, control)) &&
        self.automation_mutation() is Some(mutation) else {
        return state
      }
      let next = { ..state, confirmation: None, notice: None, retry: None, }
      next.issue(
        Control({
          project: row.project,
          run: row.run,
          rule: row.rule,
          revision: row.revision,
          mutation,
          control,
        }),
        effects,
      )
    }
    Retry => {
      guard self.connection is Connected &&
        state.retry is Some(op) &&
        self.can_retry_automation(op) else {
        return state
      }
      let next = { ..state, retry: None, notice: None, }
      next.issue(op, effects)
    }
  }
}

///|
/// Only retry the exact file draft or reviewed rule that is still in view.
pub fn Model::can_retry_automation(
  self : Model,
  op : AutomationOperation,
) -> Bool {
  match op {
    SaveFile(save) =>
      self.active_workspace_ref() == Some(save.draft.workspace) &&
      self.automation.draft is Some(form) &&
      form.draft() == Ok(save.draft)
    Control(input) =>
      self.automation.rows
      .iter()
      .any(row => {
        row.detail is Definition(_) &&
        row.project == input.project &&
        row.run == input.run &&
        row.rule == input.rule &&
        (row.revision == input.revision || input.control is Adopt(_, _))
      })
    _ => false
  }
}
