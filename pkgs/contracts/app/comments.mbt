// The wire types of the comments on the documents of a workspace.
//
// Each union here has the wrapper form: an object with the constructor name as
// its one key, or the constructor name in a string for a case without a
// payload. A path is relative to the workspace root, with `/` between its
// names. The server checks the rules of a path, of the text of a comment and of a
// range.

///|
let comment_urn_prefix : String = "urn:mc:comment:"

///|
/// Raised when a text is not a comment URN identifier.
#derive(Eq, Debug)
pub(all) suberror CommentIdError {
  /// The text, and the first rule that it breaks.
  InvalidCommentId(text~ : String, rule~ : UrnRule)
}

///|
pub impl ToJson for CommentIdError with fn to_json(self) {
  match self {
    InvalidCommentId(text~, rule~) =>
      union_variant(
        "InvalidCommentId",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for CommentIdError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidCommentId" =>
      InvalidCommentId(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidCommentId")
  }
}

///|
/// The URN identifier of a comment: `urn:mc:comment:<nss>`.
///
/// This type has the URN rules of the other identifiers of the contract. The
/// server also requires a ULID in `<nss>`.
#derive(Eq, Compare, Hash, Debug)
struct CommentId {
  urn : String
}

///|
/// Parses a comment URN identifier (`urn:mc:comment:<nss>`).
pub fn CommentId::CommentId(text : String) -> CommentId raise CommentIdError {
  match check_urn(text, comment_urn_prefix) {
    Some(rule) => raise InvalidCommentId(text~, rule~)
    None => { urn: text, }
  }
}

///|
/// The full URN string, such as `urn:mc:comment:01jf2m00000000000000000003`.
pub fn CommentId::to_string(self : CommentId) -> String {
  self.urn
}

///|
pub impl Show for CommentId with fn output(self, logger) {
  logger.write_string(self.urn)
}

///|
pub impl ToJson for CommentId with fn to_json(self) {
  Json::string(self.urn)
}

///|
pub impl @json.FromJson for CommentId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  CommentId::CommentId(text) catch {
    InvalidCommentId(text~, rule~) => {
      let problem = rule.problem_text(comment_urn_prefix)
      raise path.error("the comment ID \"\{text}\" \{problem}")
    }
  }
}

///|
let resource_urn_prefix : String = "urn:mc:res:"

///|
/// Raised when a text is not a resource URN identifier.
#derive(Eq, Debug)
pub(all) suberror ResourceIdError {
  /// The text, and the first rule that it breaks.
  InvalidResourceId(text~ : String, rule~ : UrnRule)
}

///|
pub impl ToJson for ResourceIdError with fn to_json(self) {
  match self {
    InvalidResourceId(text~, rule~) =>
      union_variant(
        "InvalidResourceId",
        Json::object({ "text": Json::string(text), "rule": rule.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for ResourceIdError with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "InvalidResourceId" =>
      InvalidResourceId(
        text=required_field(payload, inner, "text"),
        rule=required_field(payload, inner, "rule"),
      )
    other => raise inner.error("\"\{other}\" is not InvalidResourceId")
  }
}

///|
/// The URN identifier of a resource that has comments: `urn:mc:res:<nss>`. It does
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
/// The state of a thread of comments. Its JSON form is `"Open"` or `"Resolved"`.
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
/// What a new comment is about.
///
/// The JSON form is such as `{"Document":{"path":"docs/guide.md"}}`.
#derive(Eq, Debug)
pub(all) enum CommentTarget {
  /// A full document. The comment starts a thread.
  Document(path~ : String)
  /// A range of the text of a document. The comment starts a thread.
  ///
  /// `start` and `end` count Unicode code points from 0. The character at
  /// `start` is in the range, and the character at `end` is not. `exact` is the
  /// text that the caller saw in the range. The server refuses the comment when the
  /// document now has a different text there.
  Range(path~ : String, start~ : Int32, end~ : Int32, exact~ : String)
  /// The server resolves the page and its dependencies from this snapshot.
  Preview(PreviewTarget)
  /// A reply to a comment of a thread.
  Reply(comment~ : CommentId)
}

///|
pub impl ToJson for CommentTarget with fn to_json(self) {
  match self {
    Preview(target) => union_variant("Preview", @json.to_json(target))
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
    Reply(comment~) =>
      Json::object({ "Reply": Json::object({ "comment": comment.to_json() }) })
  }
}

///|
pub impl @json.FromJson for CommentTarget with fn from_json(json, path) {
  guard json is Object(cases) &&
    cases.length() == 1 &&
    cases.iter().head() is Some((name, payload)) else {
    raise path.error("expected an object with one key, the name of the case")
  }
  let at = path.add_key(name)
  match name {
    "Preview" => Preview(@json.from_json(payload, path=at))
    "Document" => Document(path=required_field(payload, at, "path"))
    "Range" =>
      Range(
        path=required_field(payload, at, "path"),
        start=required_field(payload, at, "start"),
        end=required_field(payload, at, "end"),
        exact=required_field(payload, at, "exact"),
      )
    "Reply" => Reply(comment=required_field(payload, at, "comment"))
    _ =>
      raise path.error(
        "\"\{name}\" is not one of: Document, Range, Preview, Reply",
      )
  }
}

///|
/// The position of a range in the text of a document when its comment was written.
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
/// One comment of a thread.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireComment {
  id : CommentId
  /// The actor who wrote the comment, such as `human:ana@example.org`.
  by : String
  /// When the comment was written: an RFC 3339 time in UTC, such as
  /// `2026-12-06T14:03:11.250Z`.
  at : String
  /// The body of the comment, in Markdown.
  text : String
}

///|
/// A thread: a first comment and its replies.
#derive(Eq, Debug)
pub(all) struct WireCommentThread {
  preview : WirePreview?
  state : ThreadState
  /// The selectors of the first comment, when the thread is on a range of text.
  range : WireRangeSelectors?
  /// The first comment. Its identifier is the identifier of the thread.
  root : WireComment
  /// The replies, in their order.
  replies : ReadOnlyArray[WireComment]
}

///|
/// The identifier of the thread, which `set_thread_state` takes.
pub fn WireCommentThread::id(self : WireCommentThread) -> CommentId {
  self.root.id
}

///|
/// The comments of the thread in their order: the first comment, then the replies.
pub fn WireCommentThread::comments(
  self : WireCommentThread,
) -> ReadOnlyArray[WireComment] {
  let comments = [self.root]
  for reply in self.replies {
    comments.push(reply)
  }
  ReadOnlyArray::from_array(comments)
}

///|
pub impl ToJson for WireCommentThread with fn to_json(self) {
  let fields : Map[String, Json] = {
    "state": self.state.to_json(),
    "root": self.root.to_json(),
    "replies": Json::array(
      self.replies.iter().map(comment => comment.to_json()).collect(),
    ),
  }
  if self.range is Some(range) {
    fields["range"] = range.to_json()
  }
  if self.preview is Some(preview) {
    fields["preview"] = @json.to_json(preview)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireCommentThread with fn from_json(json, path) {
  let replies : Array[WireComment] = required_field(json, path, "replies")
  {
    state: required_field(json, path, "state"),
    preview: optional_field(json, path, "preview"),
    range: optional_field(json, path, "range"),
    root: required_field(json, path, "root"),
    replies: ReadOnlyArray::from_array(replies),
  }
}

///|
/// A document of the workspace that has comments.
#derive(Eq, Debug)
pub(all) struct WireCommentedDocument {
  path : String
  threads : ReadOnlyArray[WireCommentThread]
}

///|
pub impl ToJson for WireCommentedDocument with fn to_json(self) {
  Json::object({
    "path": Json::string(self.path),
    "threads": Json::array(
      self.threads.iter().map(thread => thread.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireCommentedDocument with fn from_json(json, path) {
  let threads : Array[WireCommentThread] = required_field(json, path, "threads")
  {
    path: required_field(json, path, "path"),
    threads: ReadOnlyArray::from_array(threads),
  }
}

///|
/// A resource with comments that the server cannot put on one file.
#derive(Eq, Debug)
pub(all) struct WireDetachedResource {
  resource : ResourceId
  /// The last path of the resource. It is absent when the logs have no binding
  /// for the resource.
  last_path : String?
  /// The files that can be the document of the resource.
  candidates : ReadOnlyArray[String]
  threads : ReadOnlyArray[WireCommentThread]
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
  let threads : Array[WireCommentThread] = required_field(json, path, "threads")
  {
    resource: required_field(json, path, "resource"),
    last_path: optional_field(json, path, "last_path"),
    candidates: ReadOnlyArray::from_array(candidates),
    threads: ReadOnlyArray::from_array(threads),
  }
}

///|
/// The state of the v0.9.0 notes log, `.mission-control/notes.jsonl`, of a
/// workspace. Its JSON form is `"NoNotesLog"`, `"NotesLogFound"` or
/// `"NotesLogBlocked"`.
#derive(Eq, Debug)
pub(all) enum NotesLog {
  /// The path does not exist.
  NoNotesLog
  /// The path is a regular file, so `convert_notes_log` can convert it.
  NotesLogFound
  /// The path is a link, a junction, a folder or another kind of file, so it
  /// cannot be converted. It blocks the writes until the user removes or
  /// replaces it.
  NotesLogBlocked
}

///|
fn NotesLog::json_name(self : NotesLog) -> String {
  match self {
    NoNotesLog => "NoNotesLog"
    NotesLogFound => "NotesLogFound"
    NotesLogBlocked => "NotesLogBlocked"
  }
}

///|
pub impl ToJson for NotesLog with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for NotesLog with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [NoNotesLog, NotesLogFound, NotesLogBlocked],
    NotesLog::json_name,
  )
}

///|
/// The comments of one peer workspace: the reply to `list_workspace_comments`,
/// `add_comment`, `set_thread_state`, `attach_resource` and `convert_notes_log`.
#derive(Eq, Debug)
pub(all) struct WorkspaceComments {
  workspace : WorkspaceId
  /// The documents that have comments.
  documents : ReadOnlyArray[WireCommentedDocument]
  /// The detached resources that have comments.
  detached : ReadOnlyArray[WireDetachedResource]
  /// What the server could not read or use, as text for people.
  problems : ReadOnlyArray[String]
  /// The state of the v0.9.0 notes log. The UI shows the `Convert` control
  /// for `NotesLogFound`, so that it does not read the text of a problem.
  notes_log : NotesLog
}

///|
/// Each thread of the workspace: those of the documents, then those of the
/// detached resources.
pub fn WorkspaceComments::threads(
  self : WorkspaceComments,
) -> ReadOnlyArray[WireCommentThread] {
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
pub fn WorkspaceComments::open_thread_count(self : WorkspaceComments) -> Int32 {
  self.threads().iter().filter(thread => thread.state == Open).count()
}

///|
pub impl ToJson for WorkspaceComments with fn to_json(self) {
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
    "notes_log": Json::string(self.notes_log.json_name()),
  })
}

///|
pub impl @json.FromJson for WorkspaceComments with fn from_json(json, path) {
  let documents : Array[WireCommentedDocument] = required_field(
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
    notes_log: required_field(json, path, "notes_log"),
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
/// ranges of its comments count, and the fingerprint of that text.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DocumentText {
  text : String
  /// `<algorithm>:<digest>`, such as `fnv1a64:9f3c0a17b2d44e01`.
  fingerprint : String
}

///|
/// The request to `add_comment`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct AddComment {
  workspace : WorkspaceRef
  target : CommentTarget
  /// The body of the comment, in Markdown.
  text : String
}

///|
/// The request to `set_thread_state`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SetThreadState {
  workspace : WorkspaceRef
  /// The identifier of the first comment of the thread.
  thread : CommentId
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
pub extend CommentIdError with Eq::{not_equal, equal}

///|
pub extend CommentIdError with @debug.Debug::{to_repr}

///|
pub extend CommentIdError with ToJson::{to_json}

///|
pub extend CommentIdError with @json.FromJson::{from_json}

///|
pub extend CommentId with Eq::{not_equal, equal}

///|
pub extend CommentId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend CommentId with Hash::{hash, hash_combine}

///|
pub extend CommentId with @debug.Debug::{to_repr}

///|
pub extend CommentId with Show::{output}

///|
pub extend CommentId with ToJson::{to_json}

///|
pub extend CommentId with @json.FromJson::{from_json}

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
pub extend CommentTarget with Eq::{not_equal, equal}

///|
pub extend CommentTarget with @debug.Debug::{to_repr}

///|
pub extend CommentTarget with ToJson::{to_json}

///|
pub extend CommentTarget with @json.FromJson::{from_json}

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
pub extend WireComment with Eq::{not_equal, equal}

///|
pub extend WireComment with @debug.Debug::{to_repr}

///|
pub extend WireComment with ToJson::{to_json}

///|
pub extend WireComment with @json.FromJson::{from_json}

///|
pub extend WireCommentThread with Eq::{not_equal, equal}

///|
pub extend WireCommentThread with @debug.Debug::{to_repr}

///|
pub extend WireCommentThread with ToJson::{to_json}

///|
pub extend WireCommentThread with @json.FromJson::{from_json}

///|
pub extend WireCommentedDocument with Eq::{not_equal, equal}

///|
pub extend WireCommentedDocument with @debug.Debug::{to_repr}

///|
pub extend WireCommentedDocument with ToJson::{to_json}

///|
pub extend WireCommentedDocument with @json.FromJson::{from_json}

///|
pub extend WireDetachedResource with Eq::{not_equal, equal}

///|
pub extend WireDetachedResource with @debug.Debug::{to_repr}

///|
pub extend WireDetachedResource with ToJson::{to_json}

///|
pub extend WireDetachedResource with @json.FromJson::{from_json}

///|
pub extend WorkspaceComments with Eq::{not_equal, equal}

///|
pub extend WorkspaceComments with @debug.Debug::{to_repr}

///|
pub extend WorkspaceComments with ToJson::{to_json}

///|
pub extend WorkspaceComments with @json.FromJson::{from_json}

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
pub extend AddComment with Eq::{not_equal, equal}

///|
pub extend AddComment with @debug.Debug::{to_repr}

///|
pub extend AddComment with ToJson::{to_json}

///|
pub extend AddComment with @json.FromJson::{from_json}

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
