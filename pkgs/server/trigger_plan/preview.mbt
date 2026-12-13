///|
/// A sample has no occurrence ID, path capability, cursor or journal.
/// Match the same event and conditions as a live handoff after applying
/// the source filter that normally runs before recipient selection.
#derive(Eq, Debug)
pub struct MatchPreview {
  source : Bool
  conditions : @execution.Conditions
}

///|
pub fn preview(
  rule : @workflows.Trigger,
  event : @sources.Event,
  facts : Facts,
) -> MatchPreview raise @sources.SourceError {
  let selected = rule.enabled && selects(rule.source, event)
  let source = if !selected {
    false
  } else {
    match (channel(rule.source, 1L), event) {
      (Files(filter), FileChanged(_, change)) =>
        match change {
          Created(path) | Modified(path) | Deleted(path) =>
            filter.includes(path)
          Renamed(before, after) =>
            filter.includes(before) && filter.includes(after)
        }
      (Calendar(schedule), Scheduled(zone, _, _)) =>
        schedule.zone.to_string() == zone
      (_, HealthChanged(before, after)) => before != after
      (_, ChecksChanged(before, after, _)) => before != after
      _ => true
    }
  }
  { source, conditions: facts.conditions(rule), }
}
