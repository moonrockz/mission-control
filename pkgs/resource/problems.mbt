// The problems that a read, a fold, a merge or a repair reports. A result has a
// set of problems: the same problem two times is one problem.

///|
/// A log of a workspace.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum LogKind {
  /// `.mission-control/comments.jsonl`
  CommentLog
  /// `.mission-control/resources.jsonl`
  BindingLog
}

///|
pub extend LogKind with Eq::{equal, not_equal}

///|
pub extend LogKind with Compare::{compare}

///|
pub extend LogKind with Hash::{hash_combine}

///|
pub extend LogKind with @debug.Debug::{to_repr}

///|
/// Why the reader skipped a line of a log.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum LineFault {
  /// The line is not valid JSON.
  InvalidJson
  /// The line is not an object with one key.
  NotAnEvent
  /// The event name is not one that this version knows.
  UnknownEvent(String)
  /// The record has a version `v` that is larger than this version knows.
  NewerVersion(Int32)
  /// A value of the record broke a rule.
  RuleBroken(String)
  /// The last line of the log has no line feed: a write did not complete.
  IncompleteLine
}

///|
pub extend LineFault with Eq::{equal, not_equal}

///|
pub extend LineFault with Compare::{compare}

///|
pub extend LineFault with Hash::{hash_combine}

///|
pub extend LineFault with @debug.Debug::{to_repr}

///|
/// A problem that a result reports. A problem does not stop the result: the
/// other events, comments and resources stay.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Problem {
  /// The reader skipped line `line` (from 1) of a log.
  UnreadableLine(log~ : LogKind, line~ : Int32, fault~ : LineFault)
  /// Two events with the identifier `event` are not equal. The event whose
  /// canonical encoding sorts first stays.
  ConflictingEvent(event~ : EventId)
  /// The event `event` adds the comment `comment`, which an event with a smaller
  /// identifier already added. The event is skipped.
  DuplicateComment(comment~ : CommentId, event~ : EventId)
  /// The chain of targets of the reply `comment` does not end at a comment about a
  /// resource: a parent is not in the log, or the chain has a cycle.
  ReplyWithoutThread(comment~ : CommentId)
  /// The event `event` sets the state of `thread`, which is not the first comment
  /// of a thread. It has no effect.
  StateOfNonRoot(event~ : EventId, thread~ : CommentId)
  /// A store failed. Its comments are not in the result.
  StoreFailed(store~ : StoreId, message~ : String)
  /// The file of the resource is larger than 2 MiB, so it has no fingerprint.
  DocumentTooLarge(resource~ : ResourceId, path~ : WorkspacePath)
  /// The folder listing has the file of the resource, but the server cannot
  /// read it, so it has no fingerprint.
  DocumentUnreadable(resource~ : ResourceId, path~ : WorkspacePath)
  /// The search for moved files stopped at a limit, so the resource is
  /// detached.
  SearchIncomplete(resource~ : ResourceId)
  /// The resource has comments and no binding.
  ResourceWithoutBinding(resource~ : ResourceId)
}

///|
pub extend Problem with Eq::{equal, not_equal}

///|
pub extend Problem with Compare::{compare}

///|
pub extend Problem with Hash::{hash_combine}

///|
pub extend Problem with @debug.Debug::{to_repr}

///|
/// A sentence in plain English that describes the problem, for a person.
pub fn Problem::message(self : Problem) -> String {
  let log_name = (log : LogKind) => {
    match log {
      CommentLog => ".mission-control/comments.jsonl"
      BindingLog => ".mission-control/resources.jsonl"
    }
  }
  match self {
    UnreadableLine(log~, line~, fault~) => {
      let reason = match fault {
        InvalidJson => "the line is not valid JSON"
        NotAnEvent => "the line is not an object with one event name"
        UnknownEvent(name) => "this version does not know the event \{name}"
        NewerVersion(v) =>
          "the record has version \{v}, which is newer than this version"
        RuleBroken(detail) => "a value broke a rule: \{detail}"
        IncompleteLine =>
          "the last line has no line feed, so a write did not complete"
      }
      "Line \{line} of \{log_name(log)} was skipped: \{reason}."
    }
    ConflictingEvent(event~) =>
      "Two different events have the identifier \{event}. One of them was kept."
    DuplicateComment(comment~, event~) =>
      "The event \{event} adds the comment \{comment} a second time. It was skipped."
    ReplyWithoutThread(comment~) =>
      "The reply \{comment} is not in a thread, because its parent comment is missing or its chain of replies has a cycle."
    StateOfNonRoot(event~, thread~) =>
      "The event \{event} sets the state of \{thread}, which is not the first comment of a thread. It has no effect."
    StoreFailed(store~, message~) =>
      "The store \{store} failed, so its comments are not shown: \{message}"
    DocumentTooLarge(resource~, path~) =>
      "The document \{path} of \{resource} is larger than 2 MiB, so its comments cannot follow it."
    DocumentUnreadable(resource~, path~) =>
      "The document \{path} of \{resource} cannot be read, so its comments stay on it until it can be read."
    SearchIncomplete(resource~) =>
      "The search for the moved document of \{resource} stopped at a limit. Attach the comments to a document."
    ResourceWithoutBinding(resource~) =>
      "The comments of \{resource} have no document in .mission-control/resources.jsonl. Attach them to a document."
  }
}

///|
/// The problems in `problems`, sorted, with each problem one time.
pub fn problem_set(problems : ArrayView[Problem]) -> ReadOnlyArray[Problem] {
  let sorted = problems.to_owned()
  sorted.sort()
  sorted.dedup()
  ReadOnlyArray::from_array(sorted)
}
