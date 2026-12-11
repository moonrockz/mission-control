// Package-local bridges connecting `@state`, `@ui`, `@assets`, and `@reconnect`
// for the shared shell chrome.

///|
using @state {
  type Action,
  type ActionGroup,
  type ActionId,
  type AddState,
  type ConnectionState,
  type DialogElement,
  type DiagnosticFilter,
  type DockPanelRole,
  type Grade,
  type MockupWorkspace,
  type Model,
  type Msg,
  type NavigationPane,
  type PaletteQuery,
  type Perspective,
  type PrimarySidebar,
  type DocumentDestinations,
  type ProblemDestination,
  type ProblemGroup,
  type ProblemKey,
  type ProblemsTreeItem,
  type ProblemsTreePlace,
  type ProjectHeader,
  type SecondarySidebar,
  type SettingsTab,
  type Shortcut,
  type SidebarWidth,
  type SourcesLoad,
  type StripItem,
  type WorkspaceDialogPhase,
  type WorkspaceDialogState,
  type WorkspaceSummary,
  actions,
  add_path_id,
  assign_dock_roles,
  diagnostic_severity_label,
  diagnostic_source_label,
  diagnostics_splitter_key,
  inspector_pane_control_id,
  inspector_splitter_key,
  live_eval_for,
  live_stage_of,
  live_status_label,
  main_title_id,
  max_diagnostics_height,
  max_inspector_width,
  max_navigation_width,
  max_secondary_width,
  max_sidebar_width,
  min_diagnostics_height,
  min_inspector_width,
  min_navigation_width,
  min_secondary_width,
  min_sidebar_width,
  navigation_pane_control_id,
  navigation_splitter_key,
  perspective_panel_id,
  problem_line_label,
  problem_row_label,
  problem_severities,
  problem_severity_label,
  problem_severity_plural,
  problem_source_label,
  problems_control_label,
  problems_omitted_text,
  problems_tree_id,
  problems_tree_key,
  project_header_control_id,
  project_header_details_id,
  resolve_slot_role,
  secondary_sidebar_control_id,
  secondary_splitter_key,
  sidebar_splitter_key,
  slot_is_visible,
  tree_tab_stop,
  workspace_dialog_primary_input_id,
  workspace_primary_label,
}

///|
using @ui {
  type CodeLanguage,
  type DockPanel,
  type PerspectiveView,
  type WordWrap,
  enabled_attrs,
  grade_badge_class,
  shortcut_kbd,
  text_style,
  title_style,
}

///|
fn shortcut_hint(shortcut : Shortcut, mac~ : Bool) -> @html.Html {
  shortcut_kbd(shortcut.text(mac~))
}

///|
fn grade_class(grade : Grade) -> String {
  grade_badge_class(grade.label())
}

///|
fn live_grade_class(grade : String) -> String {
  grade_badge_class(grade)
}

///|
fn brand_header_button(model : Model, on_click~ : @cmd.Cmd) -> @html.Html {
  @ui.brand_header_button(
    title=model.brand.title.as_str(),
    emblem=model.brand_emblem(),
    on_click~,
  )
}

///|
fn sidebar_splitter_view(
  width : SidebarWidth,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @ui.vertical_splitter(
    id=@state.SidebarSplitterId,
    title="Drag to resize sidebar · Double-click to reset",
    aria_label="Resize primary sidebar",
    min_px=min_sidebar_width,
    max_px=max_sidebar_width,
    now_px=width.pixels(),
    on_keydown=event => {
      match
        sidebar_splitter_key(key=event.key(), shift=event.shift_key(), width) {
        Some(msg) => emit(msg)
        None => @cmd.none
      }
    },
  )
}

///|
fn diagnostics_splitter_view(
  height : @state.DiagnosticsHeight,
  maximized~ : Bool,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @ui.horizontal_splitter(
    id=@state.DiagnosticsSplitterId,
    title=if maximized {
      "Drag down to restore and resize the bottom panel · Double-click to reset"
    } else {
      "Drag to resize the bottom panel · Double-click to reset"
    },
    aria_label="Resize bottom panel",
    min_px=min_diagnostics_height,
    max_px=max_diagnostics_height,
    now_px=height.pixels(),
    on_keydown=event => {
      match
        diagnostics_splitter_key(
          key=event.key(),
          shift=event.shift_key(),
          height,
        ) {
        Some(msg) => emit(msg)
        None => @cmd.none
      }
    },
  )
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
fn reconnect_dialog(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let draft = match model.dialog {
    ReconnectDialog(d) => Some(d)
    _ => None
  }
  @reconnect.reconnect_dialog_view(
    dialog_id=@state.DialogElement::ReconnectElement.id(),
    draft,
    instance=model.instance,
    origin=model.origin,
    on_digit_typed=(idx, val) => emit(ReconnectDigitTyped(idx, val)),
    on_digit_backspace=idx => emit(ReconnectDigitBackspace(idx)),
    on_digit_focused=idx => emit(ReconnectDigitFocused(idx)),
    on_raw_typed=val => emit(ReconnectRawTyped(val)),
    on_mode_chosen=mode => emit(ReconnectModeChosen(mode)),
    on_submit=emit(ReconnectSubmitted),
    on_cancel=emit(CloseDialog),
    on_close=emit(DialogClosed(ReconnectElement)),
  )
}
