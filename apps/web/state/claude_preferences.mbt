///|
/// Only one scope is editable at a time. The saved values remain visible.
#derive(Eq, Debug)
pub(all) enum ConnectionScope {
  Account
  Assistance
}

///|
/// Only local, user-chosen values can enter the diagnostic draft.
#derive(Eq, Debug)
pub struct ConnectionDiagnostic {
  stage : @app.ClaudeStage
  reason : @app.ClaudeReason
  text : String
}

///|
/// Preferences are scoped to the person on the provider host. No key or
/// authentication response enters the browser.
#derive(Eq, Debug)
pub struct ClaudeSettings {
  report : @app.ClaudePreferences?
  checked : @app.ClaudeMethod?
  inspected : Bool
  account_check : @app.ClaudePreferences?
  editor : ConnectionScope?
  status : String?
  pending : (Int32, @app.ClaudePreferenceAction)?
  problem : String?
  diagnostic : ConnectionDiagnostic?
  priv epoch : Int32
}

///|
fn ClaudeSettings::initial() -> ClaudeSettings {
  {
    report: None,
    checked: None,
    pending: None,
    problem: None,
    epoch: 0,
    editor: None,
    status: None,
    inspected: false,
    account_check: None,
    diagnostic: None,
  }
}

///|
/// Only this settings page can change a saved assistance preference.
#derive(Eq, Debug)
pub(all) enum ClaudeEvent {
  Read
  Edit(ConnectionScope)
  Restore
  Choose(@app.ClaudeMethod?)
  Cancel
  Check
  CheckDefault
  Save
  Diagnose(@app.ClaudeStage, @app.ClaudeReason)
  EditSummary(String)
  Discard
  Reply(Int32, Result[@app.ClaudePreferences, String])
}

///|
fn ClaudeSettings::accepts(
  self : ClaudeSettings,
  requested : @app.ClaudePreferenceAction,
  report : @app.ClaudePreferences,
) -> Bool {
  if requested is ReadPreferences {
    return true
  }
  guard self.report is Some(previous) && report.host == previous.host else {
    false
  }
  match requested {
    CheckAccount | CheckMethod(_) =>
      report.usage == previous.usage &&
      report.revision == previous.revision &&
      report.account_profile_id == previous.account_profile_id &&
      report.assist_profile_id == previous.assist_profile_id
    SaveDefault(choice, _) =>
      report.account_default == Some(choice) &&
      report.override_method == previous.override_method
    ResetDefault(_) =>
      report.account_default is None &&
      report.override_method == previous.override_method
    SaveMethod(choice, _) =>
      report.override_method == Some(choice) &&
      report.account_default == previous.account_default
    ClearMethod(_) =>
      report.override_method is None &&
      report.account_default == previous.account_default
    _ => false
  }
}

///|
fn Model::claude_event(
  self : Model,
  event : ClaudeEvent,
) -> (Model, Array[Effect]) {
  guard self.settings is Open(ClaudeCode) else { return (self, []) }
  let state = self.claude
  let action : @app.ClaudePreferenceAction = match event {
    Read => ReadPreferences
    Reply(epoch, result) => {
      guard state.pending is Some((current, requested)) && epoch == current else {
        return (self, [])
      }
      let claude = match result {
        Err(reason) => { ..state, pending: None, problem: Some(reason), }
        Ok(report) if !state.accepts(requested, report) =>
          {
            ..state,
            pending: None,
            problem: Some(
              "Configuration changed. Reload preferences before making another change.",
            ),
          }
        Ok(report) if requested is CheckAccount =>
          {
            ..state,
            pending: None,
            account_check: Some(report),
            status: Some("Account default checked locally. No request sent."),
            problem: None,
          }
        Ok(report) => {
          let status = match requested {
            CheckMethod(_) => Some("Checked locally. No request sent.")
            ReadPreferences => None
            ClearMethod(_) =>
              Some("Assistance now follows your account default.")
            SaveMethod(_, _) =>
              Some("Override saved. Agents and Studio are unchanged.")
            _ => Some("Default saved for new requests.")
          }
          {
            ..state,
            pending: None,
            report: Some(report),
            account_check: if requested is CheckMethod(_) {
              state.account_check
            } else {
              None
            },
            checked: None,
            inspected: requested is CheckMethod(_),
            problem: None,
            editor: None,
            status,
          }
        }
      }
      let focus = if requested
        is (CheckMethod(_) | CheckAccount | ReadPreferences) ||
        claude.problem is Some(_) {
        KeepFocus
      } else {
        FocusElementId(
          if requested is (SaveDefault(_, _) | ResetDefault(_)) {
            "mc-claude-default"
          } else {
            "mc-claude-override"
          },
        )
      }
      return ({ ..self, claude, }, [focus])
    }
    _ if state.pending is Some(_) => return (self, [])
    Edit(scope) if state.report is Some(report) => {
      let checked = match scope {
        Account => report.account_default
        Assistance => report.override_method
      }
      let claude = {
        ..state,
        checked,
        editor: Some(scope),
        problem: None,
        status: None,
      }
      return ({ ..self, claude, }, [FocusElementId("mc-claude-first")])
    }
    Restore if state.report is Some({ override_method: Some(_), .. }) => {
      let claude = {
        ..state,
        checked: None,
        editor: Some(Assistance),
        problem: None,
        status: None,
      }
      return ({ ..self, claude, }, [FocusElementId("mc-claude-first")])
    }
    Cancel => {
      let claude = {
        ..state,
        checked: None,
        editor: None,
        problem: None,
        status: None,
      }
      return (
        { ..self, claude, },
        [
          FocusElementId(
            if state.editor is Some(Account) {
              "mc-claude-default"
            } else {
              "mc-claude-override"
            },
          ),
        ],
      )
    }
    Choose(value) if state.editor is Some(_) =>
      return ({ ..self, claude: { ..state, checked: value, }, }, [])
    Check if state.report.bind(r => r.usage) is Some(value) =>
      CheckMethod(value)
    CheckDefault if state.report.bind(r => r.account_default) is Some(_) =>
      CheckAccount
    Save if state.report is Some(report) =>
      match (state.editor, state.checked) {
        (Some(Account), Some(choice)) if state.can_save() =>
          SaveDefault(choice, report.revision)
        (Some(Account), None) if report.account_default is Some(_) =>
          ResetDefault(report.revision)
        (Some(Assistance), Some(choice)) if state.can_save() =>
          SaveMethod(choice, report.revision)
        (Some(Assistance), None) if report.override_method is Some(_) =>
          ClearMethod(report.revision)
        _ => return (self, [])
      }
    Diagnose(stage, reason) => {
      let text = @app.claude_diagnostics(
        state.report.map(r => r.host).unwrap_or("Unknown"),
        if self.surface is Desktop {
          Desktop
        } else {
          Web
        },
        stage,
        reason,
      )
      let claude = { ..state, diagnostic: Some({ stage, reason, text, }), }
      return (
        { ..self, claude, },
        if state.diagnostic is None {
          [FocusElementId("mc-claude-stage")]
        } else {
          []
        },
      )
    }
    EditSummary(text) if state.diagnostic is Some(d) =>
      return (
        { ..self, claude: { ..state, diagnostic: Some({ ..d, text, }), }, },
        [],
      )
    Discard =>
      return (
        { ..self, claude: { ..state, diagnostic: None, }, },
        [FocusElementId("mc-review-diagnostics")],
      )
    _ => return (self, [])
  }
  let epoch = state.epoch + 1
  let state = if event is Read { ClaudeSettings::initial() } else { state }
  let claude = {
    ..state,
    epoch,
    pending: Some((epoch, action)),
    problem: None,
  }
  ({ ..self, claude, }, [Call(ClaudeSettingsCall(epoch, action))])
}

///|
/// Allow a person to deliberately bind a changed route after local review.
pub fn ClaudeSettings::can_save(self : ClaudeSettings) -> Bool {
  guard self.report is Some(report) &&
    self.editor is Some(scope) &&
    self.pending is None else {
    false
  }
  match scope {
    Account =>
      self.checked != report.account_default ||
      (
        self.checked is Some(ExistingConnection) &&
        (
          (report.override_method is None && !report.available) ||
          self.account_check is Some({ available: false, .. })
        )
      )
    Assistance =>
      self.checked != report.override_method ||
      (self.checked is Some(ExistingConnection) && !report.available)
  }
}

///|
/// Closing the overlay discards every source approval and outstanding return.
/// The drafts stay mounted and no provider action is started.
fn Model::resume_after_settings(self : Model) -> (Model, Array[Effect]) {
  let next = {
    ..self,
    claude: { ..ClaudeSettings::initial(), epoch: self.claude.epoch, },
  }
  if next.setup.panel.visible() {
    return next.ask_setup(next.setup.panel.restart(), Inspect)
  }
  if next.issues.plan is Some(plan) && !(plan.assist is Closed) {
    return next.show_issue({
      ..plan,
      assist: plan.assist.restart(),
      pending: None,
      problem: None,
    })
  }
  (next, [KeepFocus])
}
