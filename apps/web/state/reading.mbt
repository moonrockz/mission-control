// Pure reading-time preferences and section-aware voice narration state machine.

///|
/// Target entry point for starting browser voice narration.
#derive(Eq, Debug)
pub(all) enum NarrationStartTarget {
  /// Document-level Listen control: starts at the first speakable chunk.
  FromDocument
  /// First chunk of the visible passage in Reading.
  FromPassage(@ui.ChunkIndex)
  /// Section-level Read control: starts only if the section has speakable chunks.
  FromSection(@ui.SectionIndex)
  /// Settings -> Reading & Narration Test Voice preview.
  VoicePreview
}

///|
pub extend NarrationStartTarget with Eq::{equal, not_equal}

///|
pub extend NarrationStartTarget with @debug.Debug::{to_repr}

///|
/// Surface owning an active narration session.
#derive(Eq, Debug)
pub enum NarrationOwner {
  /// Playback started from a Review or Knowledge Base document reader.
  DocumentReader
  /// Playback started from Settings -> Reading & Narration Test Voice.
  SettingsPreview
}

///|
pub extend NarrationOwner with Eq::{equal, not_equal}

///|
pub extend NarrationOwner with @debug.Debug::{to_repr}

///|
/// Active playback phase of browser voice narration.
/// Constructors are private so callers outside `@state` cannot fabricate
/// out-of-range session IDs or chunk indices.
#derive(Eq, Debug)
pub enum NarrationPlayback {
  /// No narration is active.
  Stopped
  /// Actively speaking `script.chunk(chunk_index.as_int())`.
  Speaking(
    session_id~ : @ui.SpeechSessionId,
    script~ : @ui.SpeechScript,
    chunk_index~ : @ui.ChunkIndex,
    owner~ : NarrationOwner,
  )
  /// Paused at `script.chunk(chunk_index.as_int())`.
  Paused(
    session_id~ : @ui.SpeechSessionId,
    script~ : @ui.SpeechScript,
    chunk_index~ : @ui.ChunkIndex,
    owner~ : NarrationOwner,
  )
}

///|
pub extend NarrationPlayback with Eq::{equal, not_equal}

///|
pub extend NarrationPlayback with @debug.Debug::{to_repr}

///|
/// Returns `true` when narration is stopped.
pub fn NarrationPlayback::is_stopped(self : NarrationPlayback) -> Bool {
  self is Stopped
}

///|
/// Returns `true` when narration is actively speaking.
pub fn NarrationPlayback::is_speaking(self : NarrationPlayback) -> Bool {
  self is Speaking(..)
}

///|
/// Returns `true` when narration is paused.
pub fn NarrationPlayback::is_paused(self : NarrationPlayback) -> Bool {
  self is Paused(..)
}

///|
/// Returns the active session id when speaking or paused, or `None` when stopped.
pub fn NarrationPlayback::session_id(
  self : NarrationPlayback,
) -> @ui.SpeechSessionId? {
  match self {
    Speaking(session_id~, ..) | Paused(session_id~, ..) => Some(session_id)
    Stopped => None
  }
}

///|
/// Returns the active chunk index when speaking or paused, or `None` when stopped.
pub fn NarrationPlayback::chunk_index(
  self : NarrationPlayback,
) -> @ui.ChunkIndex? {
  match self {
    Speaking(chunk_index~, ..) | Paused(chunk_index~, ..) => Some(chunk_index)
    Stopped => None
  }
}

///|
/// Returns the active script when speaking or paused, or `None` when stopped.
pub fn NarrationPlayback::script(self : NarrationPlayback) -> @ui.SpeechScript? {
  match self {
    Speaking(script~, ..) | Paused(script~, ..) => Some(script)
    Stopped => None
  }
}

///|
/// Returns the playback owner when active, or `None` when stopped.
pub fn NarrationPlayback::owner(self : NarrationPlayback) -> NarrationOwner? {
  match self {
    Speaking(owner~, ..) | Paused(owner~, ..) => Some(owner)
    Stopped => None
  }
}

///|
/// Immutable narration runtime state stored inside `Model`.
#derive(Eq, Debug)
pub struct NarrationState {
  /// Monotonic session counter used to ignore stale `onend`/`onerror` callbacks.
  next_session : @ui.SpeechSessionId
  /// Last reported browser speech synthesis availability and voice list.
  availability : @ui.SpeechAvailability
  /// Current playback state.
  playback : NarrationPlayback
  /// Non-fatal user-facing failure from the last speech synthesis error, if any.
  last_error : @ui.SpeechFailure?
}

///|
pub extend NarrationState with Eq::{equal, not_equal}

///|
pub extend NarrationState with @debug.Debug::{to_repr}

///|
/// Initial idle narration state before browser capability checks finish.
pub fn NarrationState::initial() -> NarrationState {
  {
    next_session: @ui.SpeechSessionId::initial(),
    availability: Unknown,
    playback: Stopped,
    last_error: None,
  }
}

///|
/// Returns `true` when narration is currently speaking or paused.
pub fn NarrationState::is_active(self : NarrationState) -> Bool {
  !(self.playback is Stopped)
}

///|
/// Returns the list of curated browser voices (empty when unknown or unavailable).
pub fn NarrationState::voices(
  self : NarrationState,
) -> ReadOnlyArray[@ui.SpeechVoiceInfo] {
  match self.availability {
    Available(voices) => voices
    Unknown | Unavailable(_) => []
  }
}

///|
/// Returns `true` when speech synthesis is available or has not failed its check.
pub fn NarrationState::can_speak(self : NarrationState) -> Bool {
  !(self.availability is Unavailable(_))
}

///|
/// Computes the 1-based position and total count of speakable sections for
/// `section_index` within `script`.
fn section_progress(
  script : @ui.SpeechScript,
  section_index : @ui.SectionIndex,
) -> (Int32, Int32) {
  let mut pos = 1
  let mut total = 0
  for sec in script.sections() {
    if sec.chunk_count() > 0 {
      total = total + 1
      if sec.index() == section_index {
        pos = total
      }
    }
  }
  if total == 0 {
    (1, 1)
  } else {
    (pos, total)
  }
}

///|
/// Returns the UI view status for a specific document key (`doc_key`).
pub fn Model::narration_view_status(
  self : Model,
  doc_key : @ui.DocumentKey,
) -> @ui.NarrationViewStatus {
  match self.narration.playback {
    Stopped => Idle
    Speaking(script~, chunk_index~, ..) =>
      if script.doc_key() == doc_key {
        match script.chunk(chunk_index.as_int()) {
          Some(chunk) => {
            let (section_pos, section_total) = section_progress(
              script,
              chunk.section_index(),
            )
            Speaking(
              section_index=chunk.section_index(),
              section_title=chunk.section_title(),
              section_pos~,
              section_total~,
            )
          }
          None => Idle
        }
      } else {
        Idle
      }
    Paused(script~, chunk_index~, ..) =>
      if script.doc_key() == doc_key {
        match script.chunk(chunk_index.as_int()) {
          Some(chunk) => {
            let (section_pos, section_total) = section_progress(
              script,
              chunk.section_index(),
            )
            Paused(
              section_index=chunk.section_index(),
              section_title=chunk.section_title(),
              section_pos~,
              section_total~,
            )
          }
          None => Idle
        }
      } else {
        Idle
      }
  }
}

///|
/// Returns the active section index when narration is active on `doc_key`, or
/// `None` otherwise.
pub fn Model::active_narration_section(
  self : Model,
  doc_key : @ui.DocumentKey,
) -> @ui.SectionIndex? {
  match self.narration_view_status(doc_key) {
    Speaking(section_index~, ..) | Paused(section_index~, ..) =>
      Some(section_index)
    Idle => None
  }
}

///|
/// Returns the surface-appropriate focus recovery effect when active playback
/// stops and unmounts its controls (`SettingsTestVoiceButton` while Settings is
/// open so focus never targets the inert workspace, `ReaderListenButton`
/// otherwise).
fn Model::narration_stop_keep_focus(self : Model) -> Effect {
  match self.settings {
    Open(_) => KeepFocusOn(SettingsTestVoiceButton)
    Closed => KeepFocusOn(ReaderListenButton)
  }
}

///|
/// Stops active narration and advances the session id so late browser callbacks
/// do not affect new playback.
fn Model::stop_narration(
  self : Model,
  clear_error~ : Bool = true,
) -> (Model, Array[Effect]) {
  let was_active = self.narration.is_active()
  let next_narration : NarrationState = {
    ..self.narration,
    next_session: self.narration.next_session.next(),
    playback: Stopped,
    last_error: if clear_error {
      None
    } else {
      self.narration.last_error
    },
  }
  let effects : Array[Effect] = if was_active { [StopSpeech] } else { [] }
  ({ ..self, narration: next_narration, }, effects)
}

///|
/// Starts speaking `script` from `chunk_index` on a new session id.
fn Model::speak_chunk_at(
  self : Model,
  script : @ui.SpeechScript,
  chunk_index : @ui.ChunkIndex,
  owner~ : NarrationOwner,
  scroll~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.voice_narration.is_enabled() else {
    return self.stop_narration(clear_error=true)
  }
  if self.narration.availability is Unavailable(failure) {
    return (
      {
        ..self,
        narration: {
          ..self.narration,
          next_session: self.narration.next_session.next(),
          playback: Stopped,
          last_error: Some(failure),
        },
      },
      [StopSpeech],
    )
  }
  guard script.chunk(chunk_index.as_int()) is Some(chunk) else {
    return self.stop_narration(clear_error=true)
  }
  let session_id = self.narration.next_session
  let next_narration : NarrationState = {
    ..self.narration,
    next_session: session_id.next(),
    playback: Speaking(session_id~, script~, chunk_index~, owner~),
    last_error: None,
  }
  let effects : Array[Effect] = [
    SpeakChunk(
      session_id~,
      chunk_index~,
      chunk~,
      rate=self.speech_rate,
      voice=self.voice_choice,
    ),
  ]
  if scroll && owner is DocumentReader {
    effects.push(ScrollToSpeechSection(chunk.section_index()))
  }
  ({ ..self, narration: next_narration, }, effects)
}

///|
/// Handles speech availability results from `apps/web/browser`, curating the
/// voice catalog in pure MoonBit.
fn Model::apply_speech_availability(
  self : Model,
  availability : @ui.SpeechAvailability,
) -> (Model, Array[Effect]) {
  match availability {
    Available(raw_voices) => {
      let curated = @ui.curate_speech_voices(
        raw_voices,
        browser_lang=self.browser_lang,
        saved=self.voice_choice,
      )
      (
        {
          ..self,
          narration: { ..self.narration, availability: Available(curated), },
        },
        [],
      )
    }
    Unavailable(failure) if self.narration.is_active() =>
      (
        {
          ..self,
          narration: {
            next_session: self.narration.next_session.next(),
            availability,
            playback: Stopped,
            last_error: Some(failure),
          },
        },
        [StopSpeech, self.narration_stop_keep_focus()],
      )
    Unknown | Unavailable(_) =>
      ({ ..self, narration: { ..self.narration, availability, }, }, [])
  }
}

///|
/// Starts narrating `script` according to `target`.
fn Model::start_narration(
  self : Model,
  script : @ui.SpeechScript,
  target : NarrationStartTarget,
) -> (Model, Array[Effect]) {
  guard self.voice_narration.is_enabled() else { return (self, []) }
  if self.narration.availability is Unavailable(failure) {
    return (
      { ..self, narration: { ..self.narration, last_error: Some(failure), }, },
      [],
    )
  }
  guard !script.is_empty() else { return (self, []) }
  match target {
    FromPassage(index) =>
      self.speak_chunk_at(script, index, owner=DocumentReader, scroll=true)
    FromDocument =>
      self.speak_chunk_at(
        script,
        @ui.ChunkIndex::zero(),
        owner=DocumentReader,
        scroll=true,
      )
    VoicePreview =>
      self.speak_chunk_at(
        script,
        @ui.ChunkIndex::zero(),
        owner=SettingsPreview,
        scroll=false,
      )
    FromSection(sec) =>
      match script.first_chunk_of_section(sec) {
        Some(raw_idx) =>
          match @ui.ChunkIndex::of_int(raw_idx) {
            Some(chunk_index) =>
              self.speak_chunk_at(
                script,
                chunk_index,
                owner=DocumentReader,
                scroll=true,
              )
            None => (self, [])
          }
        None => (self, [])
      }
  }
}

///|
/// Advances to the next chunk when the active utterance finishes.
fn Model::advance_narration_chunk(
  self : Model,
  session_id : @ui.SpeechSessionId,
  chunk_index : @ui.ChunkIndex,
) -> (Model, Array[Effect]) {
  match self.narration.playback {
    Speaking(session_id=cur_sid, script~, chunk_index=cur_idx, owner~) if cur_sid ==
      session_id &&
      cur_idx == chunk_index =>
      match cur_idx.next() {
        Some(next_idx) =>
          match script.chunk(next_idx.as_int()) {
            Some(next_chunk) => {
              let prev_sec = script
                .chunk(cur_idx.as_int())
                .map(c => c.section_index())
              let section_changed = prev_sec != Some(next_chunk.section_index())
              let next_narration : NarrationState = {
                ..self.narration,
                playback: Speaking(
                  session_id=cur_sid,
                  script~,
                  chunk_index=next_idx,
                  owner~,
                ),
              }
              let effects : Array[Effect] = [
                SpeakChunk(
                  session_id=cur_sid,
                  chunk_index=next_idx,
                  chunk=next_chunk,
                  rate=self.speech_rate,
                  voice=self.voice_choice,
                ),
              ]
              if section_changed && owner is DocumentReader {
                effects.push(ScrollToSpeechSection(next_chunk.section_index()))
              }
              ({ ..self, narration: next_narration, }, effects)
            }
            None =>
              (
                {
                  ..self,
                  narration: {
                    ..self.narration,
                    next_session: self.narration.next_session.next(),
                    playback: Stopped,
                  },
                },
                [self.narration_stop_keep_focus()],
              )
          }
        None =>
          (
            {
              ..self,
              narration: {
                ..self.narration,
                next_session: self.narration.next_session.next(),
                playback: Stopped,
              },
            },
            [self.narration_stop_keep_focus()],
          )
      }
    _ => (self, [])
  }
}

///|
/// Records a non-fatal speech error for the active session and chunk, stopping
/// cleanly while ignoring stale callbacks from earlier sessions or chunks.
fn Model::fail_narration(
  self : Model,
  session_id : @ui.SpeechSessionId,
  chunk_index : @ui.ChunkIndex,
  failure : @ui.SpeechFailure,
) -> (Model, Array[Effect]) {
  match self.narration.playback {
    Speaking(session_id=cur_sid, chunk_index=cur_idx, ..)
    | Paused(session_id=cur_sid, chunk_index=cur_idx, ..) if cur_sid ==
      session_id &&
      cur_idx == chunk_index =>
      (
        {
          ..self,
          narration: {
            ..self.narration,
            next_session: self.narration.next_session.next(),
            playback: Stopped,
            last_error: Some(failure),
          },
        },
        [StopSpeech, self.narration_stop_keep_focus()],
      )
    _ => (self, [])
  }
}

///|
/// Pauses active narration by stopping the current utterance while keeping the
/// current chunk index for reliable cross-browser resume.
fn Model::pause_narration(self : Model) -> (Model, Array[Effect]) {
  match self.narration.playback {
    Speaking(script~, chunk_index~, owner~, ..) => {
      let sid = self.narration.next_session
      (
        {
          ..self,
          narration: {
            ..self.narration,
            next_session: sid.next(),
            playback: Paused(session_id=sid, script~, chunk_index~, owner~),
          },
        },
        [StopSpeech],
      )
    }
    _ => (self, [])
  }
}

///|
/// Resumes paused narration from the retained chunk index.
fn Model::resume_narration(self : Model) -> (Model, Array[Effect]) {
  match self.narration.playback {
    Paused(script~, chunk_index~, owner~, ..) =>
      self.speak_chunk_at(script, chunk_index, owner~, scroll=false)
    _ => (self, [])
  }
}

///|
/// Moves narration backward (`Previous`) or forward (`Next`) by one speakable
/// section.
fn Model::step_narration_section(
  self : Model,
  direction : @ui.SectionStep,
) -> (Model, Array[Effect]) {
  let (is_paused, script, chunk_index, owner) = match self.narration.playback {
    Speaking(script~, chunk_index~, owner~, ..) =>
      (false, script, chunk_index, owner)
    Paused(script~, chunk_index~, owner~, ..) =>
      (true, script, chunk_index, owner)
    Stopped => return (self, [])
  }
  let speakable : Array[@ui.SpeechSection] = []
  for sec in script.sections() {
    if sec.chunk_count() > 0 {
      speakable.push(sec)
    }
  }
  guard !speakable.is_empty() else { return (self, []) }
  let cur_sec_idx = script
    .chunk(chunk_index.as_int())
    .map(c => c.section_index())
    .unwrap_or(speakable[0].index())
  let mut pos = 0
  for i = 0; i < speakable.length(); i = i + 1 {
    if speakable[i].index() == cur_sec_idx {
      pos = i
      break
    }
  }
  let target_pos = match direction {
    Previous => if pos > 0 { pos - 1 } else { 0 }
    Next =>
      if pos + 1 < speakable.length() {
        pos + 1
      } else {
        speakable.length() - 1
      }
  }
  let target = speakable[target_pos]
  guard @ui.ChunkIndex::of_int(target.first_chunk()) is Some(target_chunk) &&
    script.chunk(target_chunk.as_int()) is Some(_) else {
    return (self, [])
  }
  if is_paused {
    let sid = self.narration.next_session
    let scroll_fx : Array[Effect] = if owner is DocumentReader {
      [ScrollToSpeechSection(target.index())]
    } else {
      []
    }
    (
      {
        ..self,
        narration: {
          ..self.narration,
          next_session: sid.next(),
          playback: Paused(
            session_id=sid,
            script~,
            chunk_index=target_chunk,
            owner~,
          ),
        },
      },
      scroll_fx,
    )
  } else {
    self.speak_chunk_at(script, target_chunk, owner~, scroll=true)
  }
}

///|
/// Restarts the active chunk when playback rate or voice changes mid-speech.
fn Model::restart_speaking_if_active(
  self : Model,
  base_effects : Array[Effect],
) -> (Model, Array[Effect]) {
  match self.narration.playback {
    Speaking(script~, chunk_index~, owner~, ..) => {
      let (next, speak_effects) = self.speak_chunk_at(
        script,
        chunk_index,
        owner~,
        scroll=false,
      )
      (next, [..base_effects, ..speak_effects])
    }
    _ => (self, base_effects)
  }
}

///|
/// Resolved identity of the currently displayed reader document.
#derive(Eq)
priv enum ResolvedReaderDoc {
  LiveReviewDoc(
    workspace~ : @app.WorkspaceId,
    intent~ : String?,
    path~ : String,
  )
  MockupReviewDoc(route~ : Route, mock_doc~ : ReviewDocId)
  LiveKbDoc(workspace~ : @app.WorkspaceId, doc_id~ : String)
  MockupKbDoc(route~ : Route, mock_doc~ : KbDocId)
}

///|
/// Resolves the actual displayed document identity using the shared reader
/// resolvers (`open_review_document` and `open_kb_document`).
fn Model::resolved_reader_doc(self : Model) -> ResolvedReaderDoc? {
  if self.is_over() || !(self.main_surface is PerspectiveSurface) {
    return None
  }
  if self.open_place is NoRoute {
    return None
  }
  match self.perspective {
    Review =>
      match self.active_workspace_value() {
        Some(ws) =>
          match self.intent_load(ws.id) {
            Ready(intent) => {
              guard self.review_surface is ReviewReader else { return None }
              match self.open_review_document(intent) {
                Some(doc) => {
                  guard !doc.path.has_suffix("/design.html") else {
                    return None
                  }
                  let intent_id = if self.resolves_current_specs_review(intent) {
                    None
                  } else {
                    self.selected_live_intent_item(intent).map(i => i.id)
                  }
                  Some(
                    LiveReviewDoc(
                      workspace=ws.id,
                      intent=intent_id,
                      path=doc.path,
                    ),
                  )
                }
                None => None
              }
            }
            _ => None
          }
        None =>
          Some(MockupReviewDoc(route=self.open_place, mock_doc=self.review_doc))
      }
    Knowledge => {
      guard self.knowledge_view is KnowledgeBase else { return None }
      match self.active_workspace_value() {
        Some(ws) =>
          match self.knowledge_load(ws.id) {
            Ready(kb) => {
              guard self.kb_surface is KbReader else { return None }
              match self.open_kb_document(kb) {
                Some(doc) => Some(LiveKbDoc(workspace=ws.id, doc_id=doc.id))
                None => None
              }
            }
            _ => None
          }
        None => Some(MockupKbDoc(route=self.open_place, mock_doc=self.kb_doc))
      }
    }
    Plan | Build => None
  }
}

///|
/// Cached pure Markdown reading analysis retained across unchanged renders so
/// UI interactions and Source-mode updates do not re-parse the active document.
#derive(Eq, Debug)
priv struct CachedDocumentReading {
  doc_key : String
  doc_title : String
  has_frontmatter : Bool
  lines : ReadOnlyArray[String]
  reading : @ui.DocumentReading
}

///|
/// Returns the cached `DocumentReading` when the document identity and source
/// lines match, falling back to `@ui.analyze_markdown` otherwise.
pub fn Model::document_reading(
  self : Model,
  doc_key~ : String,
  doc_title~ : String,
  lines~ : ReadOnlyArray[String],
  has_frontmatter~ : Bool = true,
) -> @ui.DocumentReading {
  match self.cached_reading {
    Some(cached) if cached.doc_key == doc_key &&
      cached.doc_title == doc_title &&
      cached.has_frontmatter == has_frontmatter &&
      cached.lines == lines => cached.reading
    _ => @ui.analyze_markdown(doc_key~, doc_title~, lines~, has_frontmatter~)
  }
}

///|
/// Refreshes `cached_reading` when the active live or mockup Review or
/// Knowledge Base document or its source lines changed, reusing the existing
/// analysis while the displayed source stays identical. Returns `(next_model,
/// cache_replaced)` so callers skip script equality comparisons on cache hits.
fn Model::sync_cached_reading(self : Model) -> (Model, Bool) {
  let target : (String, String, ReadOnlyArray[String], Bool)? = match
    self.perspective {
    Review if self.main_surface is PerspectiveSurface &&
      !(self.open_place is NoRoute) =>
      match self.active_workspace_value() {
        Some(ws) =>
          if self.review_surface is ReviewReader {
            match self.intent_load(ws.id) {
              Ready(intent) =>
                match self.open_review_document(intent) {
                  Some(doc) => {
                    let doc_key = if self.resolves_current_specs_review(intent) {
                      "review-spec:\{doc.path}"
                    } else {
                      match self.selected_live_intent_item(intent) {
                        Some(item) => "review-change:\{item.id}:\{doc.path}"
                        None => "review-spec:\{doc.path}"
                      }
                    }
                    Some((doc_key, doc.title, doc.source_lines, true))
                  }
                  None => None
                }
              _ => None
            }
          } else {
            None
          }
        None => {
          let ws = self.active_mockup()
          match ws.selected() {
            Some(active_item) => {
              let docs = ws.docs()
              let doc_opt = match ws.doc(self.review_doc) {
                Some(found) => Some(found)
                None => docs.get(0)
              }
              match doc_opt {
                Some(doc) => {
                  let content = doc_content(doc.id, active_item)
                  Some(
                    (
                      "review-mock:\{active_item.title}:\{doc.title}",
                      doc.title,
                      content.source_lines,
                      true,
                    ),
                  )
                }
                None => None
              }
            }
            None => None
          }
        }
      }
    Knowledge if self.main_surface is PerspectiveSurface &&
      self.knowledge_view is KnowledgeBase &&
      !(self.open_place is NoRoute) =>
      match self.active_workspace_value() {
        Some(ws) =>
          if self.kb_surface is KbReader {
            match self.knowledge_load(ws.id) {
              Ready(kb) =>
                match self.open_kb_document(kb) {
                  Some(doc) =>
                    Some(("kb:\{doc.id}", doc.title, doc.body_lines, false))
                  None => None
                }
              _ => None
            }
          } else {
            None
          }
        None => {
          let doc = kb_document(self.kb_doc)
          Some(("kb-mock:\{doc.path}", doc.title, doc.source_lines, true))
        }
      }
    _ => None
  }
  match target {
    None =>
      if self.cached_reading is None {
        (self, false)
      } else {
        ({ ..self, cached_reading: None, }, true)
      }
    Some((doc_key, doc_title, lines, has_frontmatter)) =>
      match self.cached_reading {
        Some(cached) if cached.doc_key == doc_key &&
          cached.doc_title == doc_title &&
          cached.has_frontmatter == has_frontmatter &&
          cached.lines == lines => (self, false)
        _ => {
          let reading = @ui.analyze_markdown(
            doc_key~,
            doc_title~,
            lines~,
            has_frontmatter~,
          )
          (
            {
              ..self,
              cached_reading: Some({
                doc_key,
                doc_title,
                has_frontmatter,
                lines,
                reading,
              }),
            },
            true,
          )
        }
      }
  }
}

///|
/// Stops active narration and clears stale reader notices when navigation moves
/// away from the displayed document, a live refresh changes the displayed
/// reading script, Settings Reading closes during a voice preview, the
/// connection ends, or narration is disabled.
fn Model::sync_narration_after_step(
  self : Model,
  before~ : Model,
) -> (Model, Array[Effect]) {
  let (refreshed, cache_replaced) = self.sync_cached_reading()
  let reader_changed = refreshed.resolved_reader_doc() !=
    before.resolved_reader_doc()
  let content_changed = if cache_replaced {
    match (before.cached_reading, refreshed.cached_reading) {
      (Some(prev_c), Some(next_c)) =>
        prev_c.reading.script() != next_c.reading.script()
      _ => false
    }
  } else {
    false
  }
  let preview_closed = before.settings is Open(Reading) &&
    !(refreshed.settings is Open(Reading))
  if !refreshed.narration.is_active() {
    if (reader_changed || content_changed || preview_closed) &&
      refreshed.narration.last_error is Some(_) {
      return (
        {
          ..refreshed,
          narration: { ..refreshed.narration, last_error: None, },
        },
        [],
      )
    }
    return (refreshed, [])
  }
  let stop_with_focus = (m : Model) => {
    let (stopped, fx) = m.stop_narration(clear_error=true)
    if fx.is_empty() {
      (stopped, fx)
    } else {
      (stopped, [..fx, stopped.narration_stop_keep_focus()])
    }
  }
  if refreshed.is_over() || !refreshed.voice_narration.is_enabled() {
    return stop_with_focus(refreshed)
  }
  match refreshed.narration.playback.owner() {
    Some(SettingsPreview) =>
      if !(refreshed.settings is Open(Reading)) {
        return stop_with_focus(refreshed)
      }
    Some(DocumentReader) =>
      if reader_changed || content_changed {
        return stop_with_focus(refreshed)
      }
    None => ()
  }
  (refreshed, [])
}
