///|
/// The single invariant top bar of the adaptive shell.
fn shell_top_bar(
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
) -> @html.Html {
  let back_btn = @rui.button(
    variant=Ghost,
    size=IconSm,
    title="\{Action::NavigateBack.title()} (\{Shortcut::GoBack.text(mac~)})",
    attrs=action_attrs(NavigateBack, model)
      .aria_label(Action::NavigateBack.title())
      .aria_keyshortcuts(Shortcut::GoBack.aria(mac~)),
    on_click=emit(ActionChosen(NavigateBack)),
    @assets.decorative_icon(ChevronLeft),
  )
  let fwd_btn = @rui.button(
    variant=Ghost,
    size=IconSm,
    title="\{Action::NavigateForward.title()} (\{Shortcut::GoForward.text(mac~)})",
    attrs=action_attrs(NavigateForward, model)
      .aria_label(Action::NavigateForward.title())
      .aria_keyshortcuts(Shortcut::GoForward.aria(mac~)),
    on_click=emit(ActionChosen(NavigateForward)),
    @assets.decorative_icon(ChevronRight),
  )
  let sidebar_toggle = match model.primary_sidebar {
    Shown => @html.nothing
    Hidden =>
      @html.span(
        class="mc-hidden-primary-sidebar",
        primary_sidebar_button(Shown, emit, mac~),
      )
  }
  let perspectives = if model.has_perspectives() {
    @html.div(
      class="mc-persp-switch",
      attrs=@html.Attrs::build()
        .role("tablist")
        .aria_label("Activity perspective"),
      [
        perspective_button(Plan, "1", model, emit, mac~),
        perspective_button(Build, "2", model, emit, mac~),
        perspective_button(Review, "3", model, emit, mac~),
        perspective_button(Knowledge, "4", model, emit, mac~),
      ],
    )
  } else {
    @html.nothing
  }
  let find_btn = match model.primary_sidebar {
    Shown => @html.nothing
    Hidden =>
      @rui.button(
        variant=Ghost,
        size=Sm,
        title="Find… (\{Shortcut::OpenPalette.text(mac~)})",
        attrs=@html.Attrs::build().aria_keyshortcuts(
          Shortcut::OpenPalette.aria(mac~),
        ),
        on_click=emit(PaletteOpened),
        [@assets.decorative_icon(Search), @html.span("Find…")],
      )
  }
  let appearance_glyph : @assets.Icon = match model.appearance {
    System => Monitor
    Light => Sun
    Dark => Moon
  }
  let appearance_btn = @rui.button(
    variant=Ghost,
    size=IconSm,
    title="Appearance: \{model.appearance.label()} (click for \{model.appearance.next().label()})",
    attrs=@html.Attrs::build().aria_label(
      "Cycle appearance (current: \{model.appearance.label()})",
    ),
    on_click=emit(AppearanceCycled),
    @assets.decorative_icon(appearance_glyph),
  )
  let settings_btn = @rui.button(
    variant=Ghost,
    size=Sm,
    title=Action::OpenSettings.title(),
    attrs=action_attrs(OpenSettings, model).aria_label(
      Action::OpenSettings.title(),
    ),
    on_click=emit(ActionChosen(OpenSettings)),
    [
      @assets.decorative_icon(Settings),
      @html.span(class="mc-settings-label", "Settings"),
    ],
  )
  let crumb = match model.open_project() {
    Some(project) => {
      let live_grade_chip : @html.Html = if model.has_perspectives() {
        match model.active_live_sdlc() {
          Some(sdlc) if !sdlc.evaluations.is_empty() =>
            @html.span(
              class=live_grade_class(sdlc.rollup_grade),
              title="Workspace rollup scorecard: Grade \{sdlc.rollup_grade} (\{sdlc.rollup_score}/100)",
              sdlc.rollup_grade,
            )
          _ => @html.nothing
        }
      } else {
        @html.nothing
      }
      let title_text = project.title.to_string()
      let workspace_pill = match model.active_workspace_value() {
        Some(active_ws) => {
          let pill_glyph_class = match active_ws.position {
            OnLine(..) | Unborn(..) => "mc-tree-glyph mc-glyph-branch"
            Detached(..) => "mc-tree-glyph mc-glyph-warn"
            Unversioned => "mc-tree-glyph"
          }
          @html.span(
            class="mc-ws-pill",
            title="Active workspace: \{active_ws.name} — \{active_ws.path}",
            [
              @html.span(
                class=pill_glyph_class,
                @assets.position_icon(active_ws.position, size=Sm),
              ),
              @html.span(class="mc-cut", workspace_primary_label(active_ws)),
            ],
          )
        }
        None => @html.nothing
      }
      @rui.button(
        variant=Ghost,
        size=Sm,
        title="Switch project or workspace (\{Shortcut::OpenPalette.text(mac~)})",
        attrs=@html.Attrs::build().aria_label(
          "Switch project or workspace \{title_text}",
        ),
        on_click=emit(PaletteOpened),
        style=[
          "display:flex;flex:0 1 auto;flex-shrink:1;align-items:center;gap:0.45rem;min-width:0;max-width:100%;overflow:hidden;padding-inline:0.45rem",
        ],
        [
          @html.span(
            class="mc-cut",
            style=[
              "flex:0 1 auto;min-width:0;font-size:0.8125rem;font-weight:600;color:var(--rui-foreground)",
            ],
            title_text,
          ),
          workspace_pill,
          live_grade_chip,
        ],
      )
    }
    None => @html.nothing
  }
  @html.header(class="mc-shell-bar", [
    @html.div(class="mc-shell-bar-left", [
      sidebar_toggle, back_btn, fwd_btn, crumb,
    ]),
    @html.div(class="mc-shell-bar-persp", perspectives),
    @html.div(class="mc-shell-bar-right", [
      find_btn, appearance_btn, settings_btn,
    ]),
  ])
}

///|
fn perspective_button(
  perspective : Perspective,
  key : String,
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
) -> @html.Html {
  let action = Action::SetPerspective(perspective)
  let active = model.perspective == perspective
  @html.button(
    id=perspective.tab_id(),
    class=if active { "mc-persp-btn active" } else { "mc-persp-btn" },
    attrs=action_attrs(action, model)
      .role("tab")
      .aria_selected(active.to_string())
      .aria_controls(perspective_panel_id)
      .tabindex(if active { 0 } else { -1 })
      .aria_label(action.title())
      .aria_keyshortcuts(Shortcut::SwitchPerspective(perspective).aria(mac~))
      .on_keydown(event => {
        guard !event.is_composing() &&
          !event.ctrl_key() &&
          !event.alt_key() &&
          !event.meta_key() &&
          !event.shift_key() else {
          @cmd.none
        }
        match perspective.move_tab(event.key()) {
          Some(next) => {
            event.prevent_default()
            emit(PerspectiveTabMoved(next))
          }
          None => @cmd.none
        }
      }),
    on_click=emit(ActionChosen(action)),
    [
      @html.span(perspective.label()),
      @html.span(
        class="mc-persp-key",
        attrs=@html.Attrs::build().aria_hidden("true"),
        key,
      ),
    ],
  )
}

///|
/// Plain-English description of why a repository store is unavailable.
fn unavailable_reason_label(reason : @app.UnavailableReason) -> String {
  match reason {
    StoreMissing => "The repository store was not found on disk."
    BackendNotKnown(backend) =>
      "This build does not know the workspace backend '\{backend}'."
    ToolMissing => "The required VCS tool is not installed or not on PATH."
    TimedOut => "Inspecting the repository timed out."
    Failed(message) => message
  }
}

///|
/// Guided state shown when a repository project has zero attached workspaces (`Empty`).
fn empty_workspace_view(
  project : @app.Project,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let remove = Action::RemoveProject(project)
  let command_hint = if project.backend == @app.BackendId::git() {
    "git worktree add ../\{project.name}-worktree <branch>"
  } else {
    "Attach a checkout to this repository."
  }
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:2rem 1.5rem;display:flex;justify-content:center;align-items:flex-start",
    ],
    [
      @html.div(
        class="mc-surface-card",
        style=[
          "max-width:36rem;width:100%;padding:1.5rem;display:flex;flex-direction:column;gap:0.875rem",
        ],
        [
          main_title(project.title.to_string()),
          @html.p(
            style=[text_style, "font-family:var(--mc-mono);font-size:0.75rem"],
            project.path,
          ),
          @html.p(
            style=[text_style],
            "This repository has no attached workspaces yet. Add an existing checkout folder or create a new Git worktree to open Plan, Build, Review, and Knowledge perspectives.",
          ),
          code_viewer(
            command_hint,
            lang=Shell,
            label="Git worktree creation command",
            copy_id="mc-copy-worktree-cmd",
            word_wrap=model.word_wrap,
            on_toggle_wrap=emit(WordWrapToggled),
            emit,
            compact=true,
          ),
          @html.div(style=["display:flex;gap:0.5rem;flex-wrap:wrap"], [
            @rui.button(
              size=Sm,
              attrs=action_attrs(AddProject, model),
              on_click=emit(ActionChosen(AddProject)),
              Action::AddProject.title(),
            ),
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=action_attrs(remove, model),
              on_click=emit(ActionChosen(remove)),
              remove.title(),
            ),
          ]),
        ],
      ),
    ],
  )
}

///|
/// Guided state shown when a repository store is unavailable (`Unavailable`).
fn unavailable_workspace_view(
  project : @app.Project,
  reason : @app.UnavailableReason,
  remembered : ReadOnlyArray[@app.RememberedWorkspace],
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let remove = Action::RemoveProject(project)
  let remembered_list = if remembered.is_empty() {
    @html.nothing
  } else {
    @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
      @html.span(class="mc-kicker", "Remembered workspaces"),
      @html.fragment(
        remembered
        .iter()
        .map(ws => {
          @html.div(
            style=[
              "display:flex;flex-direction:column;gap:0.125rem;padding:0.5rem 0.625rem;border:1px solid var(--rui-border);border-radius:0.45rem",
            ],
            [
              @html.strong(style=["font-size:0.8125rem"], ws.name.to_string()),
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.75rem;color:var(--rui-muted-foreground)",
                ],
                ws.path,
              ),
            ],
          )
        })
        .to_array(),
      ),
    ])
  }
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:2rem 1.5rem;display:flex;justify-content:center;align-items:flex-start",
    ],
    [
      @html.div(
        class="mc-surface-card",
        style=[
          "max-width:36rem;width:100%;padding:1.5rem;display:flex;flex-direction:column;gap:0.875rem",
        ],
        [
          main_title(project.title.to_string()),
          @html.p(
            class="mc-warning",
            style=["margin:0;font-size:0.875rem;font-weight:600"],
            "Workspaces unavailable",
          ),
          @html.p(style=[text_style], unavailable_reason_label(reason)),
          @html.p(
            style=[text_style, "font-family:var(--mc-mono);font-size:0.75rem"],
            project.path,
          ),
          remembered_list,
          @html.div(style=["display:flex;gap:0.5rem;flex-wrap:wrap"], [
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=action_attrs(remove, model),
              on_click=emit(ActionChosen(remove)),
              remove.title(),
            ),
          ]),
        ],
      ),
    ],
  )
}

///|
/// The adaptive shell canvas for an open live `@app.Project`.
fn shell_project_view(
  project : @app.Project,
  model : Model,
  emit : @cmd.Emit[Msg],
  perspective_toggle~ : @html.Html,
  perspective_body~ : @html.Html,
) -> @html.Html {
  match model.open_workspaces() {
    Some(Ready(Empty)) => return empty_workspace_view(project, model, emit)
    Some(Ready(Unavailable(reason~, remembered~))) =>
      return unavailable_workspace_view(
        project, reason, remembered, model, emit,
      )
    Some(Failed(message)) =>
      return unavailable_workspace_view(
        project,
        Failed(message),
        [],
        model,
        emit,
      )
    None | Some(Loading) | Some(Ready(Populated(_))) => ()
  }
  let ws = model.active_mockup()
  let active_ws = model.active_workspace_value()
  let display_path = match active_ws {
    Some(live) => live.path
    None => project.path
  }
  let effective_folder = match active_ws {
    Some(live) => live.folder
    None => project.folder
  }
  let remove = Action::RemoveProject(project)
  let missing = match effective_folder {
    Missing =>
      @html.p(
        class="mc-warning",
        style=["margin:0;font-size:0.8125rem;line-height:1.25rem"],
        [
          @html.span(style=["font-weight:600"], folder_not_found),
          @html.span(
            ". Put the folder back at this path, or remove the project from the list.",
          ),
        ],
      )
    Present => @html.nothing
  }
  let project_strip = @html.div(class="mc-project-strip", [
    @html.div(
      style=[
        "display:flex;flex-direction:column;gap:0.125rem;min-width:0;flex:1",
      ],
      [
        @html.div(
          style=["display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap"],
          [
            main_title(project.title.to_string()),
            match active_ws {
              Some(live) => {
                let pill_glyph_class = match live.position {
                  OnLine(..) | Unborn(..) => "mc-tree-glyph mc-glyph-branch"
                  Detached(..) => "mc-tree-glyph mc-glyph-warn"
                  Unversioned => "mc-tree-glyph"
                }
                @html.span(
                  class="mc-ws-pill",
                  title="Active workspace: \{live.name} — \{live.path}",
                  [
                    @html.span(
                      class=pill_glyph_class,
                      @assets.position_icon(live.position, size=Sm),
                    ),
                    @html.span(class="mc-cut", workspace_primary_label(live)),
                  ],
                )
              }
              None => @html.nothing
            },
            match model.active_live_sdlc() {
              Some(sdlc) =>
                @html.fragment([
                  if !sdlc.evaluations.is_empty() {
                    @html.span(
                      class=live_grade_class(sdlc.rollup_grade),
                      title="Workspace rollup scorecard",
                      "Grade \{sdlc.rollup_grade} · \{sdlc.rollup_score}",
                    )
                  } else {
                    @html.nothing
                  },
                  @html.span(
                    class="mc-pill-brand",
                    live_preset_title(sdlc.workflow.preset),
                  ),
                  @html.span(
                    class="mc-pill-warn",
                    "Floor >= \{sdlc.workflow.min_scorecard}",
                  ),
                ])
              None => @html.nothing
            },
          ],
        ),
        match project.caption {
          Some(caption) =>
            @html.p(
              style=[text_style, "font-size:0.8125rem"],
              caption.to_string(),
            )
          None => @html.nothing
        },
        @html.p(
          style=[
            text_style, "font-family:var(--mc-mono);font-size:0.75rem;overflow-wrap:anywhere;white-space:pre-wrap",
          ],
          display_path,
        ),
        missing,
      ],
    ),
    @html.div(
      style=[
        "display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap;flex:none",
      ],
      Map([
        ("view-toggle", perspective_toggle),
        (
          remove.id().key(),
          @rui.button(
            variant=Outline,
            size=Sm,
            attrs=action_attrs(remove, model),
            on_click=emit(ActionChosen(remove)),
            remove.title(),
          ),
        ),
      ]),
    ),
  ])
  let (inspector, inspector_open) : (@html.Html, Bool) = if model.perspective !=
    Review &&
    model.perspective != Knowledge {
    match (model.live_inspector_item_id(), model.active_live_intent()) {
      (Some(item_id), Some(intent)) if intent.items
        .iter()
        .any(item => item.id == item_id) =>
        (live_change_inspector(model, intent, item_id, emit), true)
      _ =>
        if ws.inspector_open() {
          (floating_inspector(model, ws, emit), true)
        } else {
          (@html.nothing, false)
        }
    }
  } else {
    (@html.nothing, false)
  }
  let stage_cls = if inspector_open && model.inspector_dock is Pinned {
    "mc-perspective-stage inspector-pinned"
  } else {
    "mc-perspective-stage"
  }
  @html.div(
    style=[
      "display:flex;flex-direction:column;flex:1;min-width:0;min-height:0;overflow:hidden",
    ],
    [
      project_strip,
      @html.div(
        id=perspective_panel_id,
        class=stage_cls,
        attrs=@html.Attrs::build()
          .role("tabpanel")
          .aria_labelledby(model.perspective.tab_id()),
        [perspective_body, inspector],
      ),
    ],
  )
}

///|
fn inspector_pin_button(pinned : Bool, emit : @cmd.Emit[Msg]) -> @html.Html {
  let label = if pinned {
    "Unpin inspector to floating sheet"
  } else {
    "Pin inspector to sidebar"
  }
  @rui.button(
    id="mc-inspector-pin",
    variant=Ghost,
    size=IconSm,
    class=if pinned {
      "mc-inspector-pin-btn active"
    } else {
      "mc-inspector-pin-btn"
    },
    title=label,
    attrs=@html.Attrs::build()
      .aria_label(label)
      .aria_pressed(pinned.to_string()),
    on_click=emit(InspectorDockToggled),
    @assets.decorative_icon(Pin, size=Sm),
  )
}

///|
/// On-demand floating or pinned Gate Inspector shown in Plan and Build perspectives.
fn floating_inspector(
  model : Model,
  ws : MockupWorkspace,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard ws.selected() is Some(item) else { @html.nothing }
  let stage = ws.stage_spec(item.stage)
  let eval = ws.evaluate_gates(item)
  let all_passed = eval.all_passed()
  let pinned = model.inspector_dock is Pinned
  @html.aside(
    class=if pinned { "mc-float-sheet pinned" } else { "mc-float-sheet" },
    attrs=@html.Attrs::build()
      .aria_label("Transition gate inspector")
      .data_set("pinned", pinned.to_string()),
    [
      @html.div(
        style=[
          "padding:0.75rem 0.875rem;border-bottom:1px solid var(--rui-border);display:flex;justify-content:space-between;align-items:flex-start;gap:0.5rem",
        ],
        [
          @html.div(style=["display:flex;flex-direction:column;gap:0.25rem"], [
            @html.div(style=["display:flex;align-items:center;gap:0.375rem"], [
              @html.span(
                class=grade_class(item.grade()),
                "Grade \{item.grade().label()} · \{item.score.value()}",
              ),
              @html.span(
                style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
                stage.id.label(),
              ),
            ]),
            @html.strong(style=["font-size:0.875rem"], item.title),
          ]),
          @html.div(
            style=[
              "display:inline-flex;align-items:center;gap:0.2rem;flex:none",
            ],
            [
              inspector_pin_button(pinned, emit),
              @rui.button(
                variant=Ghost,
                size=IconSm,
                attrs=@html.Attrs::build().aria_label("Close gate inspector"),
                on_click=emit(CloseInspector),
                @assets.decorative_icon(Close),
              ),
            ],
          ),
        ],
      ),
      @html.div(
        style=[
          "flex:1;overflow:auto;padding:0.75rem 0.875rem;display:flex;flex-direction:column;gap:0.75rem",
        ],
        [
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.625rem 0.75rem;font-size:0.75rem;display:flex;flex-direction:column;gap:0.25rem",
            ],
            [
              @html.div(
                "Required In: \{stage.inputs.iter().to_array().join(" · ")}",
              ),
              @html.div(
                "Expected Out: \{stage.outputs.iter().to_array().join(" · ")}",
              ),
            ],
          ),
          @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
            @html.span(
              class="mc-kicker",
              match eval.target {
                Some(next) => "Transition Gates -> \{next.label()}"
                None => "Terminal State"
              },
            ),
            @html.fragment(
              eval.checks
              .iter()
              .map(check => {
                @html.div(
                  class=if check.passed {
                    "mc-gate-row pass"
                  } else {
                    "mc-gate-row fail"
                  },
                  [
                    @html.strong(
                      style=[
                        "color:\{if check.passed { "var(--mc-good-fg)" } else { "var(--mc-wait-fg)" }}",
                      ],
                      if check.passed {
                        "✓"
                      } else {
                        "!"
                      },
                    ),
                    @html.div(
                      style=["display:flex;flex-direction:column;gap:0.125rem"],
                      [
                        @html.span(check.label),
                        @html.span(
                          style=[
                            "font-size:0.625rem;color:var(--rui-muted-foreground)",
                          ],
                          check.source.label(),
                        ),
                      ],
                    ),
                  ],
                )
              })
              .to_array(),
            ),
          ]),
        ],
      ),
      @html.div(
        style=[
          "padding:0.75rem 0.875rem;border-top:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @rui.button(
            variant=Outline,
            size=Sm,
            on_click=emit(ActionChosen(SetPerspective(Review))),
            "Open Reading & Review Packet ->",
          ),
          if !all_passed && eval.target is Some(_) {
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(ResolveOpenGates(item.id)),
              "Simulate Resolving Open Gates",
            )
          } else {
            @html.nothing
          },
          @html.div(style=["display:flex;gap:0.5rem"], [
            match stage.back {
              Some(prev) =>
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  style=["flex:1"],
                  on_click=emit(SendBackWorkflowItem(item.id)),
                  "<- \{prev.label()}",
                )
              None => @html.nothing
            },
            match eval.target {
              Some(next) =>
                @rui.button(
                  size=Sm,
                  style=["flex:1.4"],
                  attrs=enabled_attrs(all_passed),
                  on_click=emit(AdvanceWorkflowItem(item.id)),
                  "Advance -> \{next.label()}",
                )
              None => @html.nothing
            },
          ]),
        ],
      ),
    ],
  )
}

///|
/// On-demand floating Change & Gate Inspector sheet for live OpenSpec changes in
/// `Plan` and `Build` perspectives (live-change-navigation: UI-2).
fn live_change_inspector(
  model : Model,
  intent : @app.WorkspaceIntent,
  selected_id : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard intent.items.iter().find_first(item => item.id == selected_id)
    is Some(item) else {
    return @html.nothing
  }
  let eval = live_eval_for(model.active_live_sdlc(), item.id)
  let stage_label = live_stage_of(item.stage).label()
  let (status_text, status_color) = live_status_label(item.status)
  let grade_pill = match eval {
    Some(ev) =>
      @html.span(
        class=live_grade_class(ev.grade),
        "Grade \{ev.grade} · \{ev.score}",
      )
    None => @html.span(class="mc-pill-good", "Live")
  }
  let artifact_buttons : Array[@html.Html] = []
  for idx = 0; idx < item.packet.documents.length(); idx = idx + 1 {
    let doc = item.packet.documents[idx]
    let (role_mod, chip_label) = match doc.role {
      Proposal => ("role-proposal", "Intent")
      Design => ("role-design", "Arch")
      SpecDelta => {
        let n = doc.requirements.length()
        ("role-spec", if n > 0 { "Spec · \{n}" } else { "Spec" })
      }
      MainSpec => {
        let n = doc.requirements.length()
        ("role-spec", if n > 0 { "\{n} req" } else { "Spec" })
      }
      Tasks => {
        let total = doc.tasks.length()
        if total > 0 {
          let done = doc.tasks.iter().filter(t => t.completed).count()
          (
            if done == total {
              "role-tasks-done"
            } else {
              "role-tasks"
            },
            "\{done}/\{total}",
          )
        } else {
          ("role-tasks", "Checklist")
        }
      }
      Custom(_) => ("role-custom", "Doc")
    }
    let clean_summary = doc.summary
      .trim()
      .to_owned()
      .replace_all(old="`", new="")
      .replace_all(old="**", new="")
    artifact_buttons.push(
      @html.button(
        type_="button",
        class="mc-out-item mc-packet-item \{role_mod}",
        style=["text-align:left;cursor:pointer"],
        on_click=emit(LivePacketOpened(item.id, idx)),
        [
          @html.span(class="mc-out-num \{role_mod}", "\{doc.step}"),
          @html.span(class="mc-out-body", [
            @html.span(class="mc-out-top", [
              @html.span(class="mc-cut mc-out-title", doc.title),
              @html.span(class="mc-doc-role-chip \{role_mod}", chip_label),
            ]),
            @html.span(class="mc-cut mc-out-meta-mono", doc.path),
            if !clean_summary.is_empty() {
              @html.span(class="mc-cut mc-out-meta", clean_summary)
            } else {
              @html.nothing
            },
          ]),
        ],
      ),
    )
  }
  let gates_section = match eval {
    Some(ev) => {
      let gate_rows = ev.gates
        .iter()
        .map(gate => {
          @html.div(
            class=if gate.passed {
              "mc-gate-row pass"
            } else {
              "mc-gate-row fail"
            },
            [
              @html.strong(
                style=[
                  "color:\{if gate.passed { "var(--mc-good-fg)" } else { "var(--mc-wait-fg)" }}",
                ],
                if gate.passed {
                  "✓"
                } else {
                  "!"
                },
              ),
              @html.div(
                style=[
                  "display:flex;flex-direction:column;gap:0.125rem;min-width:0",
                ],
                [
                  @html.span(gate.name),
                  @html.span(
                    style=[
                      "font-size:0.6875rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
                    ],
                    if gate.detail.is_empty() {
                      gate.source
                    } else {
                      "\{gate.source} · \{gate.detail}"
                    },
                  ),
                ],
              ),
            ],
          )
        })
        .to_array()
      let finding_rows : Array[@html.Html] = []
      for doc_score in ev.documents {
        for f in doc_score.findings {
          if (f.severity == "warning" || f.severity == "error") &&
            finding_rows.length() < 4 {
            finding_rows.push(
              @html.div(class="mc-gate-row fail", [
                @html.strong(style=["color:var(--mc-wait-fg)"], "!"),
                @html.div(
                  style=[
                    "display:flex;flex-direction:column;gap:0.125rem;min-width:0",
                  ],
                  [
                    @html.span(f.message),
                    @html.span(
                      style=[
                        "font-size:0.6875rem;font-family:var(--mc-mono);color:var(--rui-muted-foreground)",
                      ],
                      f.document_path.unwrap_or(doc_score.document_path),
                    ),
                  ],
                ),
              ]),
            )
          }
        }
      }
      @html.div(style=["display:flex;flex-direction:column;gap:0.5rem"], [
        @html.span(
          class="mc-kicker",
          match ev.next_stage {
            Some(next) => "Rego Transition Gates -> \{next}"
            None => "Rego Transition Gates"
          },
        ),
        @html.fragment(gate_rows),
        if finding_rows.is_empty() {
          @html.nothing
        } else {
          @html.div(style=["display:flex;flex-direction:column;gap:0.35rem"], [
            @html.span(class="mc-kicker", "Top Scorecard Findings"),
            @html.fragment(finding_rows),
          ])
        },
      ])
    }
    None => @html.nothing
  }
  let pinned = model.inspector_dock is Pinned
  @html.aside(
    id="mc-live-change-inspector",
    class=if pinned { "mc-float-sheet pinned" } else { "mc-float-sheet" },
    attrs=@html.Attrs::build()
      .aria_label("Change and gate inspector")
      .data_set("pinned", pinned.to_string()),
    [
      @html.div(
        style=[
          "padding:0.75rem 0.875rem;border-bottom:1px solid var(--rui-border);display:flex;justify-content:space-between;align-items:flex-start;gap:0.5rem",
        ],
        [
          @html.div(
            style=[
              "display:flex;flex-direction:column;gap:0.25rem;min-width:0;flex:1",
            ],
            [
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.375rem;flex-wrap:wrap",
                ],
                [
                  grade_pill,
                  @html.span(
                    style=[
                      "font-size:0.6875rem;color:var(--rui-muted-foreground)",
                    ],
                    stage_label,
                  ),
                  @html.span(
                    style=[
                      "font-size:0.6875rem;font-weight:600;color:\{status_color}",
                    ],
                    status_text,
                  ),
                ],
              ),
              @html.strong(style=["font-size:0.875rem"], item.title),
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
                ],
                item.slug,
              ),
            ],
          ),
          @html.div(
            style=[
              "display:inline-flex;align-items:center;gap:0.2rem;flex:none",
            ],
            [
              inspector_pin_button(pinned, emit),
              @rui.button(
                variant=Ghost,
                size=IconSm,
                attrs=@html.Attrs::build().aria_label("Close change inspector"),
                on_click=emit(CloseLiveInspector),
                @assets.decorative_icon(Close),
              ),
            ],
          ),
        ],
      ),
      @html.div(
        style=[
          "flex:1;overflow:auto;padding:0.75rem 0.875rem;display:flex;flex-direction:column;gap:0.75rem",
        ],
        [
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.625rem 0.75rem;font-size:0.75rem;display:flex;flex-direction:column;gap:0.25rem",
            ],
            [
              @html.div(
                if item.task_progress.total > 0 {
                  "Tasks: \{item.task_progress.completed}/\{item.task_progress.total} complete"
                } else {
                  "Artifacts: \{item.packet.documents.length()} document(s)"
                },
              ),
              @html.div(
                style=[
                  "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
                ],
                item.origin_path,
              ),
            ],
          ),
          @html.div(style=["display:flex;flex-direction:column;gap:0.35rem"], [
            @html.span(
              class="mc-kicker",
              "Reading Packet (\{item.packet.documents.length()})",
            ),
            if artifact_buttons.is_empty() {
              @html.p(
                style=[
                  "margin:0;font-size:0.75rem;color:var(--rui-muted-foreground)",
                ],
                "No reading-packet artifacts found for this change yet.",
              )
            } else {
              @html.div(
                style=["display:flex;flex-direction:column;gap:0.25rem"],
                artifact_buttons,
              )
            },
          ]),
          gates_section,
        ],
      ),
      @html.div(
        style=[
          "padding:0.75rem 0.875rem;border-top:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @rui.button(
            size=Sm,
            on_click=emit(LivePacketOpened(item.id, 0)),
            "Open Reading & Review Packet →",
          ),
        ],
      ),
    ],
  )
}
