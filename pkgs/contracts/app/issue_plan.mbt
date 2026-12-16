///|
/// Inputs for one planning proposal. Linking uses only the selected slug.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssueProposal {
  slug : String
  why : String
  changes : String
  examples : String
  questions : String
}

///|
/// Editable fields of a linked Draft.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssueImport {
  comparison : String
  bundle : String
  purpose : String
  scope : String
  producer : String
}

///|
/// Operations that need a preview. Confirm sends the same edit and preview stamp.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum IssueEdit {
  CreateProposal(IssueProposal)
  Link(String)
  Import(IssueImport)
  Reconcile(IssueImport)
  Review(String)
  MarkReady(String)
  Handoff(IssueHandoff)
}

///|
/// Explicit evidence for a reviewed revision.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssueHandoff {
  revision : Int32
  producer : String
  evidence : String
  checks : Array[String]
}

///|
/// One local decision for optional assistance.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum IssueDecision {
  Related
  Draft
  Scope
  ExplainChanges
  NextAction
  ExplainChecks
}

///|
/// Select one candidate by slug for Related. Excerpt is optional temporary text.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssueContext {
  decision : IssueDecision
  candidate : String
  excerpt : String
}

///|
/// A local inspection has no effect. Only Suggest starts a provider turn.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum IssuePlanAction {
  List
  Inspect(String)
  Track(String, String)
  Open(WorkItemRef)
  Follow(WorkItemRef, Bool)
  Preview(WorkItemRef, IssueEdit)
  Confirm(WorkItemRef, IssueEdit, String)
  Sources(WorkItemRef, IssueContext)
  Suggest(WorkItemRef, IssueContext, String)
  Recheck(WorkItemRef, IssueContext, String)
  Cancel(String)
}

///|
/// All operations resolve the registered workspace again.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssuePlanRequest {
  target : WorkspaceRef
  action : IssuePlanAction
}

///|
/// One selected item. Use work.as_issue() for the issue snapshot.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssuePlanRow {
  work : WorkView
  pending : Bool
  reviewed : Bool
  comparison : String
  followed : Bool
  slug : String?
  proposal : String?
  purpose : String
  scope : String
  product : String?
  drift : Bool
  tasks_done : Int32
  tasks_total : Int32
  pull_request : String?
  ready : Bool
  handed_off : Bool
  notice : String?
}

///|
/// An excerpt as it appears on the consent screen.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssueExcerpt {
  reference : String
  text : String
}

///|
/// Suggestions are never commands. Only local references identify sources.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IssueSuggestion {
  field : String
  text : String
  evidence : String
}

///|
/// Preview and source responses are bound to stamp. Recheck before applying.
#derive(Eq, Debug, ToJson)
pub(all) struct IssuePlanReply {
  guided : Bool
  usage : ClaudeMethod?
  host : String
  rows : ReadOnlyArray[IssuePlanRow]
  candidates : ReadOnlyArray[String]
  bundles : ReadOnlyArray[String]
  preview : String?
  stamp : String
  sources : ReadOnlyArray[IssueExcerpt]
  suggestions : ReadOnlyArray[IssueSuggestion]
  notice : String?
}

///|
/// Plan, review and follow a GitHub issue.
pub let issue_plan : @proton_contract.Command[IssuePlanRequest, IssuePlanReply] = @proton_contract.command(
  "issue_plan",
)

///|
pub impl @json.FromJson for IssuePlanReply with fn from_json(json, path) {
  {
    guided: optional_field(json, path, "guided").unwrap_or(false),
    usage: optional_field(json, path, "usage"),
    host: required_field(json, path, "host"),
    rows: ReadOnlyArray::from_array(required_field(json, path, "rows")),
    candidates: ReadOnlyArray::from_array(
      required_field(json, path, "candidates"),
    ),
    bundles: ReadOnlyArray::from_array(required_field(json, path, "bundles")),
    preview: optional_field(json, path, "preview"),
    stamp: required_field(json, path, "stamp"),
    sources: ReadOnlyArray::from_array(required_field(json, path, "sources")),
    suggestions: ReadOnlyArray::from_array(
      required_field(json, path, "suggestions"),
    ),
    notice: optional_field(json, path, "notice"),
  }
}
