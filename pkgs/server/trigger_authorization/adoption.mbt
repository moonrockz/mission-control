///|
/// The review is evidence of the selection. It grants no rights. Include
/// the current authority revision and principal even for read-only previews.
pub fn Context::review_adoption(
  self : Context,
  selection : @app.TriggerSelection,
  facts : ReadOnlyArray[String],
) -> (@app.RevisionId, Bool) raise Refusal {
  guard selection.project == self.project && self.caller is Verified(access) else {
    raise InvalidScope
  }
  let id = @execution.Reference(selection.rule.text) catch {
    _ => raise InvalidScope
  }
  let run : Target = Run(selection.run)
  let trigger : Target = Trigger(id)
  for target in [run, trigger] {
    self.require_direct(self.caller, Inspect, target)
    self.require_direct(self.caller, ReadAudit, target)
  }
  let permitted = try {
    self.require_direct(self.caller, Adopt, run)
    self.require_direct(self.caller, Adopt, trigger)
    true
  } catch {
    _ => false
  }
  let read = self.decide(Inspect, trigger) catch {
    _ => raise UnavailableAuthority
  }
  guard read.allowed() && read.revision is Some(revision) else {
    raise UnavailableAuthority
  }
  let review = hash_fields([
    "trigger.adopt",
    self.tenant.text(),
    principal_id(access.actor()).to_string(),
    revision.text(),
    permitted.to_string(),
    ToJson::to_json(selection).stringify(),
    ToJson::to_json(facts).stringify(),
  ])
  (review, permitted)
}
