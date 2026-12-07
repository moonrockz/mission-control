// First-class Main-Canvas multi-scope TOML/YAML configuration editor powered by
// CodeMirror. Renders directly inside the center Main Canvas of the 4-slot
// workbench shell rather than inside the full-page Settings overlay.

///|
fn config_editor_host_view(
  editable~ : Bool,
  word_wrap~ : WordWrap,
) -> @html.Html {
  @html.div(
    id=@state.ConfigEditorHostId,
    class=if editable {
      "mc-studio-editor-host mc-config-editor-host"
    } else {
      "mc-studio-editor-host mc-config-editor-host readonly"
    },
    attrs=@html.Attrs::build()
      .data_set("word-wrap", word_wrap.stored())
      .data_set("mc-code-editor", "config"),
    @html.nothing,
  )
}

///|
fn config_editor_canvas(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let scope = model.config_editor_scope
  let entry = model.config_file_entry(scope)
  let is_dirty = model.config_editor_is_dirty(scope)
  let can_edit = model.config_editor_can_edit(scope)
  let is_saving = model.config_file_save is ConfigFileSaving(_)
  let has_workspace = model.active_workspace_ref() is Some(_)
  let scope_btns = @app.ConfigFileScope::all()
    .iter()
    .map(candidate => {
      let active = scope == candidate
      let dirty = model.config_editor_is_dirty(candidate)
      let disabled = (candidate == Project || candidate == LocalOverride) &&
        !has_workspace
      let candidate_exists = match model.config_file_entry(candidate) {
        Some(e) => e.exists
        None => false
      }
      let dot_class = if dirty {
        "mc-scope-dot dirty"
      } else if candidate_exists {
        "mc-scope-dot exists"
      } else {
        "mc-scope-dot empty"
      }
      @html.button(
        id="mc-config-scope-\{candidate.wire_name()}",
        type_="button",
        class=if active {
          "mc-config-scope-tab active"
        } else {
          "mc-config-scope-tab"
        },
        attrs=enabled_attrs(!disabled).aria_pressed(active.to_string()),
        on_click=if disabled {
          @cmd.none
        } else {
          emit(ConfigEditorScopeChosen(candidate))
        },
        [
          @html.span(
            class=dot_class,
            attrs=@html.Attrs::build().aria_hidden("true"),
            @html.nothing,
          ),
          @html.span(candidate.label()),
        ],
      )
    })
    .to_array()
  let file_path_text = match entry {
    Some(e) =>
      match e.path {
        Some(p) => p
        None =>
          if !has_workspace && (scope == Project || scope == LocalOverride) {
            "Open a project workspace to edit \{scope.label()} configuration"
          } else {
            "Path unavailable for \{scope.label()}"
          }
      }
    None =>
      match model.config_files {
        Loading => "Resolving configuration files…"
        Failed(err) => err
        Idle | Ready(_) => "Configuration files not loaded yet"
      }
  }
  let format_badge = match entry {
    Some(e) => @html.span(class="mc-chip-tag", e.format.label())
    None => @html.span(class="mc-chip-tag", "TOML")
  }
  let status_badge = match entry {
    Some(e) =>
      if is_dirty {
        @html.span(class="mc-pill-warn", "Unsaved changes")
      } else if e.parse_error is Some(_) {
        @html.span(class="mc-pill-warn", "Syntax error")
      } else if e.exists && e.active_in_loader {
        @html.span(class="mc-pill-good", "Loaded")
      } else if e.exists {
        @html.span(class="mc-chip-tag", "On disk (inactive)")
      } else if e.writable {
        @html.span(class="mc-chip-tag", "New file")
      } else {
        @html.span(class="mc-chip-tag", "Unavailable")
      }
    None => @html.nothing
  }
  let local_override_hint = match entry {
    Some(e) if scope == LocalOverride && !e.active_in_loader && has_workspace => {
      let project_exists = match model.config_file_entry(Project) {
        Some(p) => p.exists
        None => false
      }
      if !project_exists {
        @html.div(
          class="mc-config-hint",
          "Note: moon-lander-config loads `mission-control.local.toml` alongside a primary `mission-control.toml`. Create a Project config first to activate this local override.",
        )
      } else {
        @html.nothing
      }
    }
    _ => @html.nothing
  }
  let parse_err_banner = match entry {
    Some(e) if e.parse_error is Some(err) =>
      @html.p(
        class="mc-warning",
        style=[
          "margin:0;padding:0.4rem 0.75rem;font-size:0.75rem;font-weight:500",
        ],
        "Parse error in file: \{err}",
      )
    _ => @html.nothing
  }
  let save_banner = match model.config_file_save {
    ConfigFileSaveIdle => @html.nothing
    ConfigFileSaving(s) =>
      @html.div(class="mc-config-status-bar", [
        @html.span(
          style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
          "Validating & saving \{s.label()}…",
        ),
      ])
    ConfigFileSaved(s, path) =>
      @html.div(class="mc-config-status-bar", [
        @html.span(class="mc-pill-good", "Saved (\{s.label()})"),
        @html.span(
          style=[
            "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
          ],
          path,
        ),
      ])
    ConfigFileSaveFailed(err) =>
      @html.div(class="mc-config-status-bar", [
        @html.p(
          class="mc-warning",
          style=["margin:0;font-size:0.75rem;font-weight:500"],
          err,
        ),
      ])
  }
  let current_text = model.config_editor_text(scope)
  let can_insert_template = can_edit && current_text.trim().is_empty()
  let can_save = can_edit &&
    !is_saving &&
    (is_dirty || !entry.map(e => e.exists).unwrap_or(false))
  @html.section(
    id="mc-config-editor-surface",
    class="mc-config-canvas",
    attrs=@html.Attrs::build().aria_label("Configuration Editor"),
    [
      @html.div(class="mc-config-canvas-head", [
        @html.div(class="mc-config-canvas-title", [
          @assets.decorative_icon(FileText, size=Sm),
          @html.span(class="mc-cut", "Config / \{scope.label()}"),
          format_badge,
          status_badge,
        ]),
        @html.div(class="mc-config-canvas-actions", [
          @ui.word_wrap_toggle_btn(model.word_wrap, emit(WordWrapToggled)),
          if can_insert_template {
            @rui.button(
              id="mc-config-insert-template",
              variant=Outline,
              size=Sm,
              on_click=emit(ConfigEditorTemplateInserted),
              "Insert template",
            )
          } else {
            @html.nothing
          },
          if is_dirty {
            @rui.button(
              id="mc-config-revert",
              variant=Outline,
              size=Sm,
              on_click=emit(ConfigEditorReverted),
              "Revert",
            )
          } else {
            @html.nothing
          },
          @rui.button(
            id="mc-config-save",
            size=Sm,
            attrs=enabled_attrs(can_save),
            on_click=if can_save {
              emit(SaveConfigFileRequested)
            } else {
              @cmd.none
            },
            if is_saving {
              "Saving…"
            } else {
              "Save \{scope.label()}"
            },
          ),
          @rui.button(
            id="mc-config-close",
            variant=Ghost,
            size=IconSm,
            title="Close Config Editor and return to active perspective",
            attrs=@html.Attrs::build().aria_label("Close config editor"),
            on_click=emit(MainSurfaceClosed),
            @assets.decorative_icon(Close, size=Sm),
          ),
        ]),
      ]),
      @html.div(
        class="mc-config-scope-bar",
        attrs=@html.Attrs::build()
          .role("group")
          .aria_label("Configuration file scope"),
        scope_btns,
      ),
      @html.div(class="mc-config-meta-bar", [
        @html.span(
          id="mc-config-editor-path",
          class="mc-cut",
          title=file_path_text,
          file_path_text,
        ),
        @html.span(class="mc-config-scope-desc", scope.description()),
      ]),
      local_override_hint,
      parse_err_banner,
      @html.div(class="mc-config-editor-body", [
        config_editor_host_view(editable=can_edit, word_wrap=model.word_wrap),
      ]),
      save_banner,
    ],
  )
}
