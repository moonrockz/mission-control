// Package-local bridges for the full-page Settings overlay.

///|
using @state {
  type Appearance,
  type BrandConfig,
  type BrandEmoji,
  type BrandMonogram,
  type ColorScheme,
  type ExtraArtifactInput,
  type MockupWorkspace,
  type Model,
  type Msg,
  type Score,
  type SettingsTab,
  type StudioFormat,
  type WorkflowPreset,
  live_stage_of,
  settings_back_id,
  stage_accent,
  workspace_primary_label,
}

///|
using @ui {
  type CodeLanguage,
  type WordWrap,
  brand_emblem_view,
  enabled_attrs,
  nav_back_link,
  text_style,
  word_wrap_toggle_btn,
}

///|
fn code_viewer(
  text : String,
  lang~ : CodeLanguage,
  label~ : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  emit : @cmd.Emit[Msg],
  compact~ : Bool = false,
  fill~ : Bool = false,
) -> @html.Html {
  @ui.code_viewer(
    text,
    lang~,
    label~,
    copy_id~,
    word_wrap~,
    on_toggle_wrap~,
    on_copy=(src, btn_id) => emit(CopyCodeRequested(src, btn_id)),
    compact~,
    fill~,
  )
}

///|
/// Stable, never-diffed empty host container for the Workflow Studio CodeMirror
/// editor. The browser adapter mounts CodeMirror into this element after render.
fn studio_editor_host_view(
  editable~ : Bool,
  word_wrap~ : WordWrap,
) -> @html.Html {
  @html.div(
    id=@state.StudioEditorHostId,
    class=if editable { "mc-cm-host" } else { "mc-cm-host readonly" },
    attrs=@html.Attrs::build()
      .data_set("editable", if editable { "true" } else { "false" })
      .data_set("word-wrap", word_wrap.stored()),
    @html.nothing,
  )
}

///|
/// Interactive pure SVG State Machine / BPMN workflow preview card for Workflow Studio.
fn studio_diagram_card(
  project_name : String,
  ws : MockupWorkspace,
  is_bpmn~ : Bool,
  enabled~ : Bool,
  live_intent~ : @app.WorkspaceIntent? = None,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let stages = ws.stages()
  let active_stage_id = ws.studio_stage()
  let count_for_stage = (stage_id : @state.StageId) => {
    match live_intent {
      Some(intent) =>
        intent.items
        .iter()
        .filter(i => live_stage_of(i.stage) == stage_id)
        .count()
      None => ws.items().iter().filter(i => i.stage == stage_id).count()
    }
  }
  let nodes = ReadOnlyArray::from_iter(
    stages
    .iter()
    .map(stage => {
      let count_in = count_for_stage(stage.id)
      let node : @ui.WorkflowDiagramNode = {
        title: stage.id.label(),
        subtitle: "\{count_in} item(s) · \{stage.outputs.length()} out",
        count_in,
        is_gate: stage.id.is_gate(),
        active: active_stage_id == stage.id,
        accent: stage_accent(stage.id),
      }
      node
    }),
  )
  let stage_buttons = stages
    .iter()
    .map(stage => {
      let count_in = count_for_stage(stage.id)
      let is_selected = active_stage_id == stage.id
      @html.button(
        class=if is_selected { "mc-chip-btn active" } else { "mc-chip-btn" },
        attrs=enabled_attrs(enabled).aria_pressed(is_selected.to_string()),
        on_click=if enabled {
          emit(StudioStageChosen(stage.id))
        } else {
          @cmd.none
        },
        "\{stage.id.label()} (\{count_in})",
      )
    })
    .to_array()
  let active_stage = stages
    .iter()
    .find_first(s => s.id == active_stage_id)
    .unwrap_or_else(() => ws.stage_spec(active_stage_id))
  @ui.workflow_diagram_panel(
    project_name~,
    preset_id=ws.preset().id(),
    floor_val=ws.min_scorecard().value(),
    is_bpmn~,
    active_label="Editing stage: \{active_stage_id.label()}",
    nodes~,
    stage_buttons~,
    contract=StageContract(
      stage_title=active_stage.id.label(),
      inputs=active_stage.inputs.map(@ui.ContractRow::of_text),
      outputs=active_stage.outputs.map(@ui.ContractRow::of_text),
    ),
  )
}
