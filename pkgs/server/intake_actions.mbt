///|
fn action_id(item : @app.WorkItemRef) -> Bool {
  item.to_string().has_prefix("work-actions-")
}

///|
fn action_prefix(target : @app.WorkspaceRef) -> String {
  "actions-" + intake_hash(target.to_json().stringify()) + "-"
}

///|
/// Fetch before locking. The reference binds the exact observation to this installation.
async fn App::select_attempt(
  self : App,
  ws : ResolvedWorkspace,
  locator : @core.ActionLocator,
  expected : String?,
) -> @app.WorkReply noraise {
  let failure = match
    answer(
      self.work_sources.action_source.failed_attempt(ws.root, locator),
      self.machine,
    ) {
    Ok(row) => row
    Err(NotInstalled) =>
      return Refused("GitHub CLI is unavailable. Use work list for saved work.")
    Err(NoLogin) =>
      return Refused("Sign in to github.com to read GitHub Actions.")
    Err(Failed(_)) =>
      return Refused(
        "Inspect a completed GitHub Actions failure. Check access and select the failed attempt URL.",
      )
  }
  guard locator.matches(failure) else {
    return Refused(
      "The GitHub Actions reply does not match the selected attempt.",
    )
  }
  let target = ws.ws_ref
  let item = @core.action_work_id(target, failure) catch {
    _ => return Refused("Invalid GitHub Actions attempt.")
  }
  let reference = @core.action_reference(self.folder, item, failure)
  let row = failure.to_snapshot()
  let observed_at = (self.now)()
  guard expected is Some(selection) else {
    return Items([
      {
        id: None,
        source: Actions({ ..row, confirmation: Some(reference), }),
        observed_at,
        promotion: None,
        delivery: None,
      },
    ])
  }
  guard selection == reference else {
    return Refused(
      "The selected failure changed. Inspect the original attempt URL again.",
    )
  }
  let result = self.with_intake_lock(target, async fn() -> @app.WorkReply noraise {
    let current = match self.resolve_sync_workspace(target) {
      Ok(current) => current
      Err(reason) => return Refused(reason)
    }
    guard current.root.same_folder(ws.root) else {
      return Refused("Workspace changed. Inspect again.")
    }
    if self.authorize_sync_workspace(current, Read) is Denied(reason~, ..) {
      return Refused(reason)
    }
    if self.authorize_sync_workspace(current, Write) is Denied(reason~, ..) {
      return Refused(reason)
    }
    try {
      self.check_work_store()
      if self.read_work(target, tracked_name(target, item)) is Some(old) {
        guard old.id == item && old.source == Actions(row) else {
          return Refused(
            "Saved failure differs. Use work show to review the original attempt.",
          )
        }
        return Items([old.view()])
      }
      let next : Tracked = {
        schema: 3,
        target,
        id: item,
        source: Actions(row),
        observed_at,
        promotion: None,
        delivery: None,
      }
      self.save_work(next)
      Items([next.view()])
    } catch {
      _ =>
        Refused(
          "Cannot read or save the private failure. Check the instance folder.",
        )
    }
  })
  match result {
    Ok(reply) => reply
    Err(reason) => Refused(reason)
  }
}
