// The registry of comment stores, the merge of their logs, and the selection of
// the store for a write.

///|
/// The rule that a store identifier broke.
#derive(Eq, Debug)
pub suberror StoreIdError {
  /// The identifier is empty, has more than 32 characters, or has a character
  /// that is not `a`-`z`, `0`-`9` or `-`, or does not start with `a`-`z`.
  InvalidStoreId(input~ : String)
}

///|
pub extend StoreIdError with Eq::{equal, not_equal}

///|
pub extend StoreIdError with @debug.Debug::{to_repr}

///|
/// The identifier of a comment store, such as `workspace`, ordered by its text
/// in lexicographic order.
#derive(Eq, Hash, Debug)
pub struct StoreId {
  priv text : String
}

///|
pub extend StoreId with Eq::{equal, not_equal}

///|
pub impl Compare for StoreId with fn compare(self, other) {
  self.text.lexical_compare(other.text)
}

///|
pub extend StoreId with Compare::{compare}

///|
pub extend StoreId with Hash::{hash_combine}

///|
pub extend StoreId with @debug.Debug::{to_repr}

///|
/// Parses a store identifier: 1 to 32 characters `a`-`z`, `0`-`9` and `-`,
/// that start with `a`-`z`.
pub fn StoreId::StoreId(text : String) -> StoreId raise StoreIdError {
  let valid = text.length() >= 1 &&
    text.length() <= 32 &&
    text.code_unit_at(0) >= 'a' &&
    text.code_unit_at(0) <= 'z' &&
    text
    .iter()
    .all(ch => (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '-')
  if !valid {
    raise InvalidStoreId(input=text)
  }
  { text, }
}

///|
/// The store of the workspace tree: `workspace`.
pub fn StoreId::workspace() -> StoreId {
  { text: "workspace", }
}

///|
/// The text of the identifier.
pub fn StoreId::to_text(self : StoreId) -> String {
  self.text
}

///|
pub impl Show for StoreId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// A registry of comment stores broke a rule.
#derive(Eq, Debug)
pub suberror RegistryError {
  /// Two stores have the same identifier.
  DuplicateStore(store~ : StoreId)
  /// The default store is not in the registry.
  UnknownDefault(store~ : StoreId)
  /// The default store is not writable.
  DefaultNotWritable(store~ : StoreId)
}

///|
pub extend RegistryError with Eq::{equal, not_equal}

///|
pub extend RegistryError with @debug.Debug::{to_repr}

///|
/// The comment stores of a workspace: each with a unique identifier and a flag
/// that tells if it is writable, and the default store, which is writable.
#derive(Eq, Debug)
pub struct StoreRegistry {
  priv stores : ReadOnlyArray[(StoreId, Bool)]
  priv default_store : StoreId
}

///|
pub extend StoreRegistry with Eq::{equal, not_equal}

///|
pub extend StoreRegistry with @debug.Debug::{to_repr}

///|
/// Makes a registry from the stores and their writable flags, and the default
/// store.
pub fn StoreRegistry::StoreRegistry(
  stores : ArrayView[(StoreId, Bool)],
  default_store~ : StoreId,
) -> StoreRegistry raise RegistryError {
  let seen : Map[StoreId, Bool] = Map([])
  for entry in stores {
    if seen.contains(entry.0) {
      raise DuplicateStore(store=entry.0)
    }
    seen[entry.0] = entry.1
  }
  match seen.get(default_store) {
    None => raise UnknownDefault(store=default_store)
    Some(false) => raise DefaultNotWritable(store=default_store)
    Some(true) => ()
  }
  { stores: ReadOnlyArray::from_array(stores), default_store, }
}

///|
/// The registry of this slice: one writable store, `workspace`.
pub fn StoreRegistry::workspace_only() -> StoreRegistry {
  {
    stores: [(StoreId::workspace(), true)],
    default_store: StoreId::workspace(),
  }
}

///|
/// The default store.
pub fn StoreRegistry::default_store(self : StoreRegistry) -> StoreId {
  self.default_store
}

///|
/// The stores, with their writable flags.
pub fn StoreRegistry::stores(
  self : StoreRegistry,
) -> ReadOnlyArray[(StoreId, Bool)] {
  self.stores
}

///|
/// `true` when the registry has the store and the store is writable.
pub fn StoreRegistry::is_writable(
  self : StoreRegistry,
  store : StoreId,
) -> Bool {
  self.stores.any(entry => entry.0 == store && entry.1)
}

///|
/// A comment event and the store that it comes from.
#derive(Eq, Compare, Hash, Debug)
pub struct StoredEvent {
  priv event : CommentEvent
  priv store : StoreId
}

///|
pub extend StoredEvent with Eq::{equal, not_equal}

///|
pub extend StoredEvent with Compare::{compare}

///|
pub extend StoredEvent with Hash::{hash_combine}

///|
pub extend StoredEvent with @debug.Debug::{to_repr}

///|
/// The event.
pub fn StoredEvent::event(self : StoredEvent) -> CommentEvent {
  self.event
}

///|
/// The store of the event.
pub fn StoredEvent::store(self : StoredEvent) -> StoreId {
  self.store
}

///|
/// The events of all the stores, each event with its store, and the problems.
///
/// `MergedLog::merge` is associative and commutative, a log merged with itself
/// is that log, and `MergedLog::empty` changes nothing.
#derive(Eq, Debug)
pub struct MergedLog {
  /// Sorted by event identifier, each identifier one time.
  priv events : ReadOnlyArray[StoredEvent]
  priv problems : ReadOnlyArray[Problem]
}

///|
pub extend MergedLog with Eq::{equal, not_equal}

///|
pub extend MergedLog with @debug.Debug::{to_repr}

///|
/// The log with no events and no problems.
pub fn MergedLog::empty() -> MergedLog {
  { events: [], problems: [], }
}

///|
/// The log of one store: the events of its read, each with the store, and the
/// problems of its read.
pub fn MergedLog::of_store(
  store : StoreId,
  read : LogRead[CommentEvent],
) -> MergedLog {
  let deduped = dedupe_comment_events(read.events)
  {
    events: ReadOnlyArray::from_array(
      deduped.events.iter().map(event => { event, store, }).to_array(),
    ),
    problems: problem_set(
      read.problems.iter().collect() + deduped.problems.iter().collect(),
    ),
  }
}

///|
/// The log of a store that failed: no events and one problem.
pub fn MergedLog::of_failed_store(
  store : StoreId,
  message : String,
) -> MergedLog {
  { events: [], problems: [StoreFailed(store~, message~)], }
}

///|
/// The events, in the order of their identifiers.
pub fn MergedLog::events(self : MergedLog) -> ReadOnlyArray[StoredEvent] {
  self.events
}

///|
/// The comment events, in the order of their identifiers.
pub fn MergedLog::comment_events(self : MergedLog) -> Array[CommentEvent] {
  self.events.iter().map(stored => stored.event).to_array()
}

///|
/// The problems, as a set.
pub fn MergedLog::problems(self : MergedLog) -> ReadOnlyArray[Problem] {
  self.problems
}

///|
/// The event of `a` or `b`, which have the same identifier, that the merge
/// keeps, and a problem when the two events are not equal.
fn choose(a : StoredEvent, b : StoredEvent) -> (StoredEvent, Problem?) {
  if a.event == b.event {
    let store = if a.store <= b.store { a.store } else { b.store }
    ({ event: a.event, store, }, None)
  } else {
    let problem = Some(ConflictingEvent(event=a.event.event_id()))
    let line_a = a.event.to_line()
    let line_b = b.event.to_line()
    if line_a.lexical_compare(line_b) <= 0 {
      (a, problem)
    } else {
      (b, problem)
    }
  }
}

///|
/// Joins the events and the problems of two logs.
///
/// An event that is in both keeps the smaller store identifier. For two events
/// with the same identifier that are not equal, the event whose canonical
/// encoding sorts first stays, and the result has a problem for the
/// identifier.
pub fn MergedLog::merge(self : MergedLog, other : MergedLog) -> MergedLog {
  let events : Array[StoredEvent] = []
  let problems : Array[Problem] = self.problems.iter().collect() +
    other.problems.iter().collect()
  let left = self.events
  let right = other.events
  for i = 0, j = 0; i < left.length() || j < right.length(); {
    if j >= right.length() {
      events.push(left[i])
      continue i + 1, j
    }
    if i >= left.length() {
      events.push(right[j])
      continue i, j + 1
    }
    let order = left[i].event.event_id().compare(right[j].event.event_id())
    if order < 0 {
      events.push(left[i])
      continue i + 1, j
    } else if order > 0 {
      events.push(right[j])
      continue i, j + 1
    } else {
      let (kept, problem) = choose(left[i], right[j])
      events.push(kept)
      if problem is Some(problem) {
        problems.push(problem)
      }
      continue i + 1, j + 1
    }
  }
  {
    events: ReadOnlyArray::from_array(events),
    problems: problem_set(problems),
  }
}

///|
/// Joins the logs of all the stores. The order of the logs does not change the
/// result.
pub fn merge_logs(logs : ArrayView[MergedLog]) -> MergedLog {
  logs.fold(init=MergedLog::empty(), (acc, log) => acc.merge(log))
}

///|
/// The store for a new event.
///
/// For a reply or a change of the state of a thread, give the first comment of
/// the thread as `thread`: the result is the store of that comment when the
/// registry says that it is writable. In each other case, the result is the
/// default store of the registry.
pub fn select_store(
  registry : StoreRegistry,
  log : MergedLog,
  thread? : CommentId,
) -> StoreId {
  guard thread is Some(thread) else { return registry.default_store }
  for stored in log.events {
    if stored.event is CommentAdded(_, comment) && comment.id == thread {
      return if registry.is_writable(stored.store) {
        stored.store
      } else {
        registry.default_store
      }
    }
  }
  registry.default_store
}
