// The check of the private ledger files for the commands and the view
// (`repair-ledger-records` FND-1).

///|
/// Reads all private ledger files of the project and gives each problem. It
/// changes no file.
async fn App::check_ledger_records(
  self : App,
  project : @app.ProjectId,
) -> @app.LedgerCheckReply noraise {
  match self.ensure_project_registered(project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let files = self.workflow_ledger.store.val.read_files(project) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let repairs = self.workflow_ledger.store.val.read_repair_history(project) catch {
    _ => []
  }
  let check = @workflow_ledger.check_ledger(files.folder)
  let last_auto_repair = self.workflow_ledger.auto_check_states
    .get(project)
    .bind(st => st.last_auto_repair)
  Ready(
    check=check.to_wire(
      project,
      files.copies[:],
      repairs=repairs[:],
      last_auto_repair~,
    ),
  )
}
