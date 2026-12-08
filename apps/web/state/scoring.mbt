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
/// Plain-English notice shown when the UI cannot decode the reply of
/// `evaluate_workspace_sdlc`, `save_workspace_workflow`, or `read_scorecard`
/// (WIRE-1). Names the command, asks the user to load the page again, and
/// never claims that a save failed.
pub fn sdlc_decode_notice(command : String) -> String {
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
/// Sub-state tracking `read_scorecard` loads, one-time fingerprint mismatch
/// retry, container drill-down, and source-line focus for the `Scoring` tab.
#derive(Eq, Debug)
pub struct ScorecardsState {
  doc_loads : ReadOnlyArray[(CommentDocKey, ScorecardLoad)]
  item_loads : ReadOnlyArray[(ScorecardItemKey, ScorecardLoad)]
  retried_key : CommentDocKey?
  retry_waiting_text : Bool
  retry_waiting_scorecard : Bool
  stale_key : CommentDocKey?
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
    retried_key: None,
    retry_waiting_text: false,
    retry_waiting_scorecard: false,
    stale_key: None,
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
    retried_key: match self.retried_key {
      Some(k) if k.workspace == workspace => None
      other => other
    },
    retry_waiting_text: match self.retried_key {
      Some(k) if k.workspace == workspace => false
      _ => self.retry_waiting_text
    },
    retry_waiting_scorecard: match self.retried_key {
      Some(k) if k.workspace == workspace => false
      _ => self.retry_waiting_scorecard
    },
    stale_key: match self.stale_key {
      Some(k) if k.workspace == workspace => None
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
    retry_waiting_text: false,
    retry_waiting_scorecard: false,
  }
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
    if sc.retried_key is None &&
      !sc.retry_waiting_text &&
      !sc.retry_waiting_scorecard &&
      sc.stale_key is None &&
      sc.viewing_container is None &&
      sc.focused_source_line is None {
      return (self, [])
    }
    return (
      {
        ..self,
        scorecards: {
          ..sc,
          retried_key: None,
          retry_waiting_text: false,
          retry_waiting_scorecard: false,
          stale_key: None,
          viewing_container: None,
          focused_source_line: None,
        },
      },
      [],
    )
  }
  // Drop transient state belonging to another document.
  let same_retried = sc.retried_key == Some(key)
  let sc = {
    ..sc,
    retried_key: if same_retried {
      sc.retried_key
    } else {
      None
    },
    retry_waiting_text: if same_retried {
      sc.retry_waiting_text
    } else {
      false
    },
    retry_waiting_scorecard: if same_retried {
      sc.retry_waiting_scorecard
    } else {
      false
    },
    stale_key: match sc.stale_key {
      Some(k) if k == key => Some(k)
      _ => None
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
          (
            {
              ..self,
              scorecards: {
                ..sc,
                retried_key: None,
                retry_waiting_text: false,
                retry_waiting_scorecard: false,
                stale_key: None,
              },
            },
            [],
          )
        Some(_) =>
          // Fingerprints differ.
          if sc.retried_key != Some(key) {
            if self.connection is Connected && self.open_id() is Some(project) {
              let ws_ref : @app.WorkspaceRef = {
                project,
                workspace: key.workspace,
              }
              let next_sc = {
                ..sc,
                retried_key: Some(key),
                retry_waiting_text: true,
                retry_waiting_scorecard: true,
                stale_key: None,
              }
              (
                { ..self, scorecards: next_sc, },
                [
                  Call(ReadDocumentText({ workspace: ws_ref, path: key.path, })),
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
          } else if !sc.retry_waiting_text && !sc.retry_waiting_scorecard {
            ({ ..self, scorecards: { ..sc, stale_key: Some(key), }, }, [])
          } else {
            ({ ..self, scorecards: sc, }, [])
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
      guard line >= 1 else { return (self, []) }
      let line_index = line - 1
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
        Some((ck, item_id)) if ck == key =>
          match
            self.scorecards.item_load({ workspace: key.workspace, item_id, }) {
            None | Some(ScorecardLoading) => Some(ScoringLoading)
            Some(ScorecardRefused(msg)) => Some(ScoringRefused(msg))
            Some(ScorecardDecodeFailed(msg)) => Some(ScoringDecodeFailed(msg))
            Some(ScorecardReady(reply)) =>
              Some(
                ScoringReady({
                  reply,
                  viewing_container: true,
                  document_grade,
                  text_fingerprint: None,
                  text_line_count: None,
                  fingerprint_stale: false,
                }),
              )
          }
        _ =>
          match doc_load {
            None | Some(ScorecardLoading) => Some(ScoringLoading)
            Some(ScorecardRefused(msg)) => Some(ScoringRefused(msg))
            Some(ScorecardDecodeFailed(msg)) => Some(ScoringDecodeFailed(msg))
            Some(ScorecardReady(reply)) =>
              Some(
                ScoringReady({
                  reply,
                  viewing_container: false,
                  document_grade,
                  text_fingerprint,
                  text_line_count,
                  fingerprint_stale: self.scorecards.stale_key == Some(key),
                }),
              )
          }
      }
    }
  }
}
