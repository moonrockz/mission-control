// The planning documents of a workspace as typed records (`add-planning-concepts`,
// design SRV-1). The analysis worker reads them one time for the workflow
// ledger and for the planning data, so both know the same milestones.

///|
/// One milestone document, active or archived.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct MilestoneDocumentRecord {
  id : String
  /// The name of the document for a person, such as `kb/plans:/beta.md`.
  name : String
  archived : Bool
}

///|
/// The milestones of a workspace that have a valid identifier.
#derive(Eq, Debug, ToJson)
pub(all) struct MilestoneDocumentRecords {
  documents : ReadOnlyArray[MilestoneDocumentRecord]
  /// The sources that the server cannot read.
  problems : ReadOnlyArray[String]
}

///|
pub impl @json.FromJson for MilestoneDocumentRecords with fn from_json(
  json,
  path,
) {
  let documents : Array[MilestoneDocumentRecord] = effort_kind_field(
    json, path, "documents",
  )
  let problems : Array[String] = effort_kind_field(json, path, "problems")
  {
    documents: ReadOnlyArray::from_array(documents),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// The active and the archived milestones of the bundles and the mounts, in the
/// order of their names.
pub fn LoadedWorkspaceProducts::milestone_documents(
  self : LoadedWorkspaceProducts,
) -> MilestoneDocumentRecords {
  let workspace = self.planning_workspace(run_dir=_ => None)
  let documents : Array[MilestoneDocumentRecord] = []
  for pair in workspace.concepts() {
    let (bundle, doc) = pair
    if @planning.doc_type(doc, types=self.types) is Some(Milestone) &&
      @planning.document_id(doc) is Some(id) {
      documents.push({
        id,
        name: workspace.document_name(bundle, doc),
        archived: @product.is_archived(doc),
      })
    }
  }
  documents.sort_by((a, b) => a.name.lexical_compare(b.name))
  { documents: ReadOnlyArray::from_array(documents), problems: self.problems, }
}
