// The drafts of new threads and the inline composer (UI-3 of the change
// `rename-notes-to-comments`): the text of the range composer, the text of a
// comment on the whole document, the one open composer, and the pure rules
// that decide what a reply or a refusal of `add_comment` changes.

///|
/// A range of the text of a document that waits for a new comment, with the
/// text of the range composer.
#derive(Eq, Debug)
pub(all) struct CommentRangeDraft {
  key : CommentDocKey
  range : @text.TextRange
  /// The text of the range when the person selected it. `add_comment` sends it
  /// as the check of the range.
  exact : String
  /// The text of the new comment on the range.
  text : String
  /// The revision of this draft. It changes at each edit.
  revision : Int32
}

///|
pub extend CommentRangeDraft with Eq::{equal, not_equal}

///|
pub extend CommentRangeDraft with @debug.Debug::{to_repr}

///|
/// The inline composer that the document shows. Only one is open.
#derive(Eq, Debug)
pub(all) enum InlineComposer {
  NoComposer
  /// The composer of the range draft, below the last selected line of the
  /// Source view.
  RangeComposer
  /// The composer of a comment on the whole document, at the end of the card
  /// with this id in a Structured view of the document.
  CardComposer(CommentDocKey, String)
}

///|
pub extend InlineComposer with Eq::{equal, not_equal}

///|
pub extend InlineComposer with @debug.Debug::{to_repr}

///|
/// A new thread that `add_comment` sent: the document, the target and the
/// revision of the draft that it sent.
#derive(Eq, Debug)
pub(all) struct SentThread {
  key : CommentDocKey
  target : @app.CommentTarget
  revision : Int32
}

///|
pub extend SentThread with Eq::{equal, not_equal}

///|
pub extend SentThread with @debug.Debug::{to_repr}

///|
/// Whether `sent` is a comment on a range. Otherwise it is a comment on the
/// whole document.
fn SentThread::on_range(self : SentThread) -> Bool {
  self.target is Range(..) ||
  (self.target is Preview(target) && target.selection is Some(_))
}

///|
/// The drafts of new threads and the open inline composer.
#derive(Eq, Debug)
pub(all) struct CommentDrafts {
  /// The text of a new comment on the whole open document. A card composer and
  /// the form of the `Comments` tab both edit it.
  document : String
  /// The revision of `document`.
  document_revision : Int32
  /// The range that waits for a new comment, with its own text.
  range : CommentRangeDraft?
  composer : InlineComposer
  /// The refusal of the server for the open composer, as text for people.
  composer_error : String?
  /// The last revision that a draft got. Each new revision is larger, so that a
  /// draft that the person cancelled and typed again never has the revision of
  /// an earlier request.
  revisions : Int32
}

///|
pub extend CommentDrafts with Eq::{equal, not_equal}

///|
pub extend CommentDrafts with @debug.Debug::{to_repr}

///|
/// No draft and no composer.
pub fn CommentDrafts::initial() -> CommentDrafts {
  {
    document: "",
    document_revision: 0,
    range: None,
    composer: NoComposer,
    composer_error: None,
    revisions: 0,
  }
}

///|
/// A new revision, and the drafts that remember it.
fn CommentDrafts::next_revision(self : CommentDrafts) -> (CommentDrafts, Int32) {
  let revision = self.revisions + 1
  ({ ..self, revisions: revision, }, revision)
}

///|
/// The person changed the text of the comment on the whole document.
pub fn CommentDrafts::document_typed(
  self : CommentDrafts,
  text : String,
) -> CommentDrafts {
  let (next, revision) = self.next_revision()
  { ..next, document: text, document_revision: revision, }
}

///|
/// The person changed the text of the range composer.
pub fn CommentDrafts::range_typed(
  self : CommentDrafts,
  text : String,
) -> CommentDrafts {
  guard self.range is Some(draft) else { return self }
  let (next, revision) = self.next_revision()
  { ..next, range: Some({ ..draft, text, revision, }), }
}

///|
/// Opens the range composer on `range` of the document `key`. A range draft
/// that is open keeps its text on the new range. A card composer closes and
/// keeps its draft.
pub fn CommentDrafts::range_opened(
  self : CommentDrafts,
  key : CommentDocKey,
  range : @text.TextRange,
  exact : String,
) -> CommentDrafts {
  let text = match self.range {
    Some(draft) if draft.key == key => draft.text
    _ => ""
  }
  let (next, revision) = self.next_revision()
  {
    ..next,
    range: Some({ key, range, exact, text, revision, }),
    composer: RangeComposer,
    composer_error: None,
  }
}

///|
/// Opens the composer of the card `card` of the document `key`. A composer on
/// another card moves here with its text. The range composer closes and keeps
/// its draft.
pub fn CommentDrafts::card_opened(
  self : CommentDrafts,
  key : CommentDocKey,
  card : String,
) -> CommentDrafts {
  let (next, revision) = self.next_revision()
  {
    ..next,
    document_revision: revision,
    composer: CardComposer(key, card),
    composer_error: None,
  }
}

///|
/// `Cancel` of the open composer: it closes and its draft has no text.
pub fn CommentDrafts::cancelled(self : CommentDrafts) -> CommentDrafts {
  let (next, revision) = self.next_revision()
  match self.composer {
    NoComposer => self
    RangeComposer =>
      { ..next, range: None, composer: NoComposer, composer_error: None, }
    CardComposer(_) =>
      {
        ..next,
        document: "",
        document_revision: revision,
        composer: NoComposer,
        composer_error: None,
      }
  }
}

///|
/// The view stopped drawing the open composer, for example after a change of
/// reading mode: the composer closes and its draft keeps its text and its
/// revision. A reply then still clears a sent draft, and a refusal shows in
/// the `Comments` tab.
pub fn CommentDrafts::composer_closed(self : CommentDrafts) -> CommentDrafts {
  { ..self, composer: NoComposer, composer_error: None, }
}

///|
/// The drafts after the reply of `add_comment` for `sent`. Only the draft of
/// the target of `sent` changes, and only when it still has the sent revision:
/// then it has no text, and its composer closes.
pub fn CommentDrafts::after_written(
  self : CommentDrafts,
  sent : SentThread,
) -> CommentDrafts {
  if sent.on_range() {
    match self.range {
      Some(draft) if draft.key == sent.key && draft.revision == sent.revision =>
        {
          ..self,
          range: None,
          composer: if self.composer is RangeComposer {
            NoComposer
          } else {
            self.composer
          },
          composer_error: if self.composer is RangeComposer {
            None
          } else {
            self.composer_error
          },
        }
      _ => self
    }
  } else if self.document_revision == sent.revision {
    let card_open = self.composer is CardComposer(key, _) && key == sent.key
    {
      ..self,
      document: "",
      composer: if card_open {
        NoComposer
      } else {
        self.composer
      },
      composer_error: if card_open {
        None
      } else {
        self.composer_error
      },
    }
  } else {
    self
  }
}

///|
/// Whether the refusal of `sent` shows in the open composer: `open` is the
/// document of `sent`, the composer of its target is open, and its draft has
/// the sent revision. Otherwise the refusal shows in the `Comments` tab.
pub fn CommentDrafts::refusal_in_composer(
  self : CommentDrafts,
  sent : SentThread,
  open~ : CommentDocKey?,
) -> Bool {
  guard open == Some(sent.key) else { return false }
  if sent.on_range() {
    self.composer is RangeComposer &&
    self.range is Some(draft) &&
    draft.key == sent.key &&
    draft.revision == sent.revision
  } else {
    self.composer is CardComposer(key, _) &&
    key == sent.key &&
    self.document_revision == sent.revision
  }
}

///|
fn Model::draft_scope(self : Model) -> (@app.WorkspaceId, @app.PreviewTarget)? {
  guard self.preview_target() is Some(page) &&
    self.active_workspace_value() is Some(ws) else {
    return None
  }
  Some((ws.id, page))
}

///|
/// Preserve the caller's draft across Back and keep a refused draft on its
/// original snapshot. Draft revisions share one counter so that a late write
/// acknowledgement can only clear the draft that it sent.
fn Model::sync_preview_drafts(self : Model, before : Model) -> Model {
  let from = before.draft_scope()
  let to = self.draft_scope()
  guard from != to else { return self }
  let current = self.comments.drafts
  let parked = []
  let mut restored = CommentDrafts::initial()
  for pair in self.comments.parked {
    if pair.0 == to {
      restored = pair.1
    } else {
      parked.push(pair)
    }
  }
  if !current.document.is_empty() || current.range is Some(_) {
    parked.push((from, current))
  }
  let drafts = { ..restored, revisions: current.revisions, }
  {
    ..self,
    comments: {
      ..self.comments,
      drafts,
      parked: ReadOnlyArray::from_array(parked),
      selection: None,
      focused: None,
      error: None,
    },
  }
}
