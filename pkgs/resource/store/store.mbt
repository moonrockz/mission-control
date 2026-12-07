// Comment stores and binding logs: the traits and the in-memory implementations.
// The server has the file implementations, because they do I/O.

///|
/// A store failed: it cannot read or append.
///
/// The cases are public, so a store of another package, such as the file store
/// of the server, can raise them.
#derive(Eq, Debug)
pub(all) suberror StoreError {
  /// The store is not writable.
  ReadOnly(store~ : @resource.StoreId)
  /// The store failed for a reason that `message` gives.
  StoreFailed(message~ : String)
}

///|
pub extend StoreError with Eq::{equal, not_equal}

///|
pub extend StoreError with @debug.Debug::{to_repr}

///|
/// A store of comment events. It appends and reads, and knows no other store.
///
/// The laws: an event that was appended is in the next read, and an append of
/// the same event two times reads as one event.
pub(open) trait CommentStore {
  /// The identifier of the store.
  fn id(Self) -> @resource.StoreId
  /// `true` when the store accepts appends.
  fn writable(Self) -> Bool
  /// The events of the store, in the order of their identifiers, and the
  /// problems of the read.
  async fn read(Self) -> @resource.LogRead[@resource.CommentEvent] raise StoreError
  /// Appends the events.
  async fn append(Self, ReadOnlyArray[@resource.CommentEvent]) -> Unit raise StoreError
}

///|
/// The binding log of a workspace. It is not a comment store: a binding is about
/// the workspace tree and not about one store.
pub(open) trait BindingLog {
  /// The binding events, in the order of their identifiers, and the problems of
  /// the read.
  async fn read(Self) -> @resource.LogRead[@resource.ResourceBound] raise StoreError
  /// Appends the events.
  async fn append(Self, ReadOnlyArray[@resource.ResourceBound]) -> Unit raise StoreError
}

///|
/// A comment store in memory: the reference for the laws of a store. Its lines
/// are the lines that a file store writes, so a read uses the reader of the
/// log.
///
/// It has functions that are not `async` (`read_now` and `append_now`), so that
/// the laws also run on `wasm-gc`.
pub struct MemoryCommentStore {
  priv id : @resource.StoreId
  priv writable : Bool
  priv lines : Array[String]
}

///|
/// Makes an empty store.
pub fn MemoryCommentStore::MemoryCommentStore(
  id : @resource.StoreId,
  writable~ : Bool = true,
) -> MemoryCommentStore {
  { id, writable, lines: [], }
}

///|
/// The events of the store and the problems of the read.
pub fn MemoryCommentStore::read_now(
  self : MemoryCommentStore,
) -> @resource.LogRead[@resource.CommentEvent] {
  @resource.read_comment_log(
    self.lines.iter().map(line => line + "\n").collect().join(""),
  )
}

///|
/// Appends the events. Fails when the store is not writable.
pub fn MemoryCommentStore::append_now(
  self : MemoryCommentStore,
  events : ReadOnlyArray[@resource.CommentEvent],
) -> Unit raise StoreError {
  if !self.writable {
    raise ReadOnly(store=self.id)
  }
  for event in events {
    self.lines.push(event.to_line())
  }
}

///|
pub impl CommentStore for MemoryCommentStore with fn id(self) {
  self.id
}

///|
pub impl CommentStore for MemoryCommentStore with fn writable(self) {
  self.writable
}

///|
pub impl CommentStore for MemoryCommentStore with fn read(self) {
  self.read_now()
}

///|
pub impl CommentStore for MemoryCommentStore with fn append(self, events) {
  self.append_now(events)
}

///|
/// A binding log in memory, with functions that are not `async`.
pub struct MemoryBindingLog {
  priv lines : Array[String]
}

///|
/// Makes an empty binding log.
pub fn MemoryBindingLog::MemoryBindingLog() -> MemoryBindingLog {
  { lines: [], }
}

///|
/// The binding events and the problems of the read.
pub fn MemoryBindingLog::read_now(
  self : MemoryBindingLog,
) -> @resource.LogRead[@resource.ResourceBound] {
  @resource.read_binding_log(
    self.lines.iter().map(line => line + "\n").collect().join(""),
  )
}

///|
/// Appends the events.
pub fn MemoryBindingLog::append_now(
  self : MemoryBindingLog,
  events : ReadOnlyArray[@resource.ResourceBound],
) -> Unit {
  for event in events {
    self.lines.push(event.to_line())
  }
}

///|
pub impl BindingLog for MemoryBindingLog with fn read(self) {
  self.read_now()
}

///|
pub impl BindingLog for MemoryBindingLog with fn append(self, events) {
  self.append_now(events)
}
