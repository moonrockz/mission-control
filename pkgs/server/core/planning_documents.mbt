// The planning documents of a workspace as typed records (`add-planning-concepts`,
// design SRV-1). The analysis worker reads them one time for the workflow
// ledger and for the planning data, so both know the same documents.

///|
/// One milestone document, active or archived.
#derive(Eq, Debug)
pub(all) struct MilestoneRecord {
  document : @app.PlanningDocument
  /// The valid identifier of the document.
  id : @planning.PlanningId?
  archived : Bool
  target : String?
  conditions : ReadOnlyArray[String]
  workstream : @app.PlanningLink?
  products : ReadOnlyArray[@app.PlanningLink]
  /// The addresses of the counterparts on outside platforms.
  maps_to : ReadOnlyArray[@planning.MappedAddress]
}

///|
/// One workstream document, active or archived.
#derive(Eq, Debug)
pub(all) struct WorkstreamRecord {
  document : @app.PlanningDocument
  /// The valid identifier of the document.
  id : @planning.PlanningId?
  archived : Bool
}

///|
/// The planning documents of the bundles and the mounts of a workspace. Each
/// list has the order of the document names.
#derive(Eq, Debug)
pub(all) struct PlanningDocuments {
  /// The active roadmaps.
  roadmaps : ReadOnlyArray[@app.PlanningRoadmap]
  /// The active and the archived milestones, because an identifier is
  /// permanent.
  milestones : ReadOnlyArray[MilestoneRecord]
  /// The active and the archived workstreams.
  workstreams : ReadOnlyArray[WorkstreamRecord]
  /// The types that the workspace declares below a planning type.
  subtypes : ReadOnlyArray[@app.PlanningSubtype]
  /// The sources that the server cannot read.
  problems : ReadOnlyArray[String]
}

///|
fn set_optional(
  fields : Map[String, Json],
  key : String,
  value : Json?,
) -> Unit {
  if value is Some(value) {
    fields[key] = value
  }
}

///|
fn[T : @json.FromJson] planning_list(
  json : Json,
  path : @json.DecodeContext,
  key : String,
) -> ReadOnlyArray[T] raise @json.JsonDecodeError {
  let items : Array[T] = effort_kind_field(json, path, key)
  ReadOnlyArray::from_array(items)
}

///|
fn[T : @json.FromJson] planning_optional(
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
/// The identifier of a record. A text that is not an identifier is an error,
/// because the writer had a valid one.
fn planning_id(
  json : Json,
  path : @json.DecodeContext,
) -> @planning.PlanningId? raise @json.JsonDecodeError {
  let text : String? = planning_optional(json, path, "id")
  match text {
    None => None
    Some(text) =>
      match @planning.PlanningId::parse(text) {
        Some(id) => Some(id)
        None => raise path.add_key("id").error("expected a planning identifier")
      }
  }
}

///|
pub impl ToJson for MilestoneRecord with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("document", self.document.to_json()),
    ("archived", ToJson::to_json(self.archived)),
    ("conditions", ToJson::to_json(self.conditions)),
    ("products", ToJson::to_json(self.products)),
  ])
  set_optional(fields, "id", self.id.map(id => Json::string(id.to_string())))
  set_optional(fields, "target", self.target.map(Json::string))
  set_optional(
    fields,
    "workstream",
    self.workstream.map(link => link.to_json()),
  )
  if !self.maps_to.is_empty() {
    fields["maps_to"] = ToJson::to_json(
      self.maps_to.map(@planning.MappedAddress::to_string),
    )
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for MilestoneRecord with fn from_json(json, path) {
  let texts : Array[String]? = planning_optional(json, path, "maps_to")
  let maps_to : Array[@planning.MappedAddress] = []
  for text in texts.unwrap_or([]) {
    match @planning.MappedAddress::parse(text) {
      Some(address) => maps_to.push(address)
      None => raise path.add_key("maps_to").error("expected an address")
    }
  }
  {
    document: effort_kind_field(json, path, "document"),
    id: planning_id(json, path),
    archived: effort_kind_field(json, path, "archived"),
    target: planning_optional(json, path, "target"),
    conditions: planning_list(json, path, "conditions"),
    workstream: planning_optional(json, path, "workstream"),
    products: planning_list(json, path, "products"),
    maps_to: ReadOnlyArray::from_array(maps_to),
  }
}

///|
pub impl ToJson for WorkstreamRecord with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("document", self.document.to_json()),
    ("archived", ToJson::to_json(self.archived)),
  ])
  set_optional(fields, "id", self.id.map(id => Json::string(id.to_string())))
  Json::object(fields)
}

///|
pub impl @json.FromJson for WorkstreamRecord with fn from_json(json, path) {
  {
    document: effort_kind_field(json, path, "document"),
    id: planning_id(json, path),
    archived: effort_kind_field(json, path, "archived"),
  }
}

///|
pub impl ToJson for PlanningDocuments with fn to_json(self) {
  Json::object({
    "roadmaps": ToJson::to_json(self.roadmaps),
    "milestones": ToJson::to_json(self.milestones),
    "workstreams": ToJson::to_json(self.workstreams),
    "subtypes": ToJson::to_json(self.subtypes),
    "problems": ToJson::to_json(self.problems),
  })
}

///|
pub impl @json.FromJson for PlanningDocuments with fn from_json(json, path) {
  {
    roadmaps: planning_list(json, path, "roadmaps"),
    milestones: planning_list(json, path, "milestones"),
    workstreams: planning_list(json, path, "workstreams"),
    subtypes: planning_list(json, path, "subtypes"),
    problems: planning_list(json, path, "problems"),
  }
}

///|
/// The other documents with the same identifier, by name. Two documents with
/// one identifier are ambiguous, also when one of them is archived.
fn same_id_names(
  id : @planning.PlanningId?,
  own : String,
  records : Iter[(@planning.PlanningId?, String)],
) -> ReadOnlyArray[String] {
  guard id is Some(id) else { return [] }
  ReadOnlyArray::from_array(
    records
    .filter(record => record.0 == Some(id) && record.1 != own)
    .map(record => record.1)
    .collect(),
  )
}

///|
/// The other milestones with the identifier of `milestone`.
pub fn PlanningDocuments::same_milestones(
  self : PlanningDocuments,
  milestone : MilestoneRecord,
) -> ReadOnlyArray[String] {
  same_id_names(
    milestone.id,
    milestone.document.name,
    self.milestones.iter().map(item => (item.id, item.document.name)),
  )
}

///|
/// The other workstreams with the identifier of `workstream`.
pub fn PlanningDocuments::same_workstreams(
  self : PlanningDocuments,
  workstream : WorkstreamRecord,
) -> ReadOnlyArray[String] {
  same_id_names(
    workstream.id,
    workstream.document.name,
    self.workstreams.iter().map(item => (item.id, item.document.name)),
  )
}

///|
/// True when the target date is before the day `today`, as `YYYY-MM-DD`.
pub fn MilestoneRecord::is_target_passed(
  self : MilestoneRecord,
  today : String,
) -> Bool {
  match self.target.bind(@planning.TargetDate::parse) {
    Some(target) => target.is_before(today)
    None => false
  }
}

///|
fn planning_type(kind : @planning.PlanningDocType) -> @app.PlanningType {
  match kind {
    Roadmap => Roadmap
    Milestone => Milestone
    Workstream => Workstream
  }
}

///|
fn planning_subtype(declared : @types.DeclaredType) -> @app.DeclaredType {
  { iri: declared.iri(), label: declared.label(), }
}

///|
/// The planning documents of the bundles and the mounts. The profile `planning`
/// has no effect on them, because the profile only adds rules.
pub fn LoadedWorkspaceProducts::planning_documents(
  self : LoadedWorkspaceProducts,
) -> PlanningDocuments {
  let workspace = self.planning_workspace(run_dir=_ => None)
  let document_of = (
    bundle : @okf.Bundle,
    doc : @okf.Document,
    title : String,
    owner : String?,
  ) => @app.PlanningDocument::{
    title,
    name: workspace.document_name(bundle, doc),
    bundle_label: workspace.bundle_name(bundle),
    document_path: doc.path().to_string(),
    owner,
    declared_type: @planning.declared_type(doc, self.types).map(
      planning_subtype,
    ),
  }
  let link_of = (
    bundle : @okf.Bundle,
    doc : @okf.Document,
    path : String,
    is_expected : (@okf.Document) -> Bool,
  ) => {
    let target = workspace
      .resolve(bundle, doc, path)
      .filter(pair => is_expected(pair.1))
      .map(pair => {
        let (bundle, doc) = pair
        @app.PlanningTarget::{
          title: doc.display_title(),
          name: workspace.document_name(bundle, doc),
          bundle_label: workspace.bundle_name(bundle),
          document_path: doc.path().to_string(),
          archived: @product.is_archived(doc),
        }
      })
    @app.PlanningLink::{ path, target, }
  }
  let has_type = (kind : @planning.PlanningDocType) => {
    doc => @planning.doc_type(doc, types=self.types) == Some(kind)
  }
  let roadmaps : Array[@app.PlanningRoadmap] = []
  let milestones : Array[MilestoneRecord] = []
  let workstreams : Array[WorkstreamRecord] = []
  for pair in workspace.concepts() {
    let (bundle, doc) = pair
    let archived = @product.is_archived(doc)
    match @planning.doc_type(doc, types=self.types) {
      Some(Roadmap) =>
        if !archived {
          let roadmap = @planning.Roadmap::of_document(doc)
          roadmaps.push({
            document: document_of(bundle, doc, roadmap.title, roadmap.owner),
            entries: roadmap.entries.map(entry => {
              milestone: link_of(bundle, doc, entry.target, has_type(Milestone)),
              confidence: entry.confidence.map(@planning.Confidence::label),
            }),
          })
        }
      Some(Milestone) => {
        let milestone = @planning.Milestone::of_document(doc)
        milestones.push({
          document: document_of(bundle, doc, milestone.title, milestone.owner),
          id: milestone.id,
          archived,
          target: milestone.target.map(@planning.TargetDate::to_string),
          conditions: milestone.conditions,
          workstream: milestone.workstream.map(path => {
            link_of(bundle, doc, path, has_type(Workstream))
          }),
          products: milestone.products.map(path => {
            link_of(bundle, doc, path, found => {
              @product.doc_type(found, types=self.types)
              is Some(Product | ProductSuite)
            })
          }),
          maps_to: milestone.maps_to,
        })
      }
      Some(Workstream) => {
        let workstream = @planning.Workstream::of_document(doc)
        workstreams.push({
          document: document_of(bundle, doc, workstream.title, workstream.owner),
          id: workstream.id,
          archived,
        })
      }
      None => ()
    }
  }
  roadmaps.sort_by((a, b) => a.document.name.lexical_compare(b.document.name))
  milestones.sort_by((a, b) => a.document.name.lexical_compare(b.document.name))
  workstreams.sort_by((a, b) => a.document.name.lexical_compare(b.document.name))
  let subtypes : Array[@app.PlanningSubtype] = []
  for kind in @planning.PlanningDocType::all() {
    for declared in self.types.below("urn:mc:vocab#\{kind.name()}") {
      subtypes.push({
        declared: planning_subtype(declared),
        builtin: planning_type(kind),
      })
    }
  }
  {
    roadmaps: ReadOnlyArray::from_array(roadmaps),
    milestones: ReadOnlyArray::from_array(milestones),
    workstreams: ReadOnlyArray::from_array(workstreams),
    subtypes: ReadOnlyArray::from_array(subtypes),
    problems: self.problems,
  }
}

///|
pub extend MilestoneRecord with Eq::{equal, not_equal}

///|
pub extend MilestoneRecord with @debug.Debug::{to_repr}

///|
pub extend MilestoneRecord with ToJson::{to_json}

///|
pub extend WorkstreamRecord with Eq::{equal, not_equal}

///|
pub extend WorkstreamRecord with @debug.Debug::{to_repr}

///|
pub extend WorkstreamRecord with ToJson::{to_json}

///|
pub extend PlanningDocuments with Eq::{equal, not_equal}

///|
pub extend PlanningDocuments with @debug.Debug::{to_repr}

///|
pub extend PlanningDocuments with ToJson::{to_json}
