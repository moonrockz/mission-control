///|
/// The ID of the search field, which always has the focus in the palette.
let palette_field_id : String = "palette-field"

///|
/// The ID of the list of the palette.
let palette_list_id : String = "palette-list"

///|
/// The ID of the text that says why some actions are disabled.
let palette_note_id : String = "palette-note"

///|
/// The palette. Its element is always in the page, and it has content only while the
/// palette is open.
fn palette(model : Model, emit : @cmd.Emit[Msg], mac~ : Bool) -> @html.Html {
  @rui.dialog(
    id=DialogElement::PaletteElement.id(),
    closedby="any",
    show_close=false,
    on_close=@cmd.Emit(_ => emit(DialogClosed(PaletteElement))),
    attrs=@html.Attrs::build().aria_label("Command palette"),
    style=[
      "width:min(calc(100% - 2rem),36rem);max-width:none;margin:min(12dvh,6rem) auto auto;max-height:calc(100dvh - 2 * min(12dvh,6rem));padding:0",
    ],
    match model.dialog {
      Palette(query~, selected~) =>
        palette_content(query, selected, model, emit, mac~)
      _ => @html.nothing
    },
  )
}

///|
fn palette_prefix_hints(query : String, emit : @cmd.Emit[Msg]) -> @html.Html {
  let mode = PaletteQuery::parse(query).mode
  let chip = (
    prefix : String,
    label : String,
    active : Bool,
    next_query : String,
  ) => {
    @html.button(
      type_="button",
      class=if active {
        "mc-palette-prefix-chip active"
      } else {
        "mc-palette-prefix-chip"
      },
      attrs=@html.Attrs::build().aria_pressed(active.to_string()),
      on_click=emit(PaletteTyped(next_query)),
      [
        @html.code(class="mc-palette-prefix-code", prefix),
        if label.is_empty() {
          @html.nothing
        } else {
          @html.span(label)
        },
      ],
    )
  }
  @html.div(
    class="mc-palette-prefixes",
    attrs=@html.Attrs::build().role("group").aria_label("Palette mode prefixes"),
    [
      chip(">", "Commands", mode is CommandsOnly, "> "),
      chip("@", "Symbols", mode is SymbolsMode, "@"),
      chip("#", "Specs & Docs", mode is DocumentsMode, "#"),
      chip(
        "Preferences:",
        "",
        mode == CategoryFilter(Preferences),
        "Preferences: ",
      ),
      chip("View:", "", mode == CategoryFilter(View), "View: "),
    ],
  )
}

///|
/// A combobox with its list. The focus stays in the search field, and
/// `aria-activedescendant` tells a screen reader which entry is selected.
fn palette_content(
  query : String,
  selected : ActionId?,
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
) -> @html.Html {
  let actions = actions(model)
  let results = model.results(query)
  let note = if model.connection is Connected ||
    actions.iter().all(action => action.enabled(model)) {
    ""
  } else {
    "\{connection_text(model.connection)} The disabled commands need the server."
  }
  // A click in the palette does not take the focus from the search field. Only the
  // field itself uses the mouse for the cursor and the selection of text.
  let attrs = @html.Attrs::build().on_mousedown(event => {
    event.prevent_default()
    @cmd.none
  })
  @html.div(style=["padding:0.25rem"], attrs~, [
    palette_field(query, selected, actions, emit),
    palette_prefix_hints(query, emit),
    // The status bar is behind the palette, so a screen reader does not read it.
    @html.p(
      id=palette_note_id,
      class="mc-palette-note",
      attrs=@html.Attrs::build().role("status"),
      note,
    ),
    @html.div(
      id=palette_list_id,
      class="mc-palette-list",
      attrs=@html.Attrs::build()
        .role("listbox")
        .aria_label("Projects and commands")
        // A list that scrolls is a stop of the Tab key in some browsers.
        .tabindex(-1),
      ([Projects, Workspaces, Symbols, Documents, Commands] : Array[ActionGroup]).map(group => {
          palette_group(
            group,
            results.filter(action => action.group() == group),
            selected,
            model,
            emit,
            mac~,
          )
        },
      ),
    ),
    @html.p(
      class="mc-palette-empty",
      attrs=@html.Attrs::build().role("status"),
      if results.is_empty() {
        match PaletteQuery::parse(query).mode {
          SymbolsMode =>
            match model.active_dictionary_load() {
              Loading => "Reading the dictionary…"
              Failed(_) =>
                "Cannot read the dictionary. Reload the page to retry."
              _ => "No workspace symbols found"
            }
          DocumentsMode => "No specifications or documents found"
          _ => "No command found"
        }
      } else {
        ""
      },
    ),
  ])
}

///|
/// The search field. `actions` are the ones that the page shows with it.
fn palette_field(
  query : String,
  selected : ActionId?,
  actions : ReadOnlyArray[Action],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let attrs = @html.Attrs::build()
    .role("combobox")
    .aria_label("Find a project or a command")
    .aria_expanded("true")
    .aria_controls(palette_list_id)
    .aria_autocomplete("list")
    .aria_describedby(palette_note_id)
    .spellcheck(false)
    .autocapitalize("off")
    .on_mousedown(event => {
      event.stop_propagation()
      @cmd.none
    })
    .on_keydown(event => {
      guard palette_msg(
          key=event.key(),
          repeat=event.repeat(),
          composing=event.is_composing(),
          ctrl=event.ctrl_key(),
          alt=event.alt_key(),
          meta=event.meta_key(),
          shift=event.shift_key(),
          actions,
        )
        is Some(msg) else {
        @cmd.none
      }
      event.prevent_default()
      emit(msg)
    })
  if selected is Some(id) {
    attrs.aria_activedescendant(id.element()) |> ignore
  }
  @html.div(class="mc-palette-field", [
    @assets.decorative_icon(Search),
    @rui.input(
      id=palette_field_id,
      value=query,
      placeholder="Search projects, > commands, @ symbols, # docs…",
      autofocus=true,
      auto_complete="off",
      on_input=@cmd.Emit(text => emit(PaletteTyped(text))),
      attrs~,
      style=[
        "height:100%;padding:0;border:0;background:transparent;box-shadow:none",
      ],
    ),
  ])
}

///|
/// The message for a key in the search field. Each other key is for the text, also the
/// ones of an input method.
fn palette_msg(
  key~ : String,
  repeat~ : Bool,
  composing~ : Bool,
  ctrl~ : Bool,
  alt~ : Bool,
  meta~ : Bool,
  shift~ : Bool,
  actions : ReadOnlyArray[Action],
) -> Msg? {
  guard !composing && !ctrl && !alt && !meta && !shift else { None }
  match key {
    "ArrowDown" => Some(PaletteMoved(Down))
    "ArrowUp" => Some(PaletteMoved(Up))
    // The key that opened the palette with its control can still be down.
    "Enter" if !repeat => Some(PaletteEntered(seen=actions))
    _ => None
  }
}

///|
/// A group of the list with its name. A group with no result is not there.
fn palette_group(
  group : ActionGroup,
  results : Array[Action],
  selected : ActionId?,
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
) -> @html.Html {
  guard !results.is_empty() else { @html.nothing }
  let (id, name) = match group {
    Projects => ("palette-projects", "Projects")
    Workspaces => ("palette-workspaces", "Workspaces")
    Symbols => ("palette-symbols", "Symbols & Concepts")
    Documents => ("palette-documents", "Specs & Documents")
    Commands => ("palette-commands", "Commands")
  }
  let parts = {
    "heading": @html.div(
      id~,
      class="mc-palette-heading",
      attrs=@html.Attrs::build().role("presentation"),
      name,
    ),
  }
  for action in results {
    let is_selected = selected == Some(action.id())
    parts[action.id().key()] = palette_entry(
      action,
      is_selected~,
      model,
      emit,
      mac~,
    )
  }
  @html.div(
    class="mc-palette-group",
    attrs=@html.Attrs::build().role("group").aria_labelledby(id),
    parts,
  )
}

///|
fn palette_command_label(action : Action) -> @html.Html {
  match action.category() {
    Some(cat) =>
      @html.span(class="mc-palette-cmd-label", [
        @html.span(class="mc-palette-cat", cat.prefix()),
        @html.span(class="mc-cut", action.palette_title()),
      ])
    None => @html.span(class="mc-cut", action.palette_title())
  }
}

///|
fn palette_entry(
  action : Action,
  is_selected~ : Bool,
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
) -> @html.Html {
  let id = action.id()
  let attrs = action_attrs(action, model)
  match action {
    SetPrimarySidebar(_) =>
      attrs.aria_keyshortcuts(Shortcut::ChangePrimarySidebar.aria(mac~))
      |> ignore
    SelectStripItem(item) =>
      attrs.aria_keyshortcuts(Shortcut::SelectStrip(item).aria(mac~)) |> ignore
    NavigateBack =>
      attrs.aria_keyshortcuts(Shortcut::GoBack.aria(mac~)) |> ignore
    NavigateForward =>
      attrs.aria_keyshortcuts(Shortcut::GoForward.aria(mac~)) |> ignore
    GoToNextProblem =>
      attrs.aria_keyshortcuts(Shortcut::NextProblem.aria(mac~)) |> ignore
    GoToPreviousProblem =>
      attrs.aria_keyshortcuts(Shortcut::PreviousProblem.aria(mac~)) |> ignore
    OpenProject(_)
    | OpenWorkspace(_, _)
    | JumpToSymbol(..)
    | JumpToSpec(..)
    | JumpToKbDoc(..)
    | AddWorkspaceAction(_)
    | ForgetWorkspaceAction(_, _)
    | DiscoverAction(_)
    | CreateWorkspaceAction(_)
    | RenameWorkspaceAction(_, _)
    | ResetWorkspaceAction(_, _)
    | DeleteWorkspaceAction(_, _)
    | RemoveProject(_)
    | CaptureFeedback
    | AddProject
    | SetPerspective(_)
    | SetKnowledgeView(_)
    | SetHomePersona(_)
    | SetHomeView(_)
    | SetProductsMode(_)
    | OpenSettings
    | OpenConfigEditor(_)
    | ToggleDiagnostics(_)
    | ToggleProblems(_)
    | RefreshProblems
    | OpenAgentSessions
    | EnlistAgent
    | ToggleAgentDrawer
    | EnlistDocument(..)
    | EnlistFinding(..)
    | EnlistDictionary(..)
    | EnlistRulePack(..)
    | NewRulePackWithAgent(..)
    | ToggleNavigationPane(_)
    | ToggleInspectorPane(_)
    | ToggleSecondarySidebar(_)
    | SetProjectHeader(_)
    | ToggleSectionReadingTime(_)
    | ToggleVoiceNarration(_)
    | SignOut
    | StopApp => ()
  }
  if action.tool_id() is Some(tid) {
    attrs.data_set("tool-id", tid) |> ignore
  }
  @html.div(
    id=id.element(),
    class="mc-palette-entry",
    attrs=attrs
      .role("option")
      .aria_selected(is_selected.to_string())
      .on_mousemove(event => {
        // The browser also sends this event when the list moves below a pointer that
        // does not move.
        if is_selected ||
          (event.get_movement_x() == 0 && event.get_movement_y() == 0) {
          @cmd.none
        } else {
          emit(PalettePointed(id))
        }
      }),
    on_click=emit(ActionChosen(action)),
    match action {
      OpenProject(project) => project_lines(project)
      OpenWorkspace(_, workspace) => workspace_lines(workspace)
      JumpToSymbol(iri~, label~, kind~) =>
        @html.span(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;width:100%;min-width:0",
          ],
          [
            @html.span(
              style=["display:flex;align-items:center;gap:0.45rem;min-width:0"],
              [
                @assets.decorative_icon(Database, size=Sm),
                @html.span(class="mc-cut", style=["font-weight:500"], label),
                @html.span(class="mc-chip-tag", kind),
              ],
            ),
            @html.span(
              class="mc-cut",
              style=[
                "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground);max-width:42%",
              ],
              iri,
            ),
          ],
        )
      JumpToSpec(title~, path~, ..) =>
        @html.span(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;width:100%;min-width:0",
          ],
          [
            @html.span(
              style=["display:flex;align-items:center;gap:0.45rem;min-width:0"],
              [
                @assets.decorative_icon(List, size=Sm),
                @html.span(class="mc-cut", style=["font-weight:500"], title),
              ],
            ),
            @html.span(
              class="mc-cut",
              style=[
                "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground);max-width:42%",
              ],
              path,
            ),
          ],
        )
      JumpToKbDoc(title~, path~, ..) =>
        @html.span(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;width:100%;min-width:0",
          ],
          [
            @html.span(
              style=["display:flex;align-items:center;gap:0.45rem;min-width:0"],
              [
                @assets.decorative_icon(BookOpen, size=Sm),
                @html.span(class="mc-cut", style=["font-weight:500"], title),
              ],
            ),
            @html.span(
              class="mc-cut",
              style=[
                "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground);max-width:42%",
              ],
              path,
            ),
          ],
        )
      RemoveProject(project) =>
        // The open project can change while the palette is open.
        @html.span(
          style=["display:flex;flex-direction:column;gap:0.125rem;min-width:0"],
          [palette_command_label(action), project_line(project)],
        )
      SelectStripItem(item) =>
        @html.fragment([
          palette_command_label(action),
          shortcut_hint(SelectStrip(item), mac~),
        ])
      NavigateBack =>
        @html.fragment([
          palette_command_label(action),
          shortcut_hint(GoBack, mac~),
        ])
      NavigateForward =>
        @html.fragment([
          palette_command_label(action),
          shortcut_hint(GoForward, mac~),
        ])
      SetPrimarySidebar(_) =>
        @html.fragment([
          palette_command_label(action),
          shortcut_hint(ChangePrimarySidebar, mac~),
        ])
      GoToNextProblem =>
        @html.fragment([
          palette_command_label(action),
          shortcut_hint(NextProblem, mac~),
        ])
      GoToPreviousProblem =>
        @html.fragment([
          palette_command_label(action),
          shortcut_hint(PreviousProblem, mac~),
        ])
      OpenConfigEditor(scope) =>
        @html.span(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;width:100%;min-width:0",
          ],
          [
            palette_command_label(action),
            @html.span(
              class="mc-cut",
              style=[
                "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground)",
              ],
              scope.label(),
            ),
          ],
        )
      CaptureFeedback
      | AddProject
      | SetPerspective(_)
      | AddWorkspaceAction(_)
      | ForgetWorkspaceAction(_, _)
      | DiscoverAction(_)
      | CreateWorkspaceAction(_)
      | RenameWorkspaceAction(_, _)
      | ResetWorkspaceAction(_, _)
      | DeleteWorkspaceAction(_, _)
      | SetKnowledgeView(_)
      | SetHomePersona(_)
      | SetHomeView(_)
      | SetProductsMode(_)
      | OpenSettings
      | ToggleDiagnostics(_)
      | ToggleProblems(_)
      | RefreshProblems
      | OpenAgentSessions
      | EnlistAgent
      | ToggleAgentDrawer
      | EnlistDocument(..)
      | EnlistFinding(..)
      | EnlistDictionary(..)
      | EnlistRulePack(..)
      | NewRulePackWithAgent(..)
      | ToggleNavigationPane(_)
      | ToggleInspectorPane(_)
      | ToggleSecondarySidebar(_)
      | SetProjectHeader(_)
      | ToggleSectionReadingTime(_)
      | ToggleVoiceNarration(_)
      | SignOut
      | StopApp => palette_command_label(action)
    },
  )
}

///|
/// The name of a project and its path in one line.
fn project_line(project : @app.Project) -> @html.Html {
  @html.span(style=["display:flex;gap:0.5rem;min-width:0"], [
    @html.span(
      class="mc-cut",
      style=[
        "flex:0 1 auto;max-width:60%;font-size:0.75rem;line-height:1.125rem;font-weight:500",
      ],
      project.title.to_string(),
    ),
    short_path(project.path),
  ])
}

///|
/// The name, position badge, missing-folder badge (when absent), and path of one
/// peer workspace for the command palette.
fn workspace_lines(workspace : @app.Workspace) -> @html.Html {
  let missing_badge = match workspace.folder {
    Missing =>
      @html.span(
        class="mc-warning",
        style=["flex:none;font-size:0.6875rem;font-weight:500"],
        folder_not_found,
      )
    Present => @html.nothing
  }
  let pos_class = match workspace.position {
    OnLine(..) | Unborn(..) => "mc-tree-glyph mc-glyph-branch"
    Detached(..) => "mc-tree-glyph mc-glyph-warn"
    Unversioned => "mc-tree-glyph"
  }
  @html.span(
    style=["display:flex;flex-direction:column;gap:0.125rem;min-width:0"],
    [
      @html.span(
        style=["display:flex;align-items:center;gap:0.45rem;min-width:0"],
        [
          @html.span(
            class=pos_class,
            @assets.position_icon(workspace.position, size=Md),
          ),
          @html.span(
            class="mc-cut",
            style=["flex:0 1 auto;font-weight:500"],
            workspace_primary_label(workspace),
          ),
          @html.span(
            class="mc-cut",
            style=[
              "flex:0 2 auto;font-family:var(--mc-mono);font-size:0.75rem;color:var(--rui-muted-foreground)",
            ],
            workspace.name.to_string(),
          ),
          missing_badge,
        ],
      ),
      short_path(workspace.path),
    ],
  )
}
