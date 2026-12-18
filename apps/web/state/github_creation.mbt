///|
/// Keep each unmapped address and the last warning for this document.
fn RoadmapState::record_creation(
  self : RoadmapState,
  draft : MappingDraft,
  outcome : Result[String, String],
) -> ReadOnlyArray[(@app.WorkspaceRef, String, Result[String, String])] {
  let kept = self.github_receipts
    .iter()
    .filter(entry => {
      let (ws, name, previous) = entry
      ws != draft.workspace ||
      name != draft.document ||
      (previous is Ok(_) && previous != outcome)
    })
    .collect()
  kept.push((draft.workspace, draft.document, outcome))
  ReadOnlyArray::from_array(kept)
}

///|
fn MappingDraft::github_place(self : MappingDraft) -> String {
  if self.choices is Some(Platforms(platforms)) {
    for platform in platforms {
      if platform.platform == "GitHub milestone" &&
        platform.offer is Offered(place~, ..) {
        return place
      }
    }
  }
  ""
}

///|
fn creation_uncertain(request : @app.CreateGitHubMilestone) -> String {
  let repo = request.repository.unwrap_or("the repository")
  "No confirmation received. Check \{repo} on GitHub before trying again."
}
