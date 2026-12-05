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
  type Grade,
  type MockupWorkspace,
  type Model,
  type Msg,
  type Perspective,
  type PrimarySidebar,
  type SettingsTab,
  type Shortcut,
  type SidebarWidth,
  type SourcesLoad,
  type WorkspaceDialogPhase,
  type WorkspaceDialogState,
  type WorkspaceSummary,
  actions,
  add_path_id,
  diagnostic_severity_label,
  diagnostic_source_label,
  live_eval_for,
  live_preset_title,
  live_stage_of,
  live_status_label,
  main_title_id,
  max_sidebar_width,
  min_sidebar_width,
  perspective_panel_id,
  sidebar_splitter_key,
  workspace_dialog_primary_input_id,
  workspace_primary_label,
}

///|
using @ui {
  type CodeLanguage,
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
