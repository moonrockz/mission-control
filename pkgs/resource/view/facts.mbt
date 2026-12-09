// Fact vocabulary types: Subject, Target, FactKey, Fact, LayerLabel,
// FactOrigin, and FactEntry.

///|
/// The base IRI for unbound workspace files.
let workspace_file_base_iri : String = "https://mission-control.local/files/workspace/"

///|
/// What a resource view is about: either bound to a stable `ResourceId`, or
/// unbound and identified only by its current `Location`.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Subject {
  /// A resource with a binding in the binding log; stable across moves.
  Bound(id~ : @resource.ResourceId, at~ : @resource.Location)
  /// A resource without a binding; named by its current location.
  Unbound(at~ : @resource.Location)
}

///|
pub extend Subject with Eq::{equal, not_equal}

///|
pub extend Subject with Compare::{compare}

///|
pub extend Subject with Hash::{hash_combine}

///|
pub extend Subject with @debug.Debug::{to_repr}

///|
/// The current location of the subject.
pub fn Subject::location(self : Subject) -> @resource.Location {
  match self {
    Bound(at~, ..) | Unbound(at~) => at
  }
}

///|
/// The workspace path of the subject.
pub fn Subject::workspace_path(self : Subject) -> @resource.WorkspacePath {
  match self.location() {
    InWorkspace(path) => path
  }
}

///|
/// The resource identifier when bound, or `None` when unbound.
pub fn Subject::resource_id(self : Subject) -> @resource.ResourceId? {
  match self {
    Bound(id~, ..) => Some(id)
    Unbound(..) => None
  }
}

///|
/// The IRI of the subject: the resource identifier URN when bound, or
/// `https://mission-control.local/files/workspace/<encoded-path>` when unbound.
pub fn Subject::iri(self : Subject) -> @rdf.Iri {
  match self {
    Bound(id~, ..) => make_iri(id.to_text())
    Unbound(at=InWorkspace(path)) => {
      let encoded = path.segments().map(percent_encode_segment).join("/")
      make_iri(workspace_file_base_iri + encoded)
    }
  }
}

///|
/// What a fact or a finding is about: the full resource, one part, or a text
/// range inside one part (in code points of the normalized resource text).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Target {
  /// The full resource.
  Whole
  /// One part of the resource outline.
  Part(PartKey)
  /// A range in code points inside one part.
  Within(PartKey, @text.TextRange)
}

///|
pub extend Target with Eq::{equal, not_equal}

///|
pub extend Target with Compare::{compare}

///|
pub extend Target with Hash::{hash_combine}

///|
pub extend Target with @debug.Debug::{to_repr}

///|
/// The text between the IRI of a subject and a part key in the IRI of a part.
let part_marker : String = "#part="

///|
/// The text between a part key and a range in the IRI of a range in a part.
let range_marker : String = "&char="

///|
/// The text of the mechanical IRI of this target, for a subject whose IRI has
/// the text `subject_iri`. `Target::iri` and the lookup of statements by
/// target use this one function, so the two always agree.
fn Target::iri_text(self : Target, subject_iri : String) -> String {
  match self {
    Whole => subject_iri
    Part(key) => "\{subject_iri}\{part_marker}\{key.as_str()}"
    Within(key, range) =>
      "\{subject_iri}\{part_marker}\{key.as_str()}\{range_marker}\{range.start()},\{range.end()}"
  }
}

///|
/// The mechanical IRI of this target, for a subject that has the IRI
/// `subject_iri`.
fn Target::iri_of(self : Target, subject_iri : @rdf.Iri) -> @rdf.Iri {
  match self {
    Whole => subject_iri
    Part(_) | Within(_, _) => make_iri(self.iri_text(subject_iri.as_str()))
  }
}

///|
/// The mechanical IRI of this target relative to `subject`.
pub fn Target::iri(self : Target, subject : Subject) -> @rdf.Iri {
  self.iri_of(subject.iri())
}

///|
/// The rule that a fact key broke.
#derive(Eq, Debug)
pub(all) enum FactKeyRule {
  Empty
  SurroundingWhitespace
  InvalidCharacter
}

///|
pub extend FactKeyRule with Eq::{equal, not_equal}

///|
pub extend FactKeyRule with @debug.Debug::{to_repr}

///|
/// Raised when a fact key is not valid.
#derive(Eq, Debug)
pub(all) suberror FactKeyError {
  InvalidFactKey(input~ : String, rule~ : FactKeyRule)
}

///|
pub extend FactKeyError with Eq::{equal, not_equal}

///|
pub extend FactKeyError with @debug.Debug::{to_repr}

///|
/// A validated fact key such as `type`, `name`, `ears-pattern`, or `ears-role`.
#derive(Eq, Compare, Hash, Debug)
pub struct FactKey {
  priv value : String
}

///|
pub extend FactKey with Eq::{equal, not_equal}

///|
pub extend FactKey with Compare::{compare}

///|
pub extend FactKey with Hash::{hash_combine}

///|
pub extend FactKey with @debug.Debug::{to_repr}

///|
/// Parses a fact key. Must be non-empty, have no leading or trailing white
/// space, and contain no control characters (including line breaks or tabs).
pub fn FactKey::FactKey(text : String) -> FactKey raise FactKeyError {
  if text.is_empty() {
    raise InvalidFactKey(input=text, rule=Empty)
  }
  if text.trim().length() != text.length() {
    raise InvalidFactKey(input=text, rule=SurroundingWhitespace)
  }
  for ch in text {
    let cp = ch.to_int()
    if cp < 32 || cp == 127 {
      raise InvalidFactKey(input=text, rule=InvalidCharacter)
    }
  }
  { value: text, }
}

///|
/// The reserved `type` fact key, encoded as `rdf:type`.
pub fn FactKey::type_key() -> FactKey {
  { value: "type", }
}

///|
/// The key text.
pub fn FactKey::as_str(self : FactKey) -> String {
  self.value
}

///|
/// True when this key is the reserved `type` key.
pub fn FactKey::is_type(self : FactKey) -> Bool {
  self.value == "type"
}

///|
/// The predicate IRI for this key: `rdf:type` for `type`, or
/// `urn:mc:fact:<percent-encoded-key>` for every other key.
pub fn FactKey::predicate_iri(self : FactKey) -> @rdf.Iri {
  if self.is_type() {
    @rdf.Iri::rdf_type()
  } else {
    make_iri("urn:mc:fact:" + percent_encode_component(self.value))
  }
}

///|
pub impl Show for FactKey with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// The IRI for a type name in the mechanical classification vocabulary:
/// `urn:mc:type:<percent-encoded-name>`.
pub fn type_iri(name : String) -> @rdf.Iri {
  make_iri("urn:mc:type:" + percent_encode_component(name))
}

///|
/// A statement about a target, without an origin.
///
/// `value` is free text (plain literal for ordinary keys, or type name for
/// `type`). Classifiers return `Fact` values without origins; the view builder
/// attaches the classifier's origin.
#derive(Eq, Compare, Hash, Debug)
pub struct Fact {
  priv target : Target
  priv key : FactKey
  priv value : String
}

///|
pub extend Fact with Eq::{equal, not_equal}

///|
pub extend Fact with Compare::{compare}

///|
pub extend Fact with Hash::{hash_combine}

///|
pub extend Fact with @debug.Debug::{to_repr}

///|
/// Creates a `Fact` for `target`, `key`, and `value`.
pub fn Fact::Fact(target~ : Target, key~ : FactKey, value~ : String) -> Fact {
  { target, key, value, }
}

///|
/// The target of the fact.
pub fn Fact::target(self : Fact) -> Target {
  self.target
}

///|
/// The key of the fact.
pub fn Fact::key(self : Fact) -> FactKey {
  self.key
}

///|
/// The value of the fact.
pub fn Fact::value(self : Fact) -> String {
  self.value
}

///|
/// The RDF object term of this fact: `IriObject(urn:mc:type:<value>)` for
/// `type`, or `LiteralObject(Plain(value))` for every other key.
pub fn Fact::object_term(self : Fact) -> @rdf.ObjectTerm {
  if self.key.is_type() {
    IriObject(type_iri(self.value))
  } else {
    LiteralObject(Plain(self.value))
  }
}

///|
/// The rule that a bundle layer label broke.
#derive(Eq, Debug)
pub(all) enum LayerLabelRule {
  Empty
  ContainsLineBreak
}

///|
pub extend LayerLabelRule with Eq::{equal, not_equal}

///|
pub extend LayerLabelRule with @debug.Debug::{to_repr}

///|
/// Raised when a bundle layer label is empty or contains a line break.
#derive(Eq, Debug)
pub(all) suberror LayerLabelError {
  InvalidLayerLabel(input~ : String, rule~ : LayerLabelRule)
}

///|
pub extend LayerLabelError with Eq::{equal, not_equal}

///|
pub extend LayerLabelError with @debug.Debug::{to_repr}

///|
/// A validated label for a bundle layer (non-empty, with no line breaks).
#derive(Eq, Compare, Hash, Debug)
pub struct LayerLabel {
  priv value : String
}

///|
pub extend LayerLabel with Eq::{equal, not_equal}

///|
pub extend LayerLabel with Compare::{compare}

///|
pub extend LayerLabel with Hash::{hash_combine}

///|
pub extend LayerLabel with @debug.Debug::{to_repr}

///|
/// Parses a bundle layer label. Refuses empty strings and any CR/LF line break.
pub fn LayerLabel::LayerLabel(
  text : String,
) -> LayerLabel raise LayerLabelError {
  if text.is_empty() {
    raise InvalidLayerLabel(input=text, rule=Empty)
  }
  for ch in text {
    if ch == '\n' || ch == '\r' {
      raise InvalidLayerLabel(input=text, rule=ContainsLineBreak)
    }
  }
  { value: text, }
}

///|
/// The label text.
pub fn LayerLabel::as_str(self : LayerLabel) -> String {
  self.value
}

///|
pub impl Show for LayerLabel with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Who stated a fact. Variants are ordered from broadest/trusted to most
/// specific.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum FactOrigin {
  /// The content of the resource itself (its frontmatter).
  OfResource
  /// Built-in program code (profiles, server built-ins).
  BuiltIn
  /// A rule source of the policy root (configuration).
  PolicyRoot
  /// A rule source of one bundle layer.
  BundleLayer(LayerLabel)
  /// A rule source supplied on the command line.
  CommandLine
}

///|
pub extend FactOrigin with Eq::{equal, not_equal}

///|
pub extend FactOrigin with Compare::{compare}

///|
pub extend FactOrigin with Hash::{hash_combine}

///|
pub extend FactOrigin with @debug.Debug::{to_repr}

///|
/// The named graph IRI for this origin.
pub fn FactOrigin::graph_iri(self : FactOrigin) -> @rdf.Iri {
  match self {
    OfResource => make_iri("urn:mc:origin:resource")
    BuiltIn => make_iri("urn:mc:origin:built-in")
    PolicyRoot => make_iri("urn:mc:origin:policy-root")
    BundleLayer(label) =>
      make_iri(
        "urn:mc:origin:bundle:" + percent_encode_component(label.as_str()),
      )
    CommandLine => make_iri("urn:mc:origin:command-line")
  }
}

///|
/// The named graph for this origin.
pub fn FactOrigin::graph_name(self : FactOrigin) -> @rdf.GraphName {
  NamedGraph(self.graph_iri())
}

///|
/// True when a rule or classifier of `self` trusts a fact from `other`.
///
/// The relation is reflexive and transitive. Every origin trusts `OfResource`
/// and `BuiltIn`. `CommandLine` trusts every origin. `PolicyRoot` trusts
/// `PolicyRoot`. `BundleLayer(b)` trusts `PolicyRoot` and `BundleLayer(b)`,
/// and never another bundle layer.
pub fn FactOrigin::trusts(self : FactOrigin, other : FactOrigin) -> Bool {
  match other {
    OfResource | BuiltIn => true
    PolicyRoot =>
      match self {
        PolicyRoot | BundleLayer(_) | CommandLine => true
        OfResource | BuiltIn => false
      }
    BundleLayer(other_label) =>
      match self {
        CommandLine => true
        BundleLayer(self_label) => self_label == other_label
        OfResource | BuiltIn | PolicyRoot => false
      }
    CommandLine => self is CommandLine
  }
}

///|
/// A deduplicated fact with all of its origins (in `FactOrigin` order) and,
/// for facts about `Target::Whole`, the origins under which a classifier or
/// caller asserted it (not from document metadata).
#derive(Eq, Debug)
pub struct FactEntry {
  priv fact : Fact
  priv origins : ReadOnlyArray[FactOrigin]
  priv asserted_origins : ReadOnlyArray[FactOrigin]
}

///|
pub extend FactEntry with Eq::{equal, not_equal}

///|
pub extend FactEntry with @debug.Debug::{to_repr}

///|
/// The fact.
pub fn FactEntry::fact(self : FactEntry) -> Fact {
  self.fact
}

///|
/// All origins that stated this fact, in `FactOrigin` order.
pub fn FactEntry::origins(self : FactEntry) -> ReadOnlyArray[FactOrigin] {
  self.origins
}

///|
/// The origins under which a classifier or caller asserted this fact about the
/// full resource (empty for metadata-only facts and non-`Whole` facts).
pub fn FactEntry::asserted_origins(
  self : FactEntry,
) -> ReadOnlyArray[FactOrigin] {
  self.asserted_origins
}
