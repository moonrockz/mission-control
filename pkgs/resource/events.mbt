// The events of the two logs: note events and binding events.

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
/// What a note is about.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum NoteTarget {
  /// The full document of a resource. The motivation is `commenting`.
  OnResource(ResourceId)
  /// A range of the text of the document of a resource. The motivation is
  /// `commenting`.
  OnRange(source~ : ResourceId, selectors~ : @text.RangeSelectors)
  /// A different note: the note is a reply. The motivation is `replying`.
  OnNote(NoteId)
}

///|
pub extend NoteTarget with Eq::{equal, not_equal}

///|
pub extend NoteTarget with Compare::{compare}

///|
pub extend NoteTarget with Hash::{hash_combine}

///|
pub extend NoteTarget with @debug.Debug::{to_repr}

///|
/// A note: a W3C Web Annotation with a Markdown body. Its author and its time
/// are in the envelope of its event.
#derive(Eq, Compare, Hash, Debug)
pub struct Note {
  priv id : NoteId
  priv target : NoteTarget
  priv body : NoteBody
}

///|
pub extend Note with Eq::{equal, not_equal}

///|
pub extend Note with Compare::{compare}

///|
pub extend Note with Hash::{hash_combine}

///|
pub extend Note with @debug.Debug::{to_repr}

///|
/// Makes a note.
pub fn Note::Note(id~ : NoteId, target~ : NoteTarget, body~ : NoteBody) -> Note {
  { id, target, body, }
}

///|
/// The identifier of the note.
pub fn Note::id(self : Note) -> NoteId {
  self.id
}

///|
/// What the note is about.
pub fn Note::target(self : Note) -> NoteTarget {
  self.target
}

///|
/// The text of the note.
pub fn Note::body(self : Note) -> NoteBody {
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
/// An event of the note log, `.mission-control/notes.jsonl`.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum NoteEvent {
  /// A note or a reply was added.
  NoteAdded(Envelope, Note)
  /// A thread was resolved or opened again. `thread` is the first note of the
  /// thread.
  ThreadStateSet(Envelope, thread~ : NoteId, state~ : ThreadState)
}

///|
pub extend NoteEvent with Eq::{equal, not_equal}

///|
pub extend NoteEvent with Compare::{compare}

///|
pub extend NoteEvent with Hash::{hash_combine}

///|
pub extend NoteEvent with @debug.Debug::{to_repr}

///|
/// The envelope of the event.
pub fn NoteEvent::envelope(self : NoteEvent) -> Envelope {
  match self {
    NoteAdded(envelope, _) => envelope
    ThreadStateSet(envelope, ..) => envelope
  }
}

///|
/// The identifier of the event.
pub fn NoteEvent::event_id(self : NoteEvent) -> EventId {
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
