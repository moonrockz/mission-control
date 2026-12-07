// The notes of the documents of a workspace in the state of the view: the
// notes of each workspace, the text of the open document for Source mode, the
// drafts, and the pure transitions of the notes messages.

///|
/// The loading state of the notes of one workspace.
#derive(Eq, Debug)
pub(all) enum NotesLoad {
  Idle
  Loading
  Ready(@app.WorkspaceNotes)
  Failed(String)
}

///|
pub extend NotesLoad with Eq::{equal, not_equal}

///|
pub extend NotesLoad with @debug.Debug::{to_repr}

///|
/// A document of a workspace. `path` is relative to the workspace root, with
/// `/` between its names, as the notes commands take it. The server checks
/// the rules of the path, so the view keeps the text that it got.
#derive(Eq, Debug)
pub(all) struct NoteDocKey {
  workspace : @app.WorkspaceId
  path : String
}

///|
pub extend NoteDocKey with Eq::{equal, not_equal}

///|
pub extend NoteDocKey with @debug.Debug::{to_repr}

///|
/// The loading state of the text of a document from `read_document_text`.
#derive(Eq, Debug)
pub(all) enum DocumentTextLoad {
  TextLoading
  /// The text on which the ranges of the notes count.
  TextReady(@text.DocumentText)
  /// The server refused the command. The text is for people.
  TextRefused(String)
}

///|
pub extend DocumentTextLoad with Eq::{equal, not_equal}

///|
pub extend DocumentTextLoad with @debug.Debug::{to_repr}

///|
/// The document that a reader shows, as the notes see it.
#derive(Eq, Debug)
pub(all) enum OpenNoteDocument {
  /// A document in the workspace tree, which can have notes.
  WorkspaceDocument(NoteDocKey)
  /// A document from a mount outside the workspace tree, which cannot.
  MountedDocument
}

///|
pub extend OpenNoteDocument with Eq::{equal, not_equal}

///|
pub extend OpenNoteDocument with @debug.Debug::{to_repr}

///|
/// A range of the text of a document that waits for a new note.
#derive(Eq, Debug)
pub(all) struct NoteRangeDraft {
  key : NoteDocKey
  range : @text.TextRange
  /// The text of the range when the person selected it. `add_note` sends it
  /// as the check of the range.
  exact : String
}

///|
pub extend NoteRangeDraft with Eq::{equal, not_equal}

///|
pub extend NoteRangeDraft with @debug.Debug::{to_repr}

///|
/// What a notes command that writes did, so that its reply clears the right
/// draft. A write of a note has the text that it sent: the person can type
/// while the server saves, and the reply clears only a draft that is still
/// that text.
#derive(Eq, Debug)
pub(all) enum NoteWrite {
  /// `add_note` with a `Document` or `Range` target, and the text it sent.
  NewThreadWrite(String)
  /// `add_note` with a `Reply` target, and the text it sent.
  ReplyWrite(@app.NoteId, String)
  /// `set_thread_state`.
  ThreadStateWrite
  /// `attach_resource`.
  AttachWrite
}

///|
pub extend NoteWrite with Eq::{equal, not_equal}

///|
pub extend NoteWrite with @debug.Debug::{to_repr}

///|
/// Gives the kind of write of an `add_note` request.
pub fn NoteWrite::of_add_note(request : @app.AddNote) -> NoteWrite {
  match request.target {
    Reply(note~) => ReplyWrite(note, request.text)
    Document(..) | Range(..) => NewThreadWrite(request.text)
  }
}

///|
/// The state of the notes in the view.
#derive(Eq, Debug)
pub struct NotesState {
  /// The notes of each workspace.
  loads : ReadOnlyArray[(@app.WorkspaceId, NotesLoad)]
  /// The text of each document that the view read for Source mode.
  texts : ReadOnlyArray[(NoteDocKey, DocumentTextLoad)]
  /// The text of the new note of the open document.
  draft : String
  /// The range that waits for the new note, if any.
  draft_range : NoteRangeDraft?
  /// The selection in the Source view, as a range of the text.
  selection : (NoteDocKey, @text.TextRange)?
  /// The text of the reply of each thread that has one.
  reply_drafts : ReadOnlyArray[(@app.NoteId, String)]
  /// The thread that the person came to from its mark or its quote.
  focused : @app.NoteId?
  /// A notes command that writes waits for the server.
  writing : Bool
  /// The failure of the last command that writes, as text for people.
  error : String?
}

///|
pub extend NotesState with Eq::{equal, not_equal}

///|
pub extend NotesState with @debug.Debug::{to_repr}

///|
/// The state before the first load.
pub fn NotesState::initial() -> NotesState {
  {
    loads: [],
    texts: [],
    draft: "",
    draft_range: None,
    selection: None,
    reply_drafts: [],
    focused: None,
    writing: false,
    error: None,
  }
}

///|
/// The text of the reply to `thread`, or the empty text.
pub fn NotesState::reply_draft(
  self : NotesState,
  thread : @app.NoteId,
) -> String {
  match self.reply_drafts.iter().find_first(pair => pair.0 == thread) {
    Some((_, text)) => text
    None => ""
  }
}

///|
fn NotesState::with_reply_draft(
  self : NotesState,
  thread : @app.NoteId,
  text : String,
) -> NotesState {
  let next : Array[(@app.NoteId, String)] = self.reply_drafts
    .iter()
    .filter(pair => pair.0 != thread)
    .collect()
  if !text.is_empty() {
    next.push((thread, text))
  }
  { ..self, reply_drafts: ReadOnlyArray::from_array(next), }
}

///|
fn NotesState::with_load(
  self : NotesState,
  id : @app.WorkspaceId,
  load : NotesLoad,
) -> NotesState {
  let next : Array[(@app.WorkspaceId, NotesLoad)] = self.loads
    .iter()
    .filter(pair => pair.0 != id)
    .collect()
  next.push((id, load))
  { ..self, loads: ReadOnlyArray::from_array(next), }
}

///|
fn NotesState::with_text(
  self : NotesState,
  key : NoteDocKey,
  load : DocumentTextLoad,
) -> NotesState {
  let next : Array[(NoteDocKey, DocumentTextLoad)] = self.texts
    .iter()
    .filter(pair => pair.0 != key)
    .collect()
  next.push((key, load))
  { ..self, texts: ReadOnlyArray::from_array(next), }
}

///|
/// Drops the texts that `drop` selects, so that the view reads them again.
fn NotesState::without_texts(
  self : NotesState,
  drop : (NoteDocKey, DocumentTextLoad) -> Bool,
) -> NotesState {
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
fn NotesState::clear_in_flight(self : NotesState) -> NotesState {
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
/// The id of the mark of the range that waits for a new note.
let draft_range_mark_id : String = "mc-note-draft-range"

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
  thread : @app.WireNoteThread,
) -> @ui.ThreadPlace {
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
) -> OpenNoteDocument? {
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
/// selected change, or a main specification.
pub fn Model::open_review_document(
  self : Model,
  intent : @app.WorkspaceIntent,
) -> @app.WirePacketDocument? {
  let docs = match self.selected_live_intent_item(intent) {
    Some(item) if !self.resolves_main_specs_review(intent) =>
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
/// The document that the reader of the active perspective shows, as the notes
/// see it, or `None` when no live reader shows a document.
pub fn Model::open_note_document(self : Model) -> OpenNoteDocument? {
  guard self.active_workspace_value() is Some(ws) else { return None }
  match self.perspective {
    Review => {
      guard self.review_surface is ReviewReader else { return None }
      guard self.intent_load(ws.id) is Ready(intent) else { return None }
      self
      .open_review_document(intent)
      .map(doc => WorkspaceDocument({ workspace: ws.id, path: doc.path, }))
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
    Review => self.read_mode is Source
    Knowledge => self.kb_read_mode is KbSource
    Plan | Build => false
  }
}

///|
/// The loading state of the notes of one workspace.
pub fn Model::notes_load(self : Model, id : @app.WorkspaceId) -> NotesLoad {
  match self.notes.loads.iter().find_first(pair => pair.0 == id) {
    Some((_, load)) => load
    None => Idle
  }
}

///|
/// The loading state of the notes of the active workspace.
pub fn Model::active_notes_load(self : Model) -> NotesLoad {
  match self.active_workspace_value() {
    Some(ws) => self.notes_load(ws.id)
    None => Idle
  }
}

///|
/// The loading state of the text of a document, or `None` before a load.
pub fn Model::document_text_load(
  self : Model,
  key : NoteDocKey,
) -> DocumentTextLoad? {
  self.notes.texts.iter().find_first(pair => pair.0 == key).map(pair => pair.1)
}

///|
/// The text of the open document when it is loaded.
pub fn Model::open_document_text(
  self : Model,
) -> (NoteDocKey, @text.DocumentText)? {
  guard self.open_note_document() is Some(WorkspaceDocument(key)) else {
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
  key : NoteDocKey,
) -> ReadOnlyArray[@app.WireNoteThread] {
  match self.notes_load(key.workspace) {
    Ready(notes) =>
      match notes.documents.iter().find_first(d => d.path == key.path) {
        Some(doc) => doc.threads
        None => []
      }
    Idle | Loading | Failed(_) => []
  }
}

///|
/// The `Notes` section of the open document, or `None` when no reader shows a
/// document.
pub fn Model::notes_section(self : Model) -> @ui.NotesSection? {
  guard self.open_note_document() is Some(open) else { return None }
  match open {
    MountedDocument => Some(NotesUnavailable)
    WorkspaceDocument(key) =>
      match self.notes_load(key.workspace) {
        Idle | Loading => Some(NotesLoading)
        Failed(message) => Some(NotesFailed(message))
        Ready(notes) => {
          let text = match self.document_text_load(key) {
            Some(TextReady(text)) => Some(text)
            _ => None
          }
          let threads = self
            .document_threads(key)
            .iter()
            .map(thread => @ui.NoteThreadView::{
              thread,
              place: thread_place(text, thread),
              reply_draft: self.notes.reply_draft(thread.id()),
              focused: self.notes.focused == Some(thread.id()),
            })
            .to_array()
          let detached = notes.detached
            .iter()
            .map(resource => @ui.DetachedChoice::{
              resource: resource.resource,
              last_path: resource.last_path,
              thread_count: resource.threads.length(),
            })
            .to_array()
          let range_quote = match self.notes.draft_range {
            Some(draft) if draft.key == key => Some(draft.exact)
            _ => None
          }
          Some(
            NotesReady({
              path: key.path,
              threads: ReadOnlyArray::from_array(threads),
              draft: self.notes.draft,
              range_quote,
              workspace_threads: notes.threads().length(),
              detached: ReadOnlyArray::from_array(detached),
              problems: notes.problems,
              error: self.notes.error,
              writing: self.notes.writing,
            }),
          )
        }
      }
  }
}

///|
/// The marks of the Source view of the open document: one for each thread
/// whose quote `anchor` finds in the text, and one for the range that waits
/// for a new note.
pub fn Model::open_document_marks(
  self : Model,
) -> ReadOnlyArray[@ui.SourceMark] {
  guard self.open_document_text() is Some((key, text)) else { return [] }
  let marks : Array[@ui.SourceMark] = []
  for thread in self.document_threads(key) {
    if thread_place(Some(text), thread) is OnRange(range) {
      marks.push(
        @ui.SourceMark(
          id=@ui.SourceMarkId(thread.id().to_string()),
          range~,
          selected=self.notes.focused == Some(thread.id()),
        ),
      )
    }
  }
  if self.notes.draft_range is Some(draft) && draft.key == key {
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
/// The selection of the Source view of the open document, as a range of its
/// text.
pub fn Model::open_document_selection(self : Model) -> @text.TextRange? {
  match (self.open_note_document(), self.notes.selection) {
    (Some(WorkspaceDocument(key)), Some((at, range))) if at == key =>
      Some(range)
    _ => None
  }
}

///|
/// Where a document of the `Notes` surface opens, when the state of the view
/// has it as a document that a perspective opens.
#derive(Eq, Debug)
pub(all) enum NoteDocumentLink {
  /// A document of an active change: the change and the document index.
  ReviewChangeDocument(String, Int32)
  /// A main specification: its index.
  ReviewSpecification(Int32)
  /// A Knowledge Base document: its id.
  KnowledgeDocument(String)
}

///|
pub extend NoteDocumentLink with Eq::{equal, not_equal}

///|
pub extend NoteDocumentLink with @debug.Debug::{to_repr}

///|
/// Where the document at `path` of the active workspace opens. It uses only
/// the documents that the view already loaded, and starts no load. Review
/// wins over the Knowledge Base reader.
pub fn Model::note_document_link(
  self : Model,
  path : String,
) -> NoteDocumentLink? {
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
/// Asks the server for the notes of a workspace.
fn Model::ensure_notes(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let call : Effect = Call(
    ReadWorkspaceNotes({ project: project_id, workspace: workspace_id, }),
  )
  match self.notes_load(workspace_id) {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ =>
      ({ ..self, notes: self.notes.with_load(workspace_id, Loading), }, [call])
  }
}

///|
/// Asks the server for the text of the open document when the Source view
/// shows it or when one of its threads is on a range, and the view has no
/// text for it.
fn Model::ensure_open_document_text(self : Model) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { return (self, []) }
  guard self.open_id() is Some(project) else { return (self, []) }
  guard self.open_note_document() is Some(WorkspaceDocument(key)) else {
    return (self, [])
  }
  guard self.document_text_load(key) is None else { return (self, []) }
  let needed = self.shows_source() ||
    self.document_threads(key).iter().any(thread => thread.range is Some(_))
  guard needed else { return (self, []) }
  (
    { ..self, notes: self.notes.with_text(key, TextLoading), },
    [
      Call(
        ReadDocumentText({
          workspace: { project, workspace: key.workspace, },
          path: key.path,
        }),
      ),
    ],
  )
}

///|
/// Shows the inspector panel, which has the `Notes` section.
fn Model::reveal_inspector(self : Model) -> (Model, Array[Effect]) {
  let slot = self.panel_docks.inspector
  let next = self.with_slot_active_role(slot, InspectorRole)
  match slot {
    Inspector if next.companion_panel is CompanionHidden =>
      (
        { ..next, companion_panel: CompanionShown, },
        [StoreCompanionPanel(CompanionShown)],
      )
    _ => (next, [])
  }
}

///|
/// The workspace of the open project, for a notes command.
fn Model::notes_workspace(self : Model) -> @app.WorkspaceRef? {
  self.active_workspace_ref()
}

///|
/// Starts a notes command that writes, unless one waits for the server.
fn Model::start_note_write(
  self : Model,
  call : ServerCall,
) -> (Model, Array[Effect]) {
  guard !self.notes.writing && self.connection is Connected else {
    return (self, [])
  }
  (
    { ..self, notes: { ..self.notes, writing: true, error: None, }, },
    [Call(call)],
  )
}

///|
/// The step of a notes action of the person.
fn Model::take_note_action(
  self : Model,
  action : @ui.NoteAction,
) -> (Model, Array[Effect]) {
  let notes = self.notes
  match action {
    NewNoteTyped(draft) => ({ ..self, notes: { ..notes, draft, }, }, [])
    ReplyTyped(thread, text) =>
      ({ ..self, notes: notes.with_reply_draft(thread, text), }, [])
    RangeNoteCleared =>
      ({ ..self, notes: { ..notes, draft_range: None, }, }, [])
    NewNoteSubmitted => {
      guard self.open_note_document() is Some(WorkspaceDocument(key)) else {
        return (self, [])
      }
      guard self.notes_workspace() is Some(workspace) else { return (self, []) }
      let text = notes.draft.trim().to_owned()
      guard !text.is_empty() else { return (self, []) }
      let target : @app.NoteTarget = match notes.draft_range {
        Some(draft) if draft.key == key =>
          Range(
            path=key.path,
            start=draft.range.start(),
            end=draft.range.end(),
            exact=draft.exact,
          )
        _ => Document(path=key.path)
      }
      self.start_note_write(AddNote({ workspace, target, text, }))
    }
    ReplySubmitted(thread) => {
      guard self.notes_workspace() is Some(workspace) else { return (self, []) }
      let text = notes.reply_draft(thread).trim().to_owned()
      guard !text.is_empty() else { return (self, []) }
      self.start_note_write(
        AddNote({ workspace, target: Reply(note=thread), text, }),
      )
    }
    ThreadStateChosen(thread, state) => {
      guard self.notes_workspace() is Some(workspace) else { return (self, []) }
      self.start_note_write(SetThreadState({ workspace, thread, state, }))
    }
    ResourceAttached(resource, path) => {
      guard self.notes_workspace() is Some(workspace) else { return (self, []) }
      self.start_note_write(AttachResource({ workspace, resource, path, }))
    }
    NotesSurfaceOpened => {
      let (base, effects) = if self.perspective is Review {
        (self, [])
      } else {
        self.do_action(SetPerspective(Review))
      }
      ({ ..base, review_surface: ReviewNotes, sidebar_hover: None, }, effects)
    }
    QuoteChosen(thread) => {
      let next = {
        ..self,
        notes: { ..notes, focused: Some(thread), },
        read_mode: if self.perspective is Review {
          Source
        } else {
          self.read_mode
        },
        kb_read_mode: if self.perspective is Knowledge {
          KbSource
        } else {
          self.kb_read_mode
        },
      }
      (next, [ShowSourceMark(source_view_root_id, thread.to_string())])
    }
    SourceSelectionChanged =>
      if self.open_document_text() is Some(_) {
        (self, [ReadSourceSelection(source_view_root_id)])
      } else {
        (self, [])
      }
    RangeNoteStarted(range) => {
      guard self.open_document_text() is Some((key, text)) else {
        return (self, [])
      }
      guard range.length() <= @text.max_exact_code_points else {
        return (
          {
            ..self,
            notes: {
              ..notes,
              error: Some(
                "A note can be on at most \{@text.max_exact_code_points} characters of text. Select less text.",
              ),
            },
          },
          [],
        )
      }
      let exact = text.slice(range) catch { _ => return (self, []) }
      let next = {
        ..self,
        notes: {
          ..notes,
          draft_range: Some({ key, range, exact, }),
          selection: None,
          error: None,
        },
      }
      let (shown, effects) = next.reveal_inspector()
      (shown, [..effects, FocusElementId(@ui.note_draft_id)])
    }
    SourceMarkChosen(mark) => {
      let thread = @app.NoteId(mark.as_str()) catch { _ => return (self, []) }
      let next = { ..self, notes: { ..notes, focused: Some(thread), }, }
      let (shown, effects) = next.reveal_inspector()
      let element = @ui.note_thread_element_id(thread)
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
  if selection == self.notes.selection {
    (self, [])
  } else {
    ({ ..self, notes: { ..self.notes, selection, }, }, [])
  }
}

///|
/// The step of the reply of a notes command that writes.
fn Model::take_note_written(
  self : Model,
  workspace : @app.WorkspaceId,
  write : NoteWrite,
  reply : @app.WorkspaceNotes,
) -> (Model, Array[Effect]) {
  let notes = {
    ..self.notes.with_load(workspace, Ready(reply)),
    writing: false,
    error: None,
  }
  // The request sent the trimmed draft. A draft that the person changed while
  // the server saved it stays.
  let notes = match write {
    NewThreadWrite(sent) if notes.draft.trim() == sent =>
      { ..notes, draft: "", draft_range: None, selection: None, }
    ReplyWrite(thread, sent) if notes.reply_draft(thread).trim() == sent =>
      notes.with_reply_draft(thread, "")
    NewThreadWrite(_) | ReplyWrite(_) | ThreadStateWrite | AttachWrite => notes
  }
  ({ ..self, notes, }, [])
}

///|
/// The step of a refused notes command that writes. The view reads the text
/// of the open document again, because a refusal can come from a change of
/// the file.
fn Model::take_note_write_failed(
  self : Model,
  message : String,
) -> (Model, Array[Effect]) {
  let open = match self.open_note_document() {
    Some(WorkspaceDocument(key)) => Some(key)
    _ => None
  }
  let notes = {
    ..self.notes.without_texts((key, _) => Some(key) == open),
    writing: false,
    error: Some("The server did not save the change: \{message}"),
  }
  ({ ..self, notes, }, [])
}

///|
/// Opens a Knowledge Base document in the Knowledge Base reader from another
/// perspective.
fn Model::open_kb_document_from_elsewhere(
  self : Model,
  doc_id : String,
) -> (Model, Array[Effect]) {
  let (base, effects) = if self.perspective is Knowledge {
    (self, [])
  } else {
    self.do_action(SetPerspective(Knowledge))
  }
  let base = { ..base, knowledge_view: KnowledgeBase, kb_surface: KbReader, }
  let (next, more) = step_alone(base, LiveKbDocSelected(doc_id))
  (next, [..effects, ..more])
}

///|
/// What the Source view of the open document can do with the notes.
#derive(Eq, Debug)
pub(all) enum SourceNotes {
  /// The view shows the lines that came with the document, with no range
  /// control and no mark: the document is not in the workspace tree, or its
  /// text is not loaded yet.
  LinesOnly
  /// The server refused `read_document_text`. The view shows the lines that
  /// came with the document and says that notes on a range are not available.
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
pub extend SourceNotes with Eq::{equal, not_equal}

///|
pub extend SourceNotes with @debug.Debug::{to_repr}

///|
/// What the Source view of the open document can do with the notes.
pub fn Model::source_notes(self : Model) -> SourceNotes {
  guard self.open_note_document() is Some(WorkspaceDocument(key)) else {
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
