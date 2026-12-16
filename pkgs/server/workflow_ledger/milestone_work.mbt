// The direct links of milestones, for the panel that changes them
// (`add-planning-concepts`, design UI-2). Zero I/O.

///|
/// One effort, work item or pull request that the ledger knows, with its direct
/// links to milestones.
#derive(Eq, Debug)
pub(all) struct LinkableWork {
  entity : LedgerEntityRef
  /// The active links that say that the work contributes to a milestone. These
  /// are the links that count, so a disputed link is here and a retracted one is
  /// not.
  links : ReadOnlyArray[(LinkId, MilestoneId)]
}

///|
/// The efforts, the work items and the pull requests of the ledger, each one one
/// time. The registered efforts are first. A release is here only when it has a
/// link to a milestone, so that a person can remove the link.
pub fn LedgerLinkState::linkable_work(
  self : LedgerLinkState,
) -> ReadOnlyArray[LinkableWork] {
  let entities : Array[LedgerEntityRef] = []
  let seen : Map[String, Array[(LinkId, MilestoneId)]] = Map([])
  fn add(entity : LedgerEntityRef) {
    guard entity is (Effort(..) | WorkItem(..) | PullRequest(..) | Release(..)) else {
      return
    }
    let key = entity.work_key()
    if !seen.contains(key) {
      seen[key] = []
      entities.push(entity)
    }
  }
  for effort in self.efforts {
    add(effort.entity_ref())
  }
  let blocked = self.inactive_or_disputed_fact_set()
  for link in self.active_links() {
    for entity in [link.from_ref, link.to_ref] {
      if !(entity is Release(..)) || link.to_ref is Milestone(..) {
        add(entity)
      }
    }
    if link.to_ref is Milestone(milestone_id~, ..) &&
      seen.get(link.from_ref.work_key()) is Some(links) {
      links.push((link.link_id, milestone_id))
    }
  }
  for record in self.observations {
    if record.observation is PullRequestStateObserved(pr~, ..) &&
      !blocked.contains(record.fact_id) {
      add(pr.to_entity_ref())
    }
  }
  ReadOnlyArray::from_array(
    entities.map(entity => {
      entity,
      links: ReadOnlyArray::from_array(
        seen.get(entity.work_key()).unwrap_or([]),
      ),
    }),
  )
}

///|
/// The text that is equal for two references to the same work. An effort has one
/// identifier for all kinds, and a forge does not compare the letter case of a
/// repository.
pub fn LedgerEntityRef::work_key(self : LedgerEntityRef) -> String {
  match self {
    Effort(effort_id~, ..) => "effort:\{effort_id.as_str()}"
    WorkItem(work_item_id~, ..) => "work:\{work_item_id.as_str()}"
    PullRequest(forge~, repository~, number~, ..) =>
      "pr:\{forge.as_str().to_lower()}/\{repository.as_str().to_lower()}#\{number.to_int()}"
    other => @debug.to_string(other)
  }
}

///|
/// The identifier for a new effort with this title. It is free, and a person can
/// read it.
pub fn LedgerLinkState::free_effort_id(
  self : LedgerLinkState,
  title : DiscoveryTitle,
) -> EffortId raise WorkflowLedgerError {
  let used : Map[String, Unit] = Map([])
  for work in self.linkable_work() {
    if work.entity is Effort(effort_id~, ..) {
      used[effort_id.as_str()] = ()
    }
  }
  let slug = @app.slugify_product_title(title.as_str(), fallback="campaign")
  // An identifier has at most 64 characters, and the number needs some of them.
  let base = if slug.length() > 56 { slug[:56].to_owned() } else { slug }
  if !used.contains(base) {
    return EffortId(base)
  }
  let mut number = 2
  while used.contains("\{base}-\{number}") {
    number += 1
  }
  EffortId("\{base}-\{number}")
}

///|
pub extend LinkableWork with Eq::{equal, not_equal}

///|
pub extend LinkableWork with @debug.Debug::{to_repr}
