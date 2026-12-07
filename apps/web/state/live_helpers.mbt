// Shared pure domain helpers for live OpenSpec intent, SDLC evaluation, and
// workflow stage styling across perspective views.

///|
/// Maps a live OpenSpec intent stage string to a typed `StageId`.
pub fn live_stage_of(stage : String) -> StageId {
  match stage {
    "explore" => Explore
    "propose" => Propose
    "implement" => Implement
    "verify" => VerifyGate
    "release" | "archived" => Archived
    _ => Implement
  }
}

///|
/// Display label and CSS color token for a live `WireIntentStatus`.
pub fn live_status_label(status : @app.WireIntentStatus) -> (String, String) {
  match status {
    Active => ("Active", "var(--mc-cobalt)")
    ReadyToVerify => ("Ready to Verify", "var(--mc-good-fg)")
    Archived => ("Archived", "var(--rui-muted-foreground)")
    Blocked(reason) => ("Blocked: \{reason}", "var(--mc-wait-fg)")
  }
}

///|
/// Finds the live SDLC evaluation entry for one intent item ID, if available.
pub fn live_eval_for(
  sdlc : @app.WorkspaceSdlc?,
  item_id : String,
) -> @app.WireItemEvaluation? {
  sdlc.bind(s => s.evaluations.iter().find_first(e => e.item_id == item_id))
}

///|
/// Human-readable title for a live workflow preset identifier.
pub fn live_preset_title(preset : String) -> String {
  match preset {
    "regulated-bpmn-v1" => "Regulated BPMN v1"
    "lightweight-rfc-v1" => "Lightweight RFC v1"
    "custom-file" => "Custom Project Workflow"
    _ => "OpenSpec SDLC v1"
  }
}

///|
/// CSS color variable accent for a workflow stage column or indicator.
pub fn stage_accent(stage : StageId) -> String {
  match stage {
    Explore | Propose => "var(--mc-cobalt)"
    Implement => "var(--mc-brand)"
    SecurityGate | VerifyGate => "var(--mc-wait)"
    Archived => "var(--mc-good)"
  }
}

///|
/// Computes the ordered workflow stages for a live workspace from its evaluated
/// workflow configuration, falling back to `ws.stages()` when no live SDLC
/// projection is loaded yet.
pub fn workflow_stages_for_live(
  ws : MockupWorkspace,
  live_sdlc : @app.WorkspaceSdlc?,
) -> ReadOnlyArray[StageSpec] {
  match live_sdlc {
    Some(sdlc) => {
      let preset : WorkflowPreset = match sdlc.workflow.preset {
        "regulated-bpmn-v1" => RegulatedBpmnV1
        "lightweight-rfc-v1" => LightweightRfcV1
        "custom-file" => CustomProjectFile
        _ => OpenSpecSdlcV1
      }
      let configured = ws.with_preset(preset)
      let adjusted = if configured.has_security_gate() !=
        sdlc.workflow.require_security_gate {
        configured.toggle_security_gate()
      } else {
        configured
      }
      adjusted.stages()
    }
    None => ws.stages()
  }
}

///|
/// Primary human-readable label for a workspace checkout position.
pub fn workspace_primary_label(workspace : @app.Workspace) -> String {
  match workspace.position {
    OnLine(line~, ..) => line.to_string()
    Unborn(line~) => "\{line} (unborn)"
    Detached(revision~) => "detached · \{revision.short()}"
    Unversioned => workspace.name.to_string()
  }
}

///|
/// Deterministic DOM element ID for a live change card, stage chip, or pipeline
/// row so closing the live Change & Gate Inspector restores focus accurately.
pub fn live_item_trigger_id(
  perspective : Perspective,
  plan_view : PlanView,
  item_id : String,
) -> String {
  let scope = match perspective {
    Plan =>
      match plan_view {
        Board => "plan-board"
        Intents => "plan-intents"
        Specs => "plan-specs"
        StateMachine => "plan-state"
        Bpmn => "plan-bpmn"
      }
    Build => "build"
    Review => "review"
    Knowledge => "knowledge"
  }
  let safe = StringBuilder()
  for ch in item_id {
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' {
      safe.write_char(ch)
    } else {
      safe.write_char('-')
    }
  }
  "live-trigger-\{scope}-\{safe.to_string()}"
}
