// The kinds of effort of the workflow ledger (`honor-declared-subtypes`,
// design LED-1). A kind is one of the built-in kinds, a kind that the RDF
// files of a project declare, or a kind that this version does not know. The
// private events, the references, the shared journal and the replies use this
// one encoding.

///|
/// The largest number of characters of the IRI of a declared kind.
let max_effort_kind_iri_length : Int32 = 2048

///|
/// The largest number of characters of the label of a declared kind.
let max_effort_kind_label_length : Int32 = 200

///|
/// The largest number of characters of a kind that this version does not know.
let max_unknown_effort_kind_length : Int32 = 4096

///|
/// The built-in class that is nearest above a declared kind of effort.
#derive(Eq, Hash, Debug)
pub(all) enum EffortKindAncestor {
  Effort
  Epic
  Sprint
  Spree
  FeaturePush
  Campaign
  Workstream
}

///|
/// Every built-in class that can be above a declared kind, the general one
/// first.
pub fn EffortKindAncestor::all() -> ReadOnlyArray[EffortKindAncestor] {
  [Effort, Epic, Sprint, Spree, FeaturePush, Campaign, Workstream]
}

///|
/// The name of the class, which is also its JSON text.
pub fn EffortKindAncestor::name(self : EffortKindAncestor) -> String {
  match self {
    Effort => "Effort"
    Epic => "Epic"
    Sprint => "Sprint"
    Spree => "Spree"
    FeaturePush => "FeaturePush"
    Campaign => "Campaign"
    Workstream => "Workstream"
  }
}

///|
pub impl ToJson for EffortKindAncestor with fn to_json(self) {
  Json::string(self.name())
}

///|
pub impl @json.FromJson for EffortKindAncestor with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    EffortKindAncestor::all()[:],
    EffortKindAncestor::name,
  )
}

///|
/// A kind of effort that the RDF files of a project declare, as the ledger saw
/// it at the registration. The IRI is its identity. The label and the ancestor
/// are a record, so two values with one IRI are equal.
#derive(Debug)
pub struct DeclaredEffortKind {
  priv iri : String
  priv label : String
  priv ancestor : EffortKindAncestor
}

///|
/// Whether a text of one line cannot show this character: a control character
/// or a line break.
fn is_control_or_line_break(c : Char) -> Bool {
  let code = c.to_int()
  code < 0x20 ||
  (code >= 0x7f && code <= 0x9f) ||
  code == 0x2028 ||
  code == 0x2029
}

///|
/// Gives the reason why a text of a declared kind is not valid.
fn validate_effort_kind_text(text : String, max_length : Int32) -> String? {
  if text.trim().is_empty() {
    return Some("must not be empty or blank")
  }
  let mut count = 0
  for c in text {
    if is_control_or_line_break(c) {
      return Some("must not contain control characters or line breaks")
    }
    count += 1
  }
  if count > max_length {
    return Some("must have at most \{max_length} characters")
  }
  None
}

///|
/// Gives the reason why a text is not the IRI of a declared kind.
fn validate_effort_kind_iri(text : String) -> String? {
  if validate_effort_kind_text(text, max_effort_kind_iri_length) is Some(reason) {
    return Some(reason)
  }
  if text.iter().any(c => c == ' ') {
    return Some("must not contain spaces")
  }
  match text.find(":") {
    Some(colon) if colon > 0 => None
    _ => Some("must be an absolute IRI")
  }
}

///|
/// The text for a message: the whole text, or the start of a long one.
fn start_of(text : String) -> String {
  let chars = text.iter().take(81).collect()
  if chars.length() <= 80 {
    text
  } else {
    "\{String::from_array(chars[:80])}…"
  }
}

///|
/// Makes a declared kind from the IRI and the label of its class and the
/// nearest built-in class above it.
pub fn DeclaredEffortKind::DeclaredEffortKind(
  iri~ : String,
  label~ : String,
  ancestor~ : EffortKindAncestor,
) -> DeclaredEffortKind raise WorkflowLedgerWireError {
  if validate_effort_kind_iri(iri) is Some(reason) {
    raise InvalidEffortKind(text=start_of(iri), reason="the IRI \{reason}")
  }
  if validate_effort_kind_text(label, max_effort_kind_label_length)
    is Some(reason) {
    raise InvalidEffortKind(text=start_of(label), reason="the label \{reason}")
  }
  { iri, label, ancestor, }
}

///|
/// The IRI of the class, which is the identity of the kind.
pub fn DeclaredEffortKind::iri(self : DeclaredEffortKind) -> String {
  self.iri
}

///|
/// The label of the class at the registration.
pub fn DeclaredEffortKind::label(self : DeclaredEffortKind) -> String {
  self.label
}

///|
/// The nearest built-in class above the kind at the registration.
pub fn DeclaredEffortKind::ancestor(
  self : DeclaredEffortKind,
) -> EffortKindAncestor {
  self.ancestor
}

///|
pub impl Eq for DeclaredEffortKind with fn equal(self, other) {
  self.iri == other.iri
}

///|
pub impl Hash for DeclaredEffortKind with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.iri, hasher)
}

///|
pub impl ToJson for DeclaredEffortKind with fn to_json(self) {
  Json::object({
    "iri": Json::string(self.iri),
    "label": Json::string(self.label),
    "ancestor": self.ancestor.to_json(),
  })
}

///|
pub impl @json.FromJson for DeclaredEffortKind with fn from_json(json, path) {
  let iri : String = required_field(json, path, "iri")
  let label : String = required_field(json, path, "label")
  let ancestor : EffortKindAncestor = required_field(json, path, "ancestor")
  DeclaredEffortKind(iri~, label~, ancestor~) catch {
    err => raise path.error(err.message())
  }
}

///|
/// A kind of effort that this version does not know: a text, or a constructor
/// with a payload of a later version. The ledger keeps it as it is and writes
/// it again with the same meaning.
#derive(Debug)
pub struct UnknownEffortKind {
  /// The value, with the keys of each object in order.
  priv value : Json
  /// The text itself, or the JSON text of a constructor.
  priv text : String
}

///|
/// Keeps a text that names no built-in kind.
pub fn UnknownEffortKind::of_text(
  text : String,
) -> UnknownEffortKind raise WorkflowLedgerWireError {
  if text.trim().is_empty() {
    raise InvalidEffortKind(text~, reason="must not be empty or blank")
  }
  if WireEffortKind::builtin(text) is Some(_) {
    raise InvalidEffortKind(text~, reason="is the name of a built-in kind")
  }
  check_unknown_effort_kind_length(text)
  { value: Json::string(text), text, }
}

///|
/// Keeps a constructor of a later version: an object with one key.
fn UnknownEffortKind::of_constructor(
  json : Json,
) -> UnknownEffortKind raise WorkflowLedgerWireError {
  let value = with_sorted_keys(json)
  let text = value.stringify()
  check_unknown_effort_kind_length(text)
  { value, text, }
}

///|
/// Refuses a too large kind.
fn check_unknown_effort_kind_length(
  text : String,
) -> Unit raise WorkflowLedgerWireError {
  if text.iter().count() > max_unknown_effort_kind_length {
    raise InvalidEffortKind(
      text=start_of(text),
      reason="must have at most \{max_unknown_effort_kind_length} characters",
    )
  }
}

///|
/// The same JSON value with the keys of each object in order.
fn with_sorted_keys(json : Json) -> Json {
  match json {
    Object(fields) => {
      let keys = fields.keys().collect()
      keys.sort_by(compare_code_points)
      let sorted : Map[String, Json] = Map([])
      for key in keys {
        if fields.get(key) is Some(value) {
          sorted[key] = with_sorted_keys(value)
        }
      }
      Json::object(sorted)
    }
    Array(items) => Json::array(items.map(with_sorted_keys))
    _ => json
  }
}

///|
/// The text of the kind, or the JSON text of a constructor.
pub fn UnknownEffortKind::text(self : UnknownEffortKind) -> String {
  self.text
}

///|
/// The text of the kind for one line of a report. A text with a control
/// character has its JSON form, so a record cannot change the terminal.
pub fn UnknownEffortKind::label(self : UnknownEffortKind) -> String {
  if !self.text.iter().any(is_control_or_line_break) {
    return self.text
  }
  let out = StringBuilder()
  for c in self.text {
    if is_control_or_line_break(c) {
      out.write_string("\\u\{hex4(c.to_int())}")
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// The four hexadecimal digits of a code below 65,536.
fn hex4(code : Int32) -> String {
  let digits = "0123456789abcdef".to_array()
  let out = StringBuilder()
  for shift in [12, 8, 4, 0] {
    out.write_char(digits[(code >> shift) & 15])
  }
  out.to_string()
}

///|
/// Every text in the value: the text itself, or each key and each text of a
/// constructor.
fn UnknownEffortKind::texts(self : UnknownEffortKind) -> Array[String] {
  let texts : Array[String] = []
  fn visit(json : Json) -> Unit {
    match json {
      String(text) => texts.push(text)
      Object(fields) =>
        for key, value in fields {
          texts.push(key)
          visit(value)
        }
      Array(items) =>
        for item in items {
          visit(item)
        }
      _ => ()
    }
  }
  visit(self.value)
  texts
}

///|
/// Whether the kind is a text and not a constructor with a payload.
pub fn UnknownEffortKind::is_text(self : UnknownEffortKind) -> Bool {
  self.value is String(_)
}

///|
pub impl Eq for UnknownEffortKind with fn equal(self, other) {
  self.text == other.text && self.is_text() == other.is_text()
}

///|
pub impl Hash for UnknownEffortKind with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.text, hasher)
}

///|
pub impl ToJson for UnknownEffortKind with fn to_json(self) {
  self.value
}

///|
/// Classification of a planning effort group. A kind gives no new gate and no
/// automatic schedule (`design.md` TERM-1).
#derive(Eq, Hash, Debug)
pub(all) enum WireEffortKind {
  Epic
  Sprint
  Spree
  FeaturePush
  Campaign
  Workstream
  /// A kind that the RDF files of a project declare below `mc:Effort`.
  Declared(DeclaredEffortKind)
  /// A kind of a later version. The ledger reads it and does not accept it for
  /// a new effort.
  Unknown(UnknownEffortKind)
}

///|
/// The built-in kinds, in the order of the documentation.
pub fn WireEffortKind::builtins() -> ReadOnlyArray[WireEffortKind] {
  [Epic, Sprint, Spree, FeaturePush, Campaign, Workstream]
}

///|
/// The built-in kind with exactly this name.
pub fn WireEffortKind::builtin(name : String) -> WireEffortKind? {
  WireEffortKind::builtins().iter().find_first(kind => kind.label() == name)
}

///|
/// The kind that a text names before a dictionary resolves it: a built-in kind
/// or a text that only the dictionary of the project can resolve.
pub fn WireEffortKind::of_text(
  text : String,
) -> WireEffortKind raise WorkflowLedgerWireError {
  match WireEffortKind::builtin(text) {
    Some(kind) => kind
    None => Unknown(UnknownEffortKind::of_text(text))
  }
}

///|
/// The name of the kind for a person: the label of a declared kind, and the
/// recorded text of a kind that this version does not know.
pub fn WireEffortKind::label(self : WireEffortKind) -> String {
  match self {
    Epic => "Epic"
    Sprint => "Sprint"
    Spree => "Spree"
    FeaturePush => "FeaturePush"
    Campaign => "Campaign"
    Workstream => "Workstream"
    Declared(kind) => kind.label()
    Unknown(kind) => kind.label()
  }
}

///|
/// Every text of the kind that a person or a file of a project wrote. A check
/// before a publication looks at each of them. A built-in kind has none.
pub fn WireEffortKind::free_texts(
  self : WireEffortKind,
) -> ReadOnlyArray[String] {
  match self {
    Epic | Sprint | Spree | FeaturePush | Campaign | Workstream => []
    Declared(kind) => [kind.iri(), kind.label()]
    Unknown(kind) => ReadOnlyArray::from_array(kind.texts())
  }
}

///|
pub impl ToJson for WireEffortKind with fn to_json(self) {
  match self {
    Declared(kind) => union_variant("Declared", kind.to_json())
    Unknown(kind) => kind.to_json()
    _ => Json::string(self.label())
  }
}

///|
/// Reads a built-in kind, a declared kind, or a kind of a later version. A
/// `Declared` value that breaks a rule is an error and not an unknown kind.
pub impl @json.FromJson for WireEffortKind with fn from_json(json, path) {
  match json {
    String(text) =>
      WireEffortKind::of_text(text) catch {
        err => raise path.error(err.message())
      }
    Object(fields) if fields.length() == 1 =>
      match fields.get("Declared") {
        Some(payload) =>
          Declared(@json.from_json(payload, path=path.add_key("Declared")))
        None =>
          Unknown(UnknownEffortKind::of_constructor(json)) catch {
            err => raise path.error(err.message())
          }
      }
    _ =>
      raise path.error(
        "a kind of effort must be a text or an object with one constructor",
      )
  }
}

///|
pub extend WireEffortKind with ToJson::{to_json}

///|
pub extend EffortKindAncestor with ToJson::{to_json}

///|
pub extend DeclaredEffortKind with ToJson::{to_json}

///|
pub extend UnknownEffortKind with ToJson::{to_json}
