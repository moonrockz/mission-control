///|
/// Display fields of one GitHub Project item on an issue.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ProjectObservation {
  project_id : String
  url : String
  title : String
  item_id : String
  status : String?
}

///|
/// Only inspection supplies a confirmation and an optional replaced item ID.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WorkProject {
  work_id : WorkItemRef
  issue_id : String
  project : ProjectObservation
  observed_at : UnixMillis
  confirmation : String?
  replaces : String?
}

///|
/// Inspect visible memberships or list saved observations offline.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct QueryWorkProjects {
  target : WorkspaceRef
  item : WorkItemRef
  inspect : Bool
}

///|
/// Confirm the inspected membership of one tracked issue.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct LinkWorkProject {
  target : WorkspaceRef
  item : WorkItemRef
  expected : String
}

///|
/// A complete selection or a refusal. Never return partial data.
#derive(Eq, Debug)
pub(all) enum WorkProjectsReply {
  Projects(ReadOnlyArray[WorkProject])
  Refused(String)
}

///|
pub impl ToJson for WorkProjectsReply with fn to_json(self) {
  match self {
    Projects(items) => { "Projects": ToJson::to_json(items) }
    Refused(reason) => { "Refused": Json::string(reason) }
  }
}

///|
pub impl @json.FromJson for WorkProjectsReply with fn from_json(json, path) {
  guard json is Object(fields) && fields.length() == 1 else {
    raise path.error("Expected one project reply.")
  }
  match json {
    { "Projects": rows, .. } =>
      Projects(ReadOnlyArray::from_array(@json.from_json(rows, path~)))
    { "Refused": String(reason), .. } => Refused(reason)
    _ => raise path.error("Invalid project reply.")
  }
}

///|
/// Read the selected issue's GitHub Projects.
pub let query_work_projects : @proton_contract.Command[
  QueryWorkProjects,
  WorkProjectsReply,
] = @proton_contract.command("query_work_projects")

///|
/// Save one confirmed project observation.
pub let link_work_project : @proton_contract.Command[
  LinkWorkProject,
  WorkProjectsReply,
] = @proton_contract.command("link_work_project")

///|
/// A selection uses a full lowercase SHA-256 digest.
pub fn is_project_reference(text : String) -> Bool {
  text.length() == 64 && text.iter().all(is_lower_hex)
}
