///|
/// A project-wide pack edit can affect every future run of a workflow.
/// Require direct access at project and rule scope independently.
pub struct Editor {
  actor : @app.RevisionId
  policy : @app.RevisionId
  permitted : Bool
  priv tenant : String
  priv project : @app.ProjectId
}

///|
pub fn Context::editor(
  self : Context,
  rule : @execution.Reference,
) -> Editor raise Refusal {
  guard self.caller is Verified(access) else { raise UnavailableAuthority }
  self.require_direct(self.caller, Inspect, Project)
  self.require_direct(self.caller, Inspect, Trigger(rule))
  let read = self.decide(Inspect, Trigger(rule)) catch {
    _ => raise UnavailableAuthority
  }
  guard read.allowed() && read.revision is Some(revision) else {
    raise UnavailableAuthority
  }
  let permitted = try {
    self.require_direct(self.caller, Edit, Project)
    self.require_direct(self.caller, Edit, Trigger(rule))
    true
  } catch {
    _ => false
  }
  {
    actor: principal_id(access.actor()),
    policy: hash_fields([revision.text()]),
    permitted,
    tenant: self.tenant.text(),
    project: self.project,
  }
}

///|
pub fn Editor::key(
  self : Editor,
  mutation : @app.RevisionId,
) -> @app.RevisionId raise Refusal {
  hash_fields([
    self.tenant,
    self.project.to_string(),
    self.actor.to_string(),
    mutation.to_string(),
  ])
}
