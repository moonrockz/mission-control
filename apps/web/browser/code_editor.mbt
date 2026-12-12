// Imperative CodeMirror 5 editor host for editable code surfaces in Mission
// Control (Settings -> Workflow Studio diagram source).

///|
/// Module-level imperative host state for the Workflow Studio CodeMirror
/// instance. Never stored in `@state.Model`.
priv struct StudioEditorHost {
  mut modes_registered : Bool
  mut container : @cm_js.Node?
  mut editor : @cm_core.Editor?
  mut mode : String
  mut read_only : Bool
  mut line_wrapping : Bool
  mut syncing : Bool
}

///|
let studio_editor_host : StudioEditorHost = {
  modes_registered: false,
  container: None,
  editor: None,
  mode: "",
  read_only: false,
  line_wrapping: false,
  syncing: false,
}

///|
fn ensure_cm_modes_registered() -> Unit {
  if studio_editor_host.modes_registered {
    return
  }
  studio_editor_host.modes_registered = true
  @cm_yaml.register()
  @cm_xml.register()
  register_mermaid_cm_mode()
  register_toml_cm_mode()
}

///|
fn register_toml_cm_mode() -> Unit {
  @cm_mode.define_mode("toml", (_cfg, _spec) => {
    @cm_mode.Mode::stateless("toml", stream => {
      let line = stream.string
      let pos = stream.pos
      for span in @ui.tokenize_toml_line(line) {
        if span.end > pos {
          let target = if span.start > pos { span.start } else { span.end }
          let style = if span.start > pos { None } else { span.style }
          let steps = target - pos
          let mut n = 0
          while n < steps && !stream.eol() {
            ignore(stream.next())
            n += 1
          }
          return style
        }
      }
      stream.skip_to_end()
      None
    })
  })
}

///|
fn register_mermaid_cm_mode() -> Unit {
  @cm_mode.define_mode("mermaid", (_cfg, _spec) => {
    @cm_mode.Mode::stateless("mermaid", stream => {
      let line = stream.string
      let pos = stream.pos
      for span in @ui.tokenize_mermaid_line(line) {
        if span.end > pos {
          let target = if span.start > pos { span.start } else { span.end }
          let style = if span.start > pos { None } else { span.style }
          let steps = target - pos
          let mut n = 0
          while n < steps && !stream.eol() {
            ignore(stream.next())
            n += 1
          }
          return style
        }
      }
      stream.skip_to_end()
      None
    })
  })
}

///|
fn detach_studio_editor() -> Unit {
  studio_editor_host.container = None
  studio_editor_host.editor = None
  studio_editor_host.mode = ""
  studio_editor_host.read_only = false
  studio_editor_host.line_wrapping = false
  studio_editor_host.syncing = false
}

///|
/// Mounts or synchronizes the Workflow Studio CodeMirror instance against the
/// current `@state.Model`. Safe to call in headless tests (no-ops when DOM is absent).
pub fn sync_studio_editor(
  model : @state.Model,
  dispatch : (@state.Msg) -> Unit,
) -> Unit {
  if !@cm_js.has_dom() {
    return
  }
  guard model.settings is Open(Studio) else {
    detach_studio_editor()
    return
  }
  guard @cm_js.document().get_element_by_id(@state.StudioEditorHostId)
    is Some(host) else {
    detach_studio_editor()
    return
  }
  let has_project = model.open_project() is Some(_)
  let ws = model.active_mockup()
  let desired_source = ws.studio_source()
  let desired_mode = @state.studio_format_code_language(ws.studio_format()).cm_mode()
  let desired_read_only = !has_project
  let desired_wrapping = model.word_wrap.is_wrapped()
  ensure_cm_modes_registered()
  let already_mounted = match
    (studio_editor_host.container, studio_editor_host.editor) {
    (Some(prev), Some(_)) => prev == host
    _ => false
  }
  if !already_mounted {
    host.set_text_content("")
    let cm = @cm_core.Editor::create(host, config={
      "value": Json::string(desired_source),
      "mode": Json::string(desired_mode),
      "theme": Json::string("mc-theme"),
      "lineNumbers": Json::boolean(true),
      "lineWrapping": Json::boolean(desired_wrapping),
      "tabSize": Json::number(2.0),
      "indentUnit": Json::number(2.0),
      "readOnly": Json::boolean(desired_read_only),
      "inputStyle": Json::string("textarea"),
    })
    cm.set_extra_keys(Some(@cm_core.KeyMap::new({ "Esc": Disabled })))
    let input = cm.get_input_field()
    input.set_attribute("aria-label", "Workflow Studio diagram source")
    input.set_attribute("spellcheck", "false")
    ignore(
      cm.on("change", _ => {
        if !studio_editor_host.syncing {
          dispatch(@state.StudioSourceEdited(cm.get_value()))
        }
      }),
    )
    studio_editor_host.container = Some(host)
    studio_editor_host.editor = Some(cm)
    studio_editor_host.mode = desired_mode
    studio_editor_host.read_only = desired_read_only
    studio_editor_host.line_wrapping = desired_wrapping
    ignore(@cm_js.request_animation_frame(() => cm.refresh()))
    return
  }
  guard studio_editor_host.editor is Some(cm) else { return }
  if studio_editor_host.mode != desired_mode {
    studio_editor_host.mode = desired_mode
    cm.set_option("mode", Json::string(desired_mode))
  }
  if studio_editor_host.read_only != desired_read_only {
    studio_editor_host.read_only = desired_read_only
    cm.set_option("readOnly", Json::boolean(desired_read_only))
  }
  if studio_editor_host.line_wrapping != desired_wrapping {
    studio_editor_host.line_wrapping = desired_wrapping
    cm.set_option("lineWrapping", Json::boolean(desired_wrapping))
    ignore(@cm_js.request_animation_frame(() => cm.refresh()))
  }
  if cm.get_value() != desired_source {
    studio_editor_host.syncing = true
    cm.set_value(desired_source)
    studio_editor_host.syncing = false
  }
}

///|
/// Post-render command that keeps the imperative Workflow Studio CodeMirror
/// editor in sync with `model`.
pub fn sync_studio_editor_cmd(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @cmd.Cmd {
  @cmd.custom_cmd(
    scheduler => sync_studio_editor(model, msg => scheduler.add(emit(msg))),
    kind=@cmd.after_render,
  )
}

///|
priv struct ConfigEditorHost {
  mut container : @cm_js.Node?
  mut editor : @cm_core.Editor?
  mut mode : String
  mut read_only : Bool
  mut line_wrapping : Bool
  mut synced_version : Int32
  mut synced_line_request : Int32
  mut highlighted_line : Int32?
  mut syncing : Bool
}

///|
let config_editor_host : ConfigEditorHost = {
  container: None,
  editor: None,
  mode: "",
  read_only: false,
  line_wrapping: false,
  synced_version: -1,
  synced_line_request: -1,
  highlighted_line: None,
  syncing: false,
}

///|
fn detach_config_editor() -> Unit {
  config_editor_host.container = None
  config_editor_host.editor = None
  config_editor_host.mode = ""
  config_editor_host.read_only = false
  config_editor_host.line_wrapping = false
  config_editor_host.synced_version = -1
  config_editor_host.synced_line_request = -1
  config_editor_host.highlighted_line = None
  config_editor_host.syncing = false
}

///|
fn apply_config_editor_focused_line(
  cm : @cm_core.Editor,
  model : @state.Model,
  scope : @app.ConfigFileScope,
) -> Unit {
  match model.focused_config_line() {
    Some(target) if target.scope == scope &&
      config_editor_host.synced_line_request != target.request_id => {
      // Wait until the file entry for `scope` has actually loaded into the
      // editor before jumping and marking the request applied (design NAV-2).
      guard model.config_files is Ready(_) &&
        model.config_file_entry(scope) is Some(_) else {
        return
      }
      let count = cm.line_count()
      if count > 0 {
        if config_editor_host.highlighted_line is Some(prev) {
          ignore(
            cm.remove_line_class(
              @cm_core.LineRef::Num(prev),
              "background",
              cls="mc-source-line-focused",
            ),
          )
        }
        let clamped = if target.line < 0 {
          0
        } else if target.line >= count {
          count - 1
        } else {
          target.line
        }
        cm.set_cursor(@cm_core.Pos::new(clamped, 0))
        ignore(
          cm.add_line_class(
            @cm_core.LineRef::Num(clamped),
            "background",
            "mc-source-line-focused",
          ),
        )
        config_editor_host.synced_line_request = target.request_id
        config_editor_host.highlighted_line = Some(clamped)
      }
    }
    None =>
      if config_editor_host.highlighted_line is Some(prev) {
        ignore(
          cm.remove_line_class(
            @cm_core.LineRef::Num(prev),
            "background",
            cls="mc-source-line-focused",
          ),
        )
        config_editor_host.highlighted_line = None
      }
    _ => ()
  }
}

///|
/// Mounts or synchronizes the Settings Config Editor CodeMirror instance against
/// the current `@state.Model`. Safe to call in headless tests (no-ops when DOM is absent).
pub fn sync_config_editor(
  model : @state.Model,
  dispatch : (@state.Msg) -> Unit,
) -> Unit {
  if !@cm_js.has_dom() {
    return
  }
  guard model.main_surface is ConfigEditorSurface(_) && model.settings is Closed else {
    detach_config_editor()
    return
  }
  guard @cm_js.document().get_element_by_id(@state.ConfigEditorHostId)
    is Some(host) else {
    detach_config_editor()
    return
  }
  let scope = model.config_editor_scope
  let desired_source = model.config_editor_text(scope)
  let desired_mode = match model.config_file_entry(scope) {
    Some(entry) =>
      match entry.format {
        Toml => "toml"
        Yaml => "yaml"
      }
    None => "toml"
  }
  let desired_read_only = !model.config_editor_can_edit(scope)
  let desired_wrapping = model.word_wrap.is_wrapped()
  ensure_cm_modes_registered()
  let already_mounted = match
    (config_editor_host.container, config_editor_host.editor) {
    (Some(prev), Some(_)) => prev == host
    _ => false
  }
  if !already_mounted {
    host.set_text_content("")
    let cm = @cm_core.Editor::create(host, config={
      "value": Json::string(desired_source),
      "mode": Json::string(desired_mode),
      "theme": Json::string("mc-theme"),
      "lineNumbers": Json::boolean(true),
      "lineWrapping": Json::boolean(desired_wrapping),
      "tabSize": Json::number(2.0),
      "indentUnit": Json::number(2.0),
      "readOnly": Json::boolean(desired_read_only),
      "inputStyle": Json::string("textarea"),
    })
    cm.set_extra_keys(
      Some(
        @cm_core.KeyMap::new({
          "Esc": Disabled,
          "Ctrl-S": Fn(_ => dispatch(@state.SaveConfigFileRequested)),
          "Cmd-S": Fn(_ => dispatch(@state.SaveConfigFileRequested)),
        }),
      ),
    )
    let input = cm.get_input_field()
    input.set_attribute("aria-label", "Configuration file editor")
    input.set_attribute("spellcheck", "false")
    ignore(
      cm.on("change", _ => {
        if !config_editor_host.syncing {
          dispatch(@state.ConfigEditorEdited(cm.get_value()))
        }
      }),
    )
    config_editor_host.container = Some(host)
    config_editor_host.editor = Some(cm)
    config_editor_host.mode = desired_mode
    config_editor_host.read_only = desired_read_only
    config_editor_host.line_wrapping = desired_wrapping
    config_editor_host.synced_version = model.config_editor_version
    apply_config_editor_focused_line(cm, model, scope)
    ignore(@cm_js.request_animation_frame(() => cm.refresh()))
    return
  }
  guard config_editor_host.editor is Some(cm) else { return }
  if config_editor_host.mode != desired_mode {
    config_editor_host.mode = desired_mode
    cm.set_option("mode", Json::string(desired_mode))
  }
  if config_editor_host.read_only != desired_read_only {
    config_editor_host.read_only = desired_read_only
    cm.set_option("readOnly", Json::boolean(desired_read_only))
  }
  if config_editor_host.line_wrapping != desired_wrapping {
    config_editor_host.line_wrapping = desired_wrapping
    cm.set_option("lineWrapping", Json::boolean(desired_wrapping))
    ignore(@cm_js.request_animation_frame(() => cm.refresh()))
  }
  if config_editor_host.synced_version != model.config_editor_version {
    config_editor_host.synced_version = model.config_editor_version
    if cm.get_value() != desired_source {
      config_editor_host.syncing = true
      cm.set_value(desired_source)
      config_editor_host.syncing = false
      // `set_value` resets the cursor and drops line classes; allow any
      // pending `focused_config_line` to re-apply on the freshly loaded text.
      config_editor_host.synced_line_request = -1
      config_editor_host.highlighted_line = None
    }
  }
  apply_config_editor_focused_line(cm, model, scope)
}

///|
/// Post-render command that keeps the imperative Settings Config Editor
/// CodeMirror instance in sync with `model`.
pub fn sync_config_editor_cmd(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @cmd.Cmd {
  @cmd.custom_cmd(
    scheduler => sync_config_editor(model, msg => scheduler.add(emit(msg))),
    kind=@cmd.after_render,
  )
}
