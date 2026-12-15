///|
/// Explicit operations shared by Automation and the command line. The host
/// supplies the identity, review proof and providers independently.
#derive(Eq, Debug)
pub(all) enum ImprovementVerb {
  Overview
  Feedback
  Defer
  AssignFeedback
  GroupFeedback
  LinkIntent
  PreviewHandoff
  AuthorizeHandoff
  RecordDelivery
  CheckOutcome
  Detect
  Suggest
  Assist
  Refine
  Combine
  Dismiss
  Accept
  Draft
  AssistDraft
  Submit
  PreviewTrial
  ApproveTrial
  CancelTrial
  ApproveClosure
  DeclineClosure
  CloseIssue
  PreviewPromotion
  ApprovePromotion
  Prepare
  Reconcile
  PreviewAdoption
  Adopt
  History
}

///|
pub fn improvement_verbs() -> ReadOnlyArray[ImprovementVerb] {
  [
    Overview,
    Feedback,
    Defer,
    AssignFeedback,
    GroupFeedback,
    LinkIntent,
    PreviewHandoff,
    AuthorizeHandoff,
    RecordDelivery,
    CheckOutcome,
    Detect,
    Suggest,
    Assist,
    Refine,
    Combine,
    Dismiss,
    Accept,
    Draft,
    AssistDraft,
    Submit,
    PreviewTrial,
    ApproveTrial,
    CancelTrial,
    ApproveClosure,
    DeclineClosure,
    CloseIssue,
    PreviewPromotion,
    ApprovePromotion,
    Prepare,
    Reconcile,
    PreviewAdoption,
    Adopt,
    History,
  ]
}

///|
pub fn ImprovementVerb::name(self : ImprovementVerb) -> String {
  match self {
    Defer => "defer"
    AssignFeedback => "assign-feedback"
    GroupFeedback => "group-feedback"
    LinkIntent => "link-intent"
    PreviewHandoff => "preview-handoff"
    AuthorizeHandoff => "authorize-handoff"
    RecordDelivery => "record-delivery"
    CheckOutcome => "check-outcome"
    Overview => "overview"
    Feedback => "feedback"
    Detect => "detect"
    Suggest => "suggest"
    Assist => "assist"
    Refine => "refine"
    Combine => "combine"
    Dismiss => "dismiss"
    Accept => "accept"
    Draft => "draft"
    AssistDraft => "assist-draft"
    Submit => "submit"
    PreviewTrial => "preview-trial"
    ApproveTrial => "approve-trial"
    CancelTrial => "cancel-trial"
    ApproveClosure => "approve-closure"
    DeclineClosure => "decline-closure"
    CloseIssue => "close-issue"
    PreviewPromotion => "preview-promotion"
    ApprovePromotion => "approve-promotion"
    Prepare => "prepare"
    Reconcile => "reconcile"
    PreviewAdoption => "preview-adoption"
    Adopt => "adopt"
    History => "history"
  }
}

///|
pub fn ImprovementVerb::label(self : ImprovementVerb) -> String {
  match self {
    Defer => "Defer a learning"
    AssignFeedback => "Take or release responsibility"
    GroupFeedback => "Group feedback in a wave"
    LinkIntent => "Link an accepted learning to an intent"
    PreviewHandoff => "Preview a handoff"
    AuthorizeHandoff => "Authorize the reviewed handoff"
    RecordDelivery => "Record external evidence"
    CheckOutcome => "Record a return check"
    Overview => "Review work"
    Feedback => "Add feedback"
    Detect => "Detect repeated failures"
    Suggest => "Group evidence"
    Assist => "Ask an agent"
    Refine => "Refine proposal"
    Combine => "Merge proposals"
    Dismiss => "Dismiss proposal"
    Accept => "Accept learning"
    Draft => "Draft a plan"
    AssistDraft => "Ask an agent to draft"
    Submit => "Send for trial decision"
    PreviewTrial => "Preview trial"
    ApproveTrial => "Approve trial"
    CancelTrial => "Cancel trial"
    ApproveClosure => "Authorize issue closure"
    DeclineClosure => "Decline issue closure"
    CloseIssue => "Dispatch authorized closure"
    PreviewPromotion => "Preview promotion"
    ApprovePromotion => "Approve promotion"
    Prepare => "Prepare change for review"
    Reconcile => "Check merge and resume"
    PreviewAdoption => "Preview selective adoption"
    Adopt => "Adopt selected runs"
    History => "Find a request"
  }
}

///|
/// Fields are ordered. A trailing question mark marks optional input.
pub fn ImprovementVerb::fields(self : ImprovementVerb) -> ReadOnlyArray[String] {
  match self {
    Defer => ["learning"]
    AssignFeedback => ["item", "responsible"]
    GroupFeedback => ["wave", "evidence?", "learnings?"]
    LinkIntent => ["learning", "intent", "scope?"]
    PreviewHandoff => ["outcomes", "destination", "steps", "attachments?"]
    AuthorizeHandoff => ["preview"]
    RecordDelivery => ["handoff", "kind", "reference", "revision?", "outcome?"]
    CheckOutcome =>
      [
        "outcome", "build", "revision", "environment", "result", "evidence", "previous?",
      ]
    Overview => []
    Feedback =>
      [
        "target", "text", "links?", "context?", "scope?", "build?", "environment?",
      ]
    Detect => ["target", "start", "end", "minimum", "claim"]
    Suggest => ["evidence", "claim"]
    Assist => ["evidence"]
    Refine => ["learning", "claim"]
    Combine => ["learning", "peer", "claim"]
    Dismiss => ["learning"]
    Accept => ["learning"]
    Draft => ["target", "learnings", "change", "measure"]
    AssistDraft => ["target", "learnings"]
    Submit => ["plan", "version"]
    PreviewTrial => ["plan", "runs", "rule", "start", "end", "replaces?"]
    ApproveTrial => ["preview"]
    CancelTrial => ["trial"]
    ApproveClosure => ["trial", "attempt"]
    DeclineClosure => ["trial", "attempt"]
    CloseIssue => ["trial", "attempt"]
    PreviewPromotion => ["trial"]
    ApprovePromotion => ["preview"]
    Prepare => ["promotion"]
    Reconcile => ["decision"]
    PreviewAdoption => ["promotion", "runs"]
    Adopt => ["preview"]
    History => ["lookup"]
  }
}

///|
pub fn ImprovementVerb::writes(self : ImprovementVerb) -> Bool {
  match self {
    Overview
    | History
    | PreviewHandoff
    | PreviewTrial
    | PreviewPromotion
    | PreviewAdoption => false
    _ => true
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ImprovementField {
  name : String
  value : String
}

///|
#derive(Eq, Debug)
pub struct ImprovementRequest {
  project : ProjectId
  request : String
  operation : ImprovementVerb
  fields : ReadOnlyArray[ImprovementField]
}

///|
pub fn ImprovementRequest::get(
  self : ImprovementRequest,
  name : String,
) -> String? {
  self.fields.iter().find_first(f => f.name == name).map(f => f.value)
}

///|
/// Reject duplicate, unexpected or missing fields on both sides of the wire.
pub fn improvement_request(
  project : ProjectId,
  request : String,
  operation : ImprovementVerb,
  fields : ReadOnlyArray[ImprovementField],
) -> ImprovementRequest? {
  guard !request.trim().is_empty() &&
    request.length() <= 128 &&
    request.iter().all(ch => ch > ' ' && ch != '\u007f') else {
    return None
  }
  let names = operation.fields()
  let seen : Set[String] = Set::from_array([])
  for f in fields {
    if seen.contains(f.name) ||
      f.name.has_suffix("?") ||
      !(names.contains(f.name) || names.contains(f.name + "?")) ||
      f.value.trim().is_empty() ||
      f.value.length() > 32768 {
      return None
    }
    seen.insert(f.name)
  }
  if names.iter().any(n => !n.has_suffix("?") && !seen.contains(n)) {
    return None
  }
  Some({ project, request, operation, fields, })
}

///|
pub impl ToJson for ImprovementRequest with fn to_json(self) {
  {
    "schema_version": 1,
    "project": self.project.to_json(),
    "request": self.request,
    "operation": self.operation.name(),
    "fields": ToJson::to_json(self.fields),
  }
}

///|
pub impl @json.FromJson for ImprovementRequest with fn from_json(json, path) {
  guard json
    is {
      "schema_version": 1,
      "operation": String(name),
      "request": String(request),
      ..
    } &&
    improvement_verbs().iter().find_first(v => v.name() == name) is Some(op) else {
    raise path.error("unsupported improvement operation")
  }
  let fields : Array[ImprovementField] = required_field(json, path, "fields")
  guard improvement_request(
      required_field(json, path, "project"),
      request,
      op,
      ReadOnlyArray::from_array(fields),
    )
    is Some(input) else {
    raise path.error("invalid improvement fields")
  }
  input
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum ImprovementKind {
  Evidence
  Learning
  Plan
  Trial
  Participant
  Effect
  Promotion
  Outcome
  Impact
  Receipt
}

///|
/// A permission-filtered row. A run link is present only when authorized.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ImprovementItem {
  kind : ImprovementKind
  id : String
  title : String
  detail : String
  run : LiveRunId?
  next : String?
  state : String?
  trial : RevisionId?
  version : String?
  parent : LiveRunId?
  waiting : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ImprovementReport {
  project : ProjectId
  request : String
  operation : ImprovementVerb
  preview : RevisionId?
  rows : ReadOnlyArray[ImprovementItem]
  feedback : ReadOnlyArray[FeedbackRow]
}

///|
pub impl ToJson for ImprovementReport with fn to_json(self) {
  let preview : Json = match self.preview {
    Some(id) => Json::string(id.to_string())
    None => Json::null()
  }
  {
    "schema_version": 1,
    "project": self.project.to_json(),
    "operation": self.operation.name(),
    "request": self.request,
    "preview": preview,
    "rows": ToJson::to_json(self.rows),
    "feedback": ToJson::to_json(self.feedback),
  }
}

///|
pub impl @json.FromJson for ImprovementReport with fn from_json(json, path) {
  guard json
    is {
      "schema_version": 1,
      "operation": String(name),
      "request": String(request),
      ..
    } &&
    improvement_verbs().iter().find_first(v => v.name() == name)
    is Some(operation) else {
    raise path.error("unsupported improvement report")
  }
  let rows : Array[ImprovementItem] = required_field(json, path, "rows")
  let feedback : Array[FeedbackRow]? = optional_field(json, path, "feedback")
  {
    project: required_field(json, path, "project"),
    operation,
    request,
    preview: optional_field(json, path, "preview"),
    rows: ReadOnlyArray::from_array(rows),
    feedback: ReadOnlyArray::from_array(feedback.unwrap_or([])),
  }
}

///|
pub let improvements : @proton_contract.Command[
  ImprovementRequest,
  ImprovementReport,
] = @proton_contract.command("improvements")
