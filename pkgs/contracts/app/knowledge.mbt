///|
/// The kind of a document in the workspace Knowledge Base.
#derive(Eq, Debug)
pub(all) enum WireKnowledgeDocKind {
  /// Root `index.md` of a knowledge bundle.
  RootIndex
  /// Subdirectory `index.md` organizing a section of a bundle.
  SubIndex
  /// Typed or untyped OKF concept document.
  Concept
  /// Root `log.md` of a knowledge bundle.
  Log
  /// General Markdown document inside a bundle.
  Document
}

///|
/// The canonical wire name of a knowledge document kind.
pub fn WireKnowledgeDocKind::wire_name(self : WireKnowledgeDocKind) -> String {
  match self {
    RootIndex => "root_index"
    SubIndex => "sub_index"
    Concept => "concept"
    Log => "log"
    Document => "document"
  }
}

///|
/// Human-readable label for a knowledge document kind.
pub fn WireKnowledgeDocKind::label(self : WireKnowledgeDocKind) -> String {
  match self {
    RootIndex => "Index"
    SubIndex => "Section"
    Concept => "Concept"
    Log => "Log"
    Document => "Document"
  }
}

///|
fn WireKnowledgeDocKind::json_name(self : WireKnowledgeDocKind) -> String {
  match self {
    RootIndex => "RootIndex"
    SubIndex => "SubIndex"
    Concept => "Concept"
    Log => "Log"
    Document => "Document"
  }
}

///|
pub impl ToJson for WireKnowledgeDocKind with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireKnowledgeDocKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [RootIndex, SubIndex, Concept, Log, Document],
    WireKnowledgeDocKind::json_name,
  )
}

///|
/// Trust tier derived from OKF verification metadata for one document.
#derive(Eq, Debug)
pub(all) enum WireKnowledgeTrustTier {
  /// No verification metadata is present.
  Unverified
  /// Confirmed by an automated tool or machine verifier.
  MachineConfirmed
  /// Reviewed and signed off by a human reviewer.
  HumanReviewed
}

///|
/// The canonical wire name of a knowledge trust tier.
pub fn WireKnowledgeTrustTier::wire_name(
  self : WireKnowledgeTrustTier,
) -> String {
  match self {
    Unverified => "unverified"
    MachineConfirmed => "machine_confirmed"
    HumanReviewed => "human_reviewed"
  }
}

///|
/// Human-readable label for a knowledge trust tier.
pub fn WireKnowledgeTrustTier::label(self : WireKnowledgeTrustTier) -> String {
  match self {
    Unverified => "Unverified"
    MachineConfirmed => "Machine-Confirmed"
    HumanReviewed => "Human-Reviewed"
  }
}

///|
fn WireKnowledgeTrustTier::json_name(self : WireKnowledgeTrustTier) -> String {
  match self {
    Unverified => "Unverified"
    MachineConfirmed => "MachineConfirmed"
    HumanReviewed => "HumanReviewed"
  }
}

///|
pub impl ToJson for WireKnowledgeTrustTier with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireKnowledgeTrustTier with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Unverified, MachineConfirmed, HumanReviewed],
    WireKnowledgeTrustTier::json_name,
  )
}

///|
/// Wire DTO for one heading in a knowledge base document outline.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireKnowledgeHeading {
  level : Int32
  text : String
  slug : String
  line : Int32
}

///|
/// Wire DTO for one outgoing internal link from a knowledge base document.
#derive(Eq, Debug)
pub(all) struct WireKnowledgeLink {
  label : String
  destination : String
  target_doc_id : String?
  target_title : String?
  broken : Bool
}

///|
pub impl ToJson for WireKnowledgeLink with fn to_json(self) {
  let fields : Map[String, Json] = {
    "label": Json::string(self.label),
    "destination": Json::string(self.destination),
    "broken": Json::boolean(self.broken),
  }
  if self.target_doc_id is Some(id) {
    fields["target_doc_id"] = Json::string(id)
  }
  if self.target_title is Some(title) {
    fields["target_title"] = Json::string(title)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireKnowledgeLink with fn from_json(json, path) {
  {
    label: required_field(json, path, "label"),
    destination: required_field(json, path, "destination"),
    target_doc_id: optional_field(json, path, "target_doc_id"),
    target_title: optional_field(json, path, "target_title"),
    broken: required_field(json, path, "broken"),
  }
}

///|
/// Wire DTO for one incoming backlink referencing a knowledge base document.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireKnowledgeBacklink {
  source_doc_id : String
  source_title : String
  source_path : String
  source_bundle_name : String
  label : String
}

///|
/// Wire DTO for one discovered knowledge bundle loaded into the Knowledge Base.
#derive(Eq, Debug)
pub(all) struct WireKnowledgeBundle {
  source : BundleSource
  title : String
  description : String
  document_count : Int32
}

///|
pub impl ToJson for WireKnowledgeBundle with fn to_json(self) {
  Json::object({
    "source": self.source.to_json(),
    "title": Json::string(self.title),
    "description": Json::string(self.description),
    "document_count": @json.to_json(self.document_count),
  })
}

///|
pub impl @json.FromJson for WireKnowledgeBundle with fn from_json(json, path) {
  {
    source: required_field(json, path, "source"),
    title: required_field(json, path, "title"),
    description: required_field(json, path, "description"),
    document_count: required_field(json, path, "document_count"),
  }
}

///|
/// Wire DTO for one Markdown document inside a workspace Knowledge Base bundle.
#derive(Eq, Debug)
pub(all) struct WireKnowledgeDocument {
  id : String
  bundle_id : SourceId
  bundle_name : SourceName
  bundle_path : String
  title : String
  summary : String
  kind : WireKnowledgeDocKind
  /// The type as the document has it.
  concept_type : String?
  /// The type that the workspace declares below a built-in type, for a document
  /// that names one.
  declared_type : DeclaredType?
  /// The label of the built-in type of the document, such as `Product Suite`. A
  /// reply has it only together with `declared_type`.
  builtin_type : String?
  status : String?
  trust_tier : WireKnowledgeTrustTier
  tags : ReadOnlyArray[String]
  stale_after : String?
  body_lines : ReadOnlyArray[String]
  source_lines : ReadOnlyArray[String]
  headings : ReadOnlyArray[WireKnowledgeHeading]
  outgoing_links : ReadOnlyArray[WireKnowledgeLink]
  incoming_links : ReadOnlyArray[WireKnowledgeBacklink]
}

///|
/// The name of the type that a view shows: the label of the declared type, or
/// else the type as the document has it.
pub fn WireKnowledgeDocument::type_name(
  self : WireKnowledgeDocument,
) -> String? {
  match self.declared_type {
    Some(declared) => Some(declared.label)
    None =>
      match self.concept_type {
        Some(text) if !text.trim().is_empty() => Some(text.trim().to_owned())
        _ => None
      }
  }
}

///|
/// The names of the types that a query for documents finds this document with:
/// its own type and the built-in type that it extends.
pub fn WireKnowledgeDocument::type_names(
  self : WireKnowledgeDocument,
) -> ReadOnlyArray[String] {
  let names : Array[String] = []
  if self.type_name() is Some(name) {
    names.push(name)
  }
  if self.builtin_type is Some(name) && !names.contains(name) {
    names.push(name)
  }
  ReadOnlyArray::from_array(names)
}

///|
pub impl ToJson for WireKnowledgeDocument with fn to_json(self) {
  let fields : Map[String, Json] = {
    "id": Json::string(self.id),
    "bundle_id": self.bundle_id.to_json(),
    "bundle_name": self.bundle_name.to_json(),
    "bundle_path": Json::string(self.bundle_path),
    "title": Json::string(self.title),
    "summary": Json::string(self.summary),
    "kind": self.kind.to_json(),
    "trust_tier": self.trust_tier.to_json(),
    "tags": Json::array(self.tags.iter().map(t => Json::string(t)).collect()),
    "body_lines": Json::array(
      self.body_lines.iter().map(l => Json::string(l)).collect(),
    ),
    "source_lines": Json::array(
      self.source_lines.iter().map(l => Json::string(l)).collect(),
    ),
    "headings": Json::array(
      self.headings.iter().map(h => h.to_json()).collect(),
    ),
    "outgoing_links": Json::array(
      self.outgoing_links.iter().map(l => l.to_json()).collect(),
    ),
    "incoming_links": Json::array(
      self.incoming_links.iter().map(b => b.to_json()).collect(),
    ),
  }
  if self.concept_type is Some(ct) {
    fields["concept_type"] = Json::string(ct)
  }
  if self.declared_type is Some(declared) {
    fields["declared_type"] = declared.to_json()
  }
  if self.builtin_type is Some(builtin) {
    fields["builtin_type"] = Json::string(builtin)
  }
  if self.status is Some(st) {
    fields["status"] = Json::string(st)
  }
  if self.stale_after is Some(sa) {
    fields["stale_after"] = Json::string(sa)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireKnowledgeDocument with fn from_json(json, path) {
  let tags : Array[String] = required_field(json, path, "tags")
  let body_lines : Array[String] = required_field(json, path, "body_lines")
  let source_lines : Array[String] = required_field(json, path, "source_lines")
  let headings : Array[WireKnowledgeHeading] = required_field(
    json, path, "headings",
  )
  let outgoing_links : Array[WireKnowledgeLink] = required_field(
    json, path, "outgoing_links",
  )
  let incoming_links : Array[WireKnowledgeBacklink] = required_field(
    json, path, "incoming_links",
  )
  {
    id: required_field(json, path, "id"),
    bundle_id: required_field(json, path, "bundle_id"),
    bundle_name: required_field(json, path, "bundle_name"),
    bundle_path: required_field(json, path, "bundle_path"),
    title: required_field(json, path, "title"),
    summary: required_field(json, path, "summary"),
    kind: required_field(json, path, "kind"),
    concept_type: optional_field(json, path, "concept_type"),
    declared_type: optional_field(json, path, "declared_type"),
    builtin_type: optional_field(json, path, "builtin_type"),
    status: optional_field(json, path, "status"),
    trust_tier: required_field(json, path, "trust_tier"),
    tags: ReadOnlyArray::from_array(tags),
    stale_after: optional_field(json, path, "stale_after"),
    body_lines: ReadOnlyArray::from_array(body_lines),
    source_lines: ReadOnlyArray::from_array(source_lines),
    headings: ReadOnlyArray::from_array(headings),
    outgoing_links: ReadOnlyArray::from_array(outgoing_links),
    incoming_links: ReadOnlyArray::from_array(incoming_links),
  }
}

///|
/// Wire reply to `list_workspace_knowledge`.
#derive(Eq, Debug)
pub(all) struct WorkspaceKnowledge {
  workspace : WorkspaceId
  bundles : ReadOnlyArray[WireKnowledgeBundle]
  documents : ReadOnlyArray[WireKnowledgeDocument]
  problems : ReadOnlyArray[String]
}

///|
pub impl ToJson for WorkspaceKnowledge with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "bundles": Json::array(self.bundles.iter().map(b => b.to_json()).collect()),
    "documents": Json::array(
      self.documents.iter().map(d => d.to_json()).collect(),
    ),
    "problems": Json::array(
      self.problems.iter().map(p => Json::string(p)).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WorkspaceKnowledge with fn from_json(json, path) {
  let bundles : Array[WireKnowledgeBundle] = required_field(
    json, path, "bundles",
  )
  let documents : Array[WireKnowledgeDocument] = required_field(
    json, path, "documents",
  )
  let problems : Array[String] = required_field(json, path, "problems")
  {
    workspace: required_field(json, path, "workspace"),
    bundles: ReadOnlyArray::from_array(bundles),
    documents: ReadOnlyArray::from_array(documents),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
pub extend WireKnowledgeDocKind with Eq::{not_equal, equal}

///|
pub extend WireKnowledgeDocKind with @debug.Debug::{to_repr}

///|
pub extend WireKnowledgeDocKind with ToJson::{to_json}

///|
pub extend WireKnowledgeDocKind with @json.FromJson::{from_json}

///|
pub extend WireKnowledgeTrustTier with Eq::{not_equal, equal}

///|
pub extend WireKnowledgeTrustTier with @debug.Debug::{to_repr}

///|
pub extend WireKnowledgeTrustTier with ToJson::{to_json}

///|
pub extend WireKnowledgeTrustTier with @json.FromJson::{from_json}

///|
pub extend WireKnowledgeHeading with Eq::{not_equal, equal}

///|
pub extend WireKnowledgeHeading with @debug.Debug::{to_repr}

///|
pub extend WireKnowledgeHeading with ToJson::{to_json}

///|
pub extend WireKnowledgeHeading with @json.FromJson::{from_json}

///|
pub extend WireKnowledgeLink with Eq::{not_equal, equal}

///|
pub extend WireKnowledgeLink with @debug.Debug::{to_repr}

///|
pub extend WireKnowledgeLink with ToJson::{to_json}

///|
pub extend WireKnowledgeLink with @json.FromJson::{from_json}

///|
pub extend WireKnowledgeBacklink with Eq::{not_equal, equal}

///|
pub extend WireKnowledgeBacklink with @debug.Debug::{to_repr}

///|
pub extend WireKnowledgeBacklink with ToJson::{to_json}

///|
pub extend WireKnowledgeBacklink with @json.FromJson::{from_json}

///|
pub extend WireKnowledgeBundle with Eq::{not_equal, equal}

///|
pub extend WireKnowledgeBundle with @debug.Debug::{to_repr}

///|
pub extend WireKnowledgeBundle with ToJson::{to_json}

///|
pub extend WireKnowledgeBundle with @json.FromJson::{from_json}

///|
pub extend WireKnowledgeDocument with Eq::{not_equal, equal}

///|
pub extend WireKnowledgeDocument with @debug.Debug::{to_repr}

///|
pub extend WireKnowledgeDocument with ToJson::{to_json}

///|
pub extend WireKnowledgeDocument with @json.FromJson::{from_json}

///|
pub extend WorkspaceKnowledge with Eq::{not_equal, equal}

///|
pub extend WorkspaceKnowledge with @debug.Debug::{to_repr}

///|
pub extend WorkspaceKnowledge with ToJson::{to_json}

///|
pub extend WorkspaceKnowledge with @json.FromJson::{from_json}
