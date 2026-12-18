// The facts of the ledger for the planning data (`add-planning-concepts`,
// design LED-2 and LED-3). One scope gives them, private or shared, and the two
// are never added together.

///|
/// The records of one scope for the planning data.
pub struct PlanningFacts {
  /// The links, the efforts and the outcomes of the scope.
  state : LedgerLinkState
  /// The records that this version cannot read.
  missing : ReadOnlyArray[String]
  /// True when the private scope is selected and empty, and the shared journal
  /// has records.
  shared_has_records : Bool
  /// Number of damaged records replaced by a set-aside marker in this scope.
  set_aside_records : Int32
  /// Number of discoveries set aside as one unit in this scope.
  set_aside_discoveries : Int32
}

///|
/// The facts of the sources of one scope, or the reason why the scope cannot be
/// read. A journal that is not configured has no facts, so a count from it is
/// unknown and not zero.
pub fn ReportSourceBundle::planning_facts(
  self : ReportSourceBundle,
) -> Result[PlanningFacts, String] {
  let folded = fold_report_sources(self)
  match self {
    PublishedSources(journal_configured=false, missing_reason=None, ..) =>
      Err(
        "This project does not share its records yet. To share them, set `enabled = true` under `[workflow_ledger]` in `mission-control.toml`.",
      )
    PublishedSources(published_history=None, ..)
    | PublishedSources(journal_configured=false, ..) =>
      Err(folded.missing_sources.iter().join(" "))
    PublishedSources(..) =>
      Ok({
        state: folded.links_state,
        missing: folded.missing_sources,
        shared_has_records: false,
        set_aside_records: 0,
        set_aside_discoveries: 0,
      })
    PrivateSources(project~, links~, published_history~, ..) => {
      let shared_has_records = links.is_empty() &&
        published_history is Some(_) &&
        !fold_report_sources(
          PublishedSources(
            project~,
            journal_configured=true,
            published_commit_id=None,
            published_history~,
            pending_conflicts=[],
            missing_reason=None,
          ),
        ).link_events.is_empty()
      Ok({
        state: folded.links_state,
        missing: folded.missing_sources,
        shared_has_records,
        set_aside_records: folded.set_aside_records,
        set_aside_discoveries: folded.set_aside_discoveries,
      })
    }
  }
}

///|
/// An outcome that a person or a program recorded.
#derive(Eq, Debug)
pub(all) struct RecordedOutcome {
  status : GoalOutcomeStatus
  summary : String
  provenance : ObservationProvenance
}

///|
/// The latest outcome of `subject` that is not retracted, superseded or
/// disputed.
pub fn LedgerLinkState::latest_outcome(
  self : LedgerLinkState,
  subject : LedgerEntityRef,
) -> RecordedOutcome? {
  let blocked = self.inactive_or_disputed_fact_set()
  let mut latest : RecordedOutcome? = None
  for record in self.observations {
    if record.observation
      is OutcomeAssessed(subject=assessed, status~, summary~) &&
      assessed == subject &&
      !blocked.contains(record.fact_id) {
      latest = Some({
        status,
        summary: summary.as_str(),
        provenance: record.provenance,
      })
    }
  }
  latest
}

///|
/// Whether the kind is a workstream or a declared subtype of it.
pub fn EffortKind::is_workstream(self : EffortKind) -> Bool {
  match self {
    Workstream => true
    Declared(kind) => kind.ancestor() is Workstream
    _ => false
  }
}

///|
/// The workstreams of the ledger, each identifier one time, in the character
/// order of the identifiers. A link or an outcome can name a workstream that
/// nobody registered.
pub fn LedgerLinkState::workstreams(
  self : LedgerLinkState,
) -> ReadOnlyArray[LedgerEntityRef] {
  let found : Map[String, LedgerEntityRef] = Map([])
  fn add(entity : LedgerEntityRef) {
    if entity is Effort(effort_id~, kind~, ..) &&
      kind.is_workstream() &&
      !found.contains(effort_id.as_str()) {
      found[effort_id.as_str()] = entity
    }
  }
  for effort in self.efforts {
    add(effort.entity_ref())
  }
  for link in self.active_links() {
    add(link.from_ref)
    add(link.to_ref)
  }
  let blocked = self.inactive_or_disputed_fact_set()
  for record in self.observations {
    if record.observation is OutcomeAssessed(subject~, ..) &&
      !blocked.contains(record.fact_id) {
      add(subject)
    }
  }
  let ids = found.keys().collect()
  ids.sort_by((a, b) => a.lexical_compare(b))
  ReadOnlyArray::from_iter(ids.iter().filter_map(id => found.get(id)))
}

///|
pub extend RecordedOutcome with Eq::{equal, not_equal}

///|
pub extend RecordedOutcome with @debug.Debug::{to_repr}
