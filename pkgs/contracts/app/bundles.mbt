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
    Empty => "Empty"
    TooLong => "TooLong"
    InvalidChar => "InvalidChar"
    InvalidDash => "InvalidDash"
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
#derive(Eq, Debug)
pub(all) suberror StrategyIdError {
  /// The text, and the first rule that it breaks.
  InvalidStrategyId(text~ : String, rule~ : StrategyIdRule)
}

///|
pub impl ToJson for StrategyIdError with fn to_json(self) {
  match self {
    InvalidStrategyId(text~, rule~) =>
      union_variant(
        "InvalidStrategyId",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for StrategyIdError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidStrategyId" =>
      InvalidStrategyId(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidStrategyId")
  }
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
      union_variant("Okf", Json::object({ "version": Json::string(version) }))
    Folder => Json::string("Folder")
  }
}

///|
pub impl @json.FromJson for BundleKind with fn from_json(json, path) {
  match json {
    String("Folder") => Folder
    String(other) => raise path.error("\"\{other}\" is not Folder")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Okf" => Okf(version=required_field(payload, inner, "version"))
        other => raise inner.error("\"\{other}\" is not Okf")
      }
    }
    _ => raise path.error("expected a BundleKind string or wrapper object")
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
    Workspace => Json::string("Workspace")
    Mount(id) => union_variant("Mount", id.to_json())
  }
}

///|
pub impl @json.FromJson for BundleContainer with fn from_json(json, path) {
  match json {
    String("Workspace") => Workspace
    String(other) => raise path.error("\"\{other}\" is not Workspace")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Mount" => Mount(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not Mount")
      }
    }
    _ => raise path.error("expected a BundleContainer string or wrapper object")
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
    Root => Json::string("Root")
    Subpath(tree_path) => union_variant("Subpath", tree_path.to_json())
  }
}

///|
pub impl @json.FromJson for BundleLocation with fn from_json(json, path) {
  match json {
    String("Root") => Root
    String(other) => raise path.error("\"\{other}\" is not Root")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Subpath" => Subpath(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not Subpath")
      }
    }
    _ => raise path.error("expected a BundleLocation string or wrapper object")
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
    Available => Json::string("Available")
    EscapesContainer => Json::string("EscapesContainer")
    Unavailable(reason) => union_variant("Unavailable", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for BundleStatus with fn from_json(json, path) {
  match json {
    String("Available") => Available
    String("EscapesContainer") => EscapesContainer
    String(other) =>
      raise path.error(
        "\"\{other}\" is not one of: Available, EscapesContainer",
      )
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Unavailable" => Unavailable(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not Unavailable")
      }
    }
    _ => raise path.error("expected a BundleStatus string or wrapper object")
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
pub impl ToJson for DiscoveryLimit with fn to_json(self) {
  match self {
    Folders(value) => union_variant("Folders", ToJson::to_json(value))
    Depth(value) => union_variant("Depth", ToJson::to_json(value))
    Names(value) => union_variant("Names", ToJson::to_json(value))
  }
}

///|
pub impl @json.FromJson for DiscoveryLimit with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Folders" => Folders(@json.from_json(payload, path=inner))
    "Depth" => Depth(@json.from_json(payload, path=inner))
    "Names" => Names(@json.from_json(payload, path=inner))
    other =>
      raise inner.error("\"\{other}\" is not one of: Folders, Depth, Names")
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

///|
pub extend DiscoveryLimit with ToJson::{to_json}

///|
pub extend DiscoveryLimit with @json.FromJson::{from_json}
