// The work that moves toward an effort or a milestone (`add-planning-concepts`,
// design LED-2). One walk serves both, so a pull request of two campaigns
// counts one time and a circle of efforts ends.

///|
/// The active links as steps from a target to its work. `steps` has the
/// contributors of an entity and the artifacts that it produced, in the order of
/// the links. The keys are work keys, so two spellings of one repository are one
/// pull request, as in the panel for links.
priv struct WorkGraph {
  steps : Map[String, Array[LedgerEntityRef]]
}

///|
/// The steps of the active links.
fn LedgerLinkState::work_graph(self : LedgerLinkState) -> WorkGraph {
  let steps : Map[String, Array[LedgerEntityRef]] = Map([])
  fn add(from : LedgerEntityRef, to : LedgerEntityRef) {
    let key = from.work_key()
    match steps.get(key) {
      Some(known) => known.push(to)
      None => steps[key] = [to]
    }
  }
  for link in self.active_links() {
    match link.relation {
      ContributesTo | ExecutesFor => add(link.to_ref, link.from_ref)
      ProducesArtifact => add(link.from_ref, link.to_ref)
      DeliversRevision | FeedbackFrom | Corrects => ()
    }
  }
  { steps, }
}

///|
/// Each entity that contributes to `root`, directly or through another one,
/// without `root` itself.
fn WorkGraph::reachable(
  self : WorkGraph,
  root : LedgerEntityRef,
) -> Array[LedgerEntityRef] {
  let seen : Map[String, Unit] = Map([(root.work_key(), ())])
  let found : Array[LedgerEntityRef] = []
  let mut current = root
  let mut next = 0
  while true {
    for entity in self.steps.get(current.work_key()).unwrap_or([]) {
      let key = entity.work_key()
      if !seen.contains(key) {
        seen[key] = ()
        found.push(entity)
      }
    }
    if next >= found.length() {
      break
    }
    current = found[next]
    next += 1
  }
  found
}

///|
/// The work keys of the pull requests that are merged. The latest active
/// observation of the forge decides, and the latest active claim when the forge
/// gave none. Facts that are retracted, superseded or disputed do not count.
fn LedgerLinkState::merged_pull_requests(
  self : LedgerLinkState,
) -> Map[String, Unit] {
  let inactive = self.retracted_or_superseded_set()
  let disputed = self.explicitly_disputed_set(inactive)
  let claims : Map[String, PullRequestObservedState] = Map([])
  let observed : Map[String, PullRequestObservedState] = Map([])
  for record in self.observations {
    if record.observation
      is PullRequestStateObserved(pr~, state~, authoritative~) &&
      !inactive.contains(record.fact_id) &&
      !disputed.contains(record.fact_id) {
      let states = if authoritative { observed } else { claims }
      states[pr.to_entity_ref().work_key()] = state
    }
  }
  for key, state in observed {
    claims[key] = state
  }
  let merged : Map[String, Unit] = Map([])
  for key, state in claims {
    if state is Merged {
      merged[key] = ()
    }
  }
  merged
}

///|
/// The distinct work that contributes to one entity.
#derive(Eq, Debug)
pub(all) struct ContributingWork {
  /// The efforts, one time for each identifier.
  efforts : ReadOnlyArray[LedgerEntityRef]
  work_items : ReadOnlyArray[LedgerEntityRef]
  pull_requests : ReadOnlyArray[LedgerEntityRef]
  merged_pull_requests : ReadOnlyArray[LedgerEntityRef]
}

///|
/// The distinct work for each of the entities, in their order. The entities can
/// be efforts with or without a registration and milestones.
pub fn LedgerLinkState::contributing_work(
  self : LedgerLinkState,
  entities : ReadOnlyArray[LedgerEntityRef],
) -> ReadOnlyArray[ContributingWork] {
  let graph = self.work_graph()
  let merged = self.merged_pull_requests()
  entities.map(entity => {
    let efforts : Array[LedgerEntityRef] = []
    let effort_ids : Map[EffortId, Unit] = Map([])
    if entity is Effort(effort_id~, ..) {
      effort_ids[effort_id] = ()
    }
    let work_items : Array[LedgerEntityRef] = []
    let pull_requests : Array[LedgerEntityRef] = []
    for found in graph.reachable(entity) {
      match found {
        Effort(effort_id~, ..) =>
          if !effort_ids.contains(effort_id) {
            effort_ids[effort_id] = ()
            efforts.push(found)
          }
        WorkItem(..) => work_items.push(found)
        PullRequest(..) => pull_requests.push(found)
        _ => ()
      }
    }
    {
      efforts: ReadOnlyArray::from_array(efforts),
      work_items: ReadOnlyArray::from_array(work_items),
      pull_requests: ReadOnlyArray::from_array(pull_requests),
      merged_pull_requests: ReadOnlyArray::from_array(
        pull_requests.filter(pr => merged.contains(pr.work_key())),
      ),
    }
  })
}
