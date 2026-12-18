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
/// One item that an outside platform gives to an entity, as if a person had
/// linked it (`map-github-milestones`, design SRV-1).
#derive(Eq, Debug)
pub struct OutsideWork {
  first : LedgerEntityRef
  priv others : ReadOnlyArray[LedgerEntityRef]
  priv merged : Bool
}

///|
/// An item with each entity that the ledger can have for it. One issue has a
/// different work item in each workspace, and all of them are the same item.
/// `merged` is true for a pull request that the platform merged.
pub fn OutsideWork::OutsideWork(
  first : LedgerEntityRef,
  others~ : ReadOnlyArray[LedgerEntityRef] = [],
  merged~ : Bool = false,
) -> OutsideWork {
  { first, others, merged, }
}

///|
pub extend OutsideWork with Eq::{equal, not_equal}

///|
pub extend OutsideWork with @debug.Debug::{to_repr}

///|
/// Each entity that contributes to `root`, directly or through another one,
/// without `root` itself. The walk also starts from the items of `outside`. The
/// result has an item one time, also when the ledger has it by a different name.
fn WorkGraph::reachable(
  self : WorkGraph,
  root : LedgerEntityRef,
  outside~ : ReadOnlyArray[OutsideWork] = [],
) -> Array[LedgerEntityRef] {
  let same : Map[String, OutsideWork] = Map([])
  for item in outside {
    same[item.first.work_key()] = item
    for name in item.others {
      same[name.work_key()] = item
    }
  }
  let seen : Map[String, Unit] = Map([(root.work_key(), ())])
  let found : Array[LedgerEntityRef] = []
  let names : Array[LedgerEntityRef] = [root]
  fn add(entity : LedgerEntityRef) {
    let key = entity.work_key()
    if seen.contains(key) {
      return
    }
    found.push(entity)
    match same.get(key) {
      None => {
        seen[key] = ()
        names.push(entity)
      }
      Some(item) => {
        seen[item.first.work_key()] = ()
        names.push(item.first)
        for name in item.others {
          seen[name.work_key()] = ()
          names.push(name)
        }
      }
    }
  }
  for item in outside {
    add(item.first)
  }
  let mut next = 0
  while next < names.length() {
    for entity in self.steps.get(names[next].work_key()).unwrap_or([]) {
      add(entity)
    }
    next += 1
  }
  found
}

///|
/// The effective state of each observed pull request. The latest active
/// observation of the forge decides, and the latest active claim when the forge
/// gave none. Facts that are retracted, superseded or disputed do not count.
fn LedgerLinkState::pull_request_states(
  self : LedgerLinkState,
) -> Map[String, PullRequestObservedState] {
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
  claims
}

///|
/// The distinct work that contributes to one entity.
#derive(Eq, Debug)
pub(all) struct ContributingWork {
  /// The efforts, one time for each identifier.
  efforts : ReadOnlyArray[LedgerEntityRef]
  work_items : ReadOnlyArray[LedgerEntityRef]
  pull_requests : ReadOnlyArray[LedgerEntityRef]
  pull_states : ReadOnlyArray[PullRequestObservedState?]
  merged_pull_requests : ReadOnlyArray[LedgerEntityRef]
}

///|
/// The distinct work for each of the entities, in their order. The entities can
/// be efforts with or without a registration and milestones.
pub fn LedgerLinkState::contributing_work(
  self : LedgerLinkState,
  entities : ReadOnlyArray[LedgerEntityRef],
) -> ReadOnlyArray[ContributingWork] {
  self.contributing_work_with(entities.map(entity => (entity, [])))
}

///|
/// The distinct work for each of the entities, with the items that outside
/// platforms give to it. A pull request is merged when the ledger or the platform
/// says so, because a merge is final.
pub fn LedgerLinkState::contributing_work_with(
  self : LedgerLinkState,
  entities : ReadOnlyArray[(LedgerEntityRef, ReadOnlyArray[OutsideWork])],
) -> ReadOnlyArray[ContributingWork] {
  let graph = self.work_graph()
  let states = self.pull_request_states()
  entities.map(pair => {
    let (entity, outside) = pair
    let merged_outside : Map[String, Unit] = Map([])
    for item in outside {
      if item.merged {
        merged_outside[item.first.work_key()] = ()
      }
    }
    let efforts : Array[LedgerEntityRef] = []
    let effort_ids : Map[EffortId, Unit] = Map([])
    if entity is Effort(effort_id~, ..) {
      effort_ids[effort_id] = ()
    }
    let work_items : Array[LedgerEntityRef] = []
    let pull_requests : Array[LedgerEntityRef] = []
    for found in graph.reachable(entity, outside~) {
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
      pull_states: ReadOnlyArray::from_array(
        pull_requests.map(pr => {
          let key = pr.work_key()
          if merged_outside.contains(key) {
            Some(Merged)
          } else {
            states.get(key)
          }
        }),
      ),
      merged_pull_requests: ReadOnlyArray::from_array(
        pull_requests.filter(pr => {
          let key = pr.work_key()
          states.get(key) is Some(Merged) || merged_outside.contains(key)
        }),
      ),
    }
  })
}
