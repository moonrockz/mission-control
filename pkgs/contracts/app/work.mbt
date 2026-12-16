// Wire DTOs, deterministic comparators, JSON codecs, and command declaration
// for connected personal work sources (`list_workspace_work`, design WRK-1).
//
// Every discriminated union uses the coding-standards wrapper encoding: a
// single-key JSON object `{"ConstructorName": payload}` for variants with
// payloads, or a bare JSON string `"ConstructorName"` for payload-free
// variants.

///|
/// Identifies the origin system of a connected work source or work item.
#derive(Eq, Debug)
pub(all) enum WorkSourceKind {
  GitHub
  JiraFixture
  Custom(String)
}

///|
/// Human-readable short label for badges and CLI output.
pub fn WorkSourceKind::label(self : WorkSourceKind) -> String {
  match self {
    GitHub => "GitHub"
    JiraFixture => "Jira"
    Custom(name) => name
  }
}

///|
pub fn WorkSourceKind::compare(
  self : WorkSourceKind,
  other : WorkSourceKind,
) -> Int32 {
  compare_code_points(self.label(), other.label())
}

///|
pub impl ToJson for WorkSourceKind with fn to_json(self) {
  match self {
    GitHub => Json::string("GitHub")
    JiraFixture => Json::string("JiraFixture")
    Custom(name) => Json::object({ "Custom": Json::string(name) })
  }
}

///|
pub impl @json.FromJson for WorkSourceKind with fn from_json(json, path) {
  match json {
    String("GitHub") => GitHub
    String("JiraFixture") => JiraFixture
    String(other) =>
      raise path.error("unknown WorkSourceKind variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WorkSourceKind")
      match name {
        "Custom" => {
          let raw : String = @json.from_json(payload, path=at)
          let trimmed = raw.trim().to_owned()
          guard !trimmed.is_empty() else {
            raise at.error("WorkSourceKind::Custom cannot be empty")
          }
          Custom(trimmed)
        }
        _ => raise at.error("unknown WorkSourceKind variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for WorkSourceKind",
      )
  }
}

///|
/// Availability state of one configured or unconfigured personal work source.
#derive(Eq, Debug)
pub(all) enum WorkSourceStatus {
  Available(item_count~ : Int32)
  Unavailable(reason~ : String)
  NotConfigured
}

///|
pub impl ToJson for WorkSourceStatus with fn to_json(self) {
  match self {
    NotConfigured => Json::string("NotConfigured")
    Available(item_count~) =>
      Json::object({
        "Available": Json::object({ "item_count": @json.to_json(item_count) }),
      })
    Unavailable(reason~) =>
      Json::object({
        "Unavailable": Json::object({ "reason": Json::string(reason) }),
      })
  }
}

///|
pub impl @json.FromJson for WorkSourceStatus with fn from_json(json, path) {
  match json {
    String("NotConfigured") => NotConfigured
    String(other) =>
      raise path.error("unknown WorkSourceStatus variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WorkSourceStatus")
      match name {
        "Available" =>
          Available(
            item_count=required_non_negative_int32(payload, at, "item_count"),
          )
        "Unavailable" =>
          Unavailable(reason=required_field(payload, at, "reason"))
        _ => raise at.error("unknown WorkSourceStatus variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for WorkSourceStatus",
      )
  }
}

///|
/// Per-source availability and outage report returned by `list_workspace_work`.
#derive(Eq, Debug)
pub(all) struct WorkSourceReport {
  kind : WorkSourceKind
  label : String
  status : WorkSourceStatus
}

///|
pub impl ToJson for WorkSourceReport with fn to_json(self) {
  Json::object({
    "kind": self.kind.to_json(),
    "label": Json::string(self.label),
    "status": self.status.to_json(),
  })
}

///|
pub impl @json.FromJson for WorkSourceReport with fn from_json(json, path) {
  {
    kind: required_field(json, path, "kind"),
    label: required_field(json, path, "label"),
    status: required_field(json, path, "status"),
  }
}

///|
/// Resolved actor identity and permission boundary for connected work queries.
#derive(Eq, Debug)
pub(all) enum WorkActorSummary {
  Authenticated(login~ : String, sources~ : ReadOnlyArray[WorkSourceKind])
  ConfiguredActor(actor~ : String)
  ReadOnly(reason~ : String)
  NotRequired
}

///|
pub impl ToJson for WorkActorSummary with fn to_json(self) {
  match self {
    NotRequired => Json::string("NotRequired")
    Authenticated(login~, sources~) =>
      Json::object({
        "Authenticated": Json::object({
          "login": Json::string(login),
          "sources": Json::array(sources.iter().map(s => s.to_json()).collect()),
        }),
      })
    ConfiguredActor(actor~) =>
      Json::object({
        "ConfiguredActor": Json::object({ "actor": Json::string(actor) }),
      })
    ReadOnly(reason~) =>
      Json::object({
        "ReadOnly": Json::object({ "reason": Json::string(reason) }),
      })
  }
}

///|
pub impl @json.FromJson for WorkActorSummary with fn from_json(json, path) {
  match json {
    String("NotRequired") => NotRequired
    String(other) =>
      raise path.error("unknown WorkActorSummary variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WorkActorSummary")
      match name {
        "Authenticated" => {
          let sources : Array[WorkSourceKind] = required_field(
            payload, at, "sources",
          )
          Authenticated(
            login=required_field(payload, at, "login"),
            sources=ReadOnlyArray::from_array(sources),
          )
        }
        "ConfiguredActor" =>
          ConfiguredActor(actor=required_field(payload, at, "actor"))
        "ReadOnly" => ReadOnly(reason=required_field(payload, at, "reason"))
        _ => raise at.error("unknown WorkActorSummary variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for WorkActorSummary",
      )
  }
}

///|
/// Kind of connected work item (issue, pull request, task, or custom).
#derive(Eq, Debug)
pub(all) enum WorkItemKind {
  Issue
  PullRequest
  Task
  Custom(String)
}

///|
pub fn WorkItemKind::label(self : WorkItemKind) -> String {
  match self {
    Issue => "issue"
    PullRequest => "pull request"
    Task => "task"
    Custom(s) => s
  }
}

///|
pub impl ToJson for WorkItemKind with fn to_json(self) {
  match self {
    Issue => Json::string("Issue")
    PullRequest => Json::string("PullRequest")
    Task => Json::string("Task")
    Custom(name) => Json::object({ "Custom": Json::string(name) })
  }
}

///|
pub impl @json.FromJson for WorkItemKind with fn from_json(json, path) {
  match json {
    String("Issue") => Issue
    String("PullRequest") => PullRequest
    String("Task") => Task
    String(other) =>
      raise path.error("unknown WorkItemKind variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "WorkItemKind")
      match name {
        "Custom" => {
          let raw : String = @json.from_json(payload, path=at)
          let trimmed = raw.trim().to_owned()
          guard !trimmed.is_empty() else {
            raise at.error("WorkItemKind::Custom cannot be empty")
          }
          Custom(trimmed)
        }
        _ => raise at.error("unknown WorkItemKind variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for WorkItemKind",
      )
  }
}

///|
/// Reference to one upstream work source entry merged into a `WorkItem`.
#derive(Eq, Debug)
pub(all) struct WorkItemSourceLink {
  source_kind : WorkSourceKind
  external_id : String
  url : String?
}

///|
pub fn WorkItemSourceLink::compare(
  self : WorkItemSourceLink,
  other : WorkItemSourceLink,
) -> Int32 {
  let c1 = self.source_kind.compare(other.source_kind)
  if c1 != 0 {
    return c1
  }
  compare_code_points(self.external_id, other.external_id)
}

///|
pub impl ToJson for WorkItemSourceLink with fn to_json(self) {
  let obj : Map[String, Json] = {
    "source_kind": self.source_kind.to_json(),
    "external_id": Json::string(self.external_id),
  }
  if self.url is Some(u) {
    obj["url"] = Json::string(u)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WorkItemSourceLink with fn from_json(json, path) {
  {
    source_kind: required_field(json, path, "source_kind"),
    external_id: required_field(json, path, "external_id"),
    url: optional_field(json, path, "url"),
  }
}

///|
/// One normalized, actor-filtered, deduplicated work item surfaced in `Today`.
#derive(Eq, Debug)
pub(all) struct WorkItem {
  id : String
  title : String
  summary : String
  kind : WorkItemKind
  status : String
  source_kind : WorkSourceKind
  external_id : String
  url : String?
  assignee : String?
  activity : String?
  revision : String?
  updated_at : String?
  read_only : Bool
  github_node : String?
  linked_sources : ReadOnlyArray[WorkItemSourceLink]
  product_path : String?
  capability_path : String?
  component_path : String?
  linked_documents : ReadOnlyArray[String]
  policy : PolicyApplicabilitySummary?
}

///|
/// Total order on `WorkItem`: by `id`, `source_kind`, `external_id`, `title`.
pub fn WorkItem::compare(self : WorkItem, other : WorkItem) -> Int32 {
  let c1 = compare_code_points(self.id, other.id)
  if c1 != 0 {
    return c1
  }
  let c2 = self.source_kind.compare(other.source_kind)
  if c2 != 0 {
    return c2
  }
  let c3 = compare_code_points(self.external_id, other.external_id)
  if c3 != 0 {
    return c3
  }
  compare_code_points(self.title, other.title)
}

///|
pub impl ToJson for WorkItem with fn to_json(self) {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "title": Json::string(self.title),
    "summary": Json::string(self.summary),
    "kind": self.kind.to_json(),
    "status": Json::string(self.status),
    "source_kind": self.source_kind.to_json(),
    "external_id": Json::string(self.external_id),
    "read_only": Json::boolean(self.read_only),
    "linked_sources": Json::array(
      self.linked_sources.iter().map(l => l.to_json()).collect(),
    ),
    "linked_documents": Json::array(
      self.linked_documents.iter().map(d => Json::string(d)).collect(),
    ),
  }
  if self.url is Some(u) {
    obj["url"] = Json::string(u)
  }
  if self.github_node is Some(node) {
    obj["github_node"] = Json::string(node)
  }
  if self.assignee is Some(a) {
    obj["assignee"] = Json::string(a)
  }
  if self.activity is Some(act) {
    obj["activity"] = Json::string(act)
  }
  if self.revision is Some(rev) {
    obj["revision"] = Json::string(rev)
  }
  if self.updated_at is Some(ts) {
    obj["updated_at"] = Json::string(ts)
  }
  if self.product_path is Some(p) {
    obj["product_path"] = Json::string(p)
  }
  if self.capability_path is Some(c) {
    obj["capability_path"] = Json::string(c)
  }
  if self.component_path is Some(c) {
    obj["component_path"] = Json::string(c)
  }
  if self.policy is Some(pol) {
    obj["policy"] = pol.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WorkItem with fn from_json(json, path) {
  let linked_sources : Array[WorkItemSourceLink] = optional_field(
    json, path, "linked_sources",
  ).unwrap_or([])
  let linked_documents : Array[String] = optional_field(
    json, path, "linked_documents",
  ).unwrap_or([])
  {
    id: required_field(json, path, "id"),
    title: required_field(json, path, "title"),
    summary: required_field(json, path, "summary"),
    kind: required_field(json, path, "kind"),
    status: required_field(json, path, "status"),
    source_kind: required_field(json, path, "source_kind"),
    external_id: required_field(json, path, "external_id"),
    url: optional_field(json, path, "url"),
    assignee: optional_field(json, path, "assignee"),
    activity: optional_field(json, path, "activity"),
    revision: optional_field(json, path, "revision"),
    updated_at: optional_field(json, path, "updated_at"),
    read_only: optional_field(json, path, "read_only").unwrap_or(false),
    github_node: optional_field(json, path, "github_node"),
    linked_sources: ReadOnlyArray::from_array(linked_sources),
    product_path: optional_field(json, path, "product_path"),
    capability_path: optional_field(json, path, "capability_path"),
    component_path: optional_field(json, path, "component_path"),
    linked_documents: ReadOnlyArray::from_array(linked_documents),
    policy: optional_field(json, path, "policy"),
  }
}

///|
/// Reply to `list_workspace_work`: actor summary, per-source availability and
/// outage reports, normalized work items, and configuration problems.
#derive(Eq, Debug)
pub(all) struct WorkspaceWorkReport {
  workspace : WorkspaceId
  configured : Bool
  actor : WorkActorSummary
  sources : ReadOnlyArray[WorkSourceReport]
  items : ReadOnlyArray[WorkItem]
  problems : ReadOnlyArray[String]
}

///|
pub impl ToJson for WorkspaceWorkReport with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "configured": Json::boolean(self.configured),
    "actor": self.actor.to_json(),
    "sources": Json::array(self.sources.iter().map(s => s.to_json()).collect()),
    "items": Json::array(self.items.iter().map(i => i.to_json()).collect()),
    "problems": Json::array(
      self.problems.iter().map(p => Json::string(p)).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WorkspaceWorkReport with fn from_json(json, path) {
  let sources : Array[WorkSourceReport] = required_field(json, path, "sources")
  let items : Array[WorkItem] = required_field(json, path, "items")
  let problems : Array[String] = optional_field(json, path, "problems").unwrap_or([],
  )
  {
    workspace: required_field(json, path, "workspace"),
    configured: required_field(json, path, "configured"),
    actor: required_field(json, path, "actor"),
    sources: ReadOnlyArray::from_array(sources),
    items: ReadOnlyArray::from_array(items),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Lists connected personal work items, source availability/outages, and
/// resolved actor summary for one peer workspace (design WRK-1).
pub let list_workspace_work : @proton_contract.Command[
  WorkspaceRef,
  WorkspaceWorkReport,
] = @proton_contract.command("list_workspace_work")

///|
pub extend WorkSourceKind with Eq::{not_equal, equal}

///|
pub extend WorkSourceKind with @debug.Debug::{to_repr}

///|
pub extend WorkSourceKind with ToJson::{to_json}

///|
pub extend WorkSourceKind with @json.FromJson::{from_json}

///|
pub extend WorkSourceStatus with Eq::{not_equal, equal}

///|
pub extend WorkSourceStatus with @debug.Debug::{to_repr}

///|
pub extend WorkSourceStatus with ToJson::{to_json}

///|
pub extend WorkSourceStatus with @json.FromJson::{from_json}

///|
pub extend WorkSourceReport with Eq::{not_equal, equal}

///|
pub extend WorkSourceReport with @debug.Debug::{to_repr}

///|
pub extend WorkSourceReport with ToJson::{to_json}

///|
pub extend WorkSourceReport with @json.FromJson::{from_json}

///|
pub extend WorkActorSummary with Eq::{not_equal, equal}

///|
pub extend WorkActorSummary with @debug.Debug::{to_repr}

///|
pub extend WorkActorSummary with ToJson::{to_json}

///|
pub extend WorkActorSummary with @json.FromJson::{from_json}

///|
pub extend WorkItemKind with Eq::{not_equal, equal}

///|
pub extend WorkItemKind with @debug.Debug::{to_repr}

///|
pub extend WorkItemKind with ToJson::{to_json}

///|
pub extend WorkItemKind with @json.FromJson::{from_json}

///|
pub extend WorkItemSourceLink with Eq::{not_equal, equal}

///|
pub extend WorkItemSourceLink with @debug.Debug::{to_repr}

///|
pub extend WorkItemSourceLink with ToJson::{to_json}

///|
pub extend WorkItemSourceLink with @json.FromJson::{from_json}

///|
pub extend WorkItem with Eq::{not_equal, equal}

///|
pub extend WorkItem with @debug.Debug::{to_repr}

///|
pub extend WorkItem with ToJson::{to_json}

///|
pub extend WorkItem with @json.FromJson::{from_json}

///|
pub extend WorkspaceWorkReport with Eq::{not_equal, equal}

///|
pub extend WorkspaceWorkReport with @debug.Debug::{to_repr}

///|
pub extend WorkspaceWorkReport with ToJson::{to_json}

///|
pub extend WorkspaceWorkReport with @json.FromJson::{from_json}
