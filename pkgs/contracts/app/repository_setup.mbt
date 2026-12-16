///|
/// The target of a repository setup review. A name is a single local folder
/// name. A path identifies an existing checkout on the server.
#derive(Eq, Debug)
pub(all) enum RepositoryTarget {
  Starter(String)
  Demo(String)
  Existing(String)
  Registered(ProjectId, WorkspaceId?)
  DemoCopy(ProjectId, WorkspaceId?)
  CopyPath(String)
  ResetDemo(ProjectId)
  ExitDemo(ProjectId)
}

///|
/// Optional additions selected for a starter or an existing project.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RepositoryOptions {
  product : Bool
  knowledge : Bool
  workflow : Bool
}

///|
/// Without a confirmation digest the server only inspects the target.
#derive(Eq, Debug, ToJson)
pub(all) struct RepositorySetupRequest {
  target : RepositoryTarget
  options : RepositoryOptions
  confirm : String?
}

///|
/// A preview or the result of applying it. Only an applied review can
/// request navigation to a workspace. Exit can return to unscoped Today.
#derive(Eq, Debug, ToJson)
pub(all) struct RepositorySetupReport {
  path : String
  detected : RepositoryOptions
  keep : ReadOnlyArray[String]
  add : ReadOnlyArray[String]
  conflicts : ReadOnlyArray[String]
  digest : String
  demo : Bool
  applied : Bool
  open : WorkspaceRef?
}

///|
/// Review or confirm local repository setup from the CLI or Home.
pub let repository_setup : @proton_contract.Command[
  RepositorySetupRequest,
  RepositorySetupReport,
] = @proton_contract.command("repository_setup")

///|
pub impl ToJson for RepositoryTarget with fn to_json(self) {
  match self {
    Starter(name) => union_variant("Starter", Json::string(name))
    Demo(name) => union_variant("Demo", Json::string(name))
    Existing(folder) => union_variant("Existing", Json::string(folder))
    Registered(id, ws) =>
      union_variant("Registered", {
        "project": id.to_json(),
        "workspace": ws.map(w => w.to_json()).unwrap_or(Json::null()),
      })
    DemoCopy(id, ws) =>
      union_variant("DemoCopy", {
        "project": id.to_json(),
        "workspace": ws.map(w => w.to_json()).unwrap_or(Json::null()),
      })
    CopyPath(folder) => union_variant("CopyPath", Json::string(folder))
    ResetDemo(id) => union_variant("ResetDemo", id.to_json())
    ExitDemo(id) => union_variant("ExitDemo", id.to_json())
  }
}

///|
pub impl @json.FromJson for RepositoryTarget with fn from_json(json, path) {
  let (key, value) = expect_union_object(json, path)
  match key {
    "Starter" => Starter(@json.from_json(value, path~))
    "Demo" => Demo(@json.from_json(value, path~))
    "Existing" => Existing(@json.from_json(value, path~))
    "Registered" =>
      Registered(
        required_field(value, path, "project"),
        optional_field(value, path, "workspace"),
      )
    "DemoCopy" =>
      DemoCopy(
        required_field(value, path, "project"),
        optional_field(value, path, "workspace"),
      )
    "CopyPath" => CopyPath(@json.from_json(value, path~))
    "ResetDemo" => ResetDemo(@json.from_json(value, path~))
    "ExitDemo" => ExitDemo(@json.from_json(value, path~))
    _ => raise path.error("Unknown repository setup target")
  }
}

///|
pub impl @json.FromJson for RepositorySetupRequest with fn from_json(json, path) {
  {
    target: required_field(json, path, "target"),
    options: required_field(json, path, "options"),
    confirm: optional_field(json, path, "confirm"),
  }
}

///|
pub impl @json.FromJson for RepositorySetupReport with fn from_json(json, path) {
  {
    path: required_field(json, path, "path"),
    detected: required_field(json, path, "detected"),
    keep: ReadOnlyArray::from_array(required_field(json, path, "keep")),
    add: ReadOnlyArray::from_array(required_field(json, path, "add")),
    conflicts: ReadOnlyArray::from_array(
      required_field(json, path, "conflicts"),
    ),
    digest: required_field(json, path, "digest"),
    demo: required_field(json, path, "demo"),
    applied: required_field(json, path, "applied"),
    open: optional_field(json, path, "open"),
  }
}
