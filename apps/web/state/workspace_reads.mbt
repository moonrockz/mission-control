///|
/// Keep recent data for fast back navigation. An open timestamp alone does not
/// invalidate content. The current checkout and position must still match.
fn Model::sync_workspace_reads(
  self : Model,
  before : Model,
  msg : Msg,
  moved : Bool,
) -> (Model, Array[Effect]) {
  let current = self.active_workspace_id()
  let refocus = msg is PageVisibilityChanged(PageVisible) &&
    before.page_visibility is PageHidden
  let refreshed = msg is WorkspacesListed(_, _) || msg is WorkspacesChanged(_)
  let reconnect = msg is ConnectionChanged(Connected)
  let mut next = self
  if moved || refocus || refreshed || reconnect || msg is ProjectsListed(_) {
    let keep : Array[@app.WorkspaceId] = []
    if current is Some(id) {
      keep.push(id)
    }
    for id in before.recent_workspaces {
      if keep.length() < 6 && !keep.contains(id) {
        keep.push(id)
      }
    }
    let unchanged = (id : @app.WorkspaceId) => {
      for (pid, load) in self.workspaces {
        if self.find(pid) is Some(_) &&
          load is Ready(Populated(set)) &&
          set.get(id) is Some(ws) &&
          ws.folder == Present {
          if before.workspace_load(pid) is Some(Ready(Populated(old))) &&
            old.get(id) is Some(previous) {
            return previous.position == ws.position &&
              previous.folder == ws.folder &&
              old.registration() == set.registration()
          }
          return true
        }
      }
      false
    }
    let valid = (id : @app.WorkspaceId) => keep.contains(id) && unchanged(id)
    let changed = refreshed && current is Some(id) && !valid(id)
    let reset = moved || refocus || reconnect || changed
    let retain = (id : @app.WorkspaceId, loading : Bool) => {
      valid(id) && (!loading || (!refocus && Some(id) == current))
    }
    next = {
      ..self,
      recent_workspaces: ReadOnlyArray::from_array(keep),
      read_epoch: if reset {
        self.read_epoch + 1
      } else {
        self.read_epoch
      },
      intents: self.intents.filter(pair => retain(pair.0, pair.1 is Loading)),
      sdlc: self.sdlc.filter(pair => retain(pair.0, pair.1 is Loading)),
      dictionaries: self.dictionaries.filter(pair => {
        retain(pair.0, pair.1 is Loading)
      }),
      knowledge: self.knowledge.filter(pair => retain(pair.0, pair.1 is Loading)),
      products: self.products.filter(pair => retain(pair.0, pair.1 is Loading)),
      sources: self.sources.filter(pair => retain(pair.0, pair.1 is Loading)),
      roadmap: {
        ..self.roadmap,
        reads: self.roadmap.reads.filter(read => {
          if self.delivery_planning() {
            unchanged(read.workspace) && (!reset || !(read.load is Loading))
          } else {
            retain(read.workspace, read.load is Loading)
          }
        }),
      },
      resource_views: if moved || changed || refocus {
        ResourceViewsState::initial()
      } else {
        self.resource_views
      },
      scorecards: if moved || changed || refocus {
        ScorecardsState::initial()
      } else {
        self.scorecards
      },
      comments: {
        ..self.comments,
        texts: if moved || changed || refocus {
          []
        } else {
          self.comments.texts
        },
        loads: self.comments.loads.filter(pair => {
          retain(pair.0, pair.1 is Loading)
        }),
      },
      problems: {
        ..self.problems,
        loads: self.problems.loads.filter(pair => valid(pair.0)),
      },
      decision: {
        let base_decision = if reconnect || refocus {
          self.decision.clear_in_flight()
        } else {
          self.decision
        }
        {
          ..base_decision,
          loads: base_decision.loads.filter(pair => valid(pair.0)),
          selected_items: base_decision.selected_items.filter(pair => {
            valid(pair.0)
          }),
          selected_findings: base_decision.selected_findings.filter(pair => {
            valid(pair.0)
          }),
        }
      },
    }
  }
  if self.page_visibility is PageHidden {
    return (next, [])
  }
  if refocus {
    if next.open_id() is Some(id) {
      let (listed, calls) = next.ensure_workspaces(id, force=true)
      let (loaded, more) = listed.ensure_active_sources(force=true)
      return (loaded, [..calls, ..more])
    }
  }
  // A linked checkout can change on disk without a new commit. Recheck the
  // visible data when revisiting that checkout, keeping its last reply painted.
  if moved && current is Some(id) && before.recent_workspaces.contains(id) {
    return next.ensure_active_sources(revisit=true)
  }
  if moved ||
    refreshed ||
    reconnect ||
    before.strip != self.strip ||
    before.delivery_planning() != self.delivery_planning() ||
    before.plan_view != self.plan_view ||
    before.process_view != self.process_view ||
    (msg is IntentListed(_, _) && self.strip is Intent) ||
    before.live_inspector != self.live_inspector ||
    before.selected_live_intent != self.selected_live_intent ||
    before.perspective != self.perspective ||
    before.knowledge_view != self.knowledge_view ||
    before.settings != self.settings ||
    self.dialog != before.dialog ||
    self.diagnostics.shows_problems() != before.diagnostics.shows_problems() {
    return next.ensure_active_sources()
  }
  (next, [])
}
