///|
/// Configuration file scope addressable in the Settings Config Editor.
#derive(Eq, Debug)
pub(all) enum ConfigFileScope {
  /// Shared project configuration (`<workspace>/mission-control.toml` or loaded primary).
  Project
  /// Local workspace override (`<workspace>/mission-control.local.toml` or loaded override).
  LocalOverride
  /// User-level configuration (`<user_config_dir>/mission-control.toml` or loaded user file).
  User
  /// Global system-wide configuration (`<system_config_dir>/mission-control.toml` or loaded system file).
  Global
}

///|
/// All configuration file scopes in display/precedence order (most specific to broadest).
pub fn ConfigFileScope::all() -> ReadOnlyArray[ConfigFileScope] {
  [LocalOverride, Project, User, Global]
}

///|
/// Canonical wire string name for a `ConfigFileScope`.
pub fn ConfigFileScope::wire_name(self : ConfigFileScope) -> String {
  match self {
    Project => "project"
    LocalOverride => "local-override"
    User => "user"
    Global => "global"
  }
}

///|
/// Parses a canonical wire string into a `ConfigFileScope`.
pub fn ConfigFileScope::of_wire_name(text : String) -> ConfigFileScope? {
  match text {
    "project" => Some(Project)
    "local-override" => Some(LocalOverride)
    "user" => Some(User)
    "global" => Some(Global)
    _ => None
  }
}

///|
/// Human-readable label for a `ConfigFileScope`.
pub fn ConfigFileScope::label(self : ConfigFileScope) -> String {
  match self {
    Project => "Project"
    LocalOverride => "Local Override"
    User => "User"
    Global => "Global (System)"
  }
}

///|
/// Short plain-English description of what a scope controls.
pub fn ConfigFileScope::description(self : ConfigFileScope) -> String {
  match self {
    LocalOverride =>
      "Personal workspace override (mission-control.local.toml). Highest file precedence when a primary project config exists."
    Project =>
      "Shared workspace configuration (mission-control.toml). Overrides User and Global settings for this project."
    User =>
      "Personal defaults applied across all projects unless overridden by a project file."
    Global =>
      "Machine-wide defaults applied to all users (may require administrator permissions)."
  }
}

///|
fn ConfigFileScope::json_name(self : ConfigFileScope) -> String {
  match self {
    Project => "Project"
    LocalOverride => "LocalOverride"
    User => "User"
    Global => "Global"
  }
}

///|
pub impl ToJson for ConfigFileScope with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for ConfigFileScope with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Project, LocalOverride, User, Global],
    ConfigFileScope::json_name,
  )
}

///|
/// Serialization format of a configuration file.
#derive(Eq, Debug)
pub(all) enum ConfigFileFormat {
  Toml
  Yaml
}

///|
/// Canonical wire string name for a `ConfigFileFormat`.
pub fn ConfigFileFormat::wire_name(self : ConfigFileFormat) -> String {
  match self {
    Toml => "toml"
    Yaml => "yaml"
  }
}

///|
/// Uppercase badge label for a `ConfigFileFormat`.
pub fn ConfigFileFormat::label(self : ConfigFileFormat) -> String {
  match self {
    Toml => "TOML"
    Yaml => "YAML"
  }
}

///|
fn ConfigFileFormat::json_name(self : ConfigFileFormat) -> String {
  match self {
    Toml => "Toml"
    Yaml => "Yaml"
  }
}

///|
pub impl ToJson for ConfigFileFormat with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for ConfigFileFormat with fn from_json(json, path) {
  case_of_name(json, path, [Toml, Yaml], ConfigFileFormat::json_name)
}

///|
/// Resolved metadata and editable raw content of one configuration scope file.
#derive(Eq, Debug)
pub(all) struct ConfigFileEntry {
  scope : ConfigFileScope
  /// Native target file path resolved through `moon-lander-config`, if available.
  path : String?
  format : ConfigFileFormat
  /// True when the file currently exists on disk.
  exists : Bool
  /// Raw text content of the file (empty string when the file does not exist yet).
  content : String
  /// True when a concrete write target path is available for this scope.
  writable : Bool
  /// True when `moon-lander-config` actively loaded this file in the current pass.
  active_in_loader : Bool
  /// Any parse or read error reported on this file.
  parse_error : String?
}

///|
pub impl ToJson for ConfigFileEntry with fn to_json(self) {
  let obj : Map[String, Json] = {
    "scope": self.scope.to_json(),
    "format": self.format.to_json(),
    "exists": Json::boolean(self.exists),
    "content": Json::string(self.content),
    "writable": Json::boolean(self.writable),
    "active_in_loader": Json::boolean(self.active_in_loader),
  }
  if self.path is Some(p) {
    obj["path"] = Json::string(p)
  }
  if self.parse_error is Some(err) {
    obj["parse_error"] = Json::string(err)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ConfigFileEntry with fn from_json(json, path) {
  {
    scope: required_field(json, path, "scope"),
    path: optional_field(json, path, "path"),
    format: required_field(json, path, "format"),
    exists: required_field(json, path, "exists"),
    content: required_field(json, path, "content"),
    writable: required_field(json, path, "writable"),
    active_in_loader: required_field(json, path, "active_in_loader"),
    parse_error: optional_field(json, path, "parse_error"),
  }
}

///|
/// Request payload for `list_config_files`.
#derive(Eq, Debug)
pub(all) struct ListConfigFilesRequest {
  workspace : WorkspaceRef?
}

///|
pub impl ToJson for ListConfigFilesRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ListConfigFilesRequest with fn from_json(json, path) {
  { workspace: optional_field(json, path, "workspace"), }
}

///|
/// Request payload for `save_config_file`.
#derive(Eq, Debug)
pub(all) struct SaveConfigFileRequest {
  workspace : WorkspaceRef?
  scope : ConfigFileScope
  content : String
}

///|
pub impl ToJson for SaveConfigFileRequest with fn to_json(self) {
  let obj : Map[String, Json] = {
    "scope": self.scope.to_json(),
    "content": Json::string(self.content),
  }
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for SaveConfigFileRequest with fn from_json(json, path) {
  {
    workspace: optional_field(json, path, "workspace"),
    scope: required_field(json, path, "scope"),
    content: required_field(json, path, "content"),
  }
}

///|
/// Snapshot of all resolved configuration files across scopes plus effective UI config.
#derive(Eq, Debug)
pub(all) struct WorkspaceConfigFiles {
  entries : ReadOnlyArray[ConfigFileEntry]
  effective_ui : WorkspaceUiConfig
}

///|
pub impl ToJson for WorkspaceConfigFiles with fn to_json(self) {
  Json::object({
    "entries": Json::array(self.entries.iter().map(e => e.to_json()).collect()),
    "effective_ui": self.effective_ui.to_json(),
  })
}

///|
pub impl @json.FromJson for WorkspaceConfigFiles with fn from_json(json, path) {
  let entries : Array[ConfigFileEntry] = required_field(json, path, "entries")
  {
    entries: ReadOnlyArray::from_array(entries),
    effective_ui: required_field(json, path, "effective_ui"),
  }
}

///|
pub extend ConfigFileScope with Eq::{not_equal, equal}

///|
pub extend ConfigFileScope with @debug.Debug::{to_repr}

///|
pub extend ConfigFileScope with ToJson::{to_json}

///|
pub extend ConfigFileScope with @json.FromJson::{from_json}

///|
pub extend ConfigFileFormat with Eq::{not_equal, equal}

///|
pub extend ConfigFileFormat with @debug.Debug::{to_repr}

///|
pub extend ConfigFileFormat with ToJson::{to_json}

///|
pub extend ConfigFileFormat with @json.FromJson::{from_json}

///|
pub extend ConfigFileEntry with Eq::{not_equal, equal}

///|
pub extend ConfigFileEntry with @debug.Debug::{to_repr}

///|
pub extend ConfigFileEntry with ToJson::{to_json}

///|
pub extend ConfigFileEntry with @json.FromJson::{from_json}

///|
pub extend ListConfigFilesRequest with Eq::{not_equal, equal}

///|
pub extend ListConfigFilesRequest with @debug.Debug::{to_repr}

///|
pub extend ListConfigFilesRequest with ToJson::{to_json}

///|
pub extend ListConfigFilesRequest with @json.FromJson::{from_json}

///|
pub extend SaveConfigFileRequest with Eq::{not_equal, equal}

///|
pub extend SaveConfigFileRequest with @debug.Debug::{to_repr}

///|
pub extend SaveConfigFileRequest with ToJson::{to_json}

///|
pub extend SaveConfigFileRequest with @json.FromJson::{from_json}

///|
pub extend WorkspaceConfigFiles with Eq::{not_equal, equal}

///|
pub extend WorkspaceConfigFiles with @debug.Debug::{to_repr}

///|
pub extend WorkspaceConfigFiles with ToJson::{to_json}

///|
pub extend WorkspaceConfigFiles with @json.FromJson::{from_json}
