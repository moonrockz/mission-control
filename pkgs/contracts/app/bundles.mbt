///|
/// A rule of a discovery strategy identifier.
#derive(Eq, Debug)
pub(all) enum StrategyIdRule {
  /// The text is empty.
  Empty
  /// The text has more than 64 characters.
  TooLong
  /// A character is not a lower-case letter, a digit or `-`.
  InvalidChar
  /// The text starts or ends with `-`, or has `--`.
  InvalidDash
}

///|
fn StrategyIdRule::json_name(self : StrategyIdRule) -> String {
  match self {
    Empty => "empty"
    TooLong => "too_long"
    InvalidChar => "invalid_char"
    InvalidDash => "invalid_dash"
  }
}

///|
pub impl ToJson for StrategyIdRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for StrategyIdRule with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Empty, TooLong, InvalidChar, InvalidDash],
    StrategyIdRule::json_name,
  )
}

///|
/// Raised when a text is not a valid discovery strategy identifier.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror StrategyIdError {
  /// The text, and the first rule that it breaks.
  InvalidStrategyId(text~ : String, rule~ : StrategyIdRule)
}

///|
/// The identifier of a bundle discovery strategy, such as `okf-scan`: 1 to 64
/// characters of `[a-z0-9-]`, with no leading, trailing or double `-`.
#derive(Eq, Compare, Hash, Debug)
struct StrategyId {
  text : String
}

///|
/// Parses a discovery strategy identifier.
pub fn StrategyId::StrategyId(
  text : String,
) -> StrategyId raise StrategyIdError {
  let length = text.iter().count()
  guard length >= 1 else { raise InvalidStrategyId(text~, rule=Empty) }
  guard length <= 64 else { raise InvalidStrategyId(text~, rule=TooLong) }
  guard text.iter().all(c => c is ('a'..<='z' | '0'..<='9' | '-')) else {
    raise InvalidStrategyId(text~, rule=InvalidChar)
  }
  guard !text.has_prefix("-") && !text.has_suffix("-") && !text.contains("--") else {
    raise InvalidStrategyId(text~, rule=InvalidDash)
  }
  { text, }
}

///|
/// The strategy for bundles that a configuration file declares (`declared`).
pub fn StrategyId::declared() -> StrategyId {
  { text: "declared", }
}

///|
/// The strategy that scans folders for an OKF `index.md` (`okf-scan`).
pub fn StrategyId::okf_scan() -> StrategyId {
  { text: "okf-scan", }
}

///|
/// The strategy for the legacy top-level folder names (`legacy`).
pub fn StrategyId::legacy() -> StrategyId {
  { text: "legacy", }
}

///|
/// The strategy identifier text.
pub fn StrategyId::to_string(self : StrategyId) -> String {
  self.text
}

///|
pub impl Show for StrategyId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for StrategyId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for StrategyId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  StrategyId::StrategyId(text) catch {
    InvalidStrategyId(text~, rule~) => {
      let problem = match rule {
        Empty => "is empty"
        TooLong => "has more than 64 characters"
        InvalidChar =>
          "has a character that is not a lower-case letter, a digit or '-'"
        InvalidDash => "starts or ends with '-', or has '--'"
      }
      raise path.error("the strategy ID \"\{text}\" \{problem}")
    }
  }
}

///|
/// What a discovered bundle holds.
#derive(Eq, Debug)
pub(all) enum BundleKind {
  /// An OKF bundle with its `okf_version`.
  Okf(version~ : String)
  /// A folder of documents with no OKF index.
  Folder
}

///|
pub impl ToJson for BundleKind with fn to_json(self) {
  match self {
    Okf(version~) =>
      Json::object({
        "kind": Json::string("okf"),
        "version": Json::string(version),
      })
    Folder => Json::object({ "kind": Json::string("folder") })
  }
}

///|
pub impl @json.FromJson for BundleKind with fn from_json(json, path) {
  let kind : String = required_field(json, path, "kind")
  match kind {
    "okf" => Okf(version=required_field(json, path, "version"))
    "folder" => Folder
    other => raise path.error("unknown bundle kind \"\{other}\"")
  }
}

///|
/// The scope in which a bundle was found.
#derive(Eq, Debug)
pub(all) enum BundleContainer {
  /// The workspace checkout.
  Workspace
  /// A mounted source.
  Mount(SourceId)
}

///|
/// The container key: `in-tree` for the workspace, else the mount source URN.
pub fn BundleContainer::key(self : BundleContainer) -> String {
  match self {
    Workspace => "in-tree"
    Mount(id) => id.to_string()
  }
}

///|
pub impl ToJson for BundleContainer with fn to_json(self) {
  match self {
    Workspace => Json::object({ "kind": Json::string("workspace") })
    Mount(id) =>
      Json::object({ "kind": Json::string("mount"), "source": id.to_json() })
  }
}

///|
pub impl @json.FromJson for BundleContainer with fn from_json(json, path) {
  let kind : String = required_field(json, path, "kind")
  match kind {
    "workspace" => Workspace
    "mount" => Mount(required_field(json, path, "source"))
    other => raise path.error("unknown bundle container kind \"\{other}\"")
  }
}

///|
/// The location of a bundle inside its container.
#derive(Eq, Debug)
pub(all) enum BundleLocation {
  /// The root of the container.
  Root
  /// A validated relative subfolder of the container.
  Subpath(TreePath)
}

///|
/// The location key: `.` for the root, else the tree path.
pub fn BundleLocation::key(self : BundleLocation) -> String {
  match self {
    Root => "."
    Subpath(path) => path.to_string()
  }
}

///|
pub impl ToJson for BundleLocation with fn to_json(self) {
  match self {
    Root => Json::object({ "kind": Json::string("root") })
    Subpath(tree_path) =>
      Json::object({
        "kind": Json::string("subpath"),
        "path": tree_path.to_json(),
      })
  }
}

///|
pub impl @json.FromJson for BundleLocation with fn from_json(json, path) {
  let kind : String = required_field(json, path, "kind")
  match kind {
    "root" => Root
    "subpath" => Subpath(required_field(json, path, "path"))
    other => raise path.error("unknown bundle location kind \"\{other}\"")
  }
}

///|
/// Availability status of a discovered bundle.
#derive(Eq, Debug)
pub(all) enum BundleStatus {
  /// The folder exists inside its container.
  Available
  /// The folder is a link whose real target is outside its container.
  EscapesContainer
  /// The folder could not be read.
  Unavailable(String)
}

///|
pub impl ToJson for BundleStatus with fn to_json(self) {
  match self {
    Available => Json::object({ "kind": Json::string("available") })
    EscapesContainer =>
      Json::object({ "kind": Json::string("escapes_container") })
    Unavailable(reason) =>
      Json::object({
        "kind": Json::string("unavailable"),
        "reason": Json::string(reason),
      })
  }
}

///|
pub impl @json.FromJson for BundleStatus with fn from_json(json, path) {
  let kind : String = required_field(json, path, "kind")
  match kind {
    "available" => Available
    "escapes_container" => EscapesContainer
    "unavailable" => Unavailable(required_field(json, path, "reason"))
    other => raise path.error("unknown bundle status kind \"\{other}\"")
  }
}

///|
/// A bundle of documents that discovery found or a configuration file declared.
#derive(Eq, Debug, ToJson)
pub(all) struct BundleSource {
  id : SourceId
  name : SourceName
  kind : BundleKind
  container : BundleContainer
  location : BundleLocation
  /// Display lexical path of the bundle folder.
  path : String
  access : SourceAccess
  status : BundleStatus
  /// The strategies that found this bundle, in strategy order.
  found_by : ReadOnlyArray[StrategyId]
}

///|
pub impl @json.FromJson for BundleSource with fn from_json(json, path) {
  let found_by : Array[StrategyId] = required_field(json, path, "found_by")
  {
    id: required_field(json, path, "id"),
    name: required_field(json, path, "name"),
    kind: required_field(json, path, "kind"),
    container: required_field(json, path, "container"),
    location: required_field(json, path, "location"),
    path: required_field(json, path, "path"),
    access: required_field(json, path, "access"),
    status: required_field(json, path, "status"),
    found_by: ReadOnlyArray::from_array(found_by),
  }
}

///|
/// A limit that stops a discovery strategy, with its value.
#derive(Eq, Debug)
pub(all) enum DiscoveryLimit {
  /// The most folders that a strategy visits in one container.
  Folders(Int32)
  /// The deepest folder level that a strategy enters.
  Depth(Int32)
  /// The most top-level names that a strategy checks.
  Names(Int32)
}

///|
/// The value of the limit.
pub fn DiscoveryLimit::value(self : DiscoveryLimit) -> Int32 {
  match self {
    Folders(value) | Depth(value) | Names(value) => value
  }
}

///|
/// The wire name of the kind of the limit: `folders`, `depth` or `names`.
pub fn DiscoveryLimit::kind_name(self : DiscoveryLimit) -> String {
  match self {
    Folders(_) => "folders"
    Depth(_) => "depth"
    Names(_) => "names"
  }
}

///|
/// Makes a limit from the wire name of its kind and its value. Gives `None`
/// for a kind that is not known.
pub fn DiscoveryLimit::of_kind(kind : String, value : Int32) -> DiscoveryLimit? {
  match kind {
    "folders" => Some(Folders(value))
    "depth" => Some(Depth(value))
    "names" => Some(Names(value))
    _ => None
  }
}

///|
pub extend StrategyIdRule with Eq::{not_equal, equal}

///|
pub extend StrategyIdRule with @debug.Debug::{to_repr}

///|
pub extend StrategyIdRule with ToJson::{to_json}

///|
pub extend StrategyIdRule with @json.FromJson::{from_json}

///|
pub extend StrategyIdError with Eq::{not_equal, equal}

///|
pub extend StrategyIdError with @debug.Debug::{to_repr}

///|
pub extend StrategyIdError with ToJson::{to_json}

///|
pub extend StrategyIdError with @json.FromJson::{from_json}

///|
pub extend StrategyId with Eq::{not_equal, equal}

///|
pub extend StrategyId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend StrategyId with Hash::{hash, hash_combine}

///|
pub extend StrategyId with @debug.Debug::{to_repr}

///|
pub extend StrategyId with Show::{output}

///|
pub extend StrategyId with ToJson::{to_json}

///|
pub extend StrategyId with @json.FromJson::{from_json}

///|
pub extend BundleKind with Eq::{not_equal, equal}

///|
pub extend BundleKind with @debug.Debug::{to_repr}

///|
pub extend BundleKind with ToJson::{to_json}

///|
pub extend BundleKind with @json.FromJson::{from_json}

///|
pub extend BundleContainer with Eq::{not_equal, equal}

///|
pub extend BundleContainer with @debug.Debug::{to_repr}

///|
pub extend BundleContainer with ToJson::{to_json}

///|
pub extend BundleContainer with @json.FromJson::{from_json}

///|
pub extend BundleLocation with Eq::{not_equal, equal}

///|
pub extend BundleLocation with @debug.Debug::{to_repr}

///|
pub extend BundleLocation with ToJson::{to_json}

///|
pub extend BundleLocation with @json.FromJson::{from_json}

///|
pub extend BundleStatus with Eq::{not_equal, equal}

///|
pub extend BundleStatus with @debug.Debug::{to_repr}

///|
pub extend BundleStatus with ToJson::{to_json}

///|
pub extend BundleStatus with @json.FromJson::{from_json}

///|
pub extend BundleSource with Eq::{not_equal, equal}

///|
pub extend BundleSource with @debug.Debug::{to_repr}

///|
pub extend BundleSource with ToJson::{to_json}

///|
pub extend BundleSource with @json.FromJson::{from_json}

///|
pub extend DiscoveryLimit with Eq::{not_equal, equal}

///|
pub extend DiscoveryLimit with @debug.Debug::{to_repr}
