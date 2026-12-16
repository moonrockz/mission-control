///|
/// A rule of a single-line trimmed text value such as a project title, project
/// caption or workspace name.
#derive(Eq, Debug)
pub(all) enum SingleLineRule {
  /// The text is empty.
  Empty
  /// The text has more characters than the limit of its type.
  TooLong
  /// The text starts or ends with whitespace.
  Padding
  /// The text has a control character such as a line break or tab.
  ControlCharacter
}

///|
fn SingleLineRule::json_name(self : SingleLineRule) -> String {
  match self {
    Empty => "Empty"
    TooLong => "TooLong"
    Padding => "Padding"
    ControlCharacter => "ControlCharacter"
  }
}

///|
fn SingleLineRule::problem_text(self : SingleLineRule, limit : Int32) -> String {
  match self {
    Empty => "is empty"
    TooLong => "has more than \{limit} characters"
    Padding => "starts or ends with whitespace"
    ControlCharacter => "has a control character"
  }
}

///|
pub impl ToJson for SingleLineRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for SingleLineRule with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Empty, TooLong, Padding, ControlCharacter],
    SingleLineRule::json_name,
  )
}

///|
fn is_control_char(c : Char) -> Bool {
  let code = c.to_int()
  code < 0x20 || code == 0x7f
}

///|
fn is_padding_space(c : Char) -> Bool {
  c == ' ' || c == '\u{00a0}' || c == '\u{3000}'
}

///|
fn check_single_line(text : String, max_len : Int32) -> SingleLineRule? {
  let mut count = 0
  let mut first : Char? = None
  let mut last : Char? = None
  for c in text {
    if is_control_char(c) {
      return Some(ControlCharacter)
    }
    if first is None {
      first = Some(c)
    }
    last = Some(c)
    count += 1
  }
  if count == 0 {
    return Some(Empty)
  }
  if (first is Some(f) && is_padding_space(f)) ||
    (last is Some(l) && is_padding_space(l)) {
    return Some(Padding)
  }
  if count > max_len {
    return Some(TooLong)
  }
  None
}

///|
/// A rule of a Mission Control RFC 8141 URN identifier.
#derive(Eq, Debug)
pub(all) enum UrnRule {
  /// The text does not start with the required URN prefix.
  Prefix
  /// The namespace-specific string does not have 1 to 128 characters.
  Length
  /// The namespace-specific string does not start with a lower-case letter or digit.
  FirstCharacter
  /// The namespace-specific string has a character other than a-z, 0-9 or `-`.
  Characters
}

///|
fn UrnRule::json_name(self : UrnRule) -> String {
  match self {
    Prefix => "Prefix"
    Length => "Length"
    FirstCharacter => "FirstCharacter"
    Characters => "Characters"
  }
}

///|
fn UrnRule::problem_text(self : UrnRule, prefix : String) -> String {
  match self {
    Prefix => "does not start with \"\{prefix}\""
    Length => "does not have 1 to 128 characters after \"\{prefix}\""
    FirstCharacter =>
      "does not start with a lower-case letter or digit after \"\{prefix}\""
    Characters =>
      "has a character after \"\{prefix}\" that is not a lower-case letter, a digit or a hyphen"
  }
}

///|
pub impl ToJson for UrnRule with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for UrnRule with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Prefix, Length, FirstCharacter, Characters],
    UrnRule::json_name,
  )
}

///|
fn check_urn(text : String, prefix : String) -> UrnRule? {
  guard text.strip_prefix(prefix) is Some(nss) else { return Some(Prefix) }
  let length = nss.iter().count()
  guard length >= 1 && length <= 128 else { return Some(Length) }
  guard nss.iter().head() is Some('a'..<='z' | '0'..<='9') else {
    return Some(FirstCharacter)
  }
  guard nss.iter().all(c => c is ('a'..<='z' | '0'..<='9' | '-')) else {
    return Some(Characters)
  }
  None
}

///|
let project_urn_prefix : String = "urn:mc:proj:"

///|
/// Raised when a text is not a project URN identifier.
#derive(Eq, Debug)
pub(all) suberror ProjectIdError {
  /// The text, and the first rule that it breaks.
  InvalidProjectId(text~ : String, rule~ : UrnRule)
}

///|
pub impl ToJson for ProjectIdError with fn to_json(self) {
  match self {
    InvalidProjectId(text~, rule~) =>
      union_variant(
        "InvalidProjectId",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for ProjectIdError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidProjectId" =>
      InvalidProjectId(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidProjectId")
  }
}

///|
/// The deterministic RFC 8141 URN identifier of a project: `urn:mc:proj:<nss>`.
#derive(Eq, Compare, Hash, Debug)
struct ProjectId {
  urn : String
}

///|
/// Parses a project URN identifier (`urn:mc:proj:<nss>`).
pub fn ProjectId::ProjectId(text : String) -> ProjectId raise ProjectIdError {
  match check_urn(text, project_urn_prefix) {
    Some(rule) => raise InvalidProjectId(text~, rule~)
    None => { urn: text, }
  }
}

///|
/// The full URN string, such as `urn:mc:proj:payments-a1b2c3d4`.
pub fn ProjectId::to_string(self : ProjectId) -> String {
  self.urn
}

///|
/// The short namespace-specific suffix after `urn:mc:proj:`, such as
/// `payments-a1b2c3d4`.
pub fn ProjectId::short_id(self : ProjectId) -> String {
  match self.urn.strip_prefix(project_urn_prefix) {
    Some(nss) => nss.to_owned()
    None => self.urn
  }
}

///|
pub impl Show for ProjectId with fn output(self, logger) {
  logger.write_string(self.urn)
}

///|
pub impl ToJson for ProjectId with fn to_json(self) {
  Json::string(self.urn)
}

///|
pub impl @json.FromJson for ProjectId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ProjectId::ProjectId(text) catch {
    InvalidProjectId(text~, rule~) => {
      let problem = rule.problem_text(project_urn_prefix)
      raise path.error("the project ID \"\{text}\" \{problem}")
    }
  }
}

///|
/// Raised when a text is not a valid project display title.
#derive(Eq, Debug)
pub(all) suberror ProjectTitleError {
  /// The text, and the first rule that it breaks.
  InvalidProjectTitle(text~ : String, rule~ : SingleLineRule)
}

///|
pub impl ToJson for ProjectTitleError with fn to_json(self) {
  match self {
    InvalidProjectTitle(text~, rule~) =>
      union_variant(
        "InvalidProjectTitle",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for ProjectTitleError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidProjectTitle" =>
      InvalidProjectTitle(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidProjectTitle")
  }
}

///|
let max_project_title_len : Int32 = 120

///|
/// A single-line trimmed display title for a project (1 to 120 characters).
#derive(Eq, Compare, Hash, Debug)
struct ProjectTitle {
  text : String
}

///|
/// Parses a project display title: 1 to 120 characters, trimmed, no control
/// characters.
pub fn ProjectTitle::ProjectTitle(
  text : String,
) -> ProjectTitle raise ProjectTitleError {
  match check_single_line(text, max_project_title_len) {
    Some(rule) => raise InvalidProjectTitle(text~, rule~)
    None => { text, }
  }
}

///|
/// The single-line project display title text.
pub fn ProjectTitle::to_string(self : ProjectTitle) -> String {
  self.text
}

///|
pub impl Show for ProjectTitle with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for ProjectTitle with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for ProjectTitle with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ProjectTitle::ProjectTitle(text) catch {
    InvalidProjectTitle(text~, rule~) => {
      let problem = rule.problem_text(max_project_title_len)
      raise path.error("the project title \"\{text}\" \{problem}")
    }
  }
}

///|
/// Raised when a text is not a valid project caption.
#derive(Eq, Debug)
pub(all) suberror ProjectCaptionError {
  /// The text, and the first rule that it breaks.
  InvalidProjectCaption(text~ : String, rule~ : SingleLineRule)
}

///|
pub impl ToJson for ProjectCaptionError with fn to_json(self) {
  match self {
    InvalidProjectCaption(text~, rule~) =>
      union_variant(
        "InvalidProjectCaption",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for ProjectCaptionError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidProjectCaption" =>
      InvalidProjectCaption(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidProjectCaption")
  }
}

///|
let max_project_caption_len : Int32 = 240

///|
/// A single-line trimmed subtitle or caption for a project (1 to 240 characters).
#derive(Eq, Compare, Hash, Debug)
struct ProjectCaption {
  text : String
}

///|
/// Parses a project caption: 1 to 240 characters, trimmed, no control
/// characters.
pub fn ProjectCaption::ProjectCaption(
  text : String,
) -> ProjectCaption raise ProjectCaptionError {
  match check_single_line(text, max_project_caption_len) {
    Some(rule) => raise InvalidProjectCaption(text~, rule~)
    None => { text, }
  }
}

///|
/// The single-line project caption text.
pub fn ProjectCaption::to_string(self : ProjectCaption) -> String {
  self.text
}

///|
pub impl Show for ProjectCaption with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for ProjectCaption with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for ProjectCaption with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ProjectCaption::ProjectCaption(text) catch {
    InvalidProjectCaption(text~, rule~) => {
      let problem = rule.problem_text(max_project_caption_len)
      raise path.error("the project caption \"\{text}\" \{problem}")
    }
  }
}

///|
/// Raised when a number is not a time.
#derive(Eq, Debug)
pub(all) suberror UnixMillisError {
  /// The number is less than 0.
  BelowZero(Int64)
}

///|
pub impl ToJson for UnixMillisError with fn to_json(self) {
  match self {
    BelowZero(value) => union_variant("BelowZero", ToJson::to_json(value))
  }
}

///|
pub impl @json.FromJson for UnixMillisError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "BelowZero" => BelowZero(@json.from_json(payload, path=inner))
    other => raise inner.error("\"\{other}\" is not BelowZero")
  }
}

///|
/// A time as the number of milliseconds since 1970-01-01T00:00:00Z.
///
/// The JSON form is a text, such as `"1764720000000"`. This is the form that
/// MoonBit uses for each `Int64`, because a JSON number can lose digits.
#derive(Eq, Compare, Hash, Debug)
struct UnixMillis {
  value : Int64
}

///|
/// Makes a time from a number of milliseconds that is 0 or more.
pub fn UnixMillis::UnixMillis(
  value : Int64,
) -> UnixMillis raise UnixMillisError {
  guard value >= 0L else { raise BelowZero(value) }
  { value, }
}

///|
/// Returns the Unix epoch (`0L`).
pub fn UnixMillis::zero() -> UnixMillis {
  { value: 0L, }
}

///|
/// Returns the next millisecond (`self + 1`).
pub fn UnixMillis::next(self : UnixMillis) -> UnixMillis {
  { value: self.value + 1L, }
}

///|
pub fn UnixMillis::to_int64(self : UnixMillis) -> Int64 {
  self.value
}

///|
pub impl ToJson for UnixMillis with fn to_json(self) {
  ToJson::to_json(self.value)
}

///|
pub impl @json.FromJson for UnixMillis with fn from_json(json, path) {
  let value : Int64 = @json.from_json(json, path~)
  UnixMillis::UnixMillis(value) catch {
    BelowZero(value) => raise path.error("the time \{value} is less than 0")
  }
}

///|
/// Whether the folder of a project or workspace exists.
#derive(Eq, Debug)
pub(all) enum FolderState {
  Present
  Missing
}

///|
fn FolderState::json_name(self : FolderState) -> String {
  match self {
    Present => "Present"
    Missing => "Missing"
  }
}

///|
pub impl ToJson for FolderState with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for FolderState with fn from_json(json, path) {
  case_of_name(json, path, [Present, Missing], FolderState::json_name)
}

///|
/// The details of a project, as the server gives them to each view.
///
/// `name`, `parent` and `path` are display strings supplied by the server.
#derive(Eq, Debug, ToJson)
pub(all) struct Project {
  /// A local sample project. The server verifies ownership separately.
  demo : Bool
  registration : RegistrationSummary?
  id : ProjectId
  /// The name of the folder or repository.
  name : String
  /// The single-line display title of the project.
  title : ProjectTitle
  /// An optional single-line caption or subtitle.
  caption : ProjectCaption?
  /// The parent folder. It is set while another project has the same display title.
  parent : String?
  /// The canonical path of the folder or repository store.
  path : String
  /// The VCS backend identifier (`folder`, `git`, etc.).
  backend : BackendId
  folder : FolderState
  /// The time when the user added the project.
  added : UnixMillis
  /// The time when the user opened the project last, if the user opened it.
  opened : UnixMillis?
}

///|
pub impl @json.FromJson for Project with fn from_json(json, path) {
  {
    demo: optional_field(json, path, "demo").unwrap_or(false),
    registration: optional_field(json, path, "registration"),
    id: required_field(json, path, "id"),
    name: required_field(json, path, "name"),
    title: required_field(json, path, "title"),
    caption: optional_field(json, path, "caption"),
    parent: optional_field(json, path, "parent"),
    path: required_field(json, path, "path"),
    backend: required_field(json, path, "backend"),
    folder: required_field(json, path, "folder"),
    added: required_field(json, path, "added"),
    opened: optional_field(json, path, "opened"),
  }
}

///|
/// Reads a field of a JSON object.
fn[T : @json.FromJson] required_field(
  json : Json,
  path : @json.DecodeContext,
  key : String,
) -> T raise @json.JsonDecodeError {
  match optional_field(json, path, key) {
    Some(value) => value
    None => raise path.error("the field \"\{key}\" is missing")
  }
}

///|
/// Reads a field of a JSON object. The field can be absent or null. The derived
/// `FromJson` of a struct refuses null.
fn[T : @json.FromJson] optional_field(
  json : Json,
  path : @json.DecodeContext,
  key : String,
) -> T? raise @json.JsonDecodeError {
  guard json is Object(fields) else { raise path.error("expected an object") }
  match fields.get(key) {
    None | Some(Null) => None
    Some(value) => Some(@json.from_json(value, path=path.add_key(key)))
  }
}

///|
pub extend SingleLineRule with Eq::{not_equal, equal}

///|
pub extend SingleLineRule with @debug.Debug::{to_repr}

///|
pub extend SingleLineRule with ToJson::{to_json}

///|
pub extend SingleLineRule with @json.FromJson::{from_json}

///|
pub extend UrnRule with Eq::{not_equal, equal}

///|
pub extend UrnRule with @debug.Debug::{to_repr}

///|
pub extend UrnRule with ToJson::{to_json}

///|
pub extend UrnRule with @json.FromJson::{from_json}

///|
pub extend ProjectIdError with Eq::{not_equal, equal}

///|
pub extend ProjectIdError with @debug.Debug::{to_repr}

///|
pub extend ProjectIdError with ToJson::{to_json}

///|
pub extend ProjectIdError with @json.FromJson::{from_json}

///|
pub extend ProjectId with Eq::{not_equal, equal}

///|
pub extend ProjectId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ProjectId with Hash::{hash, hash_combine}

///|
pub extend ProjectId with @debug.Debug::{to_repr}

///|
pub extend ProjectId with Show::{output}

///|
pub extend ProjectId with ToJson::{to_json}

///|
pub extend ProjectId with @json.FromJson::{from_json}

///|
pub extend ProjectTitleError with Eq::{not_equal, equal}

///|
pub extend ProjectTitleError with @debug.Debug::{to_repr}

///|
pub extend ProjectTitleError with ToJson::{to_json}

///|
pub extend ProjectTitleError with @json.FromJson::{from_json}

///|
pub extend ProjectTitle with Eq::{not_equal, equal}

///|
pub extend ProjectTitle with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ProjectTitle with Hash::{hash, hash_combine}

///|
pub extend ProjectTitle with @debug.Debug::{to_repr}

///|
pub extend ProjectTitle with Show::{output}

///|
pub extend ProjectTitle with ToJson::{to_json}

///|
pub extend ProjectTitle with @json.FromJson::{from_json}

///|
pub extend ProjectCaptionError with Eq::{not_equal, equal}

///|
pub extend ProjectCaptionError with @debug.Debug::{to_repr}

///|
pub extend ProjectCaptionError with ToJson::{to_json}

///|
pub extend ProjectCaptionError with @json.FromJson::{from_json}

///|
pub extend ProjectCaption with Eq::{not_equal, equal}

///|
pub extend ProjectCaption with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ProjectCaption with Hash::{hash, hash_combine}

///|
pub extend ProjectCaption with @debug.Debug::{to_repr}

///|
pub extend ProjectCaption with Show::{output}

///|
pub extend ProjectCaption with ToJson::{to_json}

///|
pub extend ProjectCaption with @json.FromJson::{from_json}

///|
pub extend UnixMillisError with Eq::{not_equal, equal}

///|
pub extend UnixMillisError with @debug.Debug::{to_repr}

///|
pub extend UnixMillisError with ToJson::{to_json}

///|
pub extend UnixMillisError with @json.FromJson::{from_json}

///|
pub extend UnixMillis with Eq::{not_equal, equal}

///|
pub extend UnixMillis with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend UnixMillis with Hash::{hash, hash_combine}

///|
pub extend UnixMillis with @debug.Debug::{to_repr}

///|
pub extend UnixMillis with ToJson::{to_json}

///|
pub extend UnixMillis with @json.FromJson::{from_json}

///|
pub extend FolderState with Eq::{not_equal, equal}

///|
pub extend FolderState with @debug.Debug::{to_repr}

///|
pub extend FolderState with ToJson::{to_json}

///|
pub extend FolderState with @json.FromJson::{from_json}

///|
pub extend Project with Eq::{not_equal, equal}

///|
pub extend Project with @debug.Debug::{to_repr}

///|
pub extend Project with ToJson::{to_json}

///|
pub extend Project with @json.FromJson::{from_json}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RegistrationSummary {
  count : Int32
  pending : Bool
  revision : String
}
