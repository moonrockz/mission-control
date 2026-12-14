///|
/// Supported AI agent tools for Mission Control's factory skills bundle.
#derive(Eq, Debug)
pub(all) enum FactoryAgentId {
  Claude
  Codex
  Cursor
  GithubCopilot
  Gemini
  Grok
  Opencode
  Antigravity
  Muse
}

///|
/// All supported factory agent tools in canonical table order.
pub fn FactoryAgentId::all() -> ReadOnlyArray[FactoryAgentId] {
  [
    Claude,
    Codex,
    Cursor,
    GithubCopilot,
    Gemini,
    Grok,
    Opencode,
    Antigravity,
    Muse,
  ]
}

///|
/// Canonical wire and CLI identifier.
pub fn FactoryAgentId::id(self : FactoryAgentId) -> String {
  match self {
    Claude => "claude"
    Codex => "codex"
    Cursor => "cursor"
    GithubCopilot => "github-copilot"
    Gemini => "gemini"
    Grok => "grok"
    Opencode => "opencode"
    Antigravity => "antigravity"
    Muse => "muse"
  }
}

///|
/// Human-readable label shown in the Web UI and CLI.
pub fn FactoryAgentId::label(self : FactoryAgentId) -> String {
  match self {
    Claude => "Claude Code"
    Codex => "Codex"
    Cursor => "Cursor"
    GithubCopilot => "GitHub Copilot"
    Gemini => "Gemini CLI"
    Grok => "Grok Build"
    Opencode => "OpenCode"
    Antigravity => "Antigravity"
    Muse => "Muse"
  }
}

///|
/// Parse an agent identifier (`claude`, `codex`, etc.).
pub fn FactoryAgentId::parse(id : String) -> FactoryAgentId? {
  FactoryAgentId::all().iter().find_first(a => a.id() == id)
}

///|
fn FactoryAgentId::wire_name(self : FactoryAgentId) -> String {
  match self {
    Claude => "Claude"
    Codex => "Codex"
    GithubCopilot => "GithubCopilot"
    Cursor => "Cursor"
    Antigravity => "Antigravity"
    Gemini => "Gemini"
    Grok => "Grok"
    Opencode => "Opencode"
    Muse => "Muse"
  }
}

///|
pub impl ToJson for FactoryAgentId with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for FactoryAgentId with fn from_json(json, path) {
  case_of_name(json, path, FactoryAgentId::all()[:], FactoryAgentId::wire_name)
}

///|
/// Supported language profiles for the factory bundle.
#derive(Eq, Debug)
pub(all) enum FactoryProfileId {
  Moonbit
  Scala3SbtKyo
  Custom
}

///|
/// All supported language profiles in canonical order.
pub fn FactoryProfileId::all() -> ReadOnlyArray[FactoryProfileId] {
  [Moonbit, Scala3SbtKyo, Custom]
}

///|
/// Canonical wire and CLI identifier.
pub fn FactoryProfileId::id(self : FactoryProfileId) -> String {
  match self {
    Moonbit => "moonbit"
    Scala3SbtKyo => "scala3-sbt-kyo"
    Custom => "custom"
  }
}

///|
/// Human-readable label shown in the Web UI and CLI.
pub fn FactoryProfileId::label(self : FactoryProfileId) -> String {
  match self {
    Moonbit => "MoonBit"
    Scala3SbtKyo => "Scala 3 (sbt / Kyo)"
    Custom => "Custom (bring your own profile.md)"
  }
}

///|
/// Parse a profile identifier (`moonbit`, `scala3-sbt-kyo`, `custom`).
pub fn FactoryProfileId::parse(id : String) -> FactoryProfileId? {
  FactoryProfileId::all().iter().find_first(p => p.id() == id)
}

///|
fn FactoryProfileId::wire_name(self : FactoryProfileId) -> String {
  match self {
    Moonbit => "Moonbit"
    Scala3SbtKyo => "Scala3SbtKyo"
    Custom => "Custom"
  }
}

///|
pub impl ToJson for FactoryProfileId with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for FactoryProfileId with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    FactoryProfileId::all()[:],
    FactoryProfileId::wire_name,
  )
}

///|
/// Bundled OpenSpec schemas available during repository setup.
#derive(Eq, Debug)
pub(all) enum OpenSpecSchemaId {
  MoonrockzDesign
  HtmlDesign
}

///|
/// All bundled OpenSpec schemas in canonical order.
pub fn OpenSpecSchemaId::all() -> ReadOnlyArray[OpenSpecSchemaId] {
  [MoonrockzDesign, HtmlDesign]
}

///|
/// Canonical wire and CLI identifier.
pub fn OpenSpecSchemaId::id(self : OpenSpecSchemaId) -> String {
  match self {
    MoonrockzDesign => "moonrockz-design"
    HtmlDesign => "html-design"
  }
}

///|
/// Human-readable label shown in the Web UI and CLI.
pub fn OpenSpecSchemaId::label(self : OpenSpecSchemaId) -> String {
  match self {
    MoonrockzDesign => "moonrockz-design (Markdown)"
    HtmlDesign => "html-design (HTML)"
  }
}

///|
/// Parse an OpenSpec schema identifier.
pub fn OpenSpecSchemaId::parse(id : String) -> OpenSpecSchemaId? {
  OpenSpecSchemaId::all().iter().find_first(s => s.id() == id)
}

///|
fn OpenSpecSchemaId::wire_name(self : OpenSpecSchemaId) -> String {
  match self {
    MoonrockzDesign => "MoonrockzDesign"
    HtmlDesign => "HtmlDesign"
  }
}

///|
pub impl ToJson for OpenSpecSchemaId with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for OpenSpecSchemaId with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    OpenSpecSchemaId::all()[:],
    OpenSpecSchemaId::wire_name,
  )
}

///|
/// Planned file operation in a repository factory setup preview.
#derive(Eq, Debug)
pub(all) enum RepoFactoryChangeKind {
  AddFile
  ReplaceFile
  RemoveFile
}

///|
fn RepoFactoryChangeKind::key(self : RepoFactoryChangeKind) -> String {
  match self {
    AddFile => "AddFile"
    ReplaceFile => "ReplaceFile"
    RemoveFile => "RemoveFile"
  }
}

///|
pub impl ToJson for RepoFactoryChangeKind with fn to_json(self) {
  Json::string(self.key())
}

///|
pub impl @json.FromJson for RepoFactoryChangeKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [AddFile, ReplaceFile, RemoveFile][:],
    RepoFactoryChangeKind::key,
  )
}

///|
/// One file that a repository factory setup preview plans to create, update, or delete.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RepoFactoryFileChange {
  path : String
  kind : RepoFactoryChangeKind
}

///|
/// User selection for repository skills, software factory, OpenSpec, and `.gitattributes`.
#derive(Eq, Debug, ToJson)
pub(all) struct RepoFactorySelection {
  agents : ReadOnlyArray[FactoryAgentId]
  profile : FactoryProfileId
  openspec_schema : OpenSpecSchemaId?
  update_gitattributes : Bool
  run_openspec_init : Bool
}

///|
pub impl @json.FromJson for RepoFactorySelection with fn from_json(json, path) {
  {
    agents: ReadOnlyArray::from_array(required_field(json, path, "agents")),
    profile: required_field(json, path, "profile"),
    openspec_schema: optional_field(json, path, "openspec_schema"),
    update_gitattributes: required_field(json, path, "update_gitattributes"),
    run_openspec_init: required_field(json, path, "run_openspec_init"),
  }
}

///|
/// Server-computed review preview bound to a workspace and content digest.
#derive(Eq, Debug, ToJson)
pub(all) struct RepoFactoryPreview {
  target : WorkspaceRef
  selection : RepoFactorySelection
  changes : ReadOnlyArray[RepoFactoryFileChange]
  refusals : ReadOnlyArray[String]
  notes : ReadOnlyArray[String]
  digest : String
}

///|
pub impl @json.FromJson for RepoFactoryPreview with fn from_json(json, path) {
  {
    target: required_field(json, path, "target"),
    selection: required_field(json, path, "selection"),
    changes: ReadOnlyArray::from_array(required_field(json, path, "changes")),
    refusals: ReadOnlyArray::from_array(required_field(json, path, "refusals")),
    notes: ReadOnlyArray::from_array(required_field(json, path, "notes")),
    digest: required_field(json, path, "digest"),
  }
}

///|
/// Reviewed apply request bound to the workspace target and preview digest.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RepoFactoryApply {
  target : WorkspaceRef
  selection : RepoFactorySelection
  preview_digest : String
}

///|
/// Health of one repository setup component reported during guided setup.
#derive(Eq, Debug)
pub(all) enum RepoFactoryBundleState {
  NotInstalled
  Healthy(String)
  Outdated(String)
  NeedsAttention(ReadOnlyArray[String])
}

///|
pub impl ToJson for RepoFactoryBundleState with fn to_json(self) {
  match self {
    NotInstalled => Json::string("NotInstalled")
    Healthy(summary) => union_variant("Healthy", Json::string(summary))
    Outdated(summary) => union_variant("Outdated", Json::string(summary))
    NeedsAttention(problems) =>
      union_variant("NeedsAttention", ToJson::to_json(problems))
  }
}

///|
pub impl @json.FromJson for RepoFactoryBundleState with fn from_json(json, path) {
  if json is String("NotInstalled") {
    return NotInstalled
  }
  let (key, value) = expect_union_object(json, path)
  match key {
    "Healthy" => Healthy(@json.from_json(value, path~))
    "Outdated" => Outdated(@json.from_json(value, path~))
    "NeedsAttention" => {
      let arr : Array[String] = @json.from_json(value, path~)
      NeedsAttention(ReadOnlyArray::from_array(arr))
    }
    _ => raise path.error("Unknown RepoFactoryBundleState")
  }
}

///|
/// Read-only status of a repository's skills, factory bundle, OpenSpec schema,
/// and `.gitattributes` LF rules.
#derive(Eq, Debug, ToJson)
pub(all) struct RepoFactoryStatus {
  factory : RepoFactoryBundleState
  agents : ReadOnlyArray[FactoryAgentId]
  profile : FactoryProfileId?
  openspec : RepoFactoryBundleState
  openspec_schema : OpenSpecSchemaId?
  gitattributes : RepoFactoryBundleState
}

///|
pub impl @json.FromJson for RepoFactoryStatus with fn from_json(json, path) {
  {
    factory: required_field(json, path, "factory"),
    agents: ReadOnlyArray::from_array(required_field(json, path, "agents")),
    profile: optional_field(json, path, "profile"),
    openspec: required_field(json, path, "openspec"),
    openspec_schema: optional_field(json, path, "openspec_schema"),
    gitattributes: required_field(json, path, "gitattributes"),
  }
}
