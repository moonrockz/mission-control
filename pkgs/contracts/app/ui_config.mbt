///|
/// Target workbench dock slot for a configurable dockable panel.
#derive(Eq, Debug)
pub(all) enum DockSlot {
  /// Inner left navigation pane beside the Primary Sidebar.
  Navigation
  /// Inner right inspector pane beside the Main Canvas.
  Inspector
  /// Outer right secondary sidebar.
  Secondary
}

///|
/// All supported dock slots in left-to-right workbench order.
pub fn DockSlot::all() -> ReadOnlyArray[DockSlot] {
  [Navigation, Inspector, Secondary]
}

///|
/// Canonical wire and TOML string name for a `DockSlot`.
pub fn DockSlot::wire_name(self : DockSlot) -> String {
  match self {
    Navigation => "navigation"
    Inspector => "inspector"
    Secondary => "secondary"
  }
}

///|
/// Parses a canonical wire/TOML string into a `DockSlot`.
pub fn DockSlot::of_wire_name(text : String) -> DockSlot? {
  match text {
    "navigation" => Some(Navigation)
    "inspector" => Some(Inspector)
    "secondary" => Some(Secondary)
    _ => None
  }
}

///|
/// Human-readable slot name for Settings pickers and tooltips.
pub fn DockSlot::label(self : DockSlot) -> String {
  match self {
    Navigation => "Navigation Pane"
    Inspector => "Inspector"
    Secondary => "Secondary Sidebar"
  }
}

///|
/// Short 1-2 word slot name for compact badges and tabs.
pub fn DockSlot::short_label(self : DockSlot) -> String {
  match self {
    Navigation => "Nav Pane"
    Inspector => "Inspector"
    Secondary => "Secondary"
  }
}

///|
/// Short plain-English description of where a dock slot sits in the workbench.
pub fn DockSlot::description(self : DockSlot) -> String {
  match self {
    Navigation => "Inner left pane beside the Primary Sidebar."
    Inspector => "Inner right pane beside the Main Canvas."
    Secondary => "Outer right sidebar at the far edge of the workbench."
  }
}

///|
/// Maps a `DockSlot` back to the legacy `NavPanelPlacement` representation.
pub fn DockSlot::to_nav_panel(self : DockSlot) -> NavPanelPlacement {
  match self {
    Navigation => LeftNav
    Inspector => RightNav
    Secondary => RightSecondary
  }
}

///|
fn DockSlot::json_name(self : DockSlot) -> String {
  match self {
    Navigation => "Navigation"
    Inspector => "Inspector"
    Secondary => "Secondary"
  }
}

///|
pub impl ToJson for DockSlot with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for DockSlot with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Navigation, Inspector, Secondary],
    DockSlot::json_name,
  )
}

///|
/// Per-panel dock slot assignments configured under `[ui.panels]`.
#derive(Eq, Debug)
pub(all) struct PanelDockConfig {
  /// Default slot for perspective navigation panels (`Specs`, `Packet`, `Docs`, `Dictionary`).
  navigation : DockSlot
  /// Default slot for contextual inspector panels (`Metadata`, `Links`, `Audit`, `Review`).
  inspector : DockSlot
  /// Default slot for the shell-level `Project` panel.
  project : DockSlot
}

///|
/// Default workbench dock assignments (`navigation`, `inspector`, `secondary`).
pub fn PanelDockConfig::default() -> PanelDockConfig {
  { navigation: Navigation, inspector: Inspector, project: Secondary, }
}

///|
pub impl ToJson for PanelDockConfig with fn to_json(self) {
  Json::object({
    "navigation": self.navigation.to_json(),
    "inspector": self.inspector.to_json(),
    "project": self.project.to_json(),
  })
}

///|
pub impl @json.FromJson for PanelDockConfig with fn from_json(json, path) {
  {
    navigation: required_field(json, path, "navigation"),
    inspector: required_field(json, path, "inspector"),
    project: required_field(json, path, "project"),
  }
}

///|
/// Optional per-panel dock overrides found in one configuration layer.
#derive(Eq, Debug)
pub(all) struct PartialPanelDockConfig {
  navigation : DockSlot?
  inspector : DockSlot?
  project : DockSlot?
}

///|
/// Empty partial override set (no panel keys set in this layer).
pub fn PartialPanelDockConfig::empty() -> PartialPanelDockConfig {
  { navigation: None, inspector: None, project: None, }
}

///|
/// True when no panel slot is configured in this layer.
pub fn PartialPanelDockConfig::is_empty(self : PartialPanelDockConfig) -> Bool {
  self.navigation is None && self.inspector is None && self.project is None
}

///|
/// Overlays any present fields from `self` on top of `base`.
pub fn PartialPanelDockConfig::apply_to(
  self : PartialPanelDockConfig,
  base : PanelDockConfig,
) -> PanelDockConfig {
  {
    navigation: self.navigation.unwrap_or(base.navigation),
    inspector: self.inspector.unwrap_or(base.inspector),
    project: self.project.unwrap_or(base.project),
  }
}

///|
/// Merges a higher-precedence partial config on top of `self`.
pub fn PartialPanelDockConfig::merge(
  self : PartialPanelDockConfig,
  higher : PartialPanelDockConfig,
) -> PartialPanelDockConfig {
  {
    navigation: match higher.navigation {
      Some(v) => Some(v)
      None => self.navigation
    },
    inspector: match higher.inspector {
      Some(v) => Some(v)
      None => self.inspector
    },
    project: match higher.project {
      Some(v) => Some(v)
      None => self.project
    },
  }
}

///|
pub impl ToJson for PartialPanelDockConfig with fn to_json(self) {
  let obj : Map[String, Json] = Map([])
  if self.navigation is Some(v) {
    obj["navigation"] = v.to_json()
  }
  if self.inspector is Some(v) {
    obj["inspector"] = v.to_json()
  }
  if self.project is Some(v) {
    obj["project"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for PartialPanelDockConfig with fn from_json(json, path) {
  {
    navigation: optional_field(json, path, "navigation"),
    inspector: optional_field(json, path, "inspector"),
    project: optional_field(json, path, "project"),
  }
}

///|
/// Layout placement of the workbench navigation/project panel (`mc-secondary-sidebar`).
#derive(Eq, Debug)
pub(all) enum NavPanelPlacement {
  /// Internal navigation bar docked just to the right of the primary sidebar (default).
  LeftNav
  /// Internal navigation bar docked to the right of the main canvas, inside any companion panel.
  RightNav
  /// Secondary panel docked at the far right edge, outside any companion panel.
  RightSecondary
}

///|
/// Converts a legacy `NavPanelPlacement` to the corresponding `DockSlot`.
pub fn NavPanelPlacement::to_dock_slot(self : NavPanelPlacement) -> DockSlot {
  match self {
    LeftNav => Navigation
    RightNav => Inspector
    RightSecondary => Secondary
  }
}

///|
/// Default navigation panel placement (`LeftNav`).
pub fn NavPanelPlacement::default() -> NavPanelPlacement {
  LeftNav
}

///|
/// All supported navigation panel placements in display order.
pub fn NavPanelPlacement::all() -> ReadOnlyArray[NavPanelPlacement] {
  [LeftNav, RightNav, RightSecondary]
}

///|
/// Canonical wire and configuration string value for a `NavPanelPlacement`.
pub fn NavPanelPlacement::wire_name(self : NavPanelPlacement) -> String {
  match self {
    LeftNav => "left-nav"
    RightNav => "right-nav"
    RightSecondary => "right-secondary"
  }
}

///|
/// Parses a canonical wire/config string into a `NavPanelPlacement`.
pub fn NavPanelPlacement::of_wire_name(text : String) -> NavPanelPlacement? {
  match text {
    "left-nav" => Some(LeftNav)
    "right-nav" => Some(RightNav)
    "right-secondary" => Some(RightSecondary)
    _ => None
  }
}

///|
/// Human-readable short label for UI pickers.
pub fn NavPanelPlacement::label(self : NavPanelPlacement) -> String {
  match self {
    LeftNav => "Left Internal Nav"
    RightNav => "Right Internal Nav"
    RightSecondary => "Right Secondary"
  }
}

///|
/// Short plain-English description of how this placement docks the panel.
pub fn NavPanelPlacement::description(self : NavPanelPlacement) -> String {
  match self {
    LeftNav =>
      "Internal navigation bar immediately to the right of the primary sidebar."
    RightNav =>
      "Internal navigation bar to the right of the canvas, inside companion panels."
    RightSecondary =>
      "Secondary panel docked on the far right edge, outside companion panels."
  }
}

///|
fn NavPanelPlacement::json_name(self : NavPanelPlacement) -> String {
  match self {
    LeftNav => "LeftNav"
    RightNav => "RightNav"
    RightSecondary => "RightSecondary"
  }
}

///|
pub impl ToJson for NavPanelPlacement with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for NavPanelPlacement with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [LeftNav, RightNav, RightSecondary],
    NavPanelPlacement::json_name,
  )
}

///|
/// Target configuration scope where a UI layout preference can be persisted.
#derive(Eq, Debug)
pub(all) enum UiConfigScope {
  /// Local workspace configuration (`mission-control.local.toml` when present, otherwise `mission-control.toml`).
  LocalProject
  /// User-level configuration file (`<user_config_dir>/mission-control.toml`).
  User
  /// Global system-wide configuration file (`<system_config_dir>/mission-control.toml`).
  Global
}

///|
/// All writable UI configuration scopes in precedence order (highest to lowest).
pub fn UiConfigScope::all() -> ReadOnlyArray[UiConfigScope] {
  [LocalProject, User, Global]
}

///|
/// Canonical wire string name for a `UiConfigScope`.
pub fn UiConfigScope::wire_name(self : UiConfigScope) -> String {
  match self {
    LocalProject => "local-project"
    User => "user"
    Global => "global"
  }
}

///|
/// Parses a canonical wire string into a `UiConfigScope`.
pub fn UiConfigScope::of_wire_name(text : String) -> UiConfigScope? {
  match text {
    "local-project" => Some(LocalProject)
    "user" => Some(User)
    "global" => Some(Global)
    _ => None
  }
}

///|
/// Human-readable label for a UI configuration scope.
pub fn UiConfigScope::label(self : UiConfigScope) -> String {
  match self {
    LocalProject => "Local Project"
    User => "User"
    Global => "Global (System)"
  }
}

///|
/// Short plain-English description of what a scope affects.
pub fn UiConfigScope::description(self : UiConfigScope) -> String {
  match self {
    LocalProject =>
      "Applies to this workspace (updates mission-control.local.toml if present, otherwise mission-control.toml)."
    User =>
      "Applies across your projects unless overridden by a project or local file."
    Global =>
      "System-wide default for all users on this machine (may require elevated permissions)."
  }
}

///|
fn UiConfigScope::json_name(self : UiConfigScope) -> String {
  match self {
    LocalProject => "LocalProject"
    User => "User"
    Global => "Global"
  }
}

///|
pub impl ToJson for UiConfigScope with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for UiConfigScope with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [LocalProject, User, Global],
    UiConfigScope::json_name,
  )
}

///|
/// Provenance layer that supplied the effective UI configuration value.
#derive(Eq, Debug)
pub(all) enum UiConfigSourceKind {
  /// No configuration file or variable set the key; built-in default applies.
  Default
  /// Loaded from the global system configuration file.
  GlobalFile
  /// Loaded from the user configuration file.
  UserFile
  /// Loaded from the shared workspace `mission-control.{toml,yaml,yml}` file.
  ProjectFile
  /// Loaded from the local workspace override `mission-control.local.{toml,yaml,yml}`.
  LocalProjectFile
  /// Overridden by the `MISSION_CONTROL__UI__NAV_PANEL` environment variable.
  Environment
}

///|
/// Canonical wire string name for a `UiConfigSourceKind`.
pub fn UiConfigSourceKind::wire_name(self : UiConfigSourceKind) -> String {
  match self {
    Default => "default"
    GlobalFile => "global"
    UserFile => "user"
    ProjectFile => "project"
    LocalProjectFile => "local-project"
    Environment => "env"
  }
}

///|
/// Human-readable label for a provenance layer.
pub fn UiConfigSourceKind::label(self : UiConfigSourceKind) -> String {
  match self {
    Default => "Default"
    GlobalFile => "Global (System)"
    UserFile => "User"
    ProjectFile => "Project"
    LocalProjectFile => "Local Project"
    Environment => "Environment"
  }
}

///|
fn UiConfigSourceKind::json_name(self : UiConfigSourceKind) -> String {
  match self {
    Default => "Default"
    GlobalFile => "GlobalFile"
    UserFile => "UserFile"
    ProjectFile => "ProjectFile"
    LocalProjectFile => "LocalProjectFile"
    Environment => "Environment"
  }
}

///|
pub impl ToJson for UiConfigSourceKind with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for UiConfigSourceKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Default, GlobalFile, UserFile, ProjectFile, LocalProjectFile, Environment],
    UiConfigSourceKind::json_name,
  )
}

///|
/// Data Dictionary display preferences configured under `[ui.dictionary]`.
#derive(Eq, Debug)
pub(all) struct DictionaryDisplayConfig {
  /// Whether Mission Control's built-in intrinsic vocabulary graph is displayed
  /// in Knowledge → Data Dictionary and Command Palette `@` symbol search.
  show_intrinsic : Bool
}

///|
/// Default dictionary display preferences (`show_intrinsic = false`).
pub fn DictionaryDisplayConfig::default() -> DictionaryDisplayConfig {
  { show_intrinsic: false, }
}

///|
pub impl ToJson for DictionaryDisplayConfig with fn to_json(self) {
  Json::object({ "show_intrinsic": Json::boolean(self.show_intrinsic) })
}

///|
pub impl @json.FromJson for DictionaryDisplayConfig with fn from_json(
  json,
  path,
) {
  { show_intrinsic: required_field(json, path, "show_intrinsic"), }
}

///|
/// Optional Data Dictionary display overrides found in one configuration layer.
#derive(Eq, Debug)
pub(all) struct PartialDictionaryDisplayConfig {
  show_intrinsic : Bool?
}

///|
/// Empty partial dictionary display override set.
pub fn PartialDictionaryDisplayConfig::empty() -> PartialDictionaryDisplayConfig {
  { show_intrinsic: None, }
}

///|
/// True when no dictionary display key is configured in this layer.
pub fn PartialDictionaryDisplayConfig::is_empty(
  self : PartialDictionaryDisplayConfig,
) -> Bool {
  self.show_intrinsic is None
}

///|
/// Overlays any present fields from `self` on top of `base`.
pub fn PartialDictionaryDisplayConfig::apply_to(
  self : PartialDictionaryDisplayConfig,
  base : DictionaryDisplayConfig,
) -> DictionaryDisplayConfig {
  { show_intrinsic: self.show_intrinsic.unwrap_or(base.show_intrinsic), }
}

///|
/// Merges a higher-precedence partial override on top of `self`.
pub fn PartialDictionaryDisplayConfig::merge(
  self : PartialDictionaryDisplayConfig,
  higher : PartialDictionaryDisplayConfig,
) -> PartialDictionaryDisplayConfig {
  {
    show_intrinsic: match higher.show_intrinsic {
      Some(v) => Some(v)
      None => self.show_intrinsic
    },
  }
}

///|
pub impl ToJson for PartialDictionaryDisplayConfig with fn to_json(self) {
  let obj : Map[String, Json] = Map([])
  if self.show_intrinsic is Some(v) {
    obj["show_intrinsic"] = Json::boolean(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for PartialDictionaryDisplayConfig with fn from_json(
  json,
  path,
) {
  { show_intrinsic: optional_field(json, path, "show_intrinsic"), }
}

///|
/// Resolved target file and currently configured value for one writable scope.
#derive(Eq, Debug)
pub(all) struct UiConfigScopeInfo {
  scope : UiConfigScope
  /// Resolved TOML file path that saving to this scope will create or update.
  target_path : String?
  /// Value of `ui.nav_panel` configured at this scope, if any.
  configured_nav_panel : NavPanelPlacement?
  /// Per-panel `[ui.panels]` overrides configured at this scope, if any.
  configured_panels : PartialPanelDockConfig?
  /// Data Dictionary `[ui.dictionary]` overrides configured at this scope, if any.
  configured_dictionary : PartialDictionaryDisplayConfig?
  /// Actual loaded file in this scope (may be `.yaml`/`.yml` or `.toml`), if any.
  active_origin : ConfigOrigin?
  /// Whether this scope currently has a resolvable write target.
  writable : Bool
}

///|
pub impl ToJson for UiConfigScopeInfo with fn to_json(self) {
  let obj : Map[String, Json] = {
    "scope": self.scope.to_json(),
    "writable": Json::boolean(self.writable),
  }
  if self.target_path is Some(path) {
    obj["target_path"] = Json::string(path)
  }
  if self.configured_nav_panel is Some(placement) {
    obj["configured_nav_panel"] = placement.to_json()
  }
  if self.configured_panels is Some(panels) {
    obj["configured_panels"] = panels.to_json()
  }
  if self.configured_dictionary is Some(dictionary) {
    obj["configured_dictionary"] = dictionary.to_json()
  }
  if self.active_origin is Some(origin) {
    obj["active_origin"] = origin.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for UiConfigScopeInfo with fn from_json(json, path) {
  {
    scope: required_field(json, path, "scope"),
    target_path: optional_field(json, path, "target_path"),
    configured_nav_panel: optional_field(json, path, "configured_nav_panel"),
    configured_panels: optional_field(json, path, "configured_panels"),
    configured_dictionary: optional_field(json, path, "configured_dictionary"),
    active_origin: optional_field(json, path, "active_origin"),
    writable: required_field(json, path, "writable"),
  }
}

///|
/// Request payload for `get_ui_config`. `workspace` is optional so user/global
/// layout settings can still be inspected when no project workspace is open.
#derive(Eq, Debug)
pub(all) struct UiConfigRequest {
  workspace : WorkspaceRef?
}

///|
pub impl ToJson for UiConfigRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([])
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for UiConfigRequest with fn from_json(json, path) {
  { workspace: optional_field(json, path, "workspace"), }
}

///|
/// Request payload for `save_ui_config`. Layout (`nav_panel` / `panels`) and
/// Data Dictionary (`dictionary`) sections can be saved independently so saving
/// `[ui.dictionary]` writes no layout keys.
#derive(Eq, Debug)
pub(all) struct SaveUiConfigRequest {
  /// Active workspace (required when `scope` is `LocalProject`).
  workspace : WorkspaceRef?
  /// Scope to save into (`LocalProject`, `User`, or `Global`).
  scope : UiConfigScope
  /// Optional navigation panel placement value (legacy `[ui] nav_panel` compatibility).
  nav_panel : NavPanelPlacement?
  /// Optional full per-panel dock placement values to persist under `[ui.panels]`.
  panels : PanelDockConfig?
  /// Optional Data Dictionary display preferences to persist under `[ui.dictionary]`.
  dictionary : PartialDictionaryDisplayConfig?
}

///|
pub impl ToJson for SaveUiConfigRequest with fn to_json(self) {
  let obj : Map[String, Json] = { "scope": self.scope.to_json() }
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  if self.nav_panel is Some(nav_panel) {
    obj["nav_panel"] = nav_panel.to_json()
  }
  if self.panels is Some(panels) {
    obj["panels"] = panels.to_json()
  }
  if self.dictionary is Some(dictionary) {
    obj["dictionary"] = dictionary.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for SaveUiConfigRequest with fn from_json(json, path) {
  let nav_panel : NavPanelPlacement? = optional_field(json, path, "nav_panel")
  let panels : PanelDockConfig? = optional_field(json, path, "panels")
  let dictionary : PartialDictionaryDisplayConfig? = optional_field(
    json, path, "dictionary",
  )
  let has_dictionary = match dictionary {
    Some(d) => !d.is_empty()
    None => false
  }
  guard nav_panel is Some(_) || panels is Some(_) || has_dictionary else {
    raise path.error(
      "SaveUiConfigRequest requires at least one of nav_panel, panels, or dictionary",
    )
  }
  {
    workspace: optional_field(json, path, "workspace"),
    scope: required_field(json, path, "scope"),
    nav_panel,
    panels,
    dictionary,
  }
}

///|
/// Effective UI layout and Data Dictionary configuration resolved through
/// `moon-lander-config` conventions, together with provenance and writable
/// scope targets.
#derive(Eq, Debug)
pub(all) struct WorkspaceUiConfig {
  /// Effective navigation panel placement (derived from `panels.navigation`).
  nav_panel : NavPanelPlacement
  /// Effective per-panel dock assignments after full layer precedence.
  panels : PanelDockConfig
  /// Which configuration layer supplied the highest-precedence UI dock value.
  source_kind : UiConfigSourceKind
  /// Exact file path or environment variable name that supplied the effective dock value.
  source_origin : ConfigOrigin?
  /// Effective Data Dictionary display preferences after full layer precedence.
  dictionary : DictionaryDisplayConfig
  /// Which configuration layer supplied the effective `[ui.dictionary]` value.
  dictionary_source_kind : UiConfigSourceKind
  /// Exact file path or environment variable name that supplied `[ui.dictionary]`.
  dictionary_source_origin : ConfigOrigin?
  /// Per-scope status (`LocalProject`, `User`, `Global`).
  scopes : ReadOnlyArray[UiConfigScopeInfo]
  /// Any parse or invalid-value problems encountered while loading config files.
  problems : ReadOnlyArray[SourceProblem]
}

///|
pub impl ToJson for WorkspaceUiConfig with fn to_json(self) {
  let obj : Map[String, Json] = {
    "nav_panel": self.nav_panel.to_json(),
    "panels": self.panels.to_json(),
    "source_kind": self.source_kind.to_json(),
    "dictionary": self.dictionary.to_json(),
    "dictionary_source_kind": self.dictionary_source_kind.to_json(),
    "scopes": Json::array(self.scopes.iter().map(s => s.to_json()).collect()),
    "problems": Json::array(
      self.problems.iter().map(p => p.to_json()).collect(),
    ),
  }
  if self.source_origin is Some(origin) {
    obj["source_origin"] = origin.to_json()
  }
  if self.dictionary_source_origin is Some(origin) {
    obj["dictionary_source_origin"] = origin.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WorkspaceUiConfig with fn from_json(json, path) {
  let nav_panel : NavPanelPlacement = required_field(json, path, "nav_panel")
  let panels : PanelDockConfig = match
    (optional_field(json, path, "panels") : PanelDockConfig?) {
    Some(p) => p
    None =>
      {
        navigation: nav_panel.to_dock_slot(),
        inspector: Inspector,
        project: Secondary,
      }
  }
  let dictionary : DictionaryDisplayConfig = match
    (optional_field(json, path, "dictionary") : DictionaryDisplayConfig?) {
    Some(d) => d
    None => DictionaryDisplayConfig::default()
  }
  let dictionary_source_kind : UiConfigSourceKind = match
    (optional_field(json, path, "dictionary_source_kind") : UiConfigSourceKind?) {
    Some(k) => k
    None => Default
  }
  let scopes : Array[UiConfigScopeInfo] = required_field(json, path, "scopes")
  let problems : Array[SourceProblem] = required_field(json, path, "problems")
  {
    nav_panel,
    panels,
    source_kind: required_field(json, path, "source_kind"),
    source_origin: optional_field(json, path, "source_origin"),
    dictionary,
    dictionary_source_kind,
    dictionary_source_origin: optional_field(
      json, path, "dictionary_source_origin",
    ),
    scopes: ReadOnlyArray::from_array(scopes),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
pub extend DockSlot with Eq::{not_equal, equal}

///|
pub extend DockSlot with @debug.Debug::{to_repr}

///|
pub extend DockSlot with ToJson::{to_json}

///|
pub extend DockSlot with @json.FromJson::{from_json}

///|
pub extend PanelDockConfig with Eq::{not_equal, equal}

///|
pub extend PanelDockConfig with @debug.Debug::{to_repr}

///|
pub extend PanelDockConfig with ToJson::{to_json}

///|
pub extend PanelDockConfig with @json.FromJson::{from_json}

///|
pub extend PartialPanelDockConfig with Eq::{not_equal, equal}

///|
pub extend PartialPanelDockConfig with @debug.Debug::{to_repr}

///|
pub extend PartialPanelDockConfig with ToJson::{to_json}

///|
pub extend PartialPanelDockConfig with @json.FromJson::{from_json}

///|
pub extend NavPanelPlacement with Eq::{not_equal, equal}

///|
pub extend NavPanelPlacement with @debug.Debug::{to_repr}

///|
pub extend NavPanelPlacement with ToJson::{to_json}

///|
pub extend NavPanelPlacement with @json.FromJson::{from_json}

///|
pub extend UiConfigScope with Eq::{not_equal, equal}

///|
pub extend UiConfigScope with @debug.Debug::{to_repr}

///|
pub extend UiConfigScope with ToJson::{to_json}

///|
pub extend UiConfigScope with @json.FromJson::{from_json}

///|
pub extend UiConfigSourceKind with Eq::{not_equal, equal}

///|
pub extend UiConfigSourceKind with @debug.Debug::{to_repr}

///|
pub extend UiConfigSourceKind with ToJson::{to_json}

///|
pub extend UiConfigSourceKind with @json.FromJson::{from_json}

///|
pub extend DictionaryDisplayConfig with Eq::{not_equal, equal}

///|
pub extend DictionaryDisplayConfig with @debug.Debug::{to_repr}

///|
pub extend DictionaryDisplayConfig with ToJson::{to_json}

///|
pub extend DictionaryDisplayConfig with @json.FromJson::{from_json}

///|
pub extend PartialDictionaryDisplayConfig with Eq::{not_equal, equal}

///|
pub extend PartialDictionaryDisplayConfig with @debug.Debug::{to_repr}

///|
pub extend PartialDictionaryDisplayConfig with ToJson::{to_json}

///|
pub extend PartialDictionaryDisplayConfig with @json.FromJson::{from_json}

///|
pub extend UiConfigScopeInfo with Eq::{not_equal, equal}

///|
pub extend UiConfigScopeInfo with @debug.Debug::{to_repr}

///|
pub extend UiConfigScopeInfo with ToJson::{to_json}

///|
pub extend UiConfigScopeInfo with @json.FromJson::{from_json}

///|
pub extend UiConfigRequest with Eq::{not_equal, equal}

///|
pub extend UiConfigRequest with @debug.Debug::{to_repr}

///|
pub extend UiConfigRequest with ToJson::{to_json}

///|
pub extend UiConfigRequest with @json.FromJson::{from_json}

///|
pub extend SaveUiConfigRequest with Eq::{not_equal, equal}

///|
pub extend SaveUiConfigRequest with @debug.Debug::{to_repr}

///|
pub extend SaveUiConfigRequest with ToJson::{to_json}

///|
pub extend SaveUiConfigRequest with @json.FromJson::{from_json}

///|
pub extend WorkspaceUiConfig with Eq::{not_equal, equal}

///|
pub extend WorkspaceUiConfig with @debug.Debug::{to_repr}

///|
pub extend WorkspaceUiConfig with ToJson::{to_json}

///|
pub extend WorkspaceUiConfig with @json.FromJson::{from_json}
