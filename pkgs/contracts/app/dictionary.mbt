///|
/// The origin of a named graph in the workspace Data Dictionary.
#derive(Eq, Debug)
pub(all) enum DictionaryGraphOrigin {
  /// The workspace-local writable dictionary (`.mission-control/dictionary`).
  Local
  /// A configured mounted dictionary folder.
  Mount
  /// RDF files discovered inside an available knowledge bundle.
  Bundle
  /// Mission Control's built-in read-only intrinsic vocabulary (`urn:mc:dict:intrinsic`).
  Intrinsic
}

///|
/// Infers the graph origin from a graph identifier for older JSON payloads that
/// omit `origin`.
pub fn DictionaryGraphOrigin::infer_from_graph_id(
  graph_id : String,
) -> DictionaryGraphOrigin {
  if graph_id == "urn:mc:dict:intrinsic" {
    Intrinsic
  } else if graph_id == "urn:mc:dict:local" {
    Local
  } else if graph_id.has_prefix("urn:mc:dict:mount:") {
    Mount
  } else {
    Bundle
  }
}

///|
/// Constructor name used on the wire for `DictionaryGraphOrigin`.
pub fn DictionaryGraphOrigin::wire_name(self : DictionaryGraphOrigin) -> String {
  match self {
    Local => "Local"
    Mount => "Mount"
    Bundle => "Bundle"
    Intrinsic => "Intrinsic"
  }
}

///|
pub impl ToJson for DictionaryGraphOrigin with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for DictionaryGraphOrigin with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Local, Mount, Bundle, Intrinsic],
    DictionaryGraphOrigin::wire_name,
  )
}

///|
/// Wire DTO for one named graph loaded into the workspace Data Dictionary.
#derive(Eq, Debug)
pub(all) struct WireDictionaryGraph {
  id : String
  name : String
  origin : DictionaryGraphOrigin
  access : SourceAccess
  origin_path : String
  concept_count : Int32
}

///|
pub impl ToJson for WireDictionaryGraph with fn to_json(self) {
  Json::object({
    "id": Json::string(self.id),
    "name": Json::string(self.name),
    "origin": self.origin.to_json(),
    "access": self.access.to_json(),
    "origin_path": Json::string(self.origin_path),
    "concept_count": @json.to_json(self.concept_count),
  })
}

///|
pub impl @json.FromJson for WireDictionaryGraph with fn from_json(json, path) {
  let id : String = required_field(json, path, "id")
  let origin : DictionaryGraphOrigin = match
    (optional_field(json, path, "origin") : DictionaryGraphOrigin?) {
    Some(o) => o
    None => DictionaryGraphOrigin::infer_from_graph_id(id)
  }
  {
    id,
    name: required_field(json, path, "name"),
    origin,
    access: required_field(json, path, "access"),
    origin_path: required_field(json, path, "origin_path"),
    concept_count: required_field(json, path, "concept_count"),
  }
}

///|
/// The kind of a term in the workspace Data Dictionary.
#derive(Eq, Debug)
pub(all) enum DictionaryTermKind {
  /// A SKOS concept.
  Concept
  /// An RDFS or OWL class.
  Class
  /// An RDF, RDFS or OWL property.
  Property
}

///|
/// The canonical machine name of a term kind (`concept`, `class`, `property`).
pub fn DictionaryTermKind::wire_name(self : DictionaryTermKind) -> String {
  match self {
    Concept => "concept"
    Class => "class"
    Property => "property"
  }
}

///|
fn DictionaryTermKind::json_name(self : DictionaryTermKind) -> String {
  match self {
    Concept => "Concept"
    Class => "Class"
    Property => "Property"
  }
}

///|
pub impl ToJson for DictionaryTermKind with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for DictionaryTermKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Concept, Class, Property],
    DictionaryTermKind::json_name,
  )
}

///|
/// Wire DTO for one term (SKOS concept, class or property) in the workspace
/// Data Dictionary.
#derive(Eq, Debug)
pub(all) struct WireDictionaryConcept {
  iri : String
  kind : DictionaryTermKind
  /// The graph that declares the term, when the source has named graphs: its
  /// IRI, or `_:<label>` for a blank graph name. Written only with a value.
  source_graph : String?
  graph_id : String
  graph_name : String
  origin : DictionaryGraphOrigin
  access : SourceAccess
  pref_label : String
  definition : String
  alt_labels : ReadOnlyArray[String]
  deprecated : Bool
  broader : ReadOnlyArray[String]
  narrower : ReadOnlyArray[String]
  related : ReadOnlyArray[String]
  exact_matches : ReadOnlyArray[String]
  different_from : ReadOnlyArray[String]
  /// The IRI of the nearest built-in class above a class that the workspace
  /// declares. Written only with a value.
  builtin_ancestor : String?
  constraints : ReadOnlyArray[String]
  turtle : String
  jsonld : String
}

///|
pub impl ToJson for WireDictionaryConcept with fn to_json(self) {
  let fields : Map[String, Json] = {
    "iri": Json::string(self.iri),
    "kind": self.kind.to_json(),
    "graph_id": Json::string(self.graph_id),
    "graph_name": Json::string(self.graph_name),
    "origin": self.origin.to_json(),
    "access": self.access.to_json(),
    "pref_label": Json::string(self.pref_label),
    "definition": Json::string(self.definition),
    "alt_labels": Json::array(
      self.alt_labels.iter().map(s => Json::string(s)).collect(),
    ),
    "deprecated": Json::boolean(self.deprecated),
    "broader": Json::array(
      self.broader.iter().map(s => Json::string(s)).collect(),
    ),
    "narrower": Json::array(
      self.narrower.iter().map(s => Json::string(s)).collect(),
    ),
    "related": Json::array(
      self.related.iter().map(s => Json::string(s)).collect(),
    ),
    "constraints": Json::array(
      self.constraints.iter().map(s => Json::string(s)).collect(),
    ),
    "turtle": Json::string(self.turtle),
    "jsonld": Json::string(self.jsonld),
  }
  if !self.exact_matches.is_empty() {
    fields["exact_matches"] = Json::array(
      self.exact_matches.iter().map(s => Json::string(s)).collect(),
    )
  }
  if !self.different_from.is_empty() {
    fields["different_from"] = Json::array(
      self.different_from.iter().map(s => Json::string(s)).collect(),
    )
  }
  if self.source_graph is Some(graph) {
    fields["source_graph"] = Json::string(graph)
  }
  if self.builtin_ancestor is Some(ancestor) {
    fields["builtin_ancestor"] = Json::string(ancestor)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireDictionaryConcept with fn from_json(json, path) {
  let alt_labels : Array[String] = required_field(json, path, "alt_labels")
  let broader : Array[String] = required_field(json, path, "broader")
  let narrower : Array[String] = required_field(json, path, "narrower")
  let related : Array[String] = required_field(json, path, "related")
  let exact_matches : Array[String] = optional_field(
    json, path, "exact_matches",
  ).unwrap_or([])
  let different_from : Array[String] = optional_field(
    json, path, "different_from",
  ).unwrap_or([])
  let constraints : Array[String] = required_field(json, path, "constraints")
  let graph_id : String = required_field(json, path, "graph_id")
  let origin : DictionaryGraphOrigin = match
    (optional_field(json, path, "origin") : DictionaryGraphOrigin?) {
    Some(o) => o
    None => DictionaryGraphOrigin::infer_from_graph_id(graph_id)
  }
  {
    iri: required_field(json, path, "iri"),
    kind: required_field(json, path, "kind"),
    source_graph: optional_field(json, path, "source_graph"),
    graph_id,
    graph_name: required_field(json, path, "graph_name"),
    origin,
    access: required_field(json, path, "access"),
    pref_label: required_field(json, path, "pref_label"),
    definition: required_field(json, path, "definition"),
    alt_labels: ReadOnlyArray::from_array(alt_labels),
    deprecated: required_field(json, path, "deprecated"),
    broader: ReadOnlyArray::from_array(broader),
    narrower: ReadOnlyArray::from_array(narrower),
    related: ReadOnlyArray::from_array(related),
    exact_matches: ReadOnlyArray::from_array(exact_matches),
    different_from: ReadOnlyArray::from_array(different_from),
    builtin_ancestor: optional_field(json, path, "builtin_ancestor"),
    constraints: ReadOnlyArray::from_array(constraints),
    turtle: required_field(json, path, "turtle"),
    jsonld: required_field(json, path, "jsonld"),
  }
}

///|
/// One concept participating in a non-fatal same-label ambiguity across a
/// local dictionary graph and an installed standards vocabulary.
#derive(Eq, Debug)
pub(all) struct WireDictionaryAmbiguityEntry {
  iri : String
  graph_id : String
  graph_name : String
  origin : DictionaryGraphOrigin
}

///|
pub impl ToJson for WireDictionaryAmbiguityEntry with fn to_json(self) {
  Json::object({
    "iri": Json::string(self.iri),
    "graph_id": Json::string(self.graph_id),
    "graph_name": Json::string(self.graph_name),
    "origin": self.origin.to_json(),
  })
}

///|
pub impl @json.FromJson for WireDictionaryAmbiguityEntry with fn from_json(
  json,
  path,
) {
  {
    iri: required_field(json, path, "iri"),
    graph_id: required_field(json, path, "graph_id"),
    graph_name: required_field(json, path, "graph_name"),
    origin: required_field(json, path, "origin"),
  }
}

///|
/// Non-fatal diagnostic reporting that a local concept and an installed
/// standards concept share a preferred label with different IRIs and no
/// `skos:exactMatch` or `owl:differentFrom` statement linking them.
#derive(Eq, Debug)
pub(all) struct WireDictionaryAmbiguity {
  label : String
  entries : ReadOnlyArray[WireDictionaryAmbiguityEntry]
}

///|
pub impl ToJson for WireDictionaryAmbiguity with fn to_json(self) {
  Json::object({
    "label": Json::string(self.label),
    "entries": Json::array(self.entries.iter().map(e => e.to_json()).collect()),
  })
}

///|
pub impl @json.FromJson for WireDictionaryAmbiguity with fn from_json(
  json,
  path,
) {
  let entries : Array[WireDictionaryAmbiguityEntry] = required_field(
    json, path, "entries",
  )
  {
    label: required_field(json, path, "label"),
    entries: ReadOnlyArray::from_array(entries),
  }
}

///|
/// Wire DTO for one Prose Term Audit finding against workspace intent documents.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireTermAuditFinding {
  id : String
  kind : String
  term : String
  suggested_label : String
  suggested_iri : String
  document_path : String
  excerpt : String
}

///|
/// Wire reply to `list_workspace_dictionary` and `add_dictionary_concept`.
#derive(Eq, Debug)
pub(all) struct WorkspaceDictionary {
  workspace : WorkspaceId
  graphs : ReadOnlyArray[WireDictionaryGraph]
  concepts : ReadOnlyArray[WireDictionaryConcept]
  findings : ReadOnlyArray[WireTermAuditFinding]
  ambiguities : ReadOnlyArray[WireDictionaryAmbiguity]
  problems : ReadOnlyArray[String]
}

///|
pub impl ToJson for WorkspaceDictionary with fn to_json(self) {
  let obj : Map[String, Json] = {
    "workspace": self.workspace.to_json(),
    "graphs": Json::array(self.graphs.iter().map(g => g.to_json()).collect()),
    "concepts": Json::array(
      self.concepts.iter().map(c => c.to_json()).collect(),
    ),
    "findings": Json::array(
      self.findings.iter().map(f => f.to_json()).collect(),
    ),
    "problems": Json::array(
      self.problems.iter().map(p => Json::string(p)).collect(),
    ),
  }
  if !self.ambiguities.is_empty() {
    obj["ambiguities"] = Json::array(
      self.ambiguities.iter().map(a => a.to_json()).collect(),
    )
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WorkspaceDictionary with fn from_json(json, path) {
  let graphs : Array[WireDictionaryGraph] = required_field(json, path, "graphs")
  let concepts : Array[WireDictionaryConcept] = required_field(
    json, path, "concepts",
  )
  let findings : Array[WireTermAuditFinding] = required_field(
    json, path, "findings",
  )
  let ambiguities : Array[WireDictionaryAmbiguity] = optional_field(
    json, path, "ambiguities",
  ).unwrap_or([])
  let problems : Array[String] = required_field(json, path, "problems")
  {
    workspace: required_field(json, path, "workspace"),
    graphs: ReadOnlyArray::from_array(graphs),
    concepts: ReadOnlyArray::from_array(concepts),
    findings: ReadOnlyArray::from_array(findings),
    ambiguities: ReadOnlyArray::from_array(ambiguities),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Wire request to `add_dictionary_concept`, adding a local SKOS concept to
/// `.mission-control/dictionary/local.ttl`.
#derive(Eq, Debug)
pub(all) struct AddDictionaryConcept {
  workspace : WorkspaceRef
  pref_label : String
  definition : String
  alt_labels : ReadOnlyArray[String]
}

///|
pub impl ToJson for AddDictionaryConcept with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "pref_label": Json::string(self.pref_label),
    "definition": Json::string(self.definition),
    "alt_labels": Json::array(
      self.alt_labels.iter().map(s => Json::string(s)).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for AddDictionaryConcept with fn from_json(json, path) {
  let alt_labels : Array[String] = required_field(json, path, "alt_labels")
  {
    workspace: required_field(json, path, "workspace"),
    pref_label: required_field(json, path, "pref_label"),
    definition: required_field(json, path, "definition"),
    alt_labels: ReadOnlyArray::from_array(alt_labels),
  }
}

///|
pub extend DictionaryGraphOrigin with Eq::{not_equal, equal}

///|
pub extend DictionaryGraphOrigin with @debug.Debug::{to_repr}

///|
pub extend DictionaryGraphOrigin with ToJson::{to_json}

///|
pub extend DictionaryGraphOrigin with @json.FromJson::{from_json}

///|
pub extend WireDictionaryGraph with Eq::{not_equal, equal}

///|
pub extend WireDictionaryGraph with @debug.Debug::{to_repr}

///|
pub extend WireDictionaryGraph with ToJson::{to_json}

///|
pub extend WireDictionaryGraph with @json.FromJson::{from_json}

///|
pub extend DictionaryTermKind with Eq::{not_equal, equal}

///|
pub extend DictionaryTermKind with @debug.Debug::{to_repr}

///|
pub extend DictionaryTermKind with ToJson::{to_json}

///|
pub extend DictionaryTermKind with @json.FromJson::{from_json}

///|
pub extend WireDictionaryConcept with Eq::{not_equal, equal}

///|
pub extend WireDictionaryConcept with @debug.Debug::{to_repr}

///|
pub extend WireDictionaryConcept with ToJson::{to_json}

///|
pub extend WireDictionaryConcept with @json.FromJson::{from_json}

///|
pub extend WireDictionaryAmbiguityEntry with Eq::{not_equal, equal}

///|
pub extend WireDictionaryAmbiguityEntry with @debug.Debug::{to_repr}

///|
pub extend WireDictionaryAmbiguityEntry with ToJson::{to_json}

///|
pub extend WireDictionaryAmbiguityEntry with @json.FromJson::{from_json}

///|
pub extend WireDictionaryAmbiguity with Eq::{not_equal, equal}

///|
pub extend WireDictionaryAmbiguity with @debug.Debug::{to_repr}

///|
pub extend WireDictionaryAmbiguity with ToJson::{to_json}

///|
pub extend WireDictionaryAmbiguity with @json.FromJson::{from_json}

///|
pub extend WireTermAuditFinding with Eq::{not_equal, equal}

///|
pub extend WireTermAuditFinding with @debug.Debug::{to_repr}

///|
pub extend WireTermAuditFinding with ToJson::{to_json}

///|
pub extend WireTermAuditFinding with @json.FromJson::{from_json}

///|
pub extend WorkspaceDictionary with Eq::{not_equal, equal}

///|
pub extend WorkspaceDictionary with @debug.Debug::{to_repr}

///|
pub extend WorkspaceDictionary with ToJson::{to_json}

///|
pub extend WorkspaceDictionary with @json.FromJson::{from_json}

///|
pub extend AddDictionaryConcept with Eq::{not_equal, equal}

///|
pub extend AddDictionaryConcept with @debug.Debug::{to_repr}

///|
pub extend AddDictionaryConcept with ToJson::{to_json}

///|
pub extend AddDictionaryConcept with @json.FromJson::{from_json}
