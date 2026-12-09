// State, fingerprint reconciliation, one-time retry, container toggle, and
// source-line navigation for `read_scorecard` and the `Scoring` tab
// (UI-1, UI-2, UI-3, SCORE-6, WIRE-1).

///|
/// Formats a decimal score for display outside the `Scoring` tab: cuts to at
/// most one decimal place with `trunc(places=1)` (never rounds up) and prints
/// no trailing `.0` for whole numbers (UI-2).
pub fn format_shown_score(score : @numerics.Decimal) -> String {
  @ui.format_shown_score(score)
}

///|
pub using @ui {type SdlcWireCommand, type SourceLine, type SourceLineError}

///|
/// Plain-English notice shown when the UI cannot decode the reply of
/// `evaluate_workspace_sdlc`, `save_workspace_workflow`, or `read_scorecard`
/// (WIRE-1). Names the command, asks the user to load the page again, and
/// never claims that a save failed.
pub fn sdlc_decode_notice(command : SdlcWireCommand) -> String {
  @ui.sdlc_decode_notice(command)
}

///|
/// Key identifying a cached container scorecard for one live intent item.
#derive(Eq, Debug)
pub struct ScorecardItemKey {
  workspace : @app.WorkspaceId
  item_id : String
}

///|
pub extend ScorecardItemKey with Eq::{equal, not_equal}

///|
pub extend ScorecardItemKey with @debug.Debug::{to_repr}

///|
/// Loading state of `read_scorecard` for one document or container target.
#derive(Eq, Debug)
pub(all) enum ScorecardLoad {
  ScorecardLoading
  ScorecardReady(@app.ScorecardReply)
  ScorecardRefused(String)
  ScorecardDecodeFailed(String)
}

///|
pub extend ScorecardLoad with Eq::{equal, not_equal}

///|
pub extend ScorecardLoad with @debug.Debug::{to_repr}

///|
/// Reconciliation state between the open document's loaded text and its
/// scorecard fingerprint: synced, running the single automatic reload, or
/// persistently stale after that reload (UI-3).
#derive(Eq, Debug)
priv enum FingerprintSync {
  Synced
  Retrying(CommentDocKey, waiting_text~ : Bool, waiting_scorecard~ : Bool)
  Stale(CommentDocKey)
}

///|
/// Sub-state tracking `read_scorecard` loads, one-time fingerprint mismatch
/// retry, container drill-down, and source-line focus for the `Scoring` tab.
#derive(Eq, Debug)
pub struct ScorecardsState {
  doc_loads : ReadOnlyArray[(CommentDocKey, ScorecardLoad)]
  item_loads : ReadOnlyArray[(ScorecardItemKey, ScorecardLoad)]
  priv fingerprint_sync : FingerprintSync
  viewing_container : (CommentDocKey, String)?
  focused_source_line : (CommentDocKey, Int32)?
}

///|
pub extend ScorecardsState with Eq::{equal, not_equal}

///|
pub extend ScorecardsState with @debug.Debug::{to_repr}

///|
fn ScorecardsState::initial() -> ScorecardsState {
  {
    doc_loads: [],
    item_loads: [],
    fingerprint_sync: Synced,
    viewing_container: None,
    focused_source_line: None,
  }
}

///|
fn ScorecardsState::doc_load(
  self : ScorecardsState,
  key : CommentDocKey,
) -> ScorecardLoad? {
  self.doc_loads.iter().find_first(pair => pair.0 == key).map(pair => pair.1)
}

///|
fn ScorecardsState::item_load(
  self : ScorecardsState,
  key : ScorecardItemKey,
) -> ScorecardLoad? {
  self.item_loads.iter().find_first(pair => pair.0 == key).map(pair => pair.1)
}

///|
fn ScorecardsState::with_doc_load(
  self : ScorecardsState,
  key : CommentDocKey,
  load : ScorecardLoad,
) -> ScorecardsState {
  let next : Array[(CommentDocKey, ScorecardLoad)] = []
  let mut replaced = false
  for pair in self.doc_loads {
    if pair.0 == key {
      next.push((key, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((key, load))
  }
  { ..self, doc_loads: ReadOnlyArray::from_array(next[:]), }
}

///|
fn ScorecardsState::with_item_load(
  self : ScorecardsState,
  key : ScorecardItemKey,
  load : ScorecardLoad,
) -> ScorecardsState {
  let next : Array[(ScorecardItemKey, ScorecardLoad)] = []
  let mut replaced = false
  for pair in self.item_loads {
    if pair.0 == key {
      next.push((key, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((key, load))
  }
  { ..self, item_loads: ReadOnlyArray::from_array(next[:]), }
}

///|
fn ScorecardsState::without_doc_loads(
  self : ScorecardsState,
  drop : (CommentDocKey, ScorecardLoad) -> Bool,
) -> ScorecardsState {
  let kept = self.doc_loads
    .iter()
    .filter(pair => !drop(pair.0, pair.1))
    .collect()
  { ..self, doc_loads: ReadOnlyArray::from_array(kept[:]), }
}

///|
fn ScorecardsState::without_item_loads(
  self : ScorecardsState,
  drop : (ScorecardItemKey, ScorecardLoad) -> Bool,
) -> ScorecardsState {
  let kept = self.item_loads
    .iter()
    .filter(pair => !drop(pair.0, pair.1))
    .collect()
  { ..self, item_loads: ReadOnlyArray::from_array(kept[:]), }
}

///|
fn ScorecardsState::without_workspace(
  self : ScorecardsState,
  workspace : @app.WorkspaceId,
) -> ScorecardsState {
  {
    ..self
    .without_doc_loads((k, _) => k.workspace == workspace)
    .without_item_loads((k, _) => k.workspace == workspace),
    fingerprint_sync: match self.fingerprint_sync {
      Retrying(k, ..) | Stale(k) if k.workspace == workspace => Synced
      other => other
    },
  }
}

///|
fn ScorecardsState::clear_in_flight(self : ScorecardsState) -> ScorecardsState {
  {
    ..self
    .without_doc_loads((_, load) => load is ScorecardLoading)
    .without_item_loads((_, load) => load is ScorecardLoading),
    fingerprint_sync: match self.fingerprint_sync {
      Retrying(_, ..) => Synced
      Synced | Stale(_) as other => other
    },
  }
}

///|
fn ScorecardsState::retry_text_settled(
  self : ScorecardsState,
  key : CommentDocKey,
) -> ScorecardsState {
  match self.fingerprint_sync {
    Retrying(k, waiting_scorecard~, ..) if k == key =>
      {
        ..self,
        fingerprint_sync: Retrying(k, waiting_text=false, waiting_scorecard~),
      }
    _ => self
  }
}

///|
fn ScorecardsState::retry_scorecard_settled(
  self : ScorecardsState,
  key : CommentDocKey,
) -> ScorecardsState {
  match self.fingerprint_sync {
    Retrying(k, waiting_text~, ..) if k == key =>
      {
        ..self,
        fingerprint_sync: Retrying(k, waiting_text~, waiting_scorecard=false),
      }
    _ => self
  }
}

///|
fn ScorecardsState::is_stale(
  self : ScorecardsState,
  key : CommentDocKey,
) -> Bool {
  self.fingerprint_sync == Stale(key)
}

///|
/// The current `read_scorecard` load state for `key`, if any.
pub fn Model::scorecard_load(
  self : Model,
  key : CommentDocKey,
) -> ScorecardLoad? {
  self.scorecards.doc_load(key)
}

///|
/// The current `read_scorecard` load state for a live intent item, if any.
pub fn Model::item_scorecard_load(
  self : Model,
  workspace : @app.WorkspaceId,
  item_id : String,
) -> ScorecardLoad? {
  self.scorecards.item_load({ workspace, item_id, })
}

///|
/// The 0-based Source line index focused by a `Scoring` tab link on the
/// currently open document, if any (UI-3).
pub fn Model::focused_source_line(self : Model) -> Int32? {
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    return None
  }
  match self.scorecards.focused_source_line {
    Some((k, line_idx)) if k == key => Some(line_idx)
    _ => None
  }
}

///|
/// Reconciles the open document's scorecard against its loaded text: clears
/// document-scoped state when switching documents, triggers at most one reload
/// of text and scorecard when their fingerprints differ, and marks the
/// scorecard stale if fingerprints still differ after that reload (UI-3).
fn Model::reconcile_open_scorecard(self : Model) -> (Model, Array[Effect]) {
  let sc = self.scorecards
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    if sc.fingerprint_sync is Synced &&
      sc.viewing_container is None &&
      sc.focused_source_line is None {
      return (self, [])
    }
    return (
      {
        ..self,
        scorecards: {
          ..sc,
          fingerprint_sync: Synced,
          viewing_container: None,
          focused_source_line: None,
        },
      },
      [],
    )
  }
  // Drop transient state belonging to another document.
  let sc = {
    ..sc,
    fingerprint_sync: match sc.fingerprint_sync {
      Retrying(k, ..) | Stale(k) if k == key => sc.fingerprint_sync
      _ => Synced
    },
    viewing_container: match sc.viewing_container {
      Some((k, id)) if k == key => Some((k, id))
      _ => None
    },
    focused_source_line: match sc.focused_source_line {
      Some((k, line)) if k == key => Some((k, line))
      _ => None
    },
  }
  match (self.document_text_load(key), sc.doc_load(key)) {
    (Some(TextReady(text)), Some(ScorecardReady(reply))) => {
      let text_fp = @text.fingerprint(text).as_str()
      match reply.fingerprint {
        Some(reply_fp) if reply_fp == text_fp =>
          ({ ..self, scorecards: { ..sc, fingerprint_sync: Synced, }, }, [])
        Some(_) =>
          // Fingerprints differ.
          match sc.fingerprint_sync {
            Synced =>
              if self.connection is Connected && self.open_id() is Some(project) {
                let ws_ref : @app.WorkspaceRef = {
                  project,
                  workspace: key.workspace,
                }
                let next_sc = {
                  ..sc,
                  fingerprint_sync: Retrying(
                    key,
                    waiting_text=true,
                    waiting_scorecard=true,
                  ),
                }
                (
                  { ..self, scorecards: next_sc, },
                  [
                    Call(
                      ReadDocumentText({ workspace: ws_ref, path: key.path, }),
                    ),
                    Call(
                      ReadScorecard({
                        workspace: ws_ref,
                        target: Document(path=key.path),
                      }),
                    ),
                  ],
                )
              } else {
                ({ ..self, scorecards: sc, }, [])
              }
            Retrying(k, waiting_text=false, waiting_scorecard=false) if k == key =>
              (
                { ..self, scorecards: { ..sc, fingerprint_sync: Stale(key), }, },
                [],
              )
            Retrying(_, ..) | Stale(_) => ({ ..self, scorecards: sc, }, [])
          }
        None => ({ ..self, scorecards: sc, }, [])
      }
    }
    _ => ({ ..self, scorecards: sc, }, [])
  }
}

///|
/// Handles an interactive action from the `Scoring` inspector tab (UI-1, UI-3).
fn Model::take_scoring_action(
  self : Model,
  action : @ui.ScoringAction,
) -> (Model, Array[Effect]) {
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    return (self, [])
  }
  match action {
    LineChosen(line) => {
      let line_index = line.zero_based()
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
      let base = if read_mode == self.read_mode &&
        kb_read_mode == self.kb_read_mode {
        self
      } else {
        self.with_composer_closed()
      }
      (
        {
          ..base,
          read_mode,
          kb_read_mode,
          scorecards: {
            ..base.scorecards,
            focused_source_line: Some((key, line_index)),
          },
        },
        [ScrollToSourceLine(line_index)],
      )
    }
    ContainerChosen(item_id) =>
      (
        {
          ..self,
          scorecards: {
            ..self.scorecards,
            viewing_container: Some((key, item_id)),
          },
        },
        [],
      )
    BackToDocumentChosen =>
      (
        { ..self, scorecards: { ..self.scorecards, viewing_container: None, }, },
        [],
      )
    FindingEnlistChosen(
      document_fingerprint~,
      rule_id~,
      part_id_or_ordinal~,
      occurrence_index~,
      label~,
      trigger_id~,
    ) =>
      self.choose(
        EnlistFinding(
          workspace_id=key.workspace.to_string(),
          document_path=key.path,
          document_fingerprint~,
          rule_id~,
          part_id_or_ordinal~,
          occurrence_index~,
          label~,
          trigger_id=Some(trigger_id),
        ),
      )
  }
}

///|
/// The `Scoring` section of the open document, or `None` when no live reader
/// shows a document (UI-1, UI-2, UI-3).
pub fn Model::scoring_section(self : Model) -> @ui.ScoringSection? {
  guard self.open_comment_document() is Some(open) else { return None }
  match open {
    MountedDocument => Some(ScoringUnavailableMount)
    WorkspaceDocument(key) => {
      let doc_load = self.scorecards.doc_load(key)
      let document_grade : String? = match doc_load {
        Some(ScorecardReady(reply)) =>
          match reply.outcome {
            Scored(grade~, ..) => Some(grade.to_string())
            Unscored => None
          }
        _ => None
      }
      let (text_fingerprint, text_line_count) : (String?, Int32?) = match
        self.document_text_load(key) {
        Some(TextReady(text)) =>
          (Some(@text.fingerprint(text).as_str()), Some(text.lines().length()))
        _ => (None, None)
      }
      match self.scorecards.viewing_container {
        Some((ck, item_id)) if ck == key => {
          let target : @ui.ScoringSectionTarget = ViewingContainer(
            document_grade~,
          )
          match
            self.scorecards.item_load({ workspace: key.workspace, item_id, }) {
            None | Some(ScorecardLoading) => Some(ScoringLoading(target~))
            Some(ScorecardRefused(msg)) => Some(ScoringRefused(msg, target~))
            Some(ScorecardDecodeFailed(msg)) =>
              Some(ScoringDecodeFailed(msg, target~))
            Some(ScorecardReady(reply)) =>
              Some(
                ScoringReady({ reply, document_grade, target: ContainerTarget, }),
              )
          }
        }
        _ => {
          let target : @ui.ScoringSectionTarget = ViewingDocument
          match doc_load {
            None | Some(ScorecardLoading) => Some(ScoringLoading(target~))
            Some(ScorecardRefused(msg)) => Some(ScoringRefused(msg, target~))
            Some(ScorecardDecodeFailed(msg)) =>
              Some(ScoringDecodeFailed(msg, target~))
            Some(ScorecardReady(reply)) =>
              Some(
                ScoringReady({
                  reply,
                  document_grade,
                  target: DocumentTarget(
                    text_fingerprint~,
                    text_line_count~,
                    fingerprint_stale=self.scorecards.is_stale(key),
                  ),
                }),
              )
          }
        }
      }
    }
  }
}
