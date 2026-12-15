///|
/// Agent contributions can only add an observation. The host supplies identity.
#derive(Eq, Debug, ToJson)
pub(all) struct AgentFeedback {
  workspace : WorkspaceRef
  request : String
  target : String
  text : String
  context : String?
  scope : ProjectId?
  build : String?
  environment : String?
  links : String?
}

///|
/// Strict tool schemas send null for omitted optional fields.
pub impl @json.FromJson for AgentFeedback with fn from_json(json, path) {
  {
    workspace: required_field(json, path, "workspace"),
    request: required_field(json, path, "request"),
    target: required_field(json, path, "target"),
    text: required_field(json, path, "text"),
    context: optional_field(json, path, "context"),
    scope: optional_field(json, path, "scope"),
    build: optional_field(json, path, "build"),
    environment: optional_field(json, path, "environment"),
    links: optional_field(json, path, "links"),
  }
}

///|
/// Return the observation ID only. Never give the contributor a review report.
pub let contribute_feedback : @proton_contract.Command[AgentFeedback, String] = @proton_contract.command(
  "contribute_feedback",
)

///|
/// A feedback row links back to observation and learning IDs in the workbench.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum FeedbackKind {
  Observation
  Claim
  Wave
  IntentLink
  Preview
  Handoff
  Delivery
  Attempt
  Decision
}

///|
/// Only an explicitly responsible, currently authorized person gets an action.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum FeedbackAction {
  Review
  Check
  FollowUp
}

///|
/// Structured fields for navigation. IDs in lists are comma-separated.
/// Observation: target (general or kind:value), scope (project ID), context,
/// build, environment, links, author, at. Claim: evidence, predecessors.
/// Wave: wave, evidence, learnings. IntentLink: learning, intent, scope,
/// handoff, build, revision, previous (last attempt), steps. Preview and
/// Handoff: outcomes (IntentLink IDs), destination, steps, attachments.
/// Delivery: handoff, kind (thread/pr/merge/build), reference, revision.
/// Attempt: outcome, build, revision, environment, result (pass/fail),
/// evidence, previous. Decision: learning. Absent values have no field.
/// Process uses can_review, can_assign, can_release and can_dispatch
/// when present and true for this reader. They grant no write authority.
/// AssignFeedback takes a Claim or IntentLink ID and me/none. Use action
/// alone for Today. PreviewHandoff returns the ID in report.preview.
#derive(Eq, Debug, ToJson)
pub(all) struct FeedbackRow {
  kind : FeedbackKind
  id : String
  title : String
  detail : String
  state : String
  action : FeedbackAction?
  fields : ReadOnlyArray[ImprovementField]
}

///|
/// Get a field without parsing presentation text.
pub fn FeedbackRow::get(self : FeedbackRow, name : String) -> String? {
  self.fields.iter().find_first(f => f.name == name).map(f => f.value)
}

///|
/// Restore immutable fields from a report.
pub impl @json.FromJson for FeedbackRow with fn from_json(json, path) {
  let fields : Array[ImprovementField] = required_field(json, path, "fields")
  {
    kind: required_field(json, path, "kind"),
    id: required_field(json, path, "id"),
    title: required_field(json, path, "title"),
    detail: required_field(json, path, "detail"),
    state: required_field(json, path, "state"),
    action: optional_field(json, path, "action"),
    fields: ReadOnlyArray::from_array(fields),
  }
}
