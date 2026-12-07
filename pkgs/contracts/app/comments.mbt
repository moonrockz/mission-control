// The wire types of the notes on the documents of a workspace.
//
// Each union here has the wrapper form: an object with the constructor name as
// its one key, or the constructor name in a string for a case without a
// payload. A path is relative to the workspace root, with `/` between its
// names. The server checks the rules of a path, of the text of a note and of a
// range.

///|
let note_urn_prefix : String = "urn:mc:note:"

///|
/// Raised when a text is not a note URN identifier.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror NoteIdError {
  /// The text, and the first rule that it breaks.
  InvalidNoteId(text~ : String, rule~ : UrnRule)
}

///|
/// The URN identifier of a note: `urn:mc:note:<nss>`.
///
/// This type has the URN rules of the other identifiers of the contract. The
/// server also requires a ULID in `<nss>`.
#derive(Eq, Compare, Hash, Debug)
struct NoteId {
  urn : String
}

///|
/// Parses a note URN identifier (`urn:mc:note:<nss>`).
pub fn NoteId::NoteId(text : String) -> NoteId raise NoteIdError {
  match check_urn(text, note_urn_prefix) {
    Some(rule) => raise InvalidNoteId(text~, rule~)
    None => { urn: text, }
  }
}

///|
/// The full URN string, such as `urn:mc:note:01jf2m00000000000000000003`.
pub fn NoteId::to_string(self : NoteId) -> String {
  self.urn
}

///|
pub impl Show for NoteId with fn output(self, logger) {
  logger.write_string(self.urn)
}

///|
pub impl ToJson for NoteId with fn to_json(self) {
  Json::string(self.urn)
}

///|
pub impl @json.FromJson for NoteId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  NoteId::NoteId(text) catch {
    InvalidNoteId(text~, rule~) => {
      let problem = rule.problem_text(note_urn_prefix)
      raise path.error("the note ID \"\{text}\" \{problem}")
    }
  }
}

///|
let resource_urn_prefix : String = "urn:mc:res:"

///|
/// Raised when a text is not a resource URN identifier.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) suberror ResourceIdError {
  /// The text, and the first rule that it breaks.
  InvalidResourceId(text~ : String, rule~ : UrnRule)
}

///|
/// The URN identifier of a resource that has notes: `urn:mc:res:<nss>`. It does
/// not change when the file of the resource moves.
///
/// This type has the URN rules of the other identifiers of the contract. The
/// server also requires a ULID in `<nss>`.
#derive(Eq, Compare, Hash, Debug)
struct ResourceId {
  urn : String
}

///|
/// Parses a resource URN identifier (`urn:mc:res:<nss>`).
pub fn ResourceId::ResourceId(
  text : String,
) -> ResourceId raise ResourceIdError {
  match check_urn(text, resource_urn_prefix) {
    Some(rule) => raise InvalidResourceId(text~, rule~)
    None => { urn: text, }
  }
}

///|
/// The full URN string, such as `urn:mc:res:01jf2k00000000000000000001`.
pub fn ResourceId::to_string(self : ResourceId) -> String {
  self.urn
}

///|
pub impl Show for ResourceId with fn output(self, logger) {
  logger.write_string(self.urn)
}

///|
pub impl ToJson for ResourceId with fn to_json(self) {
  Json::string(self.urn)
}

///|
pub impl @json.FromJson for ResourceId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ResourceId::ResourceId(text) catch {
    InvalidResourceId(text~, rule~) => {
      let problem = rule.problem_text(resource_urn_prefix)
      raise path.error("the resource ID \"\{text}\" \{problem}")
    }
  }
}

///|
/// The state of a thread of notes. Its JSON form is `"Open"` or `"Resolved"`.
#derive(Eq, Debug)
pub(all) enum ThreadState {
  /// The thread waits for an answer. A new thread has this state.
  Open
  /// A person closed the thread.
  Resolved
}

///|
fn ThreadState::json_name(self : ThreadState) -> String {
  match self {
    Open => "Open"
    Resolved => "Resolved"
  }
}

///|
pub impl ToJson for ThreadState with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for ThreadState with fn from_json(json, path) {
  case_of_name(json, path, [Open, Resolved], ThreadState::json_name)
}

///|
/// What a new note is about.
///
/// The JSON form is such as `{"Document":{"path":"docs/guide.md"}}`.
#derive(Eq, Debug)
pub(all) enum NoteTarget {
  /// A full document. The note starts a thread.
  Document(path~ : String)
  /// A range of the text of a document. The note starts a thread.
  ///
  /// `start` and `end` count Unicode code points from 0. The character at
  /// `start` is in the range, and the character at `end` is not. `exact` is the
  /// text that the caller saw in the range. The server refuses the note when the
  /// document now has a different text there.
  Range(path~ : String, start~ : Int32, end~ : Int32, exact~ : String)
  /// A reply to a note of a thread.
  Reply(note~ : NoteId)
}

///|
pub impl ToJson for NoteTarget with fn to_json(self) {
  match self {
    Document(path~) =>
      Json::object({ "Document": Json::object({ "path": Json::string(path) }) })
    Range(path~, start~, end~, exact~) =>
      Json::object({
        "Range": Json::object({
          "path": Json::string(path),
          "start": @json.to_json(start),
          "end": @json.to_json(end),
          "exact": Json::string(exact),
        }),
      })
    Reply(note~) =>
      Json::object({ "Reply": Json::object({ "note": note.to_json() }) })
  }
}

///|
pub impl @json.FromJson for NoteTarget with fn from_json(json, path) {
  guard json is Object(cases) &&
    cases.length() == 1 &&
    cases.iter().head() is Some((name, payload)) else {
    raise path.error("expected an object with one key, the name of the case")
  }
  let at = path.add_key(name)
  match name {
    "Document" => Document(path=required_field(payload, at, "path"))
    "Range" =>
      Range(
        path=required_field(payload, at, "path"),
        start=required_field(payload, at, "start"),
        end=required_field(payload, at, "end"),
        exact=required_field(payload, at, "exact"),
      )
    "Reply" => Reply(note=required_field(payload, at, "note"))
    _ => raise path.error("\"\{name}\" is not one of: Document, Range, Reply")
  }
}

///|
/// The position of a range in the text of a document when its note was written.
/// `start` and `end` count Unicode code points from 0, and `end` is not in the
/// range.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireTextPosition {
  start : Int32
  end : Int32
}

///|
/// The selectors of a thread on a range of text: the selected text, the text
/// immediately before and after it, and its position, which can be absent.
#derive(Eq, Debug, ToJson)
pub(all) struct WireRangeSelectors {
  exact : String
  /// Empty at the start of a document.
  prefix : String
  /// Empty at the end of a document.
  suffix : String
  position : WireTextPosition?
}

///|
pub impl @json.FromJson for WireRangeSelectors with fn from_json(json, path) {
  {
    exact: required_field(json, path, "exact"),
    prefix: required_field(json, path, "prefix"),
    suffix: required_field(json, path, "suffix"),
    position: optional_field(json, path, "position"),
  }
}

///|
/// One note of a thread.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireNote {
  id : NoteId
  /// The actor who wrote the note, such as `human:ana@example.org`.
  by : String
  /// When the note was written: an RFC 3339 time in UTC, such as
  /// `2026-12-06T14:03:11.250Z`.
  at : String
  /// The body of the note, in Markdown.
  text : String
}

///|
/// A thread: a first note and its replies.
#derive(Eq, Debug)
pub(all) struct WireNoteThread {
  state : ThreadState
  /// The selectors of the first note, when the thread is on a range of text.
  range : WireRangeSelectors?
  /// The first note. Its identifier is the identifier of the thread.
  root : WireNote
  /// The replies, in their order.
  replies : ReadOnlyArray[WireNote]
}

///|
/// The identifier of the thread, which `set_thread_state` takes.
pub fn WireNoteThread::id(self : WireNoteThread) -> NoteId {
  self.root.id
}

///|
/// The notes of the thread in their order: the first note, then the replies.
pub fn WireNoteThread::notes(self : WireNoteThread) -> ReadOnlyArray[WireNote] {
  let notes = [self.root]
  for reply in self.replies {
    notes.push(reply)
  }
  ReadOnlyArray::from_array(notes)
}

///|
pub impl ToJson for WireNoteThread with fn to_json(self) {
  let fields : Map[String, Json] = {
    "state": self.state.to_json(),
    "root": self.root.to_json(),
    "replies": Json::array(
      self.replies.iter().map(note => note.to_json()).collect(),
    ),
  }
  if self.range is Some(range) {
    fields["range"] = range.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireNoteThread with fn from_json(json, path) {
  let replies : Array[WireNote] = required_field(json, path, "replies")
  {
    state: required_field(json, path, "state"),
    range: optional_field(json, path, "range"),
    root: required_field(json, path, "root"),
    replies: ReadOnlyArray::from_array(replies),
  }
}

///|
/// A document of the workspace that has notes.
#derive(Eq, Debug)
pub(all) struct WireNotedDocument {
  path : String
  threads : ReadOnlyArray[WireNoteThread]
}

///|
pub impl ToJson for WireNotedDocument with fn to_json(self) {
  Json::object({
    "path": Json::string(self.path),
    "threads": Json::array(
      self.threads.iter().map(thread => thread.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireNotedDocument with fn from_json(json, path) {
  let threads : Array[WireNoteThread] = required_field(json, path, "threads")
  {
    path: required_field(json, path, "path"),
    threads: ReadOnlyArray::from_array(threads),
  }
}

///|
/// A resource with notes that the server cannot put on one file.
#derive(Eq, Debug)
pub(all) struct WireDetachedResource {
  resource : ResourceId
  /// The last path of the resource. It is absent when the logs have no binding
  /// for the resource.
  last_path : String?
  /// The files that can be the document of the resource.
  candidates : ReadOnlyArray[String]
  threads : ReadOnlyArray[WireNoteThread]
}

///|
pub impl ToJson for WireDetachedResource with fn to_json(self) {
  let fields : Map[String, Json] = {
    "resource": self.resource.to_json(),
    "candidates": Json::array(
      self.candidates.iter().map(path => Json::string(path)).collect(),
    ),
    "threads": Json::array(
      self.threads.iter().map(thread => thread.to_json()).collect(),
    ),
  }
  if self.last_path is Some(path) {
    fields["last_path"] = Json::string(path)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireDetachedResource with fn from_json(json, path) {
  let candidates : Array[String] = required_field(json, path, "candidates")
  let threads : Array[WireNoteThread] = required_field(json, path, "threads")
  {
    resource: required_field(json, path, "resource"),
    last_path: optional_field(json, path, "last_path"),
    candidates: ReadOnlyArray::from_array(candidates),
    threads: ReadOnlyArray::from_array(threads),
  }
}

///|
/// The notes of one peer workspace: the reply to `list_workspace_notes`,
/// `add_note`, `set_thread_state` and `attach_resource`.
#derive(Eq, Debug)
pub(all) struct WorkspaceNotes {
  workspace : WorkspaceId
  /// The documents that have notes.
  documents : ReadOnlyArray[WireNotedDocument]
  /// The detached resources that have notes.
  detached : ReadOnlyArray[WireDetachedResource]
  /// What the server could not read or use, as text for people.
  problems : ReadOnlyArray[String]
}

///|
/// Each thread of the workspace: those of the documents, then those of the
/// detached resources.
pub fn WorkspaceNotes::threads(
  self : WorkspaceNotes,
) -> ReadOnlyArray[WireNoteThread] {
  let threads = []
  for document in self.documents {
    for thread in document.threads {
      threads.push(thread)
    }
  }
  for resource in self.detached {
    for thread in resource.threads {
      threads.push(thread)
    }
  }
  ReadOnlyArray::from_array(threads)
}

///|
/// The number of threads of the workspace that are open.
pub fn WorkspaceNotes::open_thread_count(self : WorkspaceNotes) -> Int32 {
  self.threads().iter().filter(thread => thread.state == Open).count()
}

///|
pub impl ToJson for WorkspaceNotes with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "documents": Json::array(
      self.documents.iter().map(document => document.to_json()).collect(),
    ),
    "detached": Json::array(
      self.detached.iter().map(resource => resource.to_json()).collect(),
    ),
    "problems": Json::array(
      self.problems.iter().map(problem => Json::string(problem)).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WorkspaceNotes with fn from_json(json, path) {
  let documents : Array[WireNotedDocument] = required_field(
    json, path, "documents",
  )
  let detached : Array[WireDetachedResource] = required_field(
    json, path, "detached",
  )
  let problems : Array[String] = required_field(json, path, "problems")
  {
    workspace: required_field(json, path, "workspace"),
    documents: ReadOnlyArray::from_array(documents),
    detached: ReadOnlyArray::from_array(detached),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// The request to `read_document_text`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReadDocumentText {
  workspace : WorkspaceRef
  path : String
}

///|
/// The reply to `read_document_text`: the text of a document, on which the
/// ranges of its notes count, and the fingerprint of that text.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DocumentText {
  text : String
  /// `<algorithm>:<digest>`, such as `fnv1a64:9f3c0a17b2d44e01`.
  fingerprint : String
}

///|
/// The request to `add_note`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct AddNote {
  workspace : WorkspaceRef
  target : NoteTarget
  /// The body of the note, in Markdown.
  text : String
}

///|
/// The request to `set_thread_state`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SetThreadState {
  workspace : WorkspaceRef
  /// The identifier of the first note of the thread.
  thread : NoteId
  state : ThreadState
}

///|
/// The request to `attach_resource`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct AttachResource {
  workspace : WorkspaceRef
  resource : ResourceId
  /// The file that is the document of the resource.
  path : String
}

///|
pub extend NoteIdError with Eq::{not_equal, equal}

///|
pub extend NoteIdError with @debug.Debug::{to_repr}

///|
pub extend NoteIdError with ToJson::{to_json}

///|
pub extend NoteIdError with @json.FromJson::{from_json}

///|
pub extend NoteId with Eq::{not_equal, equal}

///|
pub extend NoteId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend NoteId with Hash::{hash, hash_combine}

///|
pub extend NoteId with @debug.Debug::{to_repr}

///|
pub extend NoteId with Show::{output}

///|
pub extend NoteId with ToJson::{to_json}

///|
pub extend NoteId with @json.FromJson::{from_json}

///|
pub extend ResourceIdError with Eq::{not_equal, equal}

///|
pub extend ResourceIdError with @debug.Debug::{to_repr}

///|
pub extend ResourceIdError with ToJson::{to_json}

///|
pub extend ResourceIdError with @json.FromJson::{from_json}

///|
pub extend ResourceId with Eq::{not_equal, equal}

///|
pub extend ResourceId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ResourceId with Hash::{hash, hash_combine}

///|
pub extend ResourceId with @debug.Debug::{to_repr}

///|
pub extend ResourceId with Show::{output}

///|
pub extend ResourceId with ToJson::{to_json}

///|
pub extend ResourceId with @json.FromJson::{from_json}

///|
pub extend ThreadState with Eq::{not_equal, equal}

///|
pub extend ThreadState with @debug.Debug::{to_repr}

///|
pub extend ThreadState with ToJson::{to_json}

///|
pub extend ThreadState with @json.FromJson::{from_json}

///|
pub extend NoteTarget with Eq::{not_equal, equal}

///|
pub extend NoteTarget with @debug.Debug::{to_repr}

///|
pub extend NoteTarget with ToJson::{to_json}

///|
pub extend NoteTarget with @json.FromJson::{from_json}

///|
pub extend WireTextPosition with Eq::{not_equal, equal}

///|
pub extend WireTextPosition with @debug.Debug::{to_repr}

///|
pub extend WireTextPosition with ToJson::{to_json}

///|
pub extend WireTextPosition with @json.FromJson::{from_json}

///|
pub extend WireRangeSelectors with Eq::{not_equal, equal}

///|
pub extend WireRangeSelectors with @debug.Debug::{to_repr}

///|
pub extend WireRangeSelectors with ToJson::{to_json}

///|
pub extend WireRangeSelectors with @json.FromJson::{from_json}

///|
pub extend WireNote with Eq::{not_equal, equal}

///|
pub extend WireNote with @debug.Debug::{to_repr}

///|
pub extend WireNote with ToJson::{to_json}

///|
pub extend WireNote with @json.FromJson::{from_json}

///|
pub extend WireNoteThread with Eq::{not_equal, equal}

///|
pub extend WireNoteThread with @debug.Debug::{to_repr}

///|
pub extend WireNoteThread with ToJson::{to_json}

///|
pub extend WireNoteThread with @json.FromJson::{from_json}

///|
pub extend WireNotedDocument with Eq::{not_equal, equal}

///|
pub extend WireNotedDocument with @debug.Debug::{to_repr}

///|
pub extend WireNotedDocument with ToJson::{to_json}

///|
pub extend WireNotedDocument with @json.FromJson::{from_json}

///|
pub extend WireDetachedResource with Eq::{not_equal, equal}

///|
pub extend WireDetachedResource with @debug.Debug::{to_repr}

///|
pub extend WireDetachedResource with ToJson::{to_json}

///|
pub extend WireDetachedResource with @json.FromJson::{from_json}

///|
pub extend WorkspaceNotes with Eq::{not_equal, equal}

///|
pub extend WorkspaceNotes with @debug.Debug::{to_repr}

///|
pub extend WorkspaceNotes with ToJson::{to_json}

///|
pub extend WorkspaceNotes with @json.FromJson::{from_json}

///|
pub extend ReadDocumentText with Eq::{not_equal, equal}

///|
pub extend ReadDocumentText with @debug.Debug::{to_repr}

///|
pub extend ReadDocumentText with ToJson::{to_json}

///|
pub extend ReadDocumentText with @json.FromJson::{from_json}

///|
pub extend DocumentText with Eq::{not_equal, equal}

///|
pub extend DocumentText with @debug.Debug::{to_repr}

///|
pub extend DocumentText with ToJson::{to_json}

///|
pub extend DocumentText with @json.FromJson::{from_json}

///|
pub extend AddNote with Eq::{not_equal, equal}

///|
pub extend AddNote with @debug.Debug::{to_repr}

///|
pub extend AddNote with ToJson::{to_json}

///|
pub extend AddNote with @json.FromJson::{from_json}

///|
pub extend SetThreadState with Eq::{not_equal, equal}

///|
pub extend SetThreadState with @debug.Debug::{to_repr}

///|
pub extend SetThreadState with ToJson::{to_json}

///|
pub extend SetThreadState with @json.FromJson::{from_json}

///|
pub extend AttachResource with Eq::{not_equal, equal}

///|
pub extend AttachResource with @debug.Debug::{to_repr}

///|
pub extend AttachResource with ToJson::{to_json}

///|
pub extend AttachResource with @json.FromJson::{from_json}
