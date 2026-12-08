// Wire DTOs for `read_resource_view` (SRV-1, TRUST-1).
//
// Each union uses the coding-standards union encoding: an object with the
// constructor name as its sole key for payload variants, or a plain JSON string
// with the constructor name for unit variants.

///|
fn is_valid_wire_part_key(text : String) -> Bool {
  if text.is_empty() {
    return false
  }
  for seg in text.split(".") {
    if seg.is_empty() {
      return false
    }
    if seg.length() > 1 && seg.code_unit_at(0) == 48 {
      // No leading zeros on multi-digit segments.
      return false
    }
    if seg.length() > 9 {
      return false
    }
    for i in 0..<seg.length() {
      let cu = seg.code_unit_at(i)
      if cu < 48 || cu > 57 {
        return false
      }
    }
  }
  true
}

///|
fn require_valid_wire_part_key(
  text : String,
  path : @json.JsonPath,
) -> String raise @json.JsonDecodeError {
  if !is_valid_wire_part_key(text) {
    raise path.error("invalid part key \"\{text}\"")
  }
  text
}

///|
/// Location of a resource on the wire: `{"InWorkspace":{"path":"..."}}`.
#derive(Eq, Debug)
pub(all) enum WireLocation {
  InWorkspace(path~ : String)
}

///|
pub impl ToJson for WireLocation with fn to_json(self) {
  match self {
    InWorkspace(path~) =>
      Json::object({
        "InWorkspace": Json::object({ "path": Json::string(path) }),
      })
  }
}

///|
pub impl @json.FromJson for WireLocation with fn from_json(json, path) {
  guard json is Object(cases) &&
    cases.length() == 1 &&
    cases.iter().head() is Some((name, payload)) else {
    raise path.error("expected an object with one key for WireLocation")
  }
  let at = path.add_key(name)
  match name {
    "InWorkspace" => InWorkspace(path=required_field(payload, at, "path"))
    _ => raise at.error("unknown WireLocation variant \"\{name}\"")
  }
}

///|
/// Subject of a resource view on the wire: `Bound` or `Unbound`.
#derive(Eq, Debug)
pub(all) enum WireSubject {
  Bound(id~ : ResourceId, at~ : WireLocation)
  Unbound(at~ : WireLocation)
}

///|
pub impl ToJson for WireSubject with fn to_json(self) {
  match self {
    Bound(id~, at~) =>
      Json::object({
        "Bound": Json::object({ "id": id.to_json(), "at": at.to_json() }),
      })
    Unbound(at~) =>
      Json::object({ "Unbound": Json::object({ "at": at.to_json() }) })
  }
}

///|
pub impl @json.FromJson for WireSubject with fn from_json(json, path) {
  guard json is Object(cases) &&
    cases.length() == 1 &&
    cases.iter().head() is Some((name, payload)) else {
    raise path.error("expected an object with one key for WireSubject")
  }
  let at = path.add_key(name)
  match name {
    "Bound" =>
      Bound(
        id=required_field(payload, at, "id"),
        at=required_field(payload, at, "at"),
      )
    "Unbound" => Unbound(at=required_field(payload, at, "at"))
    _ => raise at.error("unknown WireSubject variant \"\{name}\"")
  }
}

///|
/// Kind of a part in a resource outline on the wire.
#derive(Eq, Debug)
pub(all) enum WirePartKind {
  Section(level~ : Int32)
  Heading(level~ : Int32)
  Paragraph
  List
  ListItem
  Table
  CodeBlock
  Quote
  Custom(name~ : String)
}

///|
pub impl ToJson for WirePartKind with fn to_json(self) {
  match self {
    Section(level~) =>
      Json::object({
        "Section": Json::object({ "level": @json.to_json(level) }),
      })
    Heading(level~) =>
      Json::object({
        "Heading": Json::object({ "level": @json.to_json(level) }),
      })
    Paragraph => Json::string("Paragraph")
    List => Json::string("List")
    ListItem => Json::string("ListItem")
    Table => Json::string("Table")
    CodeBlock => Json::string("CodeBlock")
    Quote => Json::string("Quote")
    Custom(name~) =>
      Json::object({ "Custom": Json::object({ "name": Json::string(name) }) })
  }
}

///|
pub impl @json.FromJson for WirePartKind with fn from_json(json, path) {
  match json {
    String(name) =>
      match name {
        "Paragraph" => Paragraph
        "List" => List
        "ListItem" => ListItem
        "Table" => Table
        "CodeBlock" => CodeBlock
        "Quote" => Quote
        _ => raise path.error("unknown WirePartKind variant \"\{name}\"")
      }
    Object(cases) => {
      guard cases.length() == 1 && cases.iter().head() is Some((name, payload)) else {
        raise path.error("expected an object with one key for WirePartKind")
      }
      let at = path.add_key(name)
      match name {
        "Section" => {
          let level : Int32 = required_field(payload, at, "level")
          if level < 1 || level > 6 {
            raise at
              .add_key("level")
              .error("section level must be between 1 and 6")
          }
          Section(level~)
        }
        "Heading" => {
          let level : Int32 = required_field(payload, at, "level")
          if level < 1 || level > 6 {
            raise at
              .add_key("level")
              .error("heading level must be between 1 and 6")
          }
          Heading(level~)
        }
        "Custom" => {
          let cname : String = required_field(payload, at, "name")
          if cname.trim().is_empty() {
            raise at.add_key("name").error("custom part kind name is empty")
          }
          Custom(name=cname)
        }
        _ => raise at.error("unknown WirePartKind variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for WirePartKind",
      )
  }
}

///|
/// Selector locating a part on the wire: `TextSpan` or `Scheme`.
#derive(Eq, Debug)
pub(all) enum WireSelector {
  TextSpan(start~ : Int32, end~ : Int32)
  Scheme(scheme~ : String, value~ : String)
}

///|
pub impl ToJson for WireSelector with fn to_json(self) {
  match self {
    TextSpan(start~, end~) =>
      Json::object({
        "TextSpan": Json::object({
          "start": @json.to_json(start),
          "end": @json.to_json(end),
        }),
      })
    Scheme(scheme~, value~) =>
      Json::object({
        "Scheme": Json::object({
          "scheme": Json::string(scheme),
          "value": Json::string(value),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireSelector with fn from_json(json, path) {
  guard json is Object(cases) &&
    cases.length() == 1 &&
    cases.iter().head() is Some((name, payload)) else {
    raise path.error("expected an object with one key for WireSelector")
  }
  let at = path.add_key(name)
  match name {
    "TextSpan" => {
      let start : Int32 = required_field(payload, at, "start")
      let end : Int32 = required_field(payload, at, "end")
      if start < 0 || end < start {
        raise at.error("invalid text span [\{start}, \{end})")
      }
      TextSpan(start~, end~)
    }
    "Scheme" => {
      let scheme : String = required_field(payload, at, "scheme")
      if scheme.trim().is_empty() {
        raise at.add_key("scheme").error("selector scheme is empty")
      }
      let value : String = required_field(payload, at, "value")
      Scheme(scheme~, value~)
    }
    _ => raise at.error("unknown WireSelector variant \"\{name}\"")
  }
}

///|
/// One flattened part of a resource view on the wire.
#derive(Eq, Debug)
pub(all) struct WirePart {
  key : String
  kind : WirePartKind
  title : String?
  selector : WireSelector
}

///|
pub impl ToJson for WirePart with fn to_json(self) {
  let obj : Map[String, Json] = {
    "key": Json::string(self.key),
    "kind": self.kind.to_json(),
  }
  if self.title is Some(t) {
    obj["title"] = Json::string(t)
  }
  obj["selector"] = self.selector.to_json()
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePart with fn from_json(json, path) {
  let raw_key : String = required_field(json, path, "key")
  let key = require_valid_wire_part_key(raw_key, path.add_key("key"))
  {
    key,
    kind: required_field(json, path, "kind"),
    title: optional_field(json, path, "title"),
    selector: required_field(json, path, "selector"),
  }
}

///|
/// Target of a fact on the wire: `Whole`, `Part`, or `Within`.
#derive(Eq, Debug)
pub(all) enum WireFactTarget {
  Whole
  Part(key~ : String)
  Within(key~ : String, start~ : Int32, end~ : Int32)
}

///|
pub impl ToJson for WireFactTarget with fn to_json(self) {
  match self {
    Whole => Json::string("Whole")
    Part(key~) =>
      Json::object({ "Part": Json::object({ "key": Json::string(key) }) })
    Within(key~, start~, end~) =>
      Json::object({
        "Within": Json::object({
          "key": Json::string(key),
          "start": @json.to_json(start),
          "end": @json.to_json(end),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireFactTarget with fn from_json(json, path) {
  match json {
    String("Whole") => Whole
    String(other) =>
      raise path.error("unknown WireFactTarget variant \"\{other}\"")
    Object(cases) => {
      guard cases.length() == 1 && cases.iter().head() is Some((name, payload)) else {
        raise path.error("expected an object with one key for WireFactTarget")
      }
      let at = path.add_key(name)
      match name {
        "Part" => {
          let raw_key : String = required_field(payload, at, "key")
          let key = require_valid_wire_part_key(raw_key, at.add_key("key"))
          Part(key~)
        }
        "Within" => {
          let raw_key : String = required_field(payload, at, "key")
          let key = require_valid_wire_part_key(raw_key, at.add_key("key"))
          let start : Int32 = required_field(payload, at, "start")
          let end : Int32 = required_field(payload, at, "end")
          if start < 0 || end < start {
            raise at.error("invalid Within span [\{start}, \{end})")
          }
          Within(key~, start~, end~)
        }
        _ => raise at.error("unknown WireFactTarget variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected \"Whole\" or single-key object for WireFactTarget",
      )
  }
}

///|
/// Origin of a fact on the wire.
#derive(Eq, Debug)
pub(all) enum WireFactOrigin {
  OfResource
  BuiltIn
  PolicyRoot
  BundleLayer(label~ : String)
  CommandLine
}

///|
pub impl ToJson for WireFactOrigin with fn to_json(self) {
  match self {
    OfResource => Json::string("OfResource")
    BuiltIn => Json::string("BuiltIn")
    PolicyRoot => Json::string("PolicyRoot")
    BundleLayer(label~) =>
      Json::object({
        "BundleLayer": Json::object({ "label": Json::string(label) }),
      })
    CommandLine => Json::string("CommandLine")
  }
}

///|
pub impl @json.FromJson for WireFactOrigin with fn from_json(json, path) {
  match json {
    String(name) =>
      match name {
        "OfResource" => OfResource
        "BuiltIn" => BuiltIn
        "PolicyRoot" => PolicyRoot
        "CommandLine" => CommandLine
        _ => raise path.error("unknown WireFactOrigin variant \"\{name}\"")
      }
    Object(cases) => {
      guard cases.length() == 1 && cases.iter().head() is Some((name, payload)) else {
        raise path.error("expected an object with one key for WireFactOrigin")
      }
      let at = path.add_key(name)
      match name {
        "BundleLayer" => {
          let label : String = required_field(payload, at, "label")
          if label.trim().is_empty() ||
            label.contains("\n") ||
            label.contains("\r") {
            raise at.add_key("label").error("invalid bundle layer label")
          }
          BundleLayer(label~)
        }
        _ => raise at.error("unknown WireFactOrigin variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for WireFactOrigin",
      )
  }
}

///|
/// One fact in a resource view reply, with all its origins and (for `Whole`
/// targets) its asserted origins.
#derive(Eq, Debug)
pub(all) struct WireFact {
  target : WireFactTarget
  key : String
  value : String
  origins : ReadOnlyArray[WireFactOrigin]
  /// Only meaningful when `target` is `Whole`; omitted on the wire for `Part`
  /// and `Within` targets.
  asserted : ReadOnlyArray[WireFactOrigin]
}

///|
pub impl ToJson for WireFact with fn to_json(self) {
  let obj : Map[String, Json] = {
    "target": self.target.to_json(),
    "key": Json::string(self.key),
    "value": Json::string(self.value),
    "origins": Json::array(self.origins.iter().map(o => o.to_json()).collect()),
  }
  if self.target is Whole {
    obj["asserted"] = Json::array(
      self.asserted.iter().map(o => o.to_json()).collect(),
    )
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireFact with fn from_json(json, path) {
  guard json is Object(fields) else {
    raise path.error("expected an object for WireFact")
  }
  let target : WireFactTarget = required_field(json, path, "target")
  let key : String = required_field(json, path, "key")
  if key.trim().is_empty() {
    raise path.add_key("key").error("fact key must not be empty")
  }
  let value : String = required_field(json, path, "value")
  let origins_arr : Array[WireFactOrigin] = required_field(
    json, path, "origins",
  )
  if origins_arr.is_empty() {
    raise path.add_key("origins").error("fact origins list must not be empty")
  }
  let has_asserted = fields.contains("asserted")
  let asserted_arr : Array[WireFactOrigin] = match target {
    Whole =>
      if has_asserted {
        let arr : Array[WireFactOrigin] = required_field(json, path, "asserted")
        for ao in arr {
          if !origins_arr.contains(ao) {
            raise path
              .add_key("asserted")
              .error("asserted origin is not present in origins")
          }
        }
        arr
      } else {
        []
      }
    Part(_) | Within(..) => {
      if has_asserted {
        raise path
          .add_key("asserted")
          .error("asserted origins are only valid for Whole facts")
      }
      []
    }
  }
  {
    target,
    key,
    value,
    origins: ReadOnlyArray::from_array(origins_arr),
    asserted: ReadOnlyArray::from_array(asserted_arr),
  }
}

///|
/// A problem reported alongside a resource view reply.
#derive(Eq, Debug)
pub(all) enum WireViewProblem {
  /// The structure provider failed, so the reply has no outline.
  NoOutline(reason~ : String)
  /// An auxiliary input file was not used, while the outline stays available.
  InputNotUsed(path~ : String, reason~ : String)
}

///|
pub impl ToJson for WireViewProblem with fn to_json(self) {
  match self {
    NoOutline(reason~) =>
      Json::object({
        "NoOutline": Json::object({ "reason": Json::string(reason) }),
      })
    InputNotUsed(path~, reason~) =>
      Json::object({
        "InputNotUsed": Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WireViewProblem with fn from_json(json, path) {
  guard json is Object(cases) &&
    cases.length() == 1 &&
    cases.iter().head() is Some((name, payload)) else {
    raise path.error("expected an object with one key for WireViewProblem")
  }
  let at = path.add_key(name)
  match name {
    "NoOutline" => NoOutline(reason=required_field(payload, at, "reason"))
    "InputNotUsed" =>
      InputNotUsed(
        path=required_field(payload, at, "path"),
        reason=required_field(payload, at, "reason"),
      )
    _ => raise at.error("unknown WireViewProblem variant \"\{name}\"")
  }
}

///|
/// Request to `read_resource_view`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReadResourceView {
  workspace : WorkspaceRef
  path : String
}

///|
/// Reply from `read_resource_view`.
#derive(Eq, Debug)
pub(all) struct ResourceViewReply {
  subject : WireSubject
  fingerprint : String
  parts : ReadOnlyArray[WirePart]
  facts : ReadOnlyArray[WireFact]
  problems : ReadOnlyArray[WireViewProblem]
}

///|
pub impl ToJson for ResourceViewReply with fn to_json(self) {
  Json::object({
    "subject": self.subject.to_json(),
    "fingerprint": Json::string(self.fingerprint),
    "parts": Json::array(self.parts.iter().map(p => p.to_json()).collect()),
    "facts": Json::array(self.facts.iter().map(f => f.to_json()).collect()),
    "problems": Json::array(
      self.problems.iter().map(p => p.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for ResourceViewReply with fn from_json(json, path) {
  let parts : Array[WirePart] = required_field(json, path, "parts")
  let facts : Array[WireFact] = required_field(json, path, "facts")
  let problems : Array[WireViewProblem] = required_field(json, path, "problems")
  {
    subject: required_field(json, path, "subject"),
    fingerprint: required_field(json, path, "fingerprint"),
    parts: ReadOnlyArray::from_array(parts),
    facts: ReadOnlyArray::from_array(facts),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
pub extend WireLocation with Eq::{not_equal, equal}

///|
pub extend WireLocation with @debug.Debug::{to_repr}

///|
pub extend WireLocation with ToJson::{to_json}

///|
pub extend WireLocation with @json.FromJson::{from_json}

///|
pub extend WireSubject with Eq::{not_equal, equal}

///|
pub extend WireSubject with @debug.Debug::{to_repr}

///|
pub extend WireSubject with ToJson::{to_json}

///|
pub extend WireSubject with @json.FromJson::{from_json}

///|
pub extend WirePartKind with Eq::{not_equal, equal}

///|
pub extend WirePartKind with @debug.Debug::{to_repr}

///|
pub extend WirePartKind with ToJson::{to_json}

///|
pub extend WirePartKind with @json.FromJson::{from_json}

///|
pub extend WireSelector with Eq::{not_equal, equal}

///|
pub extend WireSelector with @debug.Debug::{to_repr}

///|
pub extend WireSelector with ToJson::{to_json}

///|
pub extend WireSelector with @json.FromJson::{from_json}

///|
pub extend WirePart with Eq::{not_equal, equal}

///|
pub extend WirePart with @debug.Debug::{to_repr}

///|
pub extend WirePart with ToJson::{to_json}

///|
pub extend WirePart with @json.FromJson::{from_json}

///|
pub extend WireFactTarget with Eq::{not_equal, equal}

///|
pub extend WireFactTarget with @debug.Debug::{to_repr}

///|
pub extend WireFactTarget with ToJson::{to_json}

///|
pub extend WireFactTarget with @json.FromJson::{from_json}

///|
pub extend WireFactOrigin with Eq::{not_equal, equal}

///|
pub extend WireFactOrigin with @debug.Debug::{to_repr}

///|
pub extend WireFactOrigin with ToJson::{to_json}

///|
pub extend WireFactOrigin with @json.FromJson::{from_json}

///|
pub extend WireFact with Eq::{not_equal, equal}

///|
pub extend WireFact with @debug.Debug::{to_repr}

///|
pub extend WireFact with ToJson::{to_json}

///|
pub extend WireFact with @json.FromJson::{from_json}

///|
pub extend WireViewProblem with Eq::{not_equal, equal}

///|
pub extend WireViewProblem with @debug.Debug::{to_repr}

///|
pub extend WireViewProblem with ToJson::{to_json}

///|
pub extend WireViewProblem with @json.FromJson::{from_json}

///|
pub extend ReadResourceView with Eq::{not_equal, equal}

///|
pub extend ReadResourceView with @debug.Debug::{to_repr}

///|
pub extend ReadResourceView with ToJson::{to_json}

///|
pub extend ReadResourceView with @json.FromJson::{from_json}

///|
pub extend ResourceViewReply with Eq::{not_equal, equal}

///|
pub extend ResourceViewReply with @debug.Debug::{to_repr}

///|
pub extend ResourceViewReply with ToJson::{to_json}

///|
pub extend ResourceViewReply with @json.FromJson::{from_json}
