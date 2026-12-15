///|
/// The three views in Process. The strip shortcut opens Automation.
#derive(Eq, Debug)
pub(all) enum ProcessView {
  Workflow
  Automation
  Improvements
}

///|
pub extend ProcessView with Eq::{equal, not_equal}

///|
pub extend ProcessView with @debug.Debug::{to_repr}

///|
/// Two representations of the same effective workflow.
#derive(Eq, Debug)
pub(all) enum WorkflowDiagram {
  StateMachine
  Bpmn
}

///|
pub extend WorkflowDiagram with Eq::{equal, not_equal}

///|
pub extend WorkflowDiagram with @debug.Debug::{to_repr}

///|
/// Follow the selected work until the user inspects or dismisses a stage.
#derive(Eq, Debug)
pub(all) enum StageInspection {
  FollowWork
  Inspect(@app.WireStageId)
  Dismissed
}

///|
pub extend StageInspection with Eq::{equal, not_equal}

///|
pub extend StageInspection with @debug.Debug::{to_repr}

///|
/// The workflow name in the Plan header.
pub let workflow_trigger_id : String = "mc-view-workflow"

///|
/// Return focus to the lane that opened Process.
pub fn lane_trigger_id(stage : @app.WireStageId) -> String {
  "mc-workflow-lane-\{stage}"
}

///|
/// Stable across diagram switches, including for stages with no items.
pub fn stage_trigger_id(stage : @app.WireStageId) -> String {
  "mc-workflow-stage-\{stage}"
}

///|
/// The enabled stage in view. The selection of work is independent.
pub fn Model::inspected_stage(self : Model) -> @app.WireStageId? {
  guard self.active_live_sdlc() is Some(reply) else { return None }
  let id = match self.stage_inspection {
    Dismissed => return None
    Inspect(id) => id
    FollowWork => {
      guard self.active_live_intent() is Some(intent) &&
        self.selected_live_intent_item(intent) is Some(item) else {
        return None
      }
      @app.WireStageId(item.stage) catch {
        _ => return None
      }
    }
  }
  match reply.effective_workflow.stage(id) {
    Some(stage) if stage.enabled => Some(id)
    _ => None
  }
}

///|
/// Reuse one Process history entry when changing tabs or representations.
fn Model::show_process(self : Model, view : ProcessView) -> Model {
  let moved = {
    ..self,
    strip: Process,
    process_view: view,
    workflow_origin: if self.strip is Process {
      self.workflow_origin
    } else {
      None
    },
    main_surface: PerspectiveSurface,
    settings: Closed,
    sidebar_hover: None,
    live_inspector: LiveInspectorClosed,
  }
  let history = if self.strip is Process {
    self.history.replace_current(moved.nav_target())
  } else {
    self.history.push(moved.nav_target())
  }
  { ..moved, history, }
}

///|
fn Model::open_workflow_view(self : Model, diagram : WorkflowDiagram) -> Model {
  { ..self.show_process(Workflow), workflow_diagram: diagram, }
}

///|
fn Model::dismiss_stage(self : Model) -> (Model, Array[Effect]) {
  let focus = match self.inspected_stage() {
    Some(id) => FocusElementId(stage_trigger_id(id))
    None => FocusElementId("mc-process-workflow")
  }
  ({ ..self, stage_inspection: Dismissed, }, [focus])
}
