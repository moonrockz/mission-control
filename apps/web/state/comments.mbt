// The comments of the documents of a workspace in the state of the view: the
// comments of each workspace, the text of the open document for Source mode, the
// drafts, and the pure transitions of the comments messages.

///|
/// The loading state of the comments of one workspace.
#derive(Eq, Debug)
pub(all) enum CommentsLoad {
  Idle
  Loading
  Ready(@app.WorkspaceComments)
  Failed(String)
}

///|
pub extend CommentsLoad with Eq::{equal, not_equal}

///|
pub extend CommentsLoad with @debug.Debug::{to_repr}

///|
/// A document of a workspace. `path` is relative to the workspace root, with
/// `/` between its names, as the comments commands take it. The server checks
/// the rules of the path, so the view keeps the text that it got.
#derive(Eq, Debug)
pub(all) struct CommentDocKey {
  workspace : @app.WorkspaceId
  path : String
}

///|
pub extend CommentDocKey with Eq::{equal, not_equal}

///|
pub extend CommentDocKey with @debug.Debug::{to_repr}

///|
/// The loading state of the text of a document from `read_document_text`.
#derive(Eq, Debug)
pub(all) enum DocumentTextLoad {
  TextLoading
  /// The text on which the ranges of the comments count.
  TextReady(@text.DocumentText)
  /// The server refused the command. The text is for people.
  TextRefused(String)
}

///|
pub extend DocumentTextLoad with Eq::{equal, not_equal}

///|
pub extend DocumentTextLoad with @debug.Debug::{to_repr}

///|
/// The document that a reader shows, as the comments see it.
#derive(Eq, Debug)
pub(all) enum OpenCommentDocument {
  /// A document in the workspace tree, which can have comments.
  WorkspaceDocument(CommentDocKey)
  /// A document from a mount outside the workspace tree, which cannot.
  MountedDocument
}

///|
pub extend OpenCommentDocument with Eq::{equal, not_equal}

///|
pub extend OpenCommentDocument with @debug.Debug::{to_repr}

///|
/// What a comments command that writes did, so that its reply clears the right
/// draft. A new thread has the revision of the draft that it sent, and a reply
/// has the text that it sent: the person can type while the server saves, and
/// the reply clears only a draft that did not change.
#derive(Eq, Debug)
pub(all) enum CommentWrite {
  /// `add_comment` with a `Document` or `Range` target.
  NewThreadWrite(SentThread)
  /// `add_comment` with a `Reply` target, and the text it sent.
  ReplyWrite(@app.CommentId, String)
  /// `set_thread_state`.
  ThreadStateWrite
  /// `attach_resource`.
  AttachWrite
  /// `convert_notes_log`.
  ConvertWrite
}

///|
pub extend CommentWrite with Eq::{equal, not_equal}

///|
pub extend CommentWrite with @debug.Debug::{to_repr}

///|
/// The state of the comments in the view.
#derive(Eq, Debug)
pub struct CommentsState {
  /// The comments of each workspace.
  loads : ReadOnlyArray[(@app.WorkspaceId, CommentsLoad)]
  /// The text of each document that the view read for Source mode.
  texts : ReadOnlyArray[(CommentDocKey, DocumentTextLoad)]
  /// The drafts of new threads and the open inline composer.
  drafts : CommentDrafts
  priv parked : ReadOnlyArray[
    ((@app.WorkspaceId, @app.PreviewTarget)?, CommentDrafts),
  ]
  /// The selection in the Source view, as a range of the text.
  selection : (CommentDocKey, @text.TextRange)?
  /// The text of the reply of each thread that has one.
  reply_drafts : ReadOnlyArray[(@app.CommentId, String)]
  /// The thread that the person came to from its mark or its quote.
  focused : @app.CommentId?
  /// A comments command that writes waits for the server.
  writing : Bool
  /// The failure of the last command that writes, as text for people.
  error : String?
}

///|
pub extend CommentsState with Eq::{equal, not_equal}

///|
pub extend CommentsState with @debug.Debug::{to_repr}

///|
/// The state before the first load.
pub fn CommentsState::initial() -> CommentsState {
  {
    loads: [],
    texts: [],
    drafts: CommentDrafts::initial(),
    parked: [],
    selection: None,
    reply_drafts: [],
    focused: None,
    writing: false,
    error: None,
  }
}

///|
/// The text of the reply to `thread`, or the empty text.
pub fn CommentsState::reply_draft(
  self : CommentsState,
  thread : @app.CommentId,
) -> String {
  match self.reply_drafts.iter().find_first(pair => pair.0 == thread) {
    Some((_, text)) => text
    None => ""
  }
}

///|
fn CommentsState::with_reply_draft(
  self : CommentsState,
  thread : @app.CommentId,
  text : String,
) -> CommentsState {
  let next : Array[(@app.CommentId, String)] = self.reply_drafts
    .iter()
    .filter(pair => pair.0 != thread)
    .collect()
  if !text.is_empty() {
    next.push((thread, text))
  }
  { ..self, reply_drafts: ReadOnlyArray::from_array(next), }
}

///|
fn CommentsState::with_load(
  self : CommentsState,
  id : @app.WorkspaceId,
  load : CommentsLoad,
) -> CommentsState {
  let next : Array[(@app.WorkspaceId, CommentsLoad)] = self.loads
    .iter()
    .filter(pair => pair.0 != id)
    .collect()
  next.push((id, load))
  { ..self, loads: ReadOnlyArray::from_array(next), }
}

///|
fn CommentsState::with_text(
  self : CommentsState,
  key : CommentDocKey,
  load : DocumentTextLoad,
) -> CommentsState {
  let next : Array[(CommentDocKey, DocumentTextLoad)] = self.texts
    .iter()
    .filter(pair => pair.0 != key)
    .collect()
  next.push((key, load))
  { ..self, texts: ReadOnlyArray::from_array(next), }
}

///|
/// Drops the texts that `drop` selects, so that the view reads them again.
fn CommentsState::without_texts(
  self : CommentsState,
  drop : (CommentDocKey, DocumentTextLoad) -> Bool,
) -> CommentsState {
  {
    ..self,
    texts: ReadOnlyArray::from_array(
      self.texts.iter().filter(pair => !drop(pair.0, pair.1)).collect(),
    ),
  }
}

///|
/// Drops the loads that wait for the server, so that a new connection asks
/// for them again.
fn CommentsState::clear_in_flight(self : CommentsState) -> CommentsState {
  {
    ..self.without_texts((_, load) => load is TextLoading),
    loads: ReadOnlyArray::from_array(
      self.loads.iter().filter(pair => !(pair.1 is Loading)).collect(),
    ),
    writing: false,
  }
}

///|
/// The DOM id of the body of the Source view of the open document, which the
/// selection reader takes.
pub let source_view_root_id : String = "mc-source-view"

///|
/// The id of the mark of the range that waits for a new comment.
let draft_range_mark_id : String = "mc-comment-draft-range"

///|
/// The selectors of a thread on a range, or `None` when the quote breaks a
/// rule of `@text.TextQuote`.
fn range_selectors(range : @app.WireRangeSelectors) -> @text.RangeSelectors? {
  let quote = @text.TextQuote(
    exact=range.exact,
    prefix=range.prefix,
    suffix=range.suffix,
  ) catch {
    _ => return None
  }
  let position = match range.position {
    Some(at) =>
      Some(@text.TextRange(start=at.start, end=at.end)) catch {
        _ => None
      }
    None => None
  }
  Some(@text.RangeSelectors(quote~, position?))
}

///|
/// Where `thread` is in `text`, the text of the open document. With no text,
/// a thread on a range shows only its quote: the view runs `anchor` only on
/// the text of the open document.
pub fn thread_place(
  text : @text.DocumentText?,
  thread : @app.WireCommentThread,
  preview? : @app.PreviewTarget,
) -> @ui.ThreadPlace {
  match (thread.preview, preview) {
    (Some(was), Some(now)) if was.snapshot == now.snapshot &&
      was.page == now.page &&
      was.document == now.document &&
      was.revision == now.revision => ()
    (Some(_), Some(_)) => return OtherPreview
    (Some(_), None) | (None, Some(_)) => return QuoteOnly
    (None, None) => ()
  }
  guard thread.range is Some(range) else { return OnDocument }
  guard text is Some(text) else { return QuoteOnly }
  guard range_selectors(range) is Some(selectors) else { return TextChanged }
  match @text.anchor(text, selectors) {
    Anchored(at) => OnRange(at)
    Orphaned => TextChanged
  }
}

///|
/// The workspace-relative path of a Knowledge Base document, or `None` when
/// its bundle is from a mount or is not in `kb`.
pub fn kb_document_path(
  kb : @app.WorkspaceKnowledge,
  doc : @app.WireKnowledgeDocument,
) -> OpenCommentDocument? {
  guard kb.bundles.iter().find_first(b => b.source.id == doc.bundle_id)
    is Some(bundle) else {
    return None
  }
  match bundle.source.container {
    Mount(_) => Some(MountedDocument)
    Workspace => {
      let mut rest = doc.bundle_path[:]
      while rest.has_prefix("/") {
        rest = rest[1:]
      }
      let path = match bundle.source.location {
        Root => rest.to_owned()
        Subpath(folder) => "\{folder}/\{rest}"
      }
      Some(WorkspaceDocument({ workspace: kb.workspace, path, }))
    }
  }
}

///|
/// Whether a Knowledge Base document passes the bundle filter and the search
/// text of the reader.
pub fn live_kb_doc_matches(
  doc : @app.WireKnowledgeDocument,
  bundle_filter : @app.SourceId?,
  query : String,
) -> Bool {
  match bundle_filter {
    Some(bid) if doc.bundle_id != bid => return false
    _ => ()
  }
  let needle = lower_case(query.trim().to_owned())
  if needle.is_empty() {
    return true
  }
  lower_case(doc.title).contains(needle) ||
  lower_case(doc.bundle_path).contains(needle) ||
  lower_case(doc.summary).contains(needle) ||
  lower_case(doc.bundle_name.to_string()).contains(needle) ||
  doc.concept_type.map(ct => lower_case(ct).contains(needle)).unwrap_or(false) ||
  doc.tags.iter().any(t => lower_case(t).contains(needle))
}

///|
/// The Knowledge Base document that the reader shows: the selected one, or the
/// first that passes the filters.
pub fn Model::open_kb_document(
  self : Model,
  kb : @app.WorkspaceKnowledge,
) -> @app.WireKnowledgeDocument? {
  let selected = match self.selected_live_kb_doc {
    Some(id) => kb.documents.iter().find_first(d => d.id == id)
    None => None
  }
  match selected {
    Some(doc) => Some(doc)
    None =>
      kb.documents
      .iter()
      .find_first(d => {
        live_kb_doc_matches(d, self.selected_live_kb_bundle, self.kb_query)
      })
  }
}

///|
/// The document that the Review reader shows for `intent`: a document of the
/// selected change, or a current specification.
pub fn Model::open_review_document(
  self : Model,
  intent : @app.WorkspaceIntent,
) -> @app.WirePacketDocument? {
  let docs = match self.selected_live_intent_item(intent) {
    Some(item) if !self.resolves_current_specs_review(intent) =>
      item.packet.documents
    _ => intent.specs
  }
  let index = if self.selected_live_doc >= 0 &&
    self.selected_live_doc < docs.length() {
    self.selected_live_doc
  } else {
    0
  }
  docs.get(index)
}

///|
/// The document that the reader of the active perspective shows, as the comments
/// see it, or `None` when no live reader shows a document.
pub fn Model::open_comment_document(self : Model) -> OpenCommentDocument? {
  guard self.active_workspace_value() is Some(ws) else { return None }
  match self.perspective {
    Review => {
      guard self.review_surface is ReviewReader else { return None }
      guard self.intent_load(ws.id) is Ready(intent) else { return None }
      guard self.open_review_document(intent) is Some(doc) else { return None }
      if self.preview_target() is Some(target) {
        return Some(WorkspaceDocument({ workspace: ws.id, path: target.page, }))
      }
      guard self.review_files.attachment is None &&
        !doc.path.has_suffix("/design.html") else {
        return None
      }
      Some(WorkspaceDocument({ workspace: ws.id, path: doc.path, }))
    }
    Knowledge => {
      guard self.knowledge_view is KnowledgeBase && self.kb_surface is KbReader else {
        return None
      }
      guard self.knowledge_load(ws.id) is Ready(kb) else { return None }
      guard self.open_kb_document(kb) is Some(doc) else { return None }
      kb_document_path(kb, doc)
    }
    Plan | Build => None
  }
}

///|
/// Whether the reader of the active perspective shows the Source view.
pub fn Model::shows_source(self : Model) -> Bool {
  match self.perspective {
    Review =>
      match self.review_files.attachment {
        Some(page) => page.mode is Source
        None => self.read_mode is Source
      }
    Knowledge => self.kb_read_mode is KbSource
    Plan | Build => false
  }
}

///|
/// The loading state of the comments of one workspace.
pub fn Model::comments_load(
  self : Model,
  id : @app.WorkspaceId,
) -> CommentsLoad {
  match self.comments.loads.iter().find_first(pair => pair.0 == id) {
    Some((_, load)) => load
    None => Idle
  }
}

///|
/// The loading state of the comments of the active workspace.
pub fn Model::active_comments_load(self : Model) -> CommentsLoad {
  match self.active_workspace_value() {
    Some(ws) => self.comments_load(ws.id)
    None => Idle
  }
}

///|
/// The loading state of the text of a document, or `None` before a load.
pub fn Model::document_text_load(
  self : Model,
  key : CommentDocKey,
) -> DocumentTextLoad? {
  if self.preview_target() is Some(target) && key.path == target.page {
    let source = match self.review_files.attachment {
      Some(page) => page.source
      None => {
        guard self.intent_load(key.workspace) is Ready(intent) &&
          self.open_review_document(intent) is Some(doc) &&
          doc.path == key.path else {
          return None
        }
        Some(doc.source_lines.iter().join("\n"))
      }
    }
    return source.map(raw => TextReady(@text.document_text(raw)))
  }
  self.comments.texts
  .iter()
  .find_first(pair => pair.0 == key)
  .map(pair => pair.1)
}

///|
/// The text of the open document when it is loaded.
pub fn Model::open_document_text(
  self : Model,
) -> (CommentDocKey, @text.DocumentText)? {
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    return None
  }
  match self.document_text_load(key) {
    Some(TextReady(text)) => Some((key, text))
    _ => None
  }
}

///|
/// The threads of the document `key`, in the order of the server.
fn Model::document_threads(
  self : Model,
  key : CommentDocKey,
) -> ReadOnlyArray[@app.WireCommentThread] {
  match self.comments_load(key.workspace) {
    Ready(comments) =>
      match comments.documents.iter().find_first(d => d.path == key.path) {
        Some(doc) => doc.threads
        None => []
      }
    Idle | Loading | Failed(_) => []
  }
}

///|
/// The `Comments` section of the open document, or `None` when no reader shows a
/// document.
pub fn Model::comments_section(self : Model) -> @ui.CommentsSection? {
  guard self.open_comment_document() is Some(open) else { return None }
  match open {
    MountedDocument => Some(CommentsUnavailable)
    WorkspaceDocument(key) =>
      match self.comments_load(key.workspace) {
        Idle | Loading => Some(CommentsLoading)
        Failed(message) => Some(CommentsFailed(message))
        Ready(comments) => {
          let text = match self.document_text_load(key) {
            Some(TextReady(text)) => Some(text)
            _ => None
          }
          let threads = self
            .document_threads(key)
            .iter()
            .map(thread => @ui.CommentThreadView::{
              thread,
              place: thread_place(text, thread, preview?=self.preview_target()),
              reply_draft: self.comments.reply_draft(thread.id()),
              focused: self.comments.focused == Some(thread.id()),
            })
            .to_array()
          let detached = comments.detached
            .iter()
            .map(resource => @ui.DetachedChoice::{
              resource: resource.resource,
              last_path: resource.last_path,
              thread_count: resource.threads.length(),
            })
            .to_array()
          Some(
            CommentsReady({
              path: key.path,
              threads: ReadOnlyArray::from_array(threads),
              draft: self.comments.drafts.document,
              preview_snapshot: self
              .preview_target()
              .map(target => target.snapshot),
              workspace_threads: comments.threads().length(),
              detached: ReadOnlyArray::from_array(detached),
              problems: comments.problems,
              notes_log: comments.notes_log,
              error: self.comments.error,
              writing: self.comments.writing,
            }),
          )
        }
      }
  }
}

///|
/// The marks of the Source view of the open document: one for each thread
/// whose quote `anchor` finds in the text, and one for the range that waits
/// for a new comment.
pub fn Model::open_document_marks(
  self : Model,
) -> ReadOnlyArray[@ui.SourceMark] {
  guard self.open_document_text() is Some((key, text)) else { return [] }
  let marks : Array[@ui.SourceMark] = []
  for thread in self.document_threads(key) {
    if thread_place(Some(text), thread, preview?=self.preview_target())
      is OnRange(range) {
      marks.push(
        @ui.SourceMark(
          id=@ui.SourceMarkId(thread.id().to_string()),
          range~,
          selected=self.comments.focused == Some(thread.id()),
        ),
      )
    }
  }
  if self.comments.drafts.range is Some(draft) && draft.key == key {
    marks.push(
      @ui.SourceMark(
        id=@ui.SourceMarkId(draft_range_mark_id),
        range=draft.range,
        selected=true,
      ),
    )
  }
  ReadOnlyArray::from_array(marks)
}

///|
/// The lines of a text as a reader compares them: without a `CR` at the end
/// of a line, and without the empty lines at the end. The server makes the
/// lines of a document in this way.
fn comparable_lines(lines : ArrayView[String]) -> Array[String] {
  let out = lines
    .iter()
    .map(line => {
      match line.strip_suffix("\r") {
        Some(rest) => rest.to_owned()
        None => line
      }
    })
    .to_array()
  while out is [.., last] && last.is_empty() {
    out.pop() |> ignore
  }
  out
}

///|
/// The number of frontmatter lines of a Knowledge Base document: the lines of
/// `source_lines` before `body_lines`. `None` when `body_lines` is not the end
/// of `source_lines`.
pub fn frontmatter_offset(
  source_lines : ReadOnlyArray[String],
  body_lines : ReadOnlyArray[String],
) -> Int32? {
  let offset = source_lines.length() - body_lines.length()
  guard offset >= 0 else { return None }
  for index, line in body_lines {
    guard source_lines[offset + index] == line else { return None }
  }
  Some(offset)
}

///|
/// The marks of a Structured or Preview view of `text` (UI-4, steps 1 to 3).
/// The view renders `rendered`, the lines of `text` from the line `offset` on.
/// When they are not those lines, the view has no marks. Each thread that
/// `anchor` finds in `text` gets the line of `rendered` where its range starts,
/// unless that line is before `offset`.
pub fn prose_marks_of(
  text : @text.DocumentText,
  threads : ReadOnlyArray[@app.WireCommentThread],
  rendered~ : ReadOnlyArray[String],
  offset~ : Int32,
  focused~ : @app.CommentId?,
) -> ReadOnlyArray[@ui.ProseMark] {
  let lines = text.lines()
  guard offset >= 0 && offset <= lines.length() else { return [] }
  guard comparable_lines(lines[offset:]) ==
    comparable_lines(rendered.iter().collect()[:]) else {
    return []
  }
  let marks : Array[@ui.ProseMark] = []
  for thread in threads {
    guard thread_place(Some(text), thread) is OnRange(range) else { continue }
    let (line, quote) = (
      text.line_column_of(range.start()).line,
      text.slice(range),
    ) catch {
      _ => continue
    }
    guard line >= offset else { continue }
    marks.push({
      id: @ui.SourceMarkId(thread.id().to_string()),
      line: line - offset,
      quote,
      selected: focused == Some(thread.id()),
    })
  }
  ReadOnlyArray::from_array(marks)
}

///|
/// The marks of a Structured or Preview view of the open document. The view
/// renders `rendered`, the lines of the document from the line `offset` on.
/// With no loaded text, or a text that the server refused, there are none.
pub fn Model::prose_marks(
  self : Model,
  rendered : ReadOnlyArray[String],
  offset~ : Int32 = 0,
) -> ReadOnlyArray[@ui.ProseMark] {
  guard self.open_document_text() is Some((key, text)) else { return [] }
  prose_marks_of(
    text,
    self.document_threads(key),
    rendered~,
    offset~,
    focused=self.comments.focused,
  )
}

///|
/// The model with the open composer closed and its draft kept: a change of
/// reading mode draws another view, which does not have the composer.
fn Model::with_composer_closed(self : Model) -> Model {
  {
    ..self,
    comments: {
      ..self.comments,
      drafts: self.comments.drafts.composer_closed(),
    },
  }
}

///|
/// The range composer of the open document, when it is open: its range and
/// what it shows.
pub fn Model::range_composer(
  self : Model,
) -> (@text.TextRange, @ui.ComposerView)? {
  let drafts = self.comments.drafts
  guard drafts.composer is RangeComposer else { return None }
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    return None
  }
  guard drafts.range is Some(draft) && draft.key == key else { return None }
  Some(
    (
      draft.range,
      {
        quote: Some(draft.exact),
        text: draft.text,
        error: drafts.composer_error,
        writing: self.comments.writing,
      },
    ),
  )
}

///|
/// The card composer of the open document, when it is open: the id of its card
/// and what it shows.
pub fn Model::card_composer(self : Model) -> (String, @ui.ComposerView)? {
  let drafts = self.comments.drafts
  guard drafts.composer is CardComposer(at, card) else { return None }
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) &&
    key == at else {
    return None
  }
  Some(
    (
      card,
      {
        quote: None,
        text: drafts.document,
        error: drafts.composer_error,
        writing: self.comments.writing,
      },
    ),
  )
}

///|
/// Whether the open document can have comments: it is open and in the
/// workspace tree, not from a mount outside it.
pub fn Model::open_document_has_comments(self : Model) -> Bool {
  self.open_comment_document() is Some(WorkspaceDocument(_))
}

///|
/// The selection of the Source view of the open document, as a range of its
/// text.
pub fn Model::open_document_selection(self : Model) -> @text.TextRange? {
  match (self.open_comment_document(), self.comments.selection) {
    (Some(WorkspaceDocument(key)), Some((at, range))) if at == key =>
      Some(range)
    _ => None
  }
}

///|
/// Where a document of the `Comments` surface opens, when the state of the view
/// has it as a document that a perspective opens.
#derive(Eq, Debug)
pub(all) enum CommentDocumentLink {
  /// A document of an active change: the change and the document index.
  ReviewChangeDocument(String, Int32)
  /// A current specification: its index.
  ReviewSpecification(Int32)
  /// A Knowledge Base document: its id.
  KnowledgeDocument(String)
}

///|
pub extend CommentDocumentLink with Eq::{equal, not_equal}

///|
pub extend CommentDocumentLink with @debug.Debug::{to_repr}

///|
/// Where the document at `path` of the active workspace opens. It uses only
/// the documents that the view already loaded, and starts no load. Review
/// wins over the Knowledge Base reader.
pub fn Model::comment_document_link(
  self : Model,
  path : String,
) -> CommentDocumentLink? {
  guard self.active_workspace_value() is Some(ws) else { return None }
  if self.intent_load(ws.id) is Ready(intent) {
    for item in intent.items {
      for index, doc in item.packet.documents {
        if doc.path == path {
          return Some(ReviewChangeDocument(item.id, index))
        }
      }
    }
    for index, spec in intent.specs {
      if spec.path == path {
        return Some(ReviewSpecification(index))
      }
    }
  }
  if self.knowledge_load(ws.id) is Ready(kb) {
    for doc in kb.documents {
      if kb_document_path(kb, doc) is Some(WorkspaceDocument(key)) &&
        key.path == path {
        return Some(KnowledgeDocument(doc.id))
      }
    }
  }
  None
}

///|
/// Asks the server for the comments of a workspace.
fn Model::ensure_comments(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let call : Effect = Call(
    ReadWorkspaceComments({ project: project_id, workspace: workspace_id, }),
  )
  match self.comments_load(workspace_id) {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ =>
      (
        { ..self, comments: self.comments.with_load(workspace_id, Loading), },
        [call],
      )
  }
}

///|
/// Asks the server for the text of the open document when the Source view
/// shows it, when Structured mode shows it, when one of its threads is on a
/// range, or when the `Scoring` inspector tab is open, and asks for the
/// resource view in Structured mode.
fn Model::ensure_open_document_text(self : Model) -> (Model, Array[Effect]) {
  if self.preview_target() is Some(_) {
    return (self, [])
  }
  guard self.connection is Connected else { return (self, []) }
  guard self.open_id() is Some(project) else { return (self, []) }
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    return (self, [])
  }
  let mut comments = self.comments
  let mut resource_views = self.resource_views
  let mut scorecards = self.scorecards
  let effects : Array[Effect] = []
  let text_needed = self.shows_source() ||
    self.shows_structured() ||
    self.document_threads(key).iter().any(thread => thread.range is Some(_)) ||
    self.inspector_panel_id() == Some(@ui.scoring_panel_id)
  if text_needed && self.document_text_load(key) is None {
    comments = comments.with_text(key, TextLoading)
    effects.push(
      Call(
        ReadDocumentText({
          workspace: { project, workspace: key.workspace, },
          path: key.path,
        }),
      ),
    )
  }
  if self.shows_structured() && self.resource_view_load(key) is None {
    resource_views = resource_views.with_load(key, ViewLoading)
    effects.push(
      Call(
        ReadResourceView({
          workspace: { project, workspace: key.workspace, },
          path: key.path,
        }),
      ),
    )
  }
  let scoring_selected = self.inspector_panel_id() == Some(@ui.scoring_panel_id)
  if scoring_selected && scorecards.doc_load(key) is None {
    scorecards = scorecards.with_doc_load(key, ScorecardLoading)
    effects.push(
      Call(
        ReadScorecard({
          workspace: { project, workspace: key.workspace, },
          target: Document(path=key.path),
        }),
      ),
    )
  }
  match scorecards.viewing_container {
    Some((ck, item_id)) if ck == key => {
      let item_key : ScorecardItemKey = { workspace: key.workspace, item_id, }
      if scorecards.item_load(item_key) is None {
        scorecards = scorecards.with_item_load(item_key, ScorecardLoading)
        effects.push(
          Call(
            ReadScorecard({
              workspace: { project, workspace: key.workspace, },
              target: Item(item_id~),
            }),
          ),
        )
      }
    }
    _ => ()
  }
  if effects.is_empty() {
    (self, [])
  } else {
    ({ ..self, comments, resource_views, scorecards, }, effects)
  }
}

///|
/// Shows the `Comments` panel of the inspector: selects the inspector role in
/// its slot and the panel `comments`, and opens the slot when it is collapsed.
fn Model::reveal_inspector(self : Model) -> (Model, Array[Effect]) {
  let slot = self.panel_docks.inspector
  let next = self
    .with_slot_active_role(slot, InspectorRole)
    .with_inspector_panel_id(@ui.comments_panel_id)
  match slot {
    Inspector if next.companion_panel is CompanionHidden =>
      (
        { ..next, companion_panel: CompanionShown, },
        [StoreCompanionPanel(CompanionShown)],
      )
    Navigation if next.navigation_pane is NavigationHidden =>
      (
        { ..next, navigation_pane: NavigationShown, },
        [StoreNavigationPane(NavigationShown)],
      )
    Secondary if next.secondary_sidebar is SecondaryHidden =>
      (
        { ..next, secondary_sidebar: SecondaryShown, },
        [StoreSecondarySidebar(SecondaryShown)],
      )
    _ => (next, [])
  }
}

///|
/// The workspace of the open project, for a comments command.
fn Model::comments_workspace(self : Model) -> @app.WorkspaceRef? {
  self.active_workspace_ref()
}

///|
/// Starts a comments command that writes, unless one waits for the server.
fn Model::start_comment_write(
  self : Model,
  call : ServerCall,
) -> (Model, Array[Effect]) {
  guard !self.comments.writing && self.connection is Connected else {
    return (self, [])
  }
  (
    { ..self, comments: { ..self.comments, writing: true, error: None, }, },
    [Call(call)],
  )
}

///|
/// The step of a comments action of the person.
fn Model::take_comment_action(
  self : Model,
  action : @ui.CommentAction,
) -> (Model, Array[Effect]) {
  let comments = self.comments
  match action {
    NewCommentTyped(text) =>
      (
        {
          ..self,
          comments: {
            ..comments,
            drafts: comments.drafts.document_typed(text),
          },
        },
        [],
      )
    RangeCommentTyped(text) =>
      (
        {
          ..self,
          comments: { ..comments, drafts: comments.drafts.range_typed(text), },
        },
        [],
      )
    ReplyTyped(thread, text) =>
      ({ ..self, comments: comments.with_reply_draft(thread, text), }, [])
    ComposerCancelled =>
      (
        {
          ..self,
          comments: { ..comments, drafts: comments.drafts.cancelled(), },
        },
        [],
      )
    CardComposerOpened(card) => {
      guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
        return (self, [])
      }
      (
        {
          ..self,
          comments: {
            ..comments,
            drafts: comments.drafts.card_opened(key, card),
          },
        },
        [FocusElementId(@ui.composer_input_id)],
      )
    }
    NewCommentSubmitted => {
      guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
        return (self, [])
      }
      guard self.comments_workspace() is Some(workspace) else {
        return (self, [])
      }
      let text = comments.drafts.document.trim().to_owned()
      guard !text.is_empty() else { return (self, []) }
      let target : @app.CommentTarget = match self.preview_target() {
        Some(page) => Preview(page)
        None => Document(path=key.path)
      }
      self.start_comment_write(
        AddComment(
          { workspace, target, text, },
          NewThreadWrite({
            key,
            target,
            revision: comments.drafts.document_revision,
          }),
        ),
      )
    }
    RangeCommentSubmitted => {
      guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
        return (self, [])
      }
      guard self.comments_workspace() is Some(workspace) else {
        return (self, [])
      }
      guard comments.drafts.range is Some(draft) && draft.key == key else {
        return (self, [])
      }
      let text = draft.text.trim().to_owned()
      guard !text.is_empty() else { return (self, []) }
      let selection : @app.PreviewSelection = {
        start: draft.range.start(),
        end: draft.range.end(),
        exact: draft.exact,
      }
      let target : @app.CommentTarget = match self.preview_target() {
        Some(page) => Preview({ ..page, selection: Some(selection), })
        None =>
          Range(
            path=key.path,
            start=selection.start,
            end=selection.end,
            exact=selection.exact,
          )
      }
      self.start_comment_write(
        AddComment(
          { workspace, target, text, },
          NewThreadWrite({ key, target, revision: draft.revision, }),
        ),
      )
    }
    ReplySubmitted(thread) => {
      guard self.comments_workspace() is Some(workspace) else {
        return (self, [])
      }
      let text = comments.reply_draft(thread).trim().to_owned()
      guard !text.is_empty() else { return (self, []) }
      self.start_comment_write(
        AddComment(
          { workspace, target: Reply(comment=thread), text, },
          ReplyWrite(thread, text),
        ),
      )
    }
    ThreadStateChosen(thread, state) => {
      guard self.comments_workspace() is Some(workspace) else {
        return (self, [])
      }
      self.start_comment_write(SetThreadState({ workspace, thread, state, }))
    }
    ResourceAttached(resource, path) => {
      guard self.comments_workspace() is Some(workspace) else {
        return (self, [])
      }
      self.start_comment_write(AttachResource({ workspace, resource, path, }))
    }
    NotesLogConvertChosen => {
      guard self.comments_workspace() is Some(workspace) else {
        return (self, [])
      }
      self.start_comment_write(ConvertNotesLog(workspace))
    }
    CommentsSurfaceOpened => {
      let (base, effects) = if self.perspective is Review {
        (self, [])
      } else {
        self.do_action(SetPerspective(Review))
      }
      (
        { ..base, review_surface: ReviewComments, sidebar_hover: None, },
        effects,
      )
    }
    QuoteChosen(thread) => {
      if self.review_files.attachment is Some(page) {
        let review_files = if page.mode is Preview {
          self.review_files.toggle_source()
        } else {
          self.review_files
        }
        return (
          {
            ..self,
            review_files,
            comments: { ..comments, focused: Some(thread), },
          },
          [ShowSourceMark(source_view_root_id, thread.to_string())],
        )
      }
      let read_mode : ReadMode = if self.perspective is Review {
        Source
      } else {
        self.read_mode
      }
      let kb_read_mode = if self.perspective is Knowledge {
        KbSource
      } else {
        self.kb_read_mode
      }
      // Source mode does not draw the card composer of another mode (UI-3).
      let base = if read_mode == self.read_mode &&
        kb_read_mode == self.kb_read_mode {
        self
      } else {
        self.with_composer_closed()
      }
      let next = {
        ..base,
        comments: { ..base.comments, focused: Some(thread), },
        read_mode,
        kb_read_mode,
      }
      (next, [ShowSourceMark(source_view_root_id, thread.to_string())])
    }
    SourceSelectionChanged =>
      if self.open_document_text() is Some(_) {
        (self, [ReadSourceSelection(source_view_root_id)])
      } else {
        (self, [])
      }
    RangeCommentStarted(range) => {
      guard self.open_document_text() is Some((key, text)) else {
        return (self, [])
      }
      guard range.length() <= @text.max_exact_code_points else {
        return (
          {
            ..self,
            comments: {
              ..comments,
              error: Some(
                "A comment can be on at most \{@text.max_exact_code_points} characters of text. Select less text.",
              ),
            },
          },
          [],
        )
      }
      let exact = text.slice(range) catch { _ => return (self, []) }
      // The composer opens in the document, and the inspector keeps its tab.
      let next = {
        ..self,
        comments: {
          ..comments,
          drafts: comments.drafts.range_opened(key, range, exact),
          selection: None,
          error: None,
        },
      }
      (next, [FocusElementId(@ui.composer_input_id)])
    }
    SourceMarkChosen(mark) => {
      let thread = @app.CommentId(mark.as_str()) catch {
        _ => return (self, [])
      }
      let next = { ..self, comments: { ..comments, focused: Some(thread), }, }
      let (shown, effects) = next.reveal_inspector()
      let element = @ui.comment_thread_element_id(thread)
      (shown, [..effects, ShowElement(element), FocusElementId(element)])
    }
  }
}

///|
/// The step of a selection that the browser read in the Source view.
fn Model::take_source_selection(
  self : Model,
  points : @ui.SourceSelectionPoints?,
) -> (Model, Array[Effect]) {
  let selection = match (self.open_document_text(), points) {
    (Some((key, text)), Some(points)) =>
      @ui.source_selection_range(text, points).map(range => (key, range))
    _ => None
  }
  if selection == self.comments.selection {
    (self, [])
  } else {
    ({ ..self, comments: { ..self.comments, selection, }, }, [])
  }
}

///|
/// The step of the reply of a comments command that writes.
fn Model::take_comment_written(
  self : Model,
  workspace : @app.WorkspaceId,
  write : CommentWrite,
  reply : @app.WorkspaceComments,
) -> (Model, Array[Effect]) {
  let comments = {
    ..self.comments.with_load(workspace, Ready(reply)),
    writing: false,
    error: None,
  }
  // A draft that the person changed while the server saved it stays.
  let comments = match write {
    NewThreadWrite(sent) =>
      {
        ..comments,
        drafts: comments.drafts.after_written(sent),
        parked: ReadOnlyArray::from_array(
          comments.parked
          .iter()
          .map(pair => (pair.0, pair.1.after_written(sent)))
          .collect(),
        ),
      }
    ReplyWrite(thread, sent) if comments.reply_draft(thread).trim() == sent =>
      comments.with_reply_draft(thread, "")
    ReplyWrite(_) | ThreadStateWrite | AttachWrite | ConvertWrite => comments
  }
  ({ ..self, comments, }, [])
}

///|
/// The step of a refused comments command that writes. The view reads the text
/// of the open document again, because a refusal can come from a change of
/// the file.
fn Model::take_comment_write_failed(
  self : Model,
  write : CommentWrite,
  message : String,
) -> (Model, Array[Effect]) {
  let open = match self.open_comment_document() {
    Some(WorkspaceDocument(key)) => Some(key)
    _ => None
  }
  let text = "The server did not save the change: \{message}"
  let comments = {
    ..self.comments.without_texts((key, _) => Some(key) == open),
    writing: false,
  }
  // The open composer of the sent draft shows the refusal, and keeps its
  // text. Otherwise the `Comments` tab shows it, and no composer changes.
  let comments = match write {
    NewThreadWrite(sent) if comments.drafts.refusal_in_composer(sent, open~) =>
      {
        ..comments,
        drafts: { ..comments.drafts, composer_error: Some(text), },
        error: None,
      }
    _ => { ..comments, error: Some(text), }
  }
  let resource_views = {
    ..self.resource_views.without_loads((key, _) => Some(key) == open),
    retried_key: match self.resource_views.retried_key {
      Some(k) if Some(k) == open => None
      other => other
    },
  }
  let scorecards = self.scorecards.without_doc_loads((key, _) => {
    Some(key) == open
  })
  ({ ..self, comments, resource_views, scorecards, }, [])
}

///|
/// Opens a Knowledge Base document in the Knowledge Base reader from another
/// perspective.
fn Model::open_kb_document_from_elsewhere(
  self : Model,
  doc_id : String,
) -> (Model, Array[Effect]) {
  let (base, effects) = if self.strip is Knowledge &&
    self.perspective is Knowledge {
    (self, [])
  } else {
    self.do_action(SetPerspective(Knowledge))
  }
  let base = { ..base, knowledge_view: KnowledgeBase, kb_surface: KbReader, }
  let (next, more) = step_alone(base, LiveKbDocSelected(doc_id))
  (next, [..effects, ..more])
}

///|
/// What the Source view of the open document can do with the comments.
#derive(Eq, Debug)
pub(all) enum SourceComments {
  /// The view shows the lines that came with the document, with no range
  /// control and no mark: the document is not in the workspace tree, or its
  /// text is not loaded yet.
  LinesOnly
  /// The server refused `read_document_text`. The view shows the lines that
  /// came with the document and says that comments on a range are not available.
  /// The text is the reason of the server.
  RangesUnavailable(String)
  /// The view shows the text of `read_document_text`, with the marks of the
  /// threads and the selection.
  RangesReady(
    @text.DocumentText,
    ReadOnlyArray[@ui.SourceMark],
    @text.TextRange?,
  )
}

///|
pub extend SourceComments with Eq::{equal, not_equal}

///|
pub extend SourceComments with @debug.Debug::{to_repr}

///|
/// What the Source view of the open document can do with the comments.
pub fn Model::source_comments(self : Model) -> SourceComments {
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    return LinesOnly
  }
  match self.document_text_load(key) {
    Some(TextReady(text)) =>
      RangesReady(
        text,
        self.open_document_marks(),
        self.open_document_selection(),
      )
    Some(TextRefused(reason)) => RangesUnavailable(reason)
    Some(TextLoading) | None => LinesOnly
  }
}
