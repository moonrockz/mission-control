///|
let workspace_urn_prefix : String = "urn:mc:ws:"

///|
/// Raised when a text is not a workspace URN identifier.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror WorkspaceIdError {
  /// The text, and the first rule that it breaks.
  InvalidWorkspaceId(text~ : String, rule~ : UrnRule)
}

///|
/// The deterministic RFC 8141 URN identifier of a workspace: `urn:mc:ws:<nss>`.
#derive(Eq, Compare, Hash, Debug)
struct WorkspaceId {
  urn : String
}

///|
/// Parses a workspace URN identifier (`urn:mc:ws:<nss>`).
pub fn WorkspaceId::WorkspaceId(
  text : String,
) -> WorkspaceId raise WorkspaceIdError {
  match check_urn(text, workspace_urn_prefix) {
    Some(rule) => raise InvalidWorkspaceId(text~, rule~)
    None => { urn: text, }
  }
}

///|
/// The full URN string, such as `urn:mc:ws:payments-billing-e5f60718`.
pub fn WorkspaceId::to_string(self : WorkspaceId) -> String {
  self.urn
}

///|
/// The short namespace-specific suffix after `urn:mc:ws:`, such as
/// `payments-billing-e5f60718`.
pub fn WorkspaceId::short_id(self : WorkspaceId) -> String {
  match self.urn.strip_prefix(workspace_urn_prefix) {
    Some(nss) => nss.to_owned()
    None => self.urn
  }
}

///|
pub impl Show for WorkspaceId with fn output(self, logger) {
  logger.write_string(self.urn)
}

///|
pub impl ToJson for WorkspaceId with fn to_json(self) {
  Json::string(self.urn)
}

///|
pub impl @json.FromJson for WorkspaceId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WorkspaceId::WorkspaceId(text) catch {
    InvalidWorkspaceId(text~, rule~) => {
      let problem = rule.problem_text(workspace_urn_prefix)
      raise path.error("the workspace ID \"\{text}\" \{problem}")
    }
  }
}

///|
/// A rule of a VCS backend identifier.
#derive(Eq, Debug)
pub(all) enum BackendIdRule {
  /// The identifier does not have 1 to 64 characters.
  Length
  /// The first character is not a lower-case letter or digit.
  FirstCharacter
  /// A character is not a lower-case letter, a digit or a hyphen.
  Characters
}

///|
fn BackendIdRule::json_name(self : BackendIdRule) -> String {
  match self {
    Length => "length"
    FirstCharacter => "first_character"
    Characters => "characters"
  }
}

///|
pub impl ToJson for BackendIdRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for BackendIdRule with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Length, FirstCharacter, Characters],
    BackendIdRule::json_name,
  )
}

///|
/// Raised when a text is not a VCS backend identifier.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror BackendIdError {
  /// The text, and the first rule that it breaks.
  InvalidBackendId(text~ : String, rule~ : BackendIdRule)
}

///|
/// An open-ended VCS backend identifier, such as `folder`, `git`, or `jj`.
#derive(Eq, Compare, Hash, Debug)
struct BackendId {
  text : String
}

///|
/// Parses a backend identifier: 1 to 64 lower-case letters, digits and hyphens,
/// starting with a lower-case letter or digit.
pub fn BackendId::BackendId(text : String) -> BackendId raise BackendIdError {
  let length = text.iter().count()
  guard length >= 1 && length <= 64 else {
    raise InvalidBackendId(text~, rule=Length)
  }
  guard text.iter().head() is Some('a'..<='z' | '0'..<='9') else {
    raise InvalidBackendId(text~, rule=FirstCharacter)
  }
  guard text.iter().all(c => c is ('a'..<='z' | '0'..<='9' | '-')) else {
    raise InvalidBackendId(text~, rule=Characters)
  }
  { text, }
}

///|
/// The plain-folder backend identifier (`folder`).
pub fn BackendId::folder() -> BackendId {
  { text: "folder", }
}

///|
/// The Git backend identifier (`git`).
pub fn BackendId::git() -> BackendId {
  { text: "git", }
}

///|
/// The backend identifier text, such as `folder` or `git`.
pub fn BackendId::to_string(self : BackendId) -> String {
  self.text
}

///|
pub impl Show for BackendId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for BackendId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for BackendId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  BackendId::BackendId(text) catch {
    InvalidBackendId(text~, rule~) => {
      let problem = match rule {
        Length => "does not have 1 to 64 characters"
        FirstCharacter => "does not start with a lower-case letter or digit"
        Characters =>
          "has a character that is not a lower-case letter, a digit or a hyphen"
      }
      raise path.error("the backend ID \"\{text}\" \{problem}")
    }
  }
}

///|
/// Raised when a text is not a valid workspace name.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror WorkspaceNameError {
  /// The text, and the first rule that it breaks.
  InvalidWorkspaceName(text~ : String, rule~ : SingleLineRule)
}

///|
let max_workspace_name_len : Int32 = 120

///|
/// A single-line trimmed display name for a workspace (1 to 120 characters).
#derive(Eq, Compare, Hash, Debug)
struct WorkspaceName {
  text : String
}

///|
/// Parses a workspace name: 1 to 120 characters, trimmed, no control characters.
pub fn WorkspaceName::WorkspaceName(
  text : String,
) -> WorkspaceName raise WorkspaceNameError {
  match check_single_line(text, max_workspace_name_len) {
    Some(rule) => raise InvalidWorkspaceName(text~, rule~)
    None => { text, }
  }
}

///|
/// The single-line workspace display name text.
pub fn WorkspaceName::to_string(self : WorkspaceName) -> String {
  self.text
}

///|
pub impl Show for WorkspaceName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for WorkspaceName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WorkspaceName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WorkspaceName::WorkspaceName(text) catch {
    InvalidWorkspaceName(text~, rule~) => {
      let problem = rule.problem_text(max_workspace_name_len)
      raise path.error("the workspace name \"\{text}\" \{problem}")
    }
  }
}

///|
/// A rule of a VCS line (branch or bookmark) name.
#derive(Eq, Debug)
pub(all) enum LineNameRule {
  /// The text is empty.
  Empty
  /// The text has more than 255 characters.
  TooLong
  /// The text contains whitespace or a control character.
  WhitespaceOrControl
}

///|
fn LineNameRule::json_name(self : LineNameRule) -> String {
  match self {
    Empty => "empty"
    TooLong => "too_long"
    WhitespaceOrControl => "whitespace_or_control"
  }
}

///|
pub impl ToJson for LineNameRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for LineNameRule with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Empty, TooLong, WhitespaceOrControl],
    LineNameRule::json_name,
  )
}

///|
/// Raised when a text is not a valid VCS line name.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror LineNameError {
  /// The text, and the first rule that it breaks.
  InvalidLineName(text~ : String, rule~ : LineNameRule)
}

///|
let max_line_name_len : Int32 = 255

///|
/// A VCS branch or bookmark name (1 to 255 characters, no whitespace or control
/// characters).
#derive(Eq, Compare, Hash, Debug)
struct LineName {
  text : String
}

///|
/// Parses a VCS line name (branch or bookmark).
pub fn LineName::LineName(text : String) -> LineName raise LineNameError {
  let mut count = 0
  for c in text {
    let code = c.to_int()
    if code <= 0x20 || code == 0x7f {
      raise InvalidLineName(text~, rule=WhitespaceOrControl)
    }
    count += 1
  }
  guard count >= 1 else { raise InvalidLineName(text~, rule=Empty) }
  guard count <= max_line_name_len else {
    raise InvalidLineName(text~, rule=TooLong)
  }
  { text, }
}

///|
/// The VCS branch or bookmark name text.
pub fn LineName::to_string(self : LineName) -> String {
  self.text
}

///|
pub impl Show for LineName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for LineName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for LineName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  LineName::LineName(text) catch {
    InvalidLineName(text~, rule~) => {
      let problem = match rule {
        Empty => "is empty"
        TooLong => "has more than \{max_line_name_len} characters"
        WhitespaceOrControl => "has whitespace or a control character"
      }
      raise path.error("the line name \"\{text}\" \{problem}")
    }
  }
}

///|
/// A rule of a VCS revision identifier (SHA-1 or SHA-256 commit digest).
#derive(Eq, Debug)
pub(all) enum RevisionIdRule {
  /// The text is not 40 or 64 characters long.
  Length
  /// A character is not a lower-case hexadecimal digit.
  Characters
}

///|
fn RevisionIdRule::json_name(self : RevisionIdRule) -> String {
  match self {
    Length => "length"
    Characters => "characters"
  }
}

///|
pub impl ToJson for RevisionIdRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for RevisionIdRule with fn from_json(json, path) {
  case_of_name(json, path, [Length, Characters], RevisionIdRule::json_name)
}

///|
/// Raised when a text is not a VCS revision identifier.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror RevisionIdError {
  /// The text, and the first rule that it breaks.
  InvalidRevisionId(text~ : String, rule~ : RevisionIdRule)
}

///|
/// A 40- or 64-character lower-case hexadecimal VCS revision identifier.
#derive(Eq, Compare, Hash, Debug)
struct RevisionId {
  text : String
}

///|
/// Parses a 40- or 64-character lower-case hexadecimal revision identifier.
pub fn RevisionId::RevisionId(
  text : String,
) -> RevisionId raise RevisionIdError {
  let length = text.iter().count()
  guard length == 40 || length == 64 else {
    raise InvalidRevisionId(text~, rule=Length)
  }
  guard text.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    raise InvalidRevisionId(text~, rule=Characters)
  }
  { text, }
}

///|
/// The full lower-case hexadecimal revision identifier text.
pub fn RevisionId::to_string(self : RevisionId) -> String {
  self.text
}

///|
/// The first 8 hexadecimal characters of the revision, for compact display.
pub fn RevisionId::short(self : RevisionId) -> String {
  self.text[0:8].to_owned()
}

///|
pub impl Show for RevisionId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for RevisionId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for RevisionId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  RevisionId::RevisionId(text) catch {
    InvalidRevisionId(text~, rule~) => {
      let problem = match rule {
        Length => "does not have 40 or 64 characters"
        Characters => "has a character that is not a lower-case hex digit"
      }
      raise path.error("the revision ID \"\{text}\" \{problem}")
    }
  }
}

///|
/// Exact history state of a workspace checkout.
#derive(Eq, Debug)
pub(all) enum Position {
  /// Plain folder with no VCS history.
  Unversioned
  /// Versioned workspace on a line with no commits yet.
  Unborn(line~ : LineName)
  /// Versioned workspace checked out on a named line at a revision.
  OnLine(line~ : LineName, revision~ : RevisionId)
  /// Versioned workspace detached directly at a revision.
  Detached(revision~ : RevisionId)
}

///|
pub impl ToJson for Position with fn to_json(self) {
  match self {
    Unversioned => Json::object({ "kind": Json::string("unversioned") })
    Unborn(line~) =>
      Json::object({ "kind": Json::string("unborn"), "line": line.to_json() })
    OnLine(line~, revision~) =>
      Json::object({
        "kind": Json::string("on_line"),
        "line": line.to_json(),
        "revision": revision.to_json(),
      })
    Detached(revision~) =>
      Json::object({
        "kind": Json::string("detached"),
        "revision": revision.to_json(),
      })
  }
}

///|
pub impl @json.FromJson for Position with fn from_json(json, path) {
  let kind : String = required_field(json, path, "kind")
  match kind {
    "unversioned" => Unversioned
    "unborn" => Unborn(line=required_field(json, path, "line"))
    "on_line" =>
      OnLine(
        line=required_field(json, path, "line"),
        revision=required_field(json, path, "revision"),
      )
    "detached" => Detached(revision=required_field(json, path, "revision"))
    _ =>
      raise path
        .add_key("kind")
        .error(
          "\"\{kind}\" is not one of: unversioned, unborn, on_line, detached",
        )
  }
}

///|
/// Wire DTO of one peer workspace under a project.
#derive(Eq, Debug, ToJson)
pub(all) struct Workspace {
  id : WorkspaceId
  name : WorkspaceName
  /// Display path text, as `Project.path` is. The server enforces path rules.
  path : String
  backend : BackendId
  folder : FolderState
  position : Position
  opened : UnixMillis?
}

///|
pub impl @json.FromJson for Workspace with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    name: required_field(json, path, "name"),
    path: required_field(json, path, "path"),
    backend: required_field(json, path, "backend"),
    folder: required_field(json, path, "folder"),
    position: required_field(json, path, "position"),
    opened: optional_field(json, path, "opened"),
  }
}

///|
/// Raised when constructing a `WorkspaceSet` breaks one of its invariants.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror WorkspaceSetError {
  /// The workspace list is empty.
  NoWorkspace
  /// Two workspaces share the same `WorkspaceId`.
  DuplicateWorkspace(WorkspaceId)
  /// The default workspace ID is not a member of the set.
  DefaultNotMember(WorkspaceId)
}

///|
/// Non-empty immutable set of peer workspaces with unique IDs where
/// `default_id` is guaranteed to be a member.
#derive(Eq, Debug)
struct WorkspaceSet {
  workspaces : ReadOnlyArray[Workspace]
  default_id : WorkspaceId
}

///|
/// Constructs a validated non-empty `WorkspaceSet`.
pub fn WorkspaceSet::WorkspaceSet(
  workspaces : ArrayView[Workspace],
  default_id~ : WorkspaceId,
) -> WorkspaceSet raise WorkspaceSetError {
  guard !workspaces.is_empty() else { raise NoWorkspace }
  let seen : Map[WorkspaceId, Unit] = Map([])
  let mut has_default = false
  for ws in workspaces {
    if seen.contains(ws.id) {
      raise DuplicateWorkspace(ws.id)
    }
    seen[ws.id] = ()
    if ws.id == default_id {
      has_default = true
    }
  }
  guard has_default else { raise DefaultNotMember(default_id) }
  { workspaces: ReadOnlyArray::from_iter(workspaces.iter()), default_id, }
}

///|
/// The immutable list of peer workspaces in display order.
pub fn WorkspaceSet::workspaces(
  self : WorkspaceSet,
) -> ReadOnlyArray[Workspace] {
  self.workspaces
}

///|
/// The guaranteed-member default workspace ID.
pub fn WorkspaceSet::default_id(self : WorkspaceSet) -> WorkspaceId {
  self.default_id
}

///|
/// The number of peer workspaces (always at least 1).
pub fn WorkspaceSet::length(self : WorkspaceSet) -> Int32 {
  self.workspaces.length()
}

///|
/// Looks up a workspace by its ID.
pub fn WorkspaceSet::get(self : WorkspaceSet, id : WorkspaceId) -> Workspace? {
  for ws in self.workspaces {
    if ws.id == id {
      return Some(ws)
    }
  }
  None
}

///|
/// Returns the default workspace (total by smart-constructor invariant).
pub fn WorkspaceSet::default_workspace(self : WorkspaceSet) -> Workspace {
  match self.get(self.default_id) {
    Some(ws) => ws
    None => self.workspaces[0]
  }
}

///|
pub impl ToJson for WorkspaceSet with fn to_json(self) {
  Json::object({
    "workspaces": Json::array(
      self.workspaces.iter().map(ws => ws.to_json()).collect(),
    ),
    "default_id": self.default_id.to_json(),
  })
}

///|
pub impl @json.FromJson for WorkspaceSet with fn from_json(json, path) {
  let workspaces : Array[Workspace] = required_field(json, path, "workspaces")
  let default_id : WorkspaceId = required_field(json, path, "default_id")
  WorkspaceSet::WorkspaceSet(workspaces, default_id~) catch {
    NoWorkspace => raise path.add_key("workspaces").error("must not be empty")
    DuplicateWorkspace(id) =>
      raise path
        .add_key("workspaces")
        .error("duplicate workspace ID \"\{id.to_string()}\"")
    DefaultNotMember(id) =>
      raise path
        .add_key("default_id")
        .error(
          "default workspace ID \"\{id.to_string()}\" is not in workspaces",
        )
  }
}

///|
/// Last-known workspace summary shown while a repository store is unavailable.
#derive(Eq, Debug, ToJson)
pub(all) struct RememberedWorkspace {
  id : WorkspaceId
  name : WorkspaceName
  /// Display path text remembered in `projects.toml`.
  path : String
  opened : UnixMillis?
}

///|
pub impl @json.FromJson for RememberedWorkspace with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    name: required_field(json, path, "name"),
    path: required_field(json, path, "path"),
    opened: optional_field(json, path, "opened"),
  }
}

///|
/// Why a repository project's workspaces could not be observed.
#derive(Eq, Debug)
pub(all) enum UnavailableReason {
  /// The repository store path does not exist on disk.
  StoreMissing
  /// The stored backend identifier is not registered in this build.
  BackendNotKnown(BackendId)
  /// The required VCS tool (such as `git`) is not available.
  ToolMissing
  /// Observing the repository timed out.
  TimedOut
  /// Another backend observation failure with a diagnostic message.
  Failed(String)
}

///|
pub impl ToJson for UnavailableReason with fn to_json(self) {
  match self {
    StoreMissing => Json::object({ "kind": Json::string("store_missing") })
    BackendNotKnown(backend) =>
      Json::object({
        "kind": Json::string("backend_not_known"),
        "backend": backend.to_json(),
      })
    ToolMissing => Json::object({ "kind": Json::string("tool_missing") })
    TimedOut => Json::object({ "kind": Json::string("timed_out") })
    Failed(message) =>
      Json::object({
        "kind": Json::string("failed"),
        "message": Json::string(message),
      })
  }
}

///|
pub impl @json.FromJson for UnavailableReason with fn from_json(json, path) {
  let kind : String = required_field(json, path, "kind")
  match kind {
    "store_missing" => StoreMissing
    "backend_not_known" =>
      BackendNotKnown(required_field(json, path, "backend"))
    "tool_missing" => ToolMissing
    "timed_out" => TimedOut
    "failed" => Failed(required_field(json, path, "message"))
    _ =>
      raise path
        .add_key("kind")
        .error(
          "\"\{kind}\" is not one of: store_missing, backend_not_known, tool_missing, timed_out, failed",
        )
  }
}

///|
/// Exact workspace state of a project (0..N for repositories; Populated(1) for
/// plain folders).
#derive(Eq, Debug)
pub(all) enum ProjectWorkspaces {
  /// Repository exists and has zero attached working trees (e.g. bare repo).
  Empty
  /// Project has one or more workspaces with a guaranteed default member.
  Populated(WorkspaceSet)
  /// Repository store could not be inspected; remembered workspaces are preserved.
  Unavailable(
    reason~ : UnavailableReason,
    remembered~ : ReadOnlyArray[RememberedWorkspace],
  )
}

///|
pub impl ToJson for ProjectWorkspaces with fn to_json(self) {
  match self {
    Empty => Json::object({ "kind": Json::string("empty") })
    Populated(set) =>
      Json::object({ "kind": Json::string("populated"), "set": set.to_json() })
    Unavailable(reason~, remembered~) =>
      Json::object({
        "kind": Json::string("unavailable"),
        "reason": reason.to_json(),
        "remembered": Json::array(
          remembered.iter().map(ws => ws.to_json()).collect(),
        ),
      })
  }
}

///|
pub impl @json.FromJson for ProjectWorkspaces with fn from_json(json, path) {
  let kind : String = required_field(json, path, "kind")
  match kind {
    "empty" => Empty
    "populated" => Populated(required_field(json, path, "set"))
    "unavailable" => {
      let reason : UnavailableReason = required_field(json, path, "reason")
      let list : Array[RememberedWorkspace] = required_field(
        json, path, "remembered",
      )
      Unavailable(reason~, remembered=ReadOnlyArray::from_iter(list.iter()))
    }
    _ =>
      raise path
        .add_key("kind")
        .error("\"\{kind}\" is not one of: empty, populated, unavailable")
  }
}

///|
/// What target `add_project` resolved the user's path to.
#derive(Eq, Debug)
pub(all) enum AddedTarget {
  /// Resolved to a specific workspace root (plain folder or checkout/worktree).
  WorkspaceRoot(WorkspaceId)
  /// Resolved to a bare repository store with no checkout at that path.
  RepositoryOnly
}

///|
pub impl ToJson for AddedTarget with fn to_json(self) {
  match self {
    WorkspaceRoot(workspace) =>
      Json::object({
        "kind": Json::string("workspace_root"),
        "workspace": workspace.to_json(),
      })
    RepositoryOnly => Json::object({ "kind": Json::string("repository_only") })
  }
}

///|
pub impl @json.FromJson for AddedTarget with fn from_json(json, path) {
  let kind : String = required_field(json, path, "kind")
  match kind {
    "workspace_root" => WorkspaceRoot(required_field(json, path, "workspace"))
    "repository_only" => RepositoryOnly
    _ =>
      raise path
        .add_key("kind")
        .error("\"\{kind}\" is not one of: workspace_root, repository_only")
  }
}

///|
/// Reference to one peer workspace inside a project.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WorkspaceRef {
  project : ProjectId
  workspace : WorkspaceId
}

///|
/// Event payload emitted when a project's workspace set changes.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WorkspacesChanged {
  project : ProjectId
  workspaces : ProjectWorkspaces
}

///|
pub extend WorkspaceIdError with Eq::{not_equal, equal}

///|
pub extend WorkspaceIdError with @debug.Debug::{to_repr}

///|
pub extend WorkspaceIdError with ToJson::{to_json}

///|
pub extend WorkspaceIdError with @json.FromJson::{from_json}

///|
pub extend WorkspaceId with Eq::{not_equal, equal}

///|
pub extend WorkspaceId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend WorkspaceId with Hash::{hash, hash_combine}

///|
pub extend WorkspaceId with @debug.Debug::{to_repr}

///|
pub extend WorkspaceId with Show::{output}

///|
pub extend WorkspaceId with ToJson::{to_json}

///|
pub extend WorkspaceId with @json.FromJson::{from_json}

///|
pub extend BackendIdRule with Eq::{not_equal, equal}

///|
pub extend BackendIdRule with @debug.Debug::{to_repr}

///|
pub extend BackendIdRule with ToJson::{to_json}

///|
pub extend BackendIdRule with @json.FromJson::{from_json}

///|
pub extend BackendIdError with Eq::{not_equal, equal}

///|
pub extend BackendIdError with @debug.Debug::{to_repr}

///|
pub extend BackendIdError with ToJson::{to_json}

///|
pub extend BackendIdError with @json.FromJson::{from_json}

///|
pub extend BackendId with Eq::{not_equal, equal}

///|
pub extend BackendId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend BackendId with Hash::{hash, hash_combine}

///|
pub extend BackendId with @debug.Debug::{to_repr}

///|
pub extend BackendId with Show::{output}

///|
pub extend BackendId with ToJson::{to_json}

///|
pub extend BackendId with @json.FromJson::{from_json}

///|
pub extend WorkspaceNameError with Eq::{not_equal, equal}

///|
pub extend WorkspaceNameError with @debug.Debug::{to_repr}

///|
pub extend WorkspaceNameError with ToJson::{to_json}

///|
pub extend WorkspaceNameError with @json.FromJson::{from_json}

///|
pub extend WorkspaceName with Eq::{not_equal, equal}

///|
pub extend WorkspaceName with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend WorkspaceName with Hash::{hash, hash_combine}

///|
pub extend WorkspaceName with @debug.Debug::{to_repr}

///|
pub extend WorkspaceName with Show::{output}

///|
pub extend WorkspaceName with ToJson::{to_json}

///|
pub extend WorkspaceName with @json.FromJson::{from_json}

///|
pub extend LineNameRule with Eq::{not_equal, equal}

///|
pub extend LineNameRule with @debug.Debug::{to_repr}

///|
pub extend LineNameRule with ToJson::{to_json}

///|
pub extend LineNameRule with @json.FromJson::{from_json}

///|
pub extend LineNameError with Eq::{not_equal, equal}

///|
pub extend LineNameError with @debug.Debug::{to_repr}

///|
pub extend LineNameError with ToJson::{to_json}

///|
pub extend LineNameError with @json.FromJson::{from_json}

///|
pub extend LineName with Eq::{not_equal, equal}

///|
pub extend LineName with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend LineName with Hash::{hash, hash_combine}

///|
pub extend LineName with @debug.Debug::{to_repr}

///|
pub extend LineName with Show::{output}

///|
pub extend LineName with ToJson::{to_json}

///|
pub extend LineName with @json.FromJson::{from_json}

///|
pub extend RevisionIdRule with Eq::{not_equal, equal}

///|
pub extend RevisionIdRule with @debug.Debug::{to_repr}

///|
pub extend RevisionIdRule with ToJson::{to_json}

///|
pub extend RevisionIdRule with @json.FromJson::{from_json}

///|
pub extend RevisionIdError with Eq::{not_equal, equal}

///|
pub extend RevisionIdError with @debug.Debug::{to_repr}

///|
pub extend RevisionIdError with ToJson::{to_json}

///|
pub extend RevisionIdError with @json.FromJson::{from_json}

///|
pub extend RevisionId with Eq::{not_equal, equal}

///|
pub extend RevisionId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend RevisionId with Hash::{hash, hash_combine}

///|
pub extend RevisionId with @debug.Debug::{to_repr}

///|
pub extend RevisionId with Show::{output}

///|
pub extend RevisionId with ToJson::{to_json}

///|
pub extend RevisionId with @json.FromJson::{from_json}

///|
pub extend Position with Eq::{not_equal, equal}

///|
pub extend Position with @debug.Debug::{to_repr}

///|
pub extend Position with ToJson::{to_json}

///|
pub extend Position with @json.FromJson::{from_json}

///|
pub extend Workspace with Eq::{not_equal, equal}

///|
pub extend Workspace with @debug.Debug::{to_repr}

///|
pub extend Workspace with ToJson::{to_json}

///|
pub extend Workspace with @json.FromJson::{from_json}

///|
pub extend WorkspaceSetError with Eq::{not_equal, equal}

///|
pub extend WorkspaceSetError with @debug.Debug::{to_repr}

///|
pub extend WorkspaceSetError with ToJson::{to_json}

///|
pub extend WorkspaceSetError with @json.FromJson::{from_json}

///|
pub extend WorkspaceSet with Eq::{not_equal, equal}

///|
pub extend WorkspaceSet with @debug.Debug::{to_repr}

///|
pub extend WorkspaceSet with ToJson::{to_json}

///|
pub extend WorkspaceSet with @json.FromJson::{from_json}

///|
pub extend RememberedWorkspace with Eq::{not_equal, equal}

///|
pub extend RememberedWorkspace with @debug.Debug::{to_repr}

///|
pub extend RememberedWorkspace with ToJson::{to_json}

///|
pub extend RememberedWorkspace with @json.FromJson::{from_json}

///|
pub extend UnavailableReason with Eq::{not_equal, equal}

///|
pub extend UnavailableReason with @debug.Debug::{to_repr}

///|
pub extend UnavailableReason with ToJson::{to_json}

///|
pub extend UnavailableReason with @json.FromJson::{from_json}

///|
pub extend ProjectWorkspaces with Eq::{not_equal, equal}

///|
pub extend ProjectWorkspaces with @debug.Debug::{to_repr}

///|
pub extend ProjectWorkspaces with ToJson::{to_json}

///|
pub extend ProjectWorkspaces with @json.FromJson::{from_json}

///|
pub extend AddedTarget with Eq::{not_equal, equal}

///|
pub extend AddedTarget with @debug.Debug::{to_repr}

///|
pub extend AddedTarget with ToJson::{to_json}

///|
pub extend AddedTarget with @json.FromJson::{from_json}

///|
pub extend WorkspaceRef with Eq::{not_equal, equal}

///|
pub extend WorkspaceRef with @debug.Debug::{to_repr}

///|
pub extend WorkspaceRef with ToJson::{to_json}

///|
pub extend WorkspaceRef with @json.FromJson::{from_json}

///|
pub extend WorkspacesChanged with Eq::{not_equal, equal}

///|
pub extend WorkspacesChanged with @debug.Debug::{to_repr}

///|
pub extend WorkspacesChanged with ToJson::{to_json}

///|
pub extend WorkspacesChanged with @json.FromJson::{from_json}
