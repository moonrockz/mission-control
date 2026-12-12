///|
let source_urn_prefix : String = "urn:mc:src:"

///|
/// Raised when a text is not a source URN identifier.
#derive(Eq, Debug)
pub(all) suberror SourceIdError {
  /// The text, and the first rule that it breaks.
  InvalidSourceId(text~ : String, rule~ : UrnRule)
}

///|
pub impl ToJson for SourceIdError with fn to_json(self) {
  match self {
    InvalidSourceId(text~, rule~) =>
      union_variant(
        "InvalidSourceId",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for SourceIdError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidSourceId" =>
      InvalidSourceId(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidSourceId")
  }
}

///|
/// The deterministic RFC 8141 URN identifier of a composed workspace source:
/// `urn:mc:src:<nss>`.
#derive(Eq, Compare, Hash, Debug)
struct SourceId {
  urn : String
}

///|
/// Parses a source URN identifier (`urn:mc:src:<nss>`).
pub fn SourceId::SourceId(text : String) -> SourceId raise SourceIdError {
  match check_urn(text, source_urn_prefix) {
    Some(rule) => raise InvalidSourceId(text~, rule~)
    None => { urn: text, }
  }
}

///|
/// The full URN string, such as `urn:mc:src:openspec-1a2b3c4d`.
pub fn SourceId::to_string(self : SourceId) -> String {
  self.urn
}

///|
/// The short namespace-specific suffix after `urn:mc:src:`, such as
/// `openspec-1a2b3c4d`.
pub fn SourceId::short_id(self : SourceId) -> String {
  match self.urn.strip_prefix(source_urn_prefix) {
    Some(nss) => nss.to_owned()
    None => self.urn
  }
}

///|
pub impl Show for SourceId with fn output(self, logger) {
  logger.write_string(self.urn)
}

///|
pub impl ToJson for SourceId with fn to_json(self) {
  Json::string(self.urn)
}

///|
pub impl @json.FromJson for SourceId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  SourceId::SourceId(text) catch {
    InvalidSourceId(text~, rule~) => {
      let problem = rule.problem_text(source_urn_prefix)
      raise path.error("the source ID \"\{text}\" \{problem}")
    }
  }
}

///|
/// A rule of a composed source or mount name.
#derive(Eq, Debug)
pub(all) enum SourceNameRule {
  /// The text is empty.
  Empty
  /// The text has more than 64 characters.
  TooLong
  /// The first character is not a lower-case letter or digit.
  InvalidStart
  /// A character is not a lower-case letter, a digit, `.`, `_` or `-`.
  InvalidChar
}

///|
fn SourceNameRule::json_name(self : SourceNameRule) -> String {
  match self {
    Empty => "Empty"
    TooLong => "TooLong"
    InvalidStart => "InvalidStart"
    InvalidChar => "InvalidChar"
  }
}

///|
pub impl ToJson for SourceNameRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for SourceNameRule with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Empty, TooLong, InvalidStart, InvalidChar],
    SourceNameRule::json_name,
  )
}

///|
/// Raised when a text is not a valid source or mount name.
#derive(Eq, Debug)
pub(all) suberror SourceNameError {
  /// The text, and the first rule that it breaks.
  InvalidSourceName(text~ : String, rule~ : SourceNameRule)
}

///|
pub impl ToJson for SourceNameError with fn to_json(self) {
  match self {
    InvalidSourceName(text~, rule~) =>
      union_variant(
        "InvalidSourceName",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for SourceNameError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidSourceName" =>
      InvalidSourceName(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidSourceName")
  }
}

///|
/// A validated source or mount name: 1 to 64 lower-case letters, digits, `.`,
/// `_` or `-`, starting with a lower-case letter or digit.
#derive(Eq, Compare, Hash, Debug)
struct SourceName {
  text : String
}

///|
/// Parses a source or mount name.
pub fn SourceName::SourceName(
  text : String,
) -> SourceName raise SourceNameError {
  let length = text.iter().count()
  guard length >= 1 else { raise InvalidSourceName(text~, rule=Empty) }
  guard length <= 64 else { raise InvalidSourceName(text~, rule=TooLong) }
  guard text.iter().head() is Some('a'..<='z' | '0'..<='9') else {
    raise InvalidSourceName(text~, rule=InvalidStart)
  }
  guard text.iter().all(c => c is ('a'..<='z' | '0'..<='9' | '.' | '_' | '-')) else {
    raise InvalidSourceName(text~, rule=InvalidChar)
  }
  { text, }
}

///|
/// The validated source name text.
pub fn SourceName::to_string(self : SourceName) -> String {
  self.text
}

///|
pub impl Show for SourceName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for SourceName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for SourceName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  SourceName::SourceName(text) catch {
    InvalidSourceName(text~, rule~) => {
      let problem = match rule {
        Empty => "is empty"
        TooLong => "has more than 64 characters"
        InvalidStart => "does not start with a lower-case letter or digit"
        InvalidChar =>
          "has a character that is not a lower-case letter, a digit, '.', '_' or '-'"
      }
      raise path.error("the source name \"\{text}\" \{problem}")
    }
  }
}

///|
/// A rule of an open slug identifier such as an adapter ID or mount kind.
#derive(Eq, Debug)
pub(all) enum OpenIdRule {
  /// The identifier does not have 1 to 64 characters.
  Length
  /// The first character is not a lower-case letter or digit.
  FirstCharacter
  /// A character is not a lower-case letter, a digit or a hyphen.
  Characters
}

///|
fn OpenIdRule::json_name(self : OpenIdRule) -> String {
  match self {
    Length => "Length"
    FirstCharacter => "FirstCharacter"
    Characters => "Characters"
  }
}

///|
fn OpenIdRule::problem_text(self : OpenIdRule) -> String {
  match self {
    Length => "does not have 1 to 64 characters"
    FirstCharacter => "does not start with a lower-case letter or digit"
    Characters =>
      "has a character that is not a lower-case letter, a digit or a hyphen"
  }
}

///|
pub impl ToJson for OpenIdRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for OpenIdRule with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Length, FirstCharacter, Characters],
    OpenIdRule::json_name,
  )
}

///|
fn check_open_id(text : String) -> OpenIdRule? {
  let length = text.iter().count()
  if length < 1 || length > 64 {
    return Some(Length)
  }
  if !(text.iter().head() is Some('a'..<='z' | '0'..<='9')) {
    return Some(FirstCharacter)
  }
  if !text.iter().all(c => c is ('a'..<='z' | '0'..<='9' | '-')) {
    return Some(Characters)
  }
  None
}

///|
/// Raised when a text is not a valid source adapter identifier.
#derive(Eq, Debug)
pub(all) suberror AdapterIdError {
  /// The text, and the first rule that it breaks.
  InvalidAdapterId(text~ : String, rule~ : OpenIdRule)
}

///|
pub impl ToJson for AdapterIdError with fn to_json(self) {
  match self {
    InvalidAdapterId(text~, rule~) =>
      union_variant(
        "InvalidAdapterId",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for AdapterIdError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidAdapterId" =>
      InvalidAdapterId(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidAdapterId")
  }
}

///|
/// An open-ended in-tree source adapter identifier such as `openspec` or
/// `dictionary`.
#derive(Eq, Compare, Hash, Debug)
struct AdapterId {
  text : String
}

///|
/// Parses a source adapter identifier.
pub fn AdapterId::AdapterId(text : String) -> AdapterId raise AdapterIdError {
  match check_open_id(text) {
    Some(rule) => raise InvalidAdapterId(text~, rule~)
    None => { text, }
  }
}

///|
/// The OpenSpec source adapter identifier (`openspec`).
pub fn AdapterId::openspec() -> AdapterId {
  { text: "openspec", }
}

///|
/// The Superpowers source adapter identifier (`superpowers`).
pub fn AdapterId::superpowers() -> AdapterId {
  { text: "superpowers", }
}

///|
/// The local dictionary source adapter identifier (`dictionary`).
pub fn AdapterId::dictionary() -> AdapterId {
  { text: "dictionary", }
}

///|
/// The source adapter identifier text.
pub fn AdapterId::to_string(self : AdapterId) -> String {
  self.text
}

///|
pub impl Show for AdapterId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for AdapterId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for AdapterId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  AdapterId::AdapterId(text) catch {
    InvalidAdapterId(text~, rule~) => {
      let problem = rule.problem_text()
      raise path.error("the adapter ID \"\{text}\" \{problem}")
    }
  }
}

///|
/// Raised when a text is not a valid mount provider kind identifier.
#derive(Eq, Debug)
pub(all) suberror MountKindError {
  /// The text, and the first rule that it breaks.
  InvalidMountKind(text~ : String, rule~ : OpenIdRule)
}

///|
pub impl ToJson for MountKindError with fn to_json(self) {
  match self {
    InvalidMountKind(text~, rule~) =>
      union_variant(
        "InvalidMountKind",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for MountKindError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidMountKind" =>
      InvalidMountKind(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidMountKind")
  }
}

///|
/// An open-ended mount provider kind identifier such as `folder`.
#derive(Eq, Compare, Hash, Debug)
struct MountKind {
  text : String
}

///|
/// Parses a mount provider kind identifier.
pub fn MountKind::MountKind(text : String) -> MountKind raise MountKindError {
  match check_open_id(text) {
    Some(rule) => raise InvalidMountKind(text~, rule~)
    None => { text, }
  }
}

///|
/// The local folder mount kind identifier (`folder`).
pub fn MountKind::folder() -> MountKind {
  { text: "folder", }
}

///|
/// The mount kind identifier text.
pub fn MountKind::to_string(self : MountKind) -> String {
  self.text
}

///|
pub impl Show for MountKind with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for MountKind with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for MountKind with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  MountKind::MountKind(text) catch {
    InvalidMountKind(text~, rule~) => {
      let problem = rule.problem_text()
      raise path.error("the mount kind \"\{text}\" \{problem}")
    }
  }
}

///|
let max_tree_path_len : Int32 = 256

///|
/// A rule of a workspace-confined relative tree path.
#derive(Eq, Debug)
pub(all) enum TreePathRule {
  /// The path is empty.
  Empty
  /// The path has more than 256 Unicode scalar values.
  TooLong
  /// The path has a control character.
  ControlChar
  /// The path has a backslash (`\`).
  BackslashNotAllowed
  /// The path has a colon (`:`).
  ColonNotAllowed
  /// The path starts with `/`.
  AbsolutePath
  /// The path has an empty segment such as `//` or a trailing `/`.
  EmptySegment
  /// The path has a `.` segment.
  DotSegment
  /// The path has a `..` parent traversal segment.
  PathTraversal
}

///|
fn TreePathRule::json_name(self : TreePathRule) -> String {
  match self {
    Empty => "Empty"
    TooLong => "TooLong"
    ControlChar => "ControlChar"
    BackslashNotAllowed => "BackslashNotAllowed"
    ColonNotAllowed => "ColonNotAllowed"
    AbsolutePath => "AbsolutePath"
    EmptySegment => "EmptySegment"
    DotSegment => "DotSegment"
    PathTraversal => "PathTraversal"
  }
}

///|
fn TreePathRule::problem_text(self : TreePathRule) -> String {
  match self {
    Empty => "is empty"
    TooLong => "has more than 256 characters"
    ControlChar => "has a control character"
    BackslashNotAllowed => "contains a backslash"
    ColonNotAllowed => "contains a colon"
    AbsolutePath => "starts with '/'"
    EmptySegment => "contains an empty path segment"
    DotSegment => "contains a '.' segment"
    PathTraversal => "contains a '..' traversal segment"
  }
}

///|
pub impl ToJson for TreePathRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for TreePathRule with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      Empty,
      TooLong,
      ControlChar,
      BackslashNotAllowed,
      ColonNotAllowed,
      AbsolutePath,
      EmptySegment,
      DotSegment,
      PathTraversal,
    ],
    TreePathRule::json_name,
  )
}

///|
/// Raised when a text is not a valid relative `TreePath`.
#derive(Eq, Debug)
pub(all) suberror TreePathError {
  /// The text, and the first rule that it breaks.
  InvalidTreePath(text~ : String, rule~ : TreePathRule)
}

///|
pub impl ToJson for TreePathError with fn to_json(self) {
  match self {
    InvalidTreePath(text~, rule~) =>
      union_variant(
        "InvalidTreePath",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for TreePathError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidTreePath" =>
      InvalidTreePath(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidTreePath")
  }
}

///|
/// A validated normalized relative POSIX-style path confined inside a workspace
/// root (1 to 256 Unicode scalar values).
#derive(Eq, Compare, Hash, Debug)
struct TreePath {
  text : String
  segments : ReadOnlyArray[String]
}

///|
/// Parses a workspace-confined relative tree path. Rejects empty paths, length
/// above 256 Unicode scalar values, control characters, `\` or `:` in any
/// position, leading `/`, empty segments, `.` segments, and `..` segments.
pub fn TreePath::TreePath(text : String) -> TreePath raise TreePathError {
  let mut count = 0
  for c in text {
    if is_control_char(c) {
      raise InvalidTreePath(text~, rule=ControlChar)
    }
    if c == '\\' {
      raise InvalidTreePath(text~, rule=BackslashNotAllowed)
    }
    if c == ':' {
      raise InvalidTreePath(text~, rule=ColonNotAllowed)
    }
    count += 1
  }
  guard count >= 1 else { raise InvalidTreePath(text~, rule=Empty) }
  guard count <= max_tree_path_len else {
    raise InvalidTreePath(text~, rule=TooLong)
  }
  if text.has_prefix("/") {
    raise InvalidTreePath(text~, rule=AbsolutePath)
  }
  let segs : Array[String] = []
  for part in text.split("/") {
    let seg = part.to_owned()
    if seg.is_empty() {
      raise InvalidTreePath(text~, rule=EmptySegment)
    }
    if seg == "." {
      raise InvalidTreePath(text~, rule=DotSegment)
    }
    if seg == ".." {
      raise InvalidTreePath(text~, rule=PathTraversal)
    }
    segs.push(seg)
  }
  { text, segments: ReadOnlyArray::from_array(segs), }
}

///|
/// The normalized relative path text, such as `shared/glossary`.
pub fn TreePath::to_string(self : TreePath) -> String {
  self.text
}

///|
/// The individual non-empty path segments, each free of separators.
pub fn TreePath::segments(self : TreePath) -> ReadOnlyArray[String] {
  self.segments
}

///|
pub impl Show for TreePath with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for TreePath with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for TreePath with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  TreePath::TreePath(text) catch {
    InvalidTreePath(text~, rule~) => {
      let problem = rule.problem_text()
      raise path.error("the tree path \"\{text}\" \{problem}")
    }
  }
}

///|
let max_config_origin_len : Int32 = 512

///|
/// Raised when a text is not a valid configuration origin path or label.
#derive(Eq, Debug)
pub(all) suberror ConfigOriginError {
  /// The text, and the first rule that it breaks.
  InvalidConfigOrigin(text~ : String, rule~ : SingleLineRule)
}

///|
pub impl ToJson for ConfigOriginError with fn to_json(self) {
  match self {
    InvalidConfigOrigin(text~, rule~) =>
      union_variant(
        "InvalidConfigOrigin",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for ConfigOriginError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidConfigOrigin" =>
      InvalidConfigOrigin(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidConfigOrigin")
  }
}

///|
/// A validated non-empty single-line configuration file path or origin label
/// (1 to 512 Unicode scalar values).
#derive(Eq, Compare, Hash, Debug)
struct ConfigOrigin {
  text : String
}

///|
/// Parses a configuration origin path or label.
pub fn ConfigOrigin::ConfigOrigin(
  text : String,
) -> ConfigOrigin raise ConfigOriginError {
  match check_single_line(text, max_config_origin_len) {
    Some(rule) => raise InvalidConfigOrigin(text~, rule~)
    None => { text, }
  }
}

///|
/// The configuration origin text.
pub fn ConfigOrigin::to_string(self : ConfigOrigin) -> String {
  self.text
}

///|
pub impl Show for ConfigOrigin with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for ConfigOrigin with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for ConfigOrigin with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ConfigOrigin::ConfigOrigin(text) catch {
    InvalidConfigOrigin(text~, rule~) => {
      let problem = rule.problem_text(max_config_origin_len)
      raise path.error("the config origin \"\{text}\" \{problem}")
    }
  }
}

///|
/// The location of an in-tree source relative to its workspace root.
#derive(Eq, Debug)
pub(all) enum InTreeLocation {
  /// Directly at the workspace root (for example a root `index.md` OKF bundle).
  WorkspaceRoot
  /// Inside a validated relative subdirectory of the workspace root.
  Subpath(TreePath)
}

///|
/// The relative location string (`"."` for `WorkspaceRoot`, else the `TreePath`).
pub fn InTreeLocation::key(self : InTreeLocation) -> String {
  match self {
    WorkspaceRoot => "."
    Subpath(path) => path.to_string()
  }
}

///|
pub impl ToJson for InTreeLocation with fn to_json(self) {
  match self {
    WorkspaceRoot => Json::string("WorkspaceRoot")
    Subpath(tree_path) => union_variant("Subpath", tree_path.to_json())
  }
}

///|
pub impl @json.FromJson for InTreeLocation with fn from_json(json, path) {
  match json {
    String("WorkspaceRoot") => WorkspaceRoot
    String(other) => raise path.error("\"\{other}\" is not WorkspaceRoot")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Subpath" => Subpath(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not Subpath")
      }
    }
    _ => raise path.error("expected an InTreeLocation string or wrapper object")
  }
}

///|
/// The domain role of a composed workspace source.
#derive(Eq, Debug)
pub(all) enum SourceRole {
  Intent
  KnowledgeBase
  Dictionary
  Policy
}

///|
/// The canonical machine name of a source role (`intent`, `knowledge-base`,
/// `dictionary`, `policy`).
pub fn SourceRole::wire_name(self : SourceRole) -> String {
  match self {
    Intent => "intent"
    KnowledgeBase => "knowledge-base"
    Dictionary => "dictionary"
    Policy => "policy"
  }
}

///|
/// Parses a source role from its canonical string name, or returns `None`.
pub fn SourceRole::of_wire_name(text : String) -> SourceRole? {
  match text {
    "intent" => Some(Intent)
    "knowledge-base" => Some(KnowledgeBase)
    "dictionary" => Some(Dictionary)
    "policy" => Some(Policy)
    _ => None
  }
}

///|
fn SourceRole::json_name(self : SourceRole) -> String {
  match self {
    Intent => "Intent"
    KnowledgeBase => "KnowledgeBase"
    Dictionary => "Dictionary"
    Policy => "Policy"
  }
}

///|
pub impl ToJson for SourceRole with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for SourceRole with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Intent, KnowledgeBase, Dictionary, Policy],
    SourceRole::json_name,
  )
}

///|
/// Access policy for a workspace source.
#derive(Eq, Debug)
pub(all) enum SourceAccess {
  ReadOnly
  ReadWrite
}

///|
/// The canonical machine name of a source access mode (`read-only`, `read-write`).
pub fn SourceAccess::wire_name(self : SourceAccess) -> String {
  match self {
    ReadOnly => "read-only"
    ReadWrite => "read-write"
  }
}

///|
/// Parses a source access mode from its canonical string name, or returns `None`.
pub fn SourceAccess::of_wire_name(text : String) -> SourceAccess? {
  match text {
    "read-only" => Some(ReadOnly)
    "read-write" => Some(ReadWrite)
    _ => None
  }
}

///|
fn SourceAccess::json_name(self : SourceAccess) -> String {
  match self {
    ReadOnly => "ReadOnly"
    ReadWrite => "ReadWrite"
  }
}

///|
pub impl ToJson for SourceAccess with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for SourceAccess with fn from_json(json, path) {
  case_of_name(json, path, [ReadOnly, ReadWrite], SourceAccess::json_name)
}

///|
/// Configuration trust tier of a mounted workspace source.
#derive(Eq, Debug)
pub(all) enum TrustTier {
  ProjectMount
  LocalMount
  UserMount
  SystemMount
}

///|
/// The canonical machine name of a mount trust tier.
pub fn TrustTier::wire_name(self : TrustTier) -> String {
  match self {
    ProjectMount => "project_mount"
    LocalMount => "local_mount"
    UserMount => "user_mount"
    SystemMount => "system_mount"
  }
}

///|
fn TrustTier::json_name(self : TrustTier) -> String {
  match self {
    ProjectMount => "ProjectMount"
    LocalMount => "LocalMount"
    UserMount => "UserMount"
    SystemMount => "SystemMount"
  }
}

///|
/// Reports whether this trust tier belongs to trusted host configuration
/// (`UserMount` or `SystemMount`).
pub fn TrustTier::is_trusted_host(self : TrustTier) -> Bool {
  match self {
    UserMount | SystemMount => true
    ProjectMount | LocalMount => false
  }
}

///|
pub impl ToJson for TrustTier with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for TrustTier with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [ProjectMount, LocalMount, UserMount, SystemMount],
    TrustTier::json_name,
  )
}

///|
/// Availability status of an auto-discovered in-tree source.
#derive(Eq, Debug)
pub(all) enum InTreeStatus {
  /// Folder exists inside the workspace root and passed real-path confinement.
  Available
  /// Discovered folder is a symlink whose canonical target escapes the workspace root.
  EscapesWorkspace
  /// Folder could not be probed due to a timeout or filesystem error.
  Unavailable(String)
}

///|
pub impl ToJson for InTreeStatus with fn to_json(self) {
  match self {
    Available => Json::string("Available")
    EscapesWorkspace => Json::string("EscapesWorkspace")
    Unavailable(reason) => union_variant("Unavailable", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for InTreeStatus with fn from_json(json, path) {
  match json {
    String("Available") => Available
    String("EscapesWorkspace") => EscapesWorkspace
    String(other) =>
      raise path.error(
        "\"\{other}\" is not one of: Available, EscapesWorkspace",
      )
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Unavailable" => Unavailable(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not Unavailable")
      }
    }
    _ => raise path.error("expected an InTreeStatus string or wrapper object")
  }
}

///|
/// Availability status of a resolved mounted source.
#derive(Eq, Debug)
pub(all) enum ResolvedMountStatus {
  Available
  Missing
  Unavailable(String)
}

///|
pub impl ToJson for ResolvedMountStatus with fn to_json(self) {
  match self {
    Available => Json::string("Available")
    Missing => Json::string("Missing")
    Unavailable(reason) => union_variant("Unavailable", Json::string(reason))
  }
}

///|
pub impl @json.FromJson for ResolvedMountStatus with fn from_json(json, path) {
  match json {
    String("Available") => Available
    String("Missing") => Missing
    String(other) =>
      raise path.error("\"\{other}\" is not one of: Available, Missing")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Unavailable" => Unavailable(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not Unavailable")
      }
    }
    _ =>
      raise path.error(
        "expected a ResolvedMountStatus string or wrapper object",
      )
  }
}

///|
/// Specific reason why a configured mount entry was refused.
#derive(Eq, Debug)
pub(all) enum MountRefusalReason {
  /// The mount path failed `TreePath` validation rules.
  InvalidPath(TreePathError)
  /// A `ProjectMount` or `LocalMount` requested `read-write` access.
  WriteAccessNotAllowed
  /// The canonical real path of a confined mount escaped the workspace root.
  EscapesWorkspace
  /// A `ProjectMount` or `LocalMount` reused a name owned by a trusted mount.
  ShadowsTrustedMount
  /// No mount provider is registered for the declared mount kind.
  UnknownMountKind(MountKind)
  /// A required mount field was missing or a known field value was invalid.
  InvalidEntry(String)
}

///|
/// Human-readable summary of a `MountRefusalReason` shared across server core,
/// CLI, `config show`, and web UI.
pub fn MountRefusalReason::summary(self : MountRefusalReason) -> String {
  match self {
    InvalidPath(InvalidTreePath(rule~, ..)) => {
      let rule_name = match rule {
        Empty => "Empty"
        TooLong => "TooLong"
        BackslashNotAllowed => "BackslashNotAllowed"
        ColonNotAllowed => "ColonNotAllowed"
        AbsolutePath => "AbsolutePath"
        PathTraversal => "PathTraversal"
        DotSegment => "DotSegment"
        EmptySegment => "EmptySegment"
        ControlChar => "ControlChar"
      }
      "InvalidPath(\{rule_name})"
    }
    WriteAccessNotAllowed => "WriteAccessNotAllowed"
    EscapesWorkspace => "EscapesWorkspace"
    ShadowsTrustedMount => "ShadowsTrustedMount"
    UnknownMountKind(kind) => "UnknownMountKind(\{kind})"
    InvalidEntry(msg) => "InvalidEntry(\{msg})"
  }
}

///|
pub impl ToJson for MountRefusalReason with fn to_json(self) {
  match self {
    InvalidPath(err) => union_variant("InvalidPath", err.to_json())
    WriteAccessNotAllowed => Json::string("WriteAccessNotAllowed")
    EscapesWorkspace => Json::string("EscapesWorkspace")
    ShadowsTrustedMount => Json::string("ShadowsTrustedMount")
    UnknownMountKind(mount_kind) =>
      union_variant("UnknownMountKind", mount_kind.to_json())
    InvalidEntry(message) =>
      union_variant("InvalidEntry", Json::string(message))
  }
}

///|
pub impl @json.FromJson for MountRefusalReason with fn from_json(json, path) {
  match json {
    String("WriteAccessNotAllowed") => WriteAccessNotAllowed
    String("EscapesWorkspace") => EscapesWorkspace
    String("ShadowsTrustedMount") => ShadowsTrustedMount
    String(other) =>
      raise path.error(
        "\"\{other}\" is not one of: WriteAccessNotAllowed, EscapesWorkspace, ShadowsTrustedMount",
      )
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "InvalidPath" => InvalidPath(@json.from_json(payload, path=inner))
        "UnknownMountKind" =>
          UnknownMountKind(@json.from_json(payload, path=inner))
        "InvalidEntry" => InvalidEntry(@json.from_json(payload, path=inner))
        other =>
          raise inner.error(
            "\"\{other}\" is not one of: InvalidPath, UnknownMountKind, InvalidEntry",
          )
      }
    }
    _ =>
      raise path.error("expected a MountRefusalReason string or wrapper object")
  }
}

///|
/// An auto-discovered source inside a workspace checkout.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct InTreeSource {
  id : SourceId
  name : SourceName
  adapter : AdapterId
  role : SourceRole
  location : InTreeLocation
  /// Display lexical path inside the workspace root (never an escaped target).
  path : String
  access : SourceAccess
  status : InTreeStatus
}

///|
/// A configured mount that passed trust validation and resolved to a folder.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ResolvedMount {
  id : SourceId
  name : SourceName
  kind : MountKind
  role : SourceRole
  /// Raw configured path target (relative `TreePath` or host path).
  target : String
  /// Resolved canonical display path of the mount target.
  resolved_path : String
  access : SourceAccess
  trust : TrustTier
  origin : ConfigOrigin
  status : ResolvedMountStatus
}

///|
/// A configured mount refused due to trust, path, collision, or schema rules.
#derive(Eq, Debug, ToJson)
pub(all) struct RefusedMount {
  id : SourceId
  name : SourceName
  kind : MountKind?
  role : SourceRole?
  target : String?
  trust : TrustTier
  origin : ConfigOrigin
  reason : MountRefusalReason
}

///|
pub impl @json.FromJson for RefusedMount with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    name: required_field(json, path, "name"),
    kind: optional_field(json, path, "kind"),
    role: optional_field(json, path, "role"),
    target: optional_field(json, path, "target"),
    trust: required_field(json, path, "trust"),
    origin: required_field(json, path, "origin"),
    reason: required_field(json, path, "reason"),
  }
}

///|
/// A configured workspace mount: either resolved to a target or refused.
#derive(Eq, Debug)
pub(all) enum MountedSource {
  Resolved(ResolvedMount)
  Refused(RefusedMount)
}

///|
pub impl ToJson for MountedSource with fn to_json(self) {
  match self {
    Resolved(mount) => union_variant("Resolved", mount.to_json())
    Refused(mount) => union_variant("Refused", mount.to_json())
  }
}

///|
pub impl @json.FromJson for MountedSource with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Resolved" => Resolved(@json.from_json(payload, path=inner))
    "Refused" => Refused(@json.from_json(payload, path=inner))
    other => raise inner.error("\"\{other}\" is not one of: Resolved, Refused")
  }
}

///|
/// One composed source attached to a workspace.
#derive(Eq, Debug)
pub(all) enum WorkspaceSource {
  InTree(InTreeSource)
  Mounted(MountedSource)
  Bundle(BundleSource)
}

///|
pub impl ToJson for WorkspaceSource with fn to_json(self) {
  match self {
    InTree(source) => union_variant("InTree", source.to_json())
    Mounted(source) => union_variant("Mounted", source.to_json())
    Bundle(source) => union_variant("Bundle", source.to_json())
  }
}

///|
pub impl @json.FromJson for WorkspaceSource with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InTree" => InTree(@json.from_json(payload, path=inner))
    "Mounted" => Mounted(@json.from_json(payload, path=inner))
    "Bundle" => Bundle(@json.from_json(payload, path=inner))
    other =>
      raise inner.error("\"\{other}\" is not one of: InTree, Mounted, Bundle")
  }
}

///|
/// File-level or key-level configuration and discovery problems encountered
/// while composing workspace sources.
#derive(Eq, Debug)
pub(all) enum SourceProblem {
  /// Reading a configuration file failed or timed out.
  ConfigReadFailed(origin~ : ConfigOrigin, reason~ : String)
  /// Parsing a TOML or YAML configuration file failed.
  ConfigParseFailed(origin~ : ConfigOrigin, reason~ : String)
  /// A configuration file exceeded the 1 MiB read limit.
  ConfigTooLarge(origin~ : ConfigOrigin)
  /// A mount table key failed `SourceName` validation.
  InvalidMountName(
    origin~ : ConfigOrigin,
    name~ : String,
    rule~ : SourceNameRule,
  )
  /// A `[workspace.bundles.<name>]` entry is not valid.
  InvalidBundleEntry(origin~ : ConfigOrigin, name~ : String, reason~ : String)
  /// A `[workspace.discovery]` key is not valid.
  InvalidDiscoverySetting(
    origin~ : ConfigOrigin,
    key~ : String,
    reason~ : String,
  )
  /// A discovery strategy stopped at its limit in a container.
  DiscoveryLimitReached(
    strategy~ : StrategyId,
    container~ : BundleContainer,
    limit~ : DiscoveryLimit,
  )
  /// A discovery strategy could not read a container.
  DiscoveryScopeUnreadable(
    strategy~ : StrategyId,
    container~ : BundleContainer,
    reason~ : String,
  )
}

///|
pub impl ToJson for SourceProblem with fn to_json(self) {
  match self {
    ConfigReadFailed(origin~, reason~) =>
      union_variant(
        "ConfigReadFailed",
        Json::object({
          "origin": origin.to_json(),
          "reason": Json::string(reason),
        }),
      )
    ConfigParseFailed(origin~, reason~) =>
      union_variant(
        "ConfigParseFailed",
        Json::object({
          "origin": origin.to_json(),
          "reason": Json::string(reason),
        }),
      )
    ConfigTooLarge(origin~) =>
      union_variant(
        "ConfigTooLarge",
        Json::object({ "origin": origin.to_json() }),
      )
    InvalidMountName(origin~, name~, rule~) =>
      union_variant(
        "InvalidMountName",
        Json::object({
          "origin": origin.to_json(),
          "name": Json::string(name),
          "rule": rule.to_json(),
        }),
      )
    InvalidBundleEntry(origin~, name~, reason~) =>
      union_variant(
        "InvalidBundleEntry",
        Json::object({
          "origin": origin.to_json(),
          "name": Json::string(name),
          "reason": Json::string(reason),
        }),
      )
    InvalidDiscoverySetting(origin~, key~, reason~) =>
      union_variant(
        "InvalidDiscoverySetting",
        Json::object({
          "origin": origin.to_json(),
          "key": Json::string(key),
          "reason": Json::string(reason),
        }),
      )
    DiscoveryLimitReached(strategy~, container~, limit~) =>
      union_variant(
        "DiscoveryLimitReached",
        Json::object({
          "strategy": strategy.to_json(),
          "container": container.to_json(),
          "limit": limit.to_json(),
        }),
      )
    DiscoveryScopeUnreadable(strategy~, container~, reason~) =>
      union_variant(
        "DiscoveryScopeUnreadable",
        Json::object({
          "strategy": strategy.to_json(),
          "container": container.to_json(),
          "reason": Json::string(reason),
        }),
      )
  }
}

///|
pub impl @json.FromJson for SourceProblem with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "ConfigReadFailed" =>
      ConfigReadFailed(
        origin=required_field(payload, inner, "origin"),
        reason=required_field(payload, inner, "reason"),
      )
    "ConfigParseFailed" =>
      ConfigParseFailed(
        origin=required_field(payload, inner, "origin"),
        reason=required_field(payload, inner, "reason"),
      )
    "ConfigTooLarge" =>
      ConfigTooLarge(origin=required_field(payload, inner, "origin"))
    "InvalidMountName" =>
      InvalidMountName(
        origin=required_field(payload, inner, "origin"),
        name=required_field(payload, inner, "name"),
        rule=required_field(payload, inner, "rule"),
      )
    "InvalidBundleEntry" =>
      InvalidBundleEntry(
        origin=required_field(payload, inner, "origin"),
        name=required_field(payload, inner, "name"),
        reason=required_field(payload, inner, "reason"),
      )
    "InvalidDiscoverySetting" =>
      InvalidDiscoverySetting(
        origin=required_field(payload, inner, "origin"),
        key=required_field(payload, inner, "key"),
        reason=required_field(payload, inner, "reason"),
      )
    "DiscoveryLimitReached" =>
      DiscoveryLimitReached(
        strategy=required_field(payload, inner, "strategy"),
        container=required_field(payload, inner, "container"),
        limit=required_field(payload, inner, "limit"),
      )
    "DiscoveryScopeUnreadable" =>
      DiscoveryScopeUnreadable(
        strategy=required_field(payload, inner, "strategy"),
        container=required_field(payload, inner, "container"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("unknown SourceProblem constructor \"\{other}\"")
  }
}

///|
/// The full reply to `list_workspace_sources`.
#derive(Eq, Debug)
pub(all) struct WorkspaceSources {
  workspace : WorkspaceId
  sources : ReadOnlyArray[WorkspaceSource]
  problems : ReadOnlyArray[SourceProblem]
}

///|
pub impl ToJson for WorkspaceSources with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "sources": Json::array(self.sources.iter().map(s => s.to_json()).collect()),
    "problems": Json::array(
      self.problems.iter().map(p => p.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WorkspaceSources with fn from_json(json, path) {
  let workspace : WorkspaceId = required_field(json, path, "workspace")
  let sources : Array[WorkspaceSource] = required_field(json, path, "sources")
  let problems : Array[SourceProblem] = required_field(json, path, "problems")
  {
    workspace,
    sources: ReadOnlyArray::from_array(sources),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
pub extend SourceIdError with Eq::{not_equal, equal}

///|
pub extend SourceIdError with @debug.Debug::{to_repr}

///|
pub extend SourceIdError with ToJson::{to_json}

///|
pub extend SourceIdError with @json.FromJson::{from_json}

///|
pub extend SourceId with Eq::{not_equal, equal}

///|
pub extend SourceId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend SourceId with Hash::{hash, hash_combine}

///|
pub extend SourceId with @debug.Debug::{to_repr}

///|
pub extend SourceId with Show::{output}

///|
pub extend SourceId with ToJson::{to_json}

///|
pub extend SourceId with @json.FromJson::{from_json}

///|
pub extend SourceNameRule with Eq::{not_equal, equal}

///|
pub extend SourceNameRule with @debug.Debug::{to_repr}

///|
pub extend SourceNameRule with ToJson::{to_json}

///|
pub extend SourceNameRule with @json.FromJson::{from_json}

///|
pub extend SourceNameError with Eq::{not_equal, equal}

///|
pub extend SourceNameError with @debug.Debug::{to_repr}

///|
pub extend SourceNameError with ToJson::{to_json}

///|
pub extend SourceNameError with @json.FromJson::{from_json}

///|
pub extend SourceName with Eq::{not_equal, equal}

///|
pub extend SourceName with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend SourceName with Hash::{hash, hash_combine}

///|
pub extend SourceName with @debug.Debug::{to_repr}

///|
pub extend SourceName with Show::{output}

///|
pub extend SourceName with ToJson::{to_json}

///|
pub extend SourceName with @json.FromJson::{from_json}

///|
pub extend OpenIdRule with Eq::{not_equal, equal}

///|
pub extend OpenIdRule with @debug.Debug::{to_repr}

///|
pub extend OpenIdRule with ToJson::{to_json}

///|
pub extend OpenIdRule with @json.FromJson::{from_json}

///|
pub extend AdapterIdError with Eq::{not_equal, equal}

///|
pub extend AdapterIdError with @debug.Debug::{to_repr}

///|
pub extend AdapterIdError with ToJson::{to_json}

///|
pub extend AdapterIdError with @json.FromJson::{from_json}

///|
pub extend AdapterId with Eq::{not_equal, equal}

///|
pub extend AdapterId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend AdapterId with Hash::{hash, hash_combine}

///|
pub extend AdapterId with @debug.Debug::{to_repr}

///|
pub extend AdapterId with Show::{output}

///|
pub extend AdapterId with ToJson::{to_json}

///|
pub extend AdapterId with @json.FromJson::{from_json}

///|
pub extend MountKindError with Eq::{not_equal, equal}

///|
pub extend MountKindError with @debug.Debug::{to_repr}

///|
pub extend MountKindError with ToJson::{to_json}

///|
pub extend MountKindError with @json.FromJson::{from_json}

///|
pub extend MountKind with Eq::{not_equal, equal}

///|
pub extend MountKind with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend MountKind with Hash::{hash, hash_combine}

///|
pub extend MountKind with @debug.Debug::{to_repr}

///|
pub extend MountKind with Show::{output}

///|
pub extend MountKind with ToJson::{to_json}

///|
pub extend MountKind with @json.FromJson::{from_json}

///|
pub extend TreePathRule with Eq::{not_equal, equal}

///|
pub extend TreePathRule with @debug.Debug::{to_repr}

///|
pub extend TreePathRule with ToJson::{to_json}

///|
pub extend TreePathRule with @json.FromJson::{from_json}

///|
pub extend TreePathError with Eq::{not_equal, equal}

///|
pub extend TreePathError with @debug.Debug::{to_repr}

///|
pub extend TreePathError with ToJson::{to_json}

///|
pub extend TreePathError with @json.FromJson::{from_json}

///|
pub extend TreePath with Eq::{not_equal, equal}

///|
pub extend TreePath with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend TreePath with Hash::{hash, hash_combine}

///|
pub extend TreePath with @debug.Debug::{to_repr}

///|
pub extend TreePath with Show::{output}

///|
pub extend TreePath with ToJson::{to_json}

///|
pub extend TreePath with @json.FromJson::{from_json}

///|
pub extend ConfigOriginError with Eq::{not_equal, equal}

///|
pub extend ConfigOriginError with @debug.Debug::{to_repr}

///|
pub extend ConfigOriginError with ToJson::{to_json}

///|
pub extend ConfigOriginError with @json.FromJson::{from_json}

///|
pub extend ConfigOrigin with Eq::{not_equal, equal}

///|
pub extend ConfigOrigin with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ConfigOrigin with Hash::{hash, hash_combine}

///|
pub extend ConfigOrigin with @debug.Debug::{to_repr}

///|
pub extend ConfigOrigin with Show::{output}

///|
pub extend ConfigOrigin with ToJson::{to_json}

///|
pub extend ConfigOrigin with @json.FromJson::{from_json}

///|
pub extend InTreeLocation with Eq::{not_equal, equal}

///|
pub extend InTreeLocation with @debug.Debug::{to_repr}

///|
pub extend InTreeLocation with ToJson::{to_json}

///|
pub extend InTreeLocation with @json.FromJson::{from_json}

///|
pub extend SourceRole with Eq::{not_equal, equal}

///|
pub extend SourceRole with @debug.Debug::{to_repr}

///|
pub extend SourceRole with ToJson::{to_json}

///|
pub extend SourceRole with @json.FromJson::{from_json}

///|
pub extend SourceAccess with Eq::{not_equal, equal}

///|
pub extend SourceAccess with @debug.Debug::{to_repr}

///|
pub extend SourceAccess with ToJson::{to_json}

///|
pub extend SourceAccess with @json.FromJson::{from_json}

///|
pub extend TrustTier with Eq::{not_equal, equal}

///|
pub extend TrustTier with @debug.Debug::{to_repr}

///|
pub extend TrustTier with ToJson::{to_json}

///|
pub extend TrustTier with @json.FromJson::{from_json}

///|
pub extend InTreeStatus with Eq::{not_equal, equal}

///|
pub extend InTreeStatus with @debug.Debug::{to_repr}

///|
pub extend InTreeStatus with ToJson::{to_json}

///|
pub extend InTreeStatus with @json.FromJson::{from_json}

///|
pub extend ResolvedMountStatus with Eq::{not_equal, equal}

///|
pub extend ResolvedMountStatus with @debug.Debug::{to_repr}

///|
pub extend ResolvedMountStatus with ToJson::{to_json}

///|
pub extend ResolvedMountStatus with @json.FromJson::{from_json}

///|
pub extend MountRefusalReason with Eq::{not_equal, equal}

///|
pub extend MountRefusalReason with @debug.Debug::{to_repr}

///|
pub extend MountRefusalReason with ToJson::{to_json}

///|
pub extend MountRefusalReason with @json.FromJson::{from_json}

///|
pub extend InTreeSource with Eq::{not_equal, equal}

///|
pub extend InTreeSource with @debug.Debug::{to_repr}

///|
pub extend InTreeSource with ToJson::{to_json}

///|
pub extend InTreeSource with @json.FromJson::{from_json}

///|
pub extend ResolvedMount with Eq::{not_equal, equal}

///|
pub extend ResolvedMount with @debug.Debug::{to_repr}

///|
pub extend ResolvedMount with ToJson::{to_json}

///|
pub extend ResolvedMount with @json.FromJson::{from_json}

///|
pub extend RefusedMount with Eq::{not_equal, equal}

///|
pub extend RefusedMount with @debug.Debug::{to_repr}

///|
pub extend RefusedMount with ToJson::{to_json}

///|
pub extend RefusedMount with @json.FromJson::{from_json}

///|
pub extend MountedSource with Eq::{not_equal, equal}

///|
pub extend MountedSource with @debug.Debug::{to_repr}

///|
pub extend MountedSource with ToJson::{to_json}

///|
pub extend MountedSource with @json.FromJson::{from_json}

///|
pub extend WorkspaceSource with Eq::{not_equal, equal}

///|
pub extend WorkspaceSource with @debug.Debug::{to_repr}

///|
pub extend WorkspaceSource with ToJson::{to_json}

///|
pub extend WorkspaceSource with @json.FromJson::{from_json}

///|
pub extend SourceProblem with Eq::{not_equal, equal}

///|
pub extend SourceProblem with @debug.Debug::{to_repr}

///|
pub extend SourceProblem with ToJson::{to_json}

///|
pub extend SourceProblem with @json.FromJson::{from_json}

///|
pub extend WorkspaceSources with Eq::{not_equal, equal}

///|
pub extend WorkspaceSources with @debug.Debug::{to_repr}

///|
pub extend WorkspaceSources with ToJson::{to_json}

///|
pub extend WorkspaceSources with @json.FromJson::{from_json}
