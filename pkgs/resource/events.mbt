// The events of the two logs: comment events and binding events.

///|
/// The version of a record that this module writes and reads.
pub let record_version : Int32 = 1

///|
/// The fields that each event has: its identifier, its time and its actor.
#derive(Eq, Compare, Hash, Debug)
pub struct Envelope {
  priv event : EventId
  priv at : Timestamp
  priv by : Actor
}

///|
pub extend Envelope with Eq::{equal, not_equal}

///|
pub extend Envelope with Compare::{compare}

///|
pub extend Envelope with Hash::{hash_combine}

///|
pub extend Envelope with @debug.Debug::{to_repr}

///|
/// Makes the envelope of an event.
pub fn Envelope::Envelope(
  event~ : EventId,
  at~ : Timestamp,
  by~ : Actor,
) -> Envelope {
  { event, at, by, }
}

///|
/// The identifier of the event.
pub fn Envelope::event(self : Envelope) -> EventId {
  self.event
}

///|
/// When the event occurred.
pub fn Envelope::at(self : Envelope) -> Timestamp {
  self.at
}

///|
/// Who caused the event.
pub fn Envelope::by(self : Envelope) -> Actor {
  self.by
}

///|
/// What a comment is about.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum CommentTarget {
  /// The full document of a resource. The motivation is `commenting`.
  OnResource(ResourceId)
  /// A range of the text of the document of a resource. The motivation is
  /// `commenting`.
  OnRange(source~ : ResourceId, selectors~ : @text.RangeSelectors)
  /// An HTML rendering at one revision, optionally anchored to its source.
  OnPreview(
    source~ : ResourceId,
    preview~ : PreviewRevision,
    selectors~ : @text.RangeSelectors?,
  )
  /// A different comment: the comment is a reply. The motivation is `replying`.
  OnComment(CommentId)
}

///|
pub extend CommentTarget with Eq::{equal, not_equal}

///|
pub extend CommentTarget with Compare::{compare}

///|
pub extend CommentTarget with Hash::{hash_combine}

///|
pub extend CommentTarget with @debug.Debug::{to_repr}

///|
/// A comment: a W3C Web Annotation with a Markdown body. Its author and its time
/// are in the envelope of its event.
#derive(Eq, Compare, Hash, Debug)
pub struct Comment {
  priv id : CommentId
  priv target : CommentTarget
  priv body : CommentBody
}

///|
pub extend Comment with Eq::{equal, not_equal}

///|
pub extend Comment with Compare::{compare}

///|
pub extend Comment with Hash::{hash_combine}

///|
pub extend Comment with @debug.Debug::{to_repr}

///|
/// Makes a comment.
pub fn Comment::Comment(
  id~ : CommentId,
  target~ : CommentTarget,
  body~ : CommentBody,
) -> Comment {
  { id, target, body, }
}

///|
/// The identifier of the comment.
pub fn Comment::id(self : Comment) -> CommentId {
  self.id
}

///|
/// What the comment is about.
pub fn Comment::target(self : Comment) -> CommentTarget {
  self.target
}

///|
/// The text of the comment.
pub fn Comment::body(self : Comment) -> CommentBody {
  self.body
}

///|
/// The state of a thread.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum ThreadState {
  Open
  Resolved
}

///|
pub extend ThreadState with Eq::{equal, not_equal}

///|
pub extend ThreadState with Compare::{compare}

///|
pub extend ThreadState with Hash::{hash_combine}

///|
pub extend ThreadState with @debug.Debug::{to_repr}

///|
/// An event of the comment log, `.mission-control/comments.jsonl`.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum CommentEvent {
  /// A comment or a reply was added.
  CommentAdded(Envelope, Comment)
  /// A thread was resolved or opened again. `thread` is the first comment of the
  /// thread.
  ThreadStateSet(Envelope, thread~ : CommentId, state~ : ThreadState)
}

///|
pub extend CommentEvent with Eq::{equal, not_equal}

///|
pub extend CommentEvent with Compare::{compare}

///|
pub extend CommentEvent with Hash::{hash_combine}

///|
pub extend CommentEvent with @debug.Debug::{to_repr}

///|
/// The envelope of the event.
pub fn CommentEvent::envelope(self : CommentEvent) -> Envelope {
  match self {
    CommentAdded(envelope, _) => envelope
    ThreadStateSet(envelope, ..) => envelope
  }
}

///|
/// The identifier of the event.
pub fn CommentEvent::event_id(self : CommentEvent) -> EventId {
  self.envelope().event
}

///|
/// Where a resource is. This slice has one case.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Location {
  /// A file in the workspace tree.
  InWorkspace(WorkspacePath)
}

///|
pub extend Location with Eq::{equal, not_equal}

///|
pub extend Location with Compare::{compare}

///|
pub extend Location with Hash::{hash_combine}

///|
pub extend Location with @debug.Debug::{to_repr}

///|
/// An event of the binding log, `.mission-control/resources.jsonl`: a resource
/// is at a location, and its document has a fingerprint.
///
/// `excluded` is the list of the candidate files that a person did not select
/// when they attached the resource. Only `attach_resource` writes it.
#derive(Eq, Compare, Hash, Debug)
pub struct ResourceBound {
  priv envelope : Envelope
  priv resource : ResourceId
  priv location : Location
  priv fingerprint : @text.Fingerprint
  priv excluded : ReadOnlyArray[WorkspacePath]
}

///|
pub extend ResourceBound with Eq::{equal, not_equal}

///|
pub extend ResourceBound with Compare::{compare}

///|
pub extend ResourceBound with Hash::{hash_combine}

///|
pub extend ResourceBound with @debug.Debug::{to_repr}

///|
/// Makes a binding event.
pub fn ResourceBound::ResourceBound(
  envelope~ : Envelope,
  resource~ : ResourceId,
  location~ : Location,
  fingerprint~ : @text.Fingerprint,
  excluded~ : ArrayView[WorkspacePath] = [],
) -> ResourceBound {
  {
    envelope,
    resource,
    location,
    fingerprint,
    excluded: ReadOnlyArray::from_array(excluded),
  }
}

///|
/// The envelope of the event.
pub fn ResourceBound::envelope(self : ResourceBound) -> Envelope {
  self.envelope
}

///|
/// The identifier of the event.
pub fn ResourceBound::event_id(self : ResourceBound) -> EventId {
  self.envelope.event
}

///|
/// The resource.
pub fn ResourceBound::resource(self : ResourceBound) -> ResourceId {
  self.resource
}

///|
/// Where the resource is.
pub fn ResourceBound::location(self : ResourceBound) -> Location {
  self.location
}

///|
/// The path of the location.
pub fn ResourceBound::path(self : ResourceBound) -> WorkspacePath {
  match self.location {
    InWorkspace(path) => path
  }
}

///|
/// The fingerprint of the document.
pub fn ResourceBound::fingerprint(self : ResourceBound) -> @text.Fingerprint {
  self.fingerprint
}

///|
/// The paths that a person did not select when they attached the resource.
pub fn ResourceBound::excluded(
  self : ResourceBound,
) -> ReadOnlyArray[WorkspacePath] {
  self.excluded
}
