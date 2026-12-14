///|
/// Describe caller rights at their actual scope. A separate decision is
/// still needed for a particular grant, expiry, worker or saved revision.
pub fn Context::permissions(
  self : Context,
  run : @app.LiveRunId,
  id : @execution.Reference,
) -> @app.TriggerPermissions {
  fn direct(op : Operation, target : Target) -> Bool {
    try {
      self.require_direct(self.caller, op, target)
      true
    } catch {
      _ => false
    }
  }
  fn both(op : Operation) -> Bool {
    (self.decide(op, Run(run)).allowed() &&
    self.decide(op, Trigger(id)).allowed()) catch {
      _ => false
    }
  }
  let inspect = direct(Inspect, Run(run)) && direct(Inspect, Trigger(id))
  let edit = self.editor(id).permitted catch { _ => false }
  {
    edit,
    evaluate: both(Evaluate),
    history: both(ReadAudit),
    adopt: inspect &&
    direct(ReadAudit, Run(run)) &&
    direct(ReadAudit, Trigger(id)) &&
    direct(Adopt, Run(run)) &&
    direct(Adopt, Trigger(id)),
    pause: inspect && direct(Pause, Project) && direct(Pause, Trigger(id)),
    can_resume: inspect &&
    direct(Resume, Project) &&
    direct(Resume, Trigger(id)),
    delegate: inspect && self.is_owner() && direct(Delegate, Trigger(id)),
  }
}
