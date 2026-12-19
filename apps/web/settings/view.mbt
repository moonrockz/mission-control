// Full-page Settings overlay with Project Workflow Presets, interactive
// Workflow Creation Studio preview, and Appearance controls.

///|
/// Renders the full-page Settings overlay for the active section tab.
pub fn overlay(
  model : Model,
  tab : SettingsTab,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let has_project = model.open_project() is Some(_)
  let project_name = match model.open_project() {
    Some(project) => project.title.to_string()
    None => "No open project"
  }
  let ws = model.active_mockup()
  let rail_item = (target : SettingsTab, label : String, badge : String) => {
    let active = tab == target
    @html.button(
      class=if active { "mc-set-nav active" } else { "mc-set-nav" },
      attrs=if active {
        @html.Attrs::build().aria_current("page")
      } else {
        @html.Attrs::build()
      },
      on_click=emit(SettingsTabChosen(target)),
      [
        @html.span(label),
        if badge.is_empty() {
          @html.nothing
        } else {
          @html.span(
            style=["font-family:var(--mc-mono);font-size:0.625rem"],
            badge,
          )
        },
      ],
    )
  }
  let mounts_badge = match model.active_workspace_value() {
    None => "—"
    Some(active_ws) =>
      match model.sources_load(active_ws.id) {
        Ready(loaded) => {
          let n = loaded.sources.length()
          if n == 1 {
            "1 source"
          } else {
            "\{n} sources"
          }
        }
        Loading => "Loading…"
        Failed(_) => "Error"
        Idle => "—"
      }
  }
  let attest_badge = match model.governance().attestations {
    GovReady(reply) => "\{reply.items.length()}"
    GovLoading => "Loading…"
    GovFailed(_) => "Error"
    GovIdle => "SSH"
  }
  let flags_badge = match model.governance().flags {
    GovReady(reply) => "\{reply.flags.length()}"
    GovLoading => "Loading…"
    GovFailed(_) => "Error"
    GovIdle => "Flags"
  }
  let body = match tab {
    ClaudeCode => claude_settings_tab(model.claude, emit)
    Workflow =>
      settings_workflow_tab(
        project_name,
        has_project~,
        ws,
        word_wrap=model.word_wrap,
        emit,
      )
    Studio =>
      settings_studio_tab(
        project_name,
        has_project~,
        ws,
        word_wrap=model.word_wrap,
        live_intent=model.active_live_intent(),
        emit,
      )
    Attestations =>
      settings_attestations_tab(model, project_name, has_project~, emit)
    FeatureFlags =>
      settings_feature_flags_tab(model, project_name, has_project~, emit)
    Appearance => settings_appearance_tab(model, emit)
    Dictionary => settings_dictionary_tab(model, emit)
    Reading => settings_reading_tab(model, emit)
    Mounts => settings_mounts_tab(model, emit)
    Adapters | Scorecards | Perspectives =>
      settings_summary_tab(tab, project_name, ws)
  }
  @html.div(
    class="mc-settings-page",
    attrs=@html.Attrs::build().role("region").aria_label("Settings"),
    [
      @html.nav(
        class="mc-settings-rail",
        attrs=@html.Attrs::build().aria_label("Settings sections"),
        [
          @html.div(class="mc-settings-back-wrap", [
            nav_back_link(
              id=settings_back_id,
              "Back to Workspace",
              on_click=emit(CloseSettings),
            ),
          ]),
          @html.span(class="mc-kicker", "Project · \{project_name}"),
          rail_item(Workflow, "SDLC Workflow", "Presets"),
          rail_item(Studio, "Workflow Studio", "diagrams"),
          rail_item(Adapters, "Intent & SDD", "OpenSpec"),
          rail_item(
            Scorecards,
            "Scorecards & Rego",
            ">=\{ws.min_scorecard().value()}",
          ),
          rail_item(Attestations, "Attestations", attest_badge),
          rail_item(FeatureFlags, "Feature Flags", flags_badge),
          rail_item(Mounts, "Mounts & Workspaces", mounts_badge),
          @html.span(
            class="mc-kicker",
            style=["margin-top:0.75rem"],
            "Application",
          ),
          rail_item(
            Appearance,
            "Appearance & Layout",
            model.color_scheme.label(),
          ),
          rail_item(ClaudeCode, "Claude Code", ""),
          rail_item(
            Dictionary,
            "Data Dictionary",
            if model.show_intrinsic_concepts() {
              "Intrinsic on"
            } else {
              "Intrinsic off"
            },
          ),
          rail_item(
            Reading,
            "Reading & Narration",
            model.voice_narration.label(),
          ),
          rail_item(Perspectives, "Perspectives & Keys", "1–8"),
          @html.span(
            class="mc-kicker",
            style=["margin-top:0.75rem"],
            "Configuration Files",
          ),
          @html.button(
            id="mc-settings-open-config-editor",
            type_="button",
            class="mc-set-nav",
            on_click=emit(
              ActionChosen(
                OpenConfigEditor(
                  if model.active_workspace_ref() is Some(_) {
                    Project
                  } else {
                    User
                  },
                ),
              ),
            ),
            [
              @html.span("Open Config Editor"),
              @html.span(
                style=["font-family:var(--mc-mono);font-size:0.625rem"],
                "TOML ↗",
              ),
            ],
          ),
          settings_build_identity(model.build),
        ],
      ),
      @html.div(
        class="mc-settings-main",
        Map([
          ("settings-notice", settings_notice(model.notice, emit)),
          (
            match tab {
              Workflow => "settings-workflow"
              Studio => "settings-studio"
              Adapters => "settings-adapters"
              Scorecards => "settings-scorecards"
              Attestations => "settings-attestations"
              FeatureFlags => "settings-feature-flags"
              Mounts => "settings-mounts"
              Appearance => "settings-appearance"
              Dictionary => "settings-dictionary"
              Reading => "settings-reading"
              Perspectives => "settings-perspectives"
              ClaudeCode => "settings-claude"
            },
            body,
          ),
        ]),
      ),
    ],
  )
}

///|
/// Renders the running build's version, channel, and fast-track number/commit
/// inside the Settings rail for problem reports.
fn settings_build_identity(build : @contracts.BuildIdentity) -> @html.Html {
  let row = (label : String, value : String) => {
    @html.div(
      style=[
        "display:flex;justify-content:space-between;align-items:baseline;gap:0.5rem;font-size:0.75rem;line-height:1.25",
      ],
      [
        @html.span(style=["color:var(--mc-fg-muted)"], label),
        @html.span(
          style=[
            "font-family:var(--mc-mono);color:var(--mc-fg);overflow-wrap:anywhere;text-align:right",
          ],
          value,
        ),
      ],
    )
  }
  let rows : Array[@html.Html] = [
    row("Version", build.version().to_string()),
    row("Channel", build.channel().name()),
  ]
  if build.fast() is Some(fast) {
    rows.push(row("Build", fast.tag()))
    rows.push(row("Number", fast.number().to_string()))
    rows.push(row("Commit", fast.commit()))
  }
  @html.div(
    id="mc-settings-build",
    style=[
      "margin-top:0.75rem;padding:0.625rem 0.75rem;border-top:1px solid var(--mc-border);display:flex;flex-direction:column;gap:0.25rem",
    ],
    attrs=@html.Attrs::build().role("group").aria_label("Build identity"),
    [
      @html.span(class="mc-kicker", style=["margin-bottom:0.125rem"], "Build"),
      ..rows,
    ],
  )
}

///|
/// Renders an active application notice inside the Settings overlay so
/// `save_workspace_workflow` decode failures and other alerts stay visible and
/// dismissible while the workspace behind Settings is `inert`.
fn settings_notice(notice : String?, emit : @cmd.Emit[Msg]) -> @html.Html {
  match notice {
    None => @html.nothing
    Some(text) =>
      @html.div(
        style=[
          "display:flex;align-items:flex-start;gap:0.5rem;margin-bottom:1rem;padding:0.5rem 0.5rem 0.5rem 0.75rem;border:1px solid var(--rui-destructive-border);border-radius:var(--rui-radius);background:var(--rui-destructive-subtle);font-size:0.875rem;line-height:1.25rem;max-width:76rem;width:100%",
        ],
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.span(
            style=[
              "flex:1;min-width:0;padding-block:0.25rem;overflow-wrap:anywhere",
            ],
            text,
          ),
          @rui.button(
            variant=Ghost,
            size=IconSm,
            attrs=@html.Attrs::build().aria_label("Close the message"),
            on_click=emit(NoticeDismissed),
            @assets.decorative_icon(Close),
          ),
        ],
      )
  }
}

///|
fn no_project_settings_notice(has_project : Bool) -> @html.Html {
  if has_project {
    @html.nothing
  } else {
    @html.div(
      class="mc-surface-card",
      style=[
        "padding:0.75rem 1rem;font-size:0.8125rem;color:var(--mc-wait-fg);border-color:var(--mc-wait)",
      ],
      "Open a project to change project workflow settings.",
    )
  }
}

///|
fn settings_workflow_tab(
  project_name : String,
  has_project~ : Bool,
  ws : MockupWorkspace,
  word_wrap~ : WordWrap,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  // A selected workflow that the four presets do not list is the first card,
  // so a save keeps its name (UI-2).
  let preset_cards = WorkflowPreset::choices(ws.preset())
    .iter()
    .map(preset => {
      let selected = ws.preset() == preset
      @html.button(
        class=if selected { "mc-zen-card selected" } else { "mc-zen-card" },
        attrs=enabled_attrs(has_project).aria_pressed(selected.to_string()),
        on_click=emit(PresetChosen(preset)),
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;width:100%",
            ],
            [
              @html.strong(style=["font-size:0.8125rem"], preset.title()),
              @html.span(class="mc-pill-brand", preset.badge()),
            ],
          ),
          @html.div(
            style=[
              "font-size:0.75rem;color:var(--rui-muted-foreground);text-align:left;line-height:1.45",
            ],
            preset.summary(),
          ),
          @html.div(
            style=[
              "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
            ],
            preset.diagram_kind(),
          ),
        ],
      )
    })
    .to_array()
  let floor_buttons = [75, 85, 90]
    .iter()
    .map(score => {
      let locked = !has_project || score < ws.policy_floor().value()
      let active = ws.min_scorecard().value() == score
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=enabled_attrs(!locked).aria_pressed(active.to_string()),
        on_click=emit(MinScorecardChosen(Score::clamped(score))),
        "\{score}",
      )
    })
    .to_array()
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;max-width:76rem;width:100%",
    ],
    [
      no_project_settings_notice(has_project),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
        ],
        [
          @html.div([
            @html.h2(
              style=["margin:0;font-size:1.125rem;font-weight:700"],
              "SDLC Workflow & Canned Defaults — \{project_name}",
            ),
            @html.p(
              style=[text_style, "margin-top:0.25rem"],
              "Select a workflow preset or open Workflow Studio to edit stages and diagram source (local preview state).",
            ),
          ]),
          @rui.button(
            size=Sm,
            on_click=emit(SettingsTabChosen(Studio)),
            "Open Workflow Studio ->",
          ),
        ],
      ),
      @html.div(
        style=[
          "display:grid;grid-template-columns:repeat(auto-fit,minmax(17rem,1fr));gap:0.75rem",
        ],
        preset_cards,
      ),
      @html.div(class="mc-studio-split", style=["min-height:0;flex:0 0 auto"], [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.strong(
              style=["font-size:0.8125rem"],
              "Verify Gate Scorecard Floor",
            ),
            @html.p(
              style=[text_style, "font-size:0.75rem"],
              "Policy Root floor enforces Scorecard >= \{ws.policy_floor().value()} for this preview project.",
            ),
            @html.div(
              class="mc-seg",
              style=["align-self:flex-start"],
              floor_buttons,
            ),
          ],
        ),
        code_viewer(
          ws.config_yaml(),
          lang=Yaml,
          label="Effective project configuration YAML",
          copy_id="mc-copy-config-yaml",
          word_wrap~,
          on_toggle_wrap=emit(WordWrapToggled),
          emit,
        ),
      ]),
    ],
  )
}

///|
fn settings_studio_tab(
  project_name : String,
  has_project~ : Bool,
  ws : MockupWorkspace,
  word_wrap~ : WordWrap,
  live_intent~ : @app.WorkspaceIntent? = None,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let stages = ws.stages()
  let sel_stage = ws.stage_spec(ws.studio_stage())
  let is_bpmn = ws.studio_diagram() == BpmnFlow
  let stage_chips = stages
    .iter()
    .map(st => {
      let active = st.id == sel_stage.id
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=enabled_attrs(has_project).aria_pressed(active.to_string()),
        on_click=emit(StudioStageChosen(st.id)),
        st.id.label(),
      )
    })
    .to_array()
  let extra_toggles = [
      ExtraArtifactInput::ThreatModel,
      DictionaryAudit,
      RunbookSignoff,
    ]
    .iter()
    .map(extra => {
      let active = ws.has_extra_input(sel_stage.id, extra)
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=enabled_attrs(has_project).aria_pressed(active.to_string()),
        on_click=emit(StudioExtraInputToggled(sel_stage.id, extra)),
        if active {
          "✓ \{extra.label()}"
        } else {
          "+ \{extra.label()}"
        },
      )
    })
    .to_array()
  let fmt_btn = (fmt : StudioFormat, label : String) => {
    let active = ws.studio_format() == fmt
    @html.button(
      class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
      attrs=enabled_attrs(has_project).aria_pressed(active.to_string()),
      on_click=emit(StudioFormatChosen(fmt)),
      label,
    )
  }
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;flex:1;min-height:100%;width:100%",
    ],
    [
      no_project_settings_notice(has_project),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
        ],
        [
          @html.div([
            @html.h2(
              style=["margin:0;font-size:1.125rem;font-weight:700"],
              "Workflow Studio — \{project_name}",
            ),
            @html.p(
              style=[text_style, "margin-top:0.25rem"],
              "Inspect and edit stage contracts, security gates, and Mermaid/BPMN/YAML source (moonrockz/diagrams.mbt preview).",
            ),
          ]),
          @html.div(
            style=["display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap"],
            [
              match ws.studio_error() {
                Some(err) =>
                  @html.span(class="mc-pill-warn", "Invalid source · \{err}")
                None =>
                  @html.span(
                    class="mc-pill-good",
                    "Valid workflow · \{stages.length()} states · 0 errors",
                  )
              },
              @rui.button(
                variant=Outline,
                size=Sm,
                attrs=enabled_attrs(has_project).aria_pressed(
                  ws.has_security_gate().to_string(),
                ),
                on_click=emit(ToggleSecurityGate),
                if ws.has_security_gate() {
                  "Remove Security Gate"
                } else {
                  "+ Add Security Gate"
                },
              ),
              @html.div(
                class="mc-seg",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Studio diagram kind"),
                [
                  @html.button(
                    class=if !is_bpmn {
                      "mc-seg-btn active"
                    } else {
                      "mc-seg-btn"
                    },
                    attrs=enabled_attrs(has_project).aria_pressed(
                      (!is_bpmn).to_string(),
                    ),
                    on_click=emit(StudioDiagramChosen(MermaidState)),
                    "Mermaid",
                  ),
                  @html.button(
                    class=if is_bpmn {
                      "mc-seg-btn active"
                    } else {
                      "mc-seg-btn"
                    },
                    attrs=enabled_attrs(has_project).aria_pressed(
                      is_bpmn.to_string(),
                    ),
                    on_click=emit(StudioDiagramChosen(BpmnFlow)),
                    "BPMN 2.0",
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      studio_diagram_card(
        project_name,
        ws,
        is_bpmn~,
        enabled=has_project,
        live_intent~,
        emit,
      ),
      @html.div(class="mc-studio-split", [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.75rem;min-width:0",
          ],
          [
            @html.div(
              style=[
                "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem",
              ],
              [
                @html.strong("State Contract: \{sel_stage.id.label()}"),
                @html.div(class="mc-seg", stage_chips),
              ],
            ),
            @html.div(
              style=["display:flex;flex-direction:column;gap:0.375rem"],
              [
                @html.span(class="mc-kicker", "Required Input Artifacts"),
                @html.div(
                  style=["display:flex;flex-wrap:wrap;gap:0.375rem"],
                  sel_stage.inputs
                  .iter()
                  .map(x => @html.span(class="mc-chip-tag", x))
                  .to_array(),
                ),
                @html.div(
                  style=[
                    "display:flex;flex-wrap:wrap;gap:0.375rem;margin-top:0.25rem",
                  ],
                  extra_toggles,
                ),
              ],
            ),
            @html.div(
              style=["display:flex;flex-direction:column;gap:0.375rem"],
              [
                @html.span(class="mc-kicker", "Expected Output Artifacts"),
                @html.div(
                  style=["display:flex;flex-wrap:wrap;gap:0.375rem"],
                  sel_stage.outputs
                  .iter()
                  .map(x => @html.span(class="mc-chip-tag", x))
                  .to_array(),
                ),
              ],
            ),
          ],
        ),
        @html.div(
          class="mc-surface-card",
          style=[
            "display:flex;flex-direction:column;overflow:hidden;min-width:0",
          ],
          [
            @html.div(
              style=[
                "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem;padding:0.5rem 0.75rem;border-bottom:1px solid var(--rui-border)",
              ],
              [
                @html.span(
                  style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
                  "Editable Diagram Source",
                ),
                @html.div(
                  style=[
                    "display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap",
                  ],
                  [
                    word_wrap_toggle_btn(word_wrap, emit(WordWrapToggled)),
                    @html.div(class="mc-seg", [
                      fmt_btn(Mermaid, "Mermaid"),
                      fmt_btn(BpmnXml, "BPMN XML"),
                      fmt_btn(ArtifactYaml, "Artifact YAML"),
                    ]),
                  ],
                ),
              ],
            ),
            studio_editor_host_view(editable=has_project, word_wrap~),
          ],
        ),
      ]),
    ],
  )
}

///|
fn panel_dock_selector_row(
  role : @state.DockPanelRole,
  title : String,
  subtitle : String,
  current : @app.DockSlot,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let slot_btns = @app.DockSlot::all()
    .iter()
    .map(slot => {
      let active = current == slot
      @html.button(
        id="mc-dock-\{role.wire_name()}-\{slot.wire_name()}",
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(PanelDockSlotChosen(role, slot)),
        slot.short_label(),
      )
    })
    .to_array()
  @html.div(
    style=[
      "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.625rem;padding:0.5rem 0;border-bottom:1px solid var(--rui-border)",
    ],
    [
      @html.div([
        @html.strong(style=["font-size:0.8125rem"], title),
        @html.p(
          style=[text_style, "font-size:0.72rem;margin-top:0.1rem"],
          subtitle,
        ),
      ]),
      @html.div(
        class="mc-seg",
        attrs=@html.Attrs::build()
          .role("group")
          .aria_label("\{title} dock slot"),
        slot_btns,
      ),
    ],
  )
}

///|
fn settings_workbench_layout_card(
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let has_workspace = model.active_workspace_ref() is Some(_)
  let resolved_cfg : @app.WorkspaceUiConfig? = match model.ui_config {
    Ready(cfg) => Some(cfg)
    Idle | Loading | Failed(_) => None
  }
  let provenance_pill = match resolved_cfg {
    Some(cfg) =>
      @html.span(
        class=if cfg.source_kind == Default {
          "mc-chip-tag"
        } else {
          "mc-pill-brand"
        },
        "Active: \{cfg.source_kind.label()}",
      )
    None =>
      match model.ui_config {
        Loading => @html.span(class="mc-chip-tag", "Loading config…")
        Failed(_) => @html.span(class="mc-pill-warn", "Config unavailable")
        Idle | Ready(_) => @html.span(class="mc-chip-tag", "Default")
      }
  }
  let provenance_detail = match resolved_cfg {
    Some(cfg) =>
      match cfg.source_origin {
        Some(origin) =>
          @html.div(
            style=[
              "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
            ],
            "Loaded `[ui.panels]` (nav=\{cfg.panels.navigation.wire_name()}, inspector=\{cfg.panels.inspector.wire_name()}, project=\{cfg.panels.project.wire_name()}) from \{origin.to_string()}",
          )
        None =>
          @html.div(
            style=["font-size:0.72rem;color:var(--rui-muted-foreground)"],
            "Using default 4-slot layout: Navigation Pane (inner left), Inspector (inner right), Secondary Sidebar (outer right).",
          )
      }
    None =>
      match model.ui_config {
        Failed(err) =>
          @html.p(class="mc-warning", style=["margin:0;font-size:0.75rem"], err)
        _ => @html.nothing
      }
  }
  let scope_btns = @app.UiConfigScope::all()
    .iter()
    .map(scope => {
      let active = model.ui_config_scope == scope
      let disabled = scope == LocalProject && !has_workspace
      @html.button(
        id="mc-ui-scope-\{scope.wire_name()}",
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=enabled_attrs(!disabled).aria_pressed(active.to_string()),
        on_click=if disabled {
          @cmd.none
        } else {
          emit(UiConfigScopeChosen(scope))
        },
        scope.label(),
      )
    })
    .to_array()
  let selected_scope_info : @app.UiConfigScopeInfo? = match resolved_cfg {
    Some(cfg) =>
      cfg.scopes.iter().find_first(s => s.scope == model.ui_config_scope)
    None => None
  }
  let scope_target_line = match selected_scope_info {
    Some(info) =>
      match info.target_path {
        Some(path) =>
          @html.div(
            style=[
              "display:flex;flex-direction:column;gap:0.2rem;padding:0.5rem 0.625rem;border-radius:0.45rem;background:var(--rui-background);border:1px solid var(--rui-border)",
            ],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
                ],
                [
                  @html.span(
                    class="mc-kicker",
                    "Target file (\{model.ui_config_scope.label()})",
                  ),
                  match info.configured_panels {
                    Some(p) =>
                      @html.span(
                        class="mc-chip-tag",
                        "Configured: nav=\{p.navigation.map(@app.DockSlot::wire_name).unwrap_or("-")} · insp=\{p.inspector.map(@app.DockSlot::wire_name).unwrap_or("-")} · proj=\{p.project.map(@app.DockSlot::wire_name).unwrap_or("-")}",
                      )
                    None =>
                      @html.span(
                        style=[
                          "font-size:0.6875rem;color:var(--rui-muted-foreground)",
                        ],
                        "Not set in this file",
                      )
                  },
                ],
              ),
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.72rem;color:var(--rui-foreground);overflow-wrap:anywhere",
                ],
                path,
              ),
              @html.span(
                style=["font-size:0.72rem;color:var(--rui-muted-foreground)"],
                model.ui_config_scope.description(),
              ),
            ],
          )
        None =>
          @html.div(
            style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
            if model.ui_config_scope == LocalProject && !has_workspace {
              "Open a project workspace to save at the Local Project level, or choose User or Global."
            } else {
              "Target file path is unavailable for this scope."
            },
          )
      }
    None =>
      @html.div(
        style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
        model.ui_config_scope.description(),
      )
  }
  let is_saving = model.ui_config_save is UiConfigSaving(_)
  let can_save = model.connection is Connected &&
    !is_saving &&
    (model.ui_config_scope != LocalProject || has_workspace)
  let save_feedback = match model.ui_config_save {
    UiConfigSaveIdle => @html.nothing
    UiConfigSaving(scope) =>
      @html.span(
        style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
        "Saving to \{scope.label()}…",
      )
    UiConfigSaved(scope, path) =>
      @html.div(
        style=[
          "display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap;font-size:0.75rem",
        ],
        [
          @html.span(class="mc-pill-good", "Saved (\{scope.label()})"),
          @html.span(
            style=[
              "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
            ],
            path,
          ),
        ],
      )
    UiConfigSaveFailed(reason) =>
      @html.p(
        class="mc-warning",
        style=["margin:0;font-size:0.75rem;font-weight:500"],
        reason,
      )
  }
  let problems_view = match resolved_cfg {
    Some(cfg) if !cfg.problems.is_empty() =>
      @html.div(
        style=["display:flex;flex-direction:column;gap:0.35rem"],
        cfg.problems
        .iter()
        .map(p => {
          let (origin_text, reason_text) = source_problem_summary(p, [])
          let detail = if origin_text == "-" {
            reason_text
          } else {
            "\{origin_text}: \{reason_text}"
          }
          @html.p(
            class="mc-warning",
            style=["margin:0;font-size:0.72rem"],
            detail,
          )
        })
        .to_array(),
      )
    _ => @html.nothing
  }
  let editor_links = @app.ConfigFileScope::all()
    .iter()
    .map(cf_scope => {
      let enabled = @state.Action::OpenConfigEditor(cf_scope).enabled(model)
      @html.button(
        id="mc-open-config-\{cf_scope.wire_name()}",
        type_="button",
        class="mc-nav-back-link",
        attrs=enabled_attrs(enabled),
        on_click=if enabled {
          emit(ActionChosen(OpenConfigEditor(cf_scope)))
        } else {
          @cmd.none
        },
        [
          @assets.decorative_icon(FileText, size=Xs),
          @html.span(cf_scope.label()),
        ],
      )
    })
    .to_array()
  @html.div(
    class="mc-surface-card",
    style=["padding:1rem;display:flex;flex-direction:column;gap:0.875rem"],
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:flex-start;flex-wrap:wrap;gap:0.5rem",
        ],
        [
          @html.div([
            @html.strong("Workbench Dock Layout"),
            @html.p(
              style=[text_style, "font-size:0.75rem;margin-top:0.2rem"],
              "Assign each panel group to Navigation Pane, Inspector, or Secondary Sidebar. Multiple panels assigned to one slot automatically render as compact icon tabs.",
            ),
          ]),
          provenance_pill,
        ],
      ),
      provenance_detail,
      @html.div(style=["display:flex;flex-direction:column"], [
        panel_dock_selector_row(
          NavigationRole,
          "Navigation Panels",
          "Specs, Packet, Docs, and Dictionary outlines",
          model.panel_docks.navigation,
          emit,
        ),
        panel_dock_selector_row(
          InspectorRole,
          "Inspector Panels",
          "Metadata, Links, Audit, and Review companions",
          model.panel_docks.inspector,
          emit,
        ),
        panel_dock_selector_row(
          ProjectRole,
          "Project Panel",
          "Repository metadata, active worktree, and SDLC gates",
          model.panel_docks.project,
          emit,
        ),
      ]),
      @html.div(
        style=[
          "display:flex;flex-direction:column;gap:0.625rem;padding-top:0.25rem",
        ],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
            ],
            [
              @html.div([
                @html.strong(style=["font-size:0.8125rem"], "Save Scope"),
                @html.p(
                  style=[text_style, "font-size:0.75rem"],
                  "Persist `[ui.panels]` via moon-lander-config.",
                ),
              ]),
              @html.div(
                class="mc-seg",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Configuration save scope"),
                scope_btns,
              ),
            ],
          ),
          scope_target_line,
          @html.div(
            style=[
              "display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:0.625rem",
            ],
            [
              save_feedback,
              @rui.button(
                id="mc-save-ui-config",
                size=Sm,
                attrs=enabled_attrs(can_save),
                on_click=emit(SaveUiConfigRequested),
                if is_saving {
                  "Saving…"
                } else {
                  "Save to \{model.ui_config_scope.label()}"
                },
              ),
            ],
          ),
          @html.div(
            style=[
              "display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:0.5rem;padding-top:0.625rem;border-top:1px solid var(--rui-border)",
            ],
            [
              @html.span(
                style=["font-size:0.72rem;color:var(--rui-muted-foreground)"],
                "Edit raw TOML/YAML on the Main Canvas:",
              ),
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.35rem;flex-wrap:wrap",
                ],
                editor_links,
              ),
            ],
          ),
          problems_view,
        ],
      ),
    ],
  )
}

///|
fn settings_appearance_tab(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let scheme_btns = ColorScheme::all()
    .iter()
    .map(scheme => {
      let active = model.color_scheme == scheme
      @html.button(
        class="mc-swatch",
        attrs=@html.Attrs::build()
          .aria_pressed(active.to_string())
          .data_set("palette", scheme.stored()),
        on_click=emit(ColorSchemeChosen(scheme)),
        [
          @html.span(
            class="mc-swatch-sample",
            attrs=@html.Attrs::build().aria_hidden("true"),
            [
              @html.span(class="mc-swatch-dot", ""),
              @html.span(class="mc-swatch-dot", ""),
              @html.span(class="mc-swatch-dot", ""),
              if scheme is Monokai {
                @html.span(class="mc-swatch-dot", "")
              } else {
                @html.nothing
              },
              if scheme is Monokai {
                @html.span(class="mc-swatch-dot", "")
              } else {
                @html.nothing
              },
              if active {
                @assets.decorative_icon(Check)
              } else {
                @html.nothing
              },
            ],
          ),
          @html.span(scheme.label()),
        ],
      )
    })
    .to_array()
  let contrast_btns = [@state.Contrast::System, Standard, High]
    .iter()
    .map(choice => {
      let active = model.contrast == choice
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(ContrastChosen(choice)),
        choice.label(),
      )
    })
    .to_array()
  let app_btns = [Appearance::System, Light, Dark]
    .iter()
    .map(appearance => {
      let active = model.appearance == appearance
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(AppearanceChosen(appearance)),
        appearance.label(),
      )
    })
    .to_array()
  let wrap_btns = [WordWrap::NoWrap, Wrap]
    .iter()
    .map(mode => {
      let active = model.word_wrap == mode
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(WordWrapChosen(mode)),
        mode.label(),
      )
    })
    .to_array()
  let is_moonrockz = model.brand.mark is Moonrockz
  let is_monogram = model.brand.mark is Monogram(_)
  let is_emoji = model.brand.mark is Emoji(_)
  let is_custom_img = model.brand.mark is CustomImage(_)
  let upload_cmd = emit(PickBrandImageRequested)
  let mark_detail = match model.brand.mark {
    Moonrockz => @html.nothing
    Monogram(mono) =>
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
        ],
        [
          @html.span(
            style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
            "Monogram letters (1–3 characters)",
          ),
          @rui.input(
            value=mono.as_str(),
            placeholder="MC",
            attrs=@html.Attrs::build()
              .aria_label("Brand monogram")
              .spellcheck(false),
            style=[
              "width:6rem;font-family:var(--mc-mono);text-transform:uppercase",
            ],
            on_input=@cmd.Emit(text => emit(BrandMonogramChanged(text))),
          ),
        ],
      )
    Emoji(emoji) =>
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
        ],
        [
          @html.span(
            style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
            "Emoji or short symbol",
          ),
          @rui.input(
            value=emoji.as_str(),
            placeholder="🚀",
            attrs=@html.Attrs::build().aria_label("Brand emoji"),
            style=["width:6rem"],
            on_input=@cmd.Emit(text => emit(BrandEmojiChanged(text))),
          ),
        ],
      )
    CustomImage(_) =>
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
        ],
        [
          @html.span(
            style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
            "PNG, JPEG, WebP, or GIF image up to 96 KB.",
          ),
          @rui.button(
            variant=Outline,
            size=Sm,
            on_click=upload_cmd,
            "Choose another image…",
          ),
        ],
      )
  }
  let brand_error_node = match model.brand_error {
    Some(err) =>
      @html.p(
        class="mc-warning",
        style=["margin:0;font-size:0.75rem;font-weight:500"],
        err,
      )
    None => @html.nothing
  }
  @html.div(
    style=["display:flex;flex-direction:column;gap:1rem;max-width:44rem"],
    [
      @html.h2(
        style=["margin:0;font-size:1.125rem;font-weight:700"],
        "Appearance & Layout",
      ),
      sidebar_choices(model.sidebar_presentation, emit),
      @html.div(
        class="mc-surface-card",
        style=["padding:1rem;display:flex;flex-direction:column;gap:0.75rem"],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
            ],
            [
              @html.div([
                @html.strong("Color Scheme"),
                @html.p(
                  style=[text_style, "font-size:0.75rem"],
                  "Choose a palette for the entire workspace.",
                ),
              ]),
              @html.strong(
                attrs=@html.Attrs::build().attribute("aria-live", "polite"),
                model.color_scheme.label(),
              ),
            ],
          ),
          @html.div(
            class="mc-swatches",
            attrs=@html.Attrs::build().role("group").aria_label("Color scheme"),
            scheme_btns,
          ),
          @html.div(class="mc-pref-row", [
            @html.div([
              @html.strong("Appearance"),
              @html.p(
                style=[text_style, "font-size:0.75rem"],
                "System follows the operating system light or dark setting.",
              ),
            ]),
            @html.div(
              class="mc-seg",
              attrs=@html.Attrs::build().role("group").aria_label("Appearance"),
              app_btns,
            ),
          ]),
          @html.div(class="mc-pref-row", [
            @html.div([
              @html.strong("Contrast"),
              @html.p(
                style=[text_style, "font-size:0.75rem"],
                match model.contrast {
                  System => "Follow the contrast setting on this device."
                  Standard => "Use the original contrast of each color scheme."
                  High => "Use stronger text, borders and focus indicators."
                },
              ),
            ]),
            @html.div(
              class="mc-seg",
              attrs=@html.Attrs::build().role("group").aria_label("Contrast"),
              contrast_btns,
            ),
          ]),
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem;padding-top:0.75rem;border-top:1px solid var(--rui-border)",
            ],
            [
              @html.div([
                @html.strong("Code Word Wrap"),
                @html.p(
                  style=[text_style, "font-size:0.75rem"],
                  "Wrap long lines in code viewers and editors. Kept in this browser.",
                ),
              ]),
              @html.div(class="mc-seg", wrap_btns),
            ],
          ),
          code_viewer(
            "scheme: \{model.color_scheme.stored()}\nappearance: \{model.appearance.stored()}\ncontrast: \{model.contrast.stored()}",
            lang=Yaml,
            label="Code preview",
            copy_id="mc-appearance-code",
            word_wrap=model.word_wrap,
            on_toggle_wrap=emit(WordWrapToggled),
            emit,
          ),
        ],
      ),
      settings_workbench_layout_card(model, emit),
      @html.div(
        class="mc-surface-card",
        style=["padding:1rem;display:flex;flex-direction:column;gap:0.875rem"],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
            ],
            [
              @html.div(style=["display:flex;align-items:center;gap:0.5rem"], [
                brand_emblem_view(model.brand_emblem()),
                @html.div([
                  @html.strong("Brand Identity"),
                  @html.p(
                    style=[text_style, "font-size:0.75rem"],
                    "Personalize the sidebar emblem and title for this browser.",
                  ),
                ]),
              ]),
              if model.brand != BrandConfig::default() {
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  on_click=emit(BrandReset),
                  "Reset to default",
                )
              } else {
                @html.nothing
              },
            ],
          ),
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem;padding-top:0.75rem;border-top:1px solid var(--rui-border)",
            ],
            [
              @html.strong(style=["font-size:0.8125rem"], "Brand Mark"),
              @html.div(
                class="mc-seg",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Brand mark style"),
                [
                  @html.button(
                    class=if is_moonrockz {
                      "mc-seg-btn active"
                    } else {
                      "mc-seg-btn"
                    },
                    attrs=@html.Attrs::build().aria_pressed(
                      is_moonrockz.to_string(),
                    ),
                    on_click=emit(BrandMarkChosen(Moonrockz)),
                    "Moonrockz",
                  ),
                  @html.button(
                    class=if is_monogram {
                      "mc-seg-btn active"
                    } else {
                      "mc-seg-btn"
                    },
                    attrs=@html.Attrs::build().aria_pressed(
                      is_monogram.to_string(),
                    ),
                    on_click=emit(
                      BrandMarkChosen(Monogram(BrandMonogram::default())),
                    ),
                    "Monogram",
                  ),
                  @html.button(
                    class=if is_emoji {
                      "mc-seg-btn active"
                    } else {
                      "mc-seg-btn"
                    },
                    attrs=@html.Attrs::build().aria_pressed(
                      is_emoji.to_string(),
                    ),
                    on_click=emit(BrandMarkChosen(Emoji(BrandEmoji::default()))),
                    "Emoji",
                  ),
                  @html.button(
                    class=if is_custom_img {
                      "mc-seg-btn active"
                    } else {
                      "mc-seg-btn"
                    },
                    attrs=@html.Attrs::build().aria_pressed(
                      is_custom_img.to_string(),
                    ),
                    on_click=upload_cmd,
                    "Custom Image…",
                  ),
                ],
              ),
            ],
          ),
          mark_detail,
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem;padding-top:0.75rem;border-top:1px solid var(--rui-border)",
            ],
            [
              @html.strong(style=["font-size:0.8125rem"], "Display Title"),
              @rui.input(
                value=model.brand.title.as_str(),
                placeholder="Mission Control",
                attrs=@html.Attrs::build().aria_label("Brand display title"),
                style=["width:14rem"],
                on_input=@cmd.Emit(text => emit(BrandTitleChanged(text))),
              ),
            ],
          ),
          brand_error_node,
        ],
      ),
    ],
  )
}

///|
fn settings_dictionary_tab(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let has_workspace = model.active_workspace_ref() is Some(_)
  let resolved_cfg : @app.WorkspaceUiConfig? = match model.ui_config {
    Ready(cfg) => Some(cfg)
    _ => None
  }
  let show_intrinsic = model.show_intrinsic_concepts()
  let provenance_pill = match resolved_cfg {
    Some(cfg) =>
      @html.span(
        class=if cfg.dictionary_source_kind == Default {
          "mc-chip-tag"
        } else {
          "mc-pill-brand"
        },
        "Active: \{cfg.dictionary_source_kind.label()}",
      )
    None =>
      match model.ui_config {
        Loading => @html.span(class="mc-chip-tag", "Loading config…")
        Failed(_) => @html.span(class="mc-pill-warn", "Config unavailable")
        Idle | Ready(_) => @html.span(class="mc-chip-tag", "Default")
      }
  }
  let provenance_detail = match resolved_cfg {
    Some(cfg) =>
      match cfg.dictionary_source_origin {
        Some(origin) =>
          @html.div(
            style=[
              "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
            ],
            "Loaded `[ui.dictionary]` (show_intrinsic=\{cfg.dictionary.show_intrinsic}) from \{origin.to_string()}",
          )
        None =>
          @html.div(
            style=["font-size:0.72rem;color:var(--rui-muted-foreground)"],
            "Using default `[ui.dictionary]`: show_intrinsic = false (built-in `mc:` terms are hidden until enabled).",
          )
      }
    None =>
      match model.ui_config {
        Failed(err) =>
          @html.p(class="mc-warning", style=["margin:0;font-size:0.75rem"], err)
        _ => @html.nothing
      }
  }
  let scope_btns = @app.UiConfigScope::all()
    .iter()
    .map(scope => {
      let active = model.ui_config_scope == scope
      let disabled = scope == LocalProject && !has_workspace
      @html.button(
        id="mc-dict-scope-\{scope.wire_name()}",
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=enabled_attrs(!disabled).aria_pressed(active.to_string()),
        on_click=if disabled {
          @cmd.none
        } else {
          emit(UiConfigScopeChosen(scope))
        },
        scope.label(),
      )
    })
    .to_array()
  let selected_scope_info : @app.UiConfigScopeInfo? = match resolved_cfg {
    Some(cfg) =>
      cfg.scopes.iter().find_first(s => s.scope == model.ui_config_scope)
    None => None
  }
  let scope_target_line = match selected_scope_info {
    Some(info) =>
      match info.target_path {
        Some(path) =>
          @html.div(
            style=[
              "display:flex;flex-direction:column;gap:0.2rem;padding:0.5rem 0.625rem;border-radius:0.45rem;background:var(--rui-background);border:1px solid var(--rui-border)",
            ],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
                ],
                [
                  @html.span(
                    class="mc-kicker",
                    "Target file (\{model.ui_config_scope.label()})",
                  ),
                  match info.configured_dictionary {
                    Some(d) =>
                      @html.span(
                        class="mc-chip-tag",
                        "Configured: show_intrinsic=\{d.show_intrinsic.map(Bool::to_string).unwrap_or("-")}",
                      )
                    None =>
                      @html.span(
                        style=[
                          "font-size:0.6875rem;color:var(--rui-muted-foreground)",
                        ],
                        "Not set in this file",
                      )
                  },
                ],
              ),
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.72rem;color:var(--rui-foreground);overflow-wrap:anywhere",
                ],
                path,
              ),
              @html.span(
                style=["font-size:0.72rem;color:var(--rui-muted-foreground)"],
                model.ui_config_scope.description(),
              ),
            ],
          )
        None =>
          @html.div(
            style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
            if model.ui_config_scope == LocalProject && !has_workspace {
              "Open a project workspace to save at the Local Project level, or choose User or Global."
            } else {
              "Target file path is unavailable for this scope."
            },
          )
      }
    None =>
      @html.div(
        style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
        model.ui_config_scope.description(),
      )
  }
  let is_saving = model.ui_config_save is UiConfigSaving(_)
  let can_save = model.connection is Connected &&
    !is_saving &&
    (model.ui_config_scope != LocalProject || has_workspace)
  let save_feedback = match model.ui_config_save {
    UiConfigSaveIdle => @html.nothing
    UiConfigSaving(scope) =>
      @html.span(
        style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
        "Saving to \{scope.label()}…",
      )
    UiConfigSaved(scope, path) =>
      @html.div(
        style=[
          "display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap;font-size:0.75rem",
        ],
        [
          @html.span(class="mc-pill-good", "Saved (\{scope.label()})"),
          @html.span(
            style=[
              "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
            ],
            path,
          ),
        ],
      )
    UiConfigSaveFailed(reason) =>
      @html.p(
        class="mc-warning",
        style=["margin:0;font-size:0.75rem;font-weight:500"],
        reason,
      )
  }
  let intrinsic_btns = [(false, "Hidden"), (true, "Shown")]
    .iter()
    .map(pair => {
      let (flag, label) = pair
      let active = show_intrinsic == flag
      @html.button(
        id=if flag {
          "mc-settings-show-intrinsic-on"
        } else {
          "mc-settings-show-intrinsic-off"
        },
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(ShowIntrinsicConceptsToggled(flag)),
        label,
      )
    })
    .to_array()
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1.25rem;max-width:48rem;width:100%",
    ],
    [
      @html.div([
        @html.span(class="mc-kicker", "Application · Data Dictionary"),
        @html.h1(
          style=[
            "margin:0.25rem 0 0;font-size:1.35rem;font-weight:700;letter-spacing:-0.02em",
          ],
          "Data Dictionary",
        ),
        @html.p(
          style=[text_style, "margin-top:0.35rem"],
          "Control how Mission Control's built-in `mc:` (`urn:mc:vocab#`) vocabulary concepts appear in Knowledge → Data Dictionary and the `@` Command Palette search.",
        ),
      ]),
      @html.div(
        class="mc-surface-card",
        style=["padding:1rem;display:flex;flex-direction:column;gap:0.875rem"],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:flex-start;flex-wrap:wrap;gap:0.5rem",
            ],
            [
              @html.div([
                @html.strong("Show intrinsic concepts"),
                @html.p(
                  style=[text_style, "font-size:0.75rem;margin-top:0.2rem"],
                  "Include Mission Control's read-only built-in vocabulary (`mc:Product`, `mc:ProductSuite`, `mc:Component`, `mc:Charter`, `mc:RequirementsDocument`, `mc:Connection`, `mc:Resource`, `mc:KnowledgeBundle`) alongside workspace dictionaries.",
                ),
              ]),
              provenance_pill,
            ],
          ),
          provenance_detail,
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
            ],
            [
              @html.div([
                @html.strong(
                  style=["font-size:0.8125rem"],
                  "Intrinsic Vocabulary Visibility",
                ),
                @html.p(
                  style=[text_style, "font-size:0.75rem"],
                  "Override via `MISSION_CONTROL__UI__DICTIONARY__SHOW_INTRINSIC` or persist `[ui.dictionary]` below.",
                ),
              ]),
              @html.div(
                id="mc-settings-show-intrinsic",
                class="mc-seg",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Show intrinsic concepts"),
                intrinsic_btns,
              ),
            ],
          ),
          @html.div(
            style=[
              "display:flex;flex-direction:column;gap:0.625rem;padding-top:0.5rem;border-top:1px solid var(--rui-border)",
            ],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
                ],
                [
                  @html.div([
                    @html.strong(style=["font-size:0.8125rem"], "Save Scope"),
                    @html.p(
                      style=[text_style, "font-size:0.75rem"],
                      "Persist `[ui.dictionary]` independently without changing layout keys.",
                    ),
                  ]),
                  @html.div(
                    class="mc-seg",
                    attrs=@html.Attrs::build()
                      .role("group")
                      .aria_label("Dictionary configuration save scope"),
                    scope_btns,
                  ),
                ],
              ),
              scope_target_line,
              @html.div(
                style=[
                  "display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:0.625rem",
                ],
                [
                  save_feedback,
                  @rui.button(
                    id="mc-save-dictionary-config",
                    size=Sm,
                    attrs=enabled_attrs(can_save),
                    on_click=emit(SaveDictionaryDisplayConfig),
                    if is_saving {
                      "Saving…"
                    } else {
                      "Save to \{model.ui_config_scope.label()}"
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  )
}

///|
fn trust_tier_label(tier : @app.TrustTier) -> String {
  match tier {
    ProjectMount => "Project"
    LocalMount => "Local"
    UserMount => "User"
    SystemMount => "System"
  }
}

///|
/// The limit of a discovery problem, such as `its depth limit of 32`.
fn discovery_limit_text(limit : @app.DiscoveryLimit) -> String {
  match limit {
    Folders(value) => "its folder limit of \{value}"
    Depth(value) => "its depth limit of \{value}"
    Names(value) => "its limit of \{value} top-level names"
  }
}

///|
/// The container of a discovery problem: `the workspace`, or `mount` and the
/// name of the mount. The text has the mount identifier when `sources` has no
/// mount with that identifier.
fn discovery_container_text(
  container : @app.BundleContainer,
  sources : ReadOnlyArray[@app.WorkspaceSource],
) -> String {
  match container {
    Workspace => "the workspace"
    Mount(id) => {
      for source in sources {
        match source {
          Mounted(Resolved(mount)) if mount.id == id =>
            return "mount \{mount.name.to_string()}"
          Mounted(Refused(mount)) if mount.id == id =>
            return "mount \{mount.name.to_string()}"
          _ => ()
        }
      }
      "mount \{id.to_string()}"
    }
  }
}

///|
fn source_problem_summary(
  problem : @app.SourceProblem,
  sources : ReadOnlyArray[@app.WorkspaceSource],
) -> (String, String) {
  match problem {
    ConfigReadFailed(origin~, reason~) =>
      (origin.to_string(), "Cannot read configuration file: \{reason}")
    ConfigParseFailed(origin~, reason~) =>
      (origin.to_string(), "Cannot parse configuration file: \{reason}")
    ConfigTooLarge(origin~) =>
      (
        origin.to_string(),
        "Configuration file exceeds the 1 MiB read size limit.",
      )
    InvalidMountName(origin~, name~, ..) =>
      (origin.to_string(), "Invalid mount name '\{name}'.")
    InvalidBundleEntry(origin~, name~, ..) =>
      (origin.to_string(), "Invalid bundle entry '\{name}'.")
    InvalidDiscoverySetting(origin~, key~, ..) =>
      (origin.to_string(), "Invalid discovery setting '\{key}'.")
    DiscoveryLimitReached(strategy~, container~, limit~) => {
      let scope_text = discovery_container_text(container, sources)
      (
        "-",
        "Discovery strategy '\{strategy}' reached \{discovery_limit_text(limit)} in \{scope_text}.",
      )
    }
    DiscoveryScopeUnreadable(strategy~, container~, reason~) => {
      let scope_text = discovery_container_text(container, sources)
      (
        "-",
        "Discovery strategy '\{strategy}' cannot read \{scope_text}: \{reason}",
      )
    }
  }
}

///|
/// The bundles whose container is `container`, in the order of the server.
fn bundles_in(
  bundles : Array[@app.BundleSource],
  container : @app.BundleContainer,
) -> Array[@app.BundleSource] {
  bundles.filter(b => b.container == container)
}

///|
/// A labeled list of bundle rows, or nothing when the list is empty.
fn bundle_list(
  title : String,
  bundles : Array[@app.BundleSource],
) -> @html.Html {
  if bundles.is_empty() {
    return @html.nothing
  }
  @html.div(
    style=["display:flex;flex-direction:column;gap:0.4rem"],
    attrs=@html.Attrs::build().role("group").aria_label(title),
    [
      @html.span(class="mc-kicker", "\{title} (\{bundles.length()})"),
      ..bundles.map(b => @ui.bundle_row(b)),
    ],
  )
}

///|
let mount_example_toml : String =
  #|[workspace.mounts.shared-glossary]
  #|kind = "folder"
  #|role = "dictionary"
  #|path = "shared/glossary"
  #|access = "read-only"

///|
fn settings_mounts_tab(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let active_ws = model.active_workspace_value()
  let header = @html.div(
    style=[
      "display:flex;justify-content:space-between;align-items:flex-start;flex-wrap:wrap;gap:0.75rem",
    ],
    [
      @html.div([
        @html.h2(
          style=["margin:0;font-size:1.125rem;font-weight:700"],
          "Mounts & Workspaces",
        ),
        match active_ws {
          Some(ws) =>
            @html.p(
              style=[text_style, "margin-top:0.25rem"],
              "Live in-tree discovery and configured mounts for \{workspace_primary_label(ws)} (\{ws.path}).",
            )
          None =>
            @html.p(
              style=[text_style, "margin-top:0.25rem"],
              "Open a project with an active workspace to inspect discovered sources and configured mounts.",
            )
        },
      ]),
      match active_ws {
        Some(_) =>
          @rui.button(
            variant=Outline,
            size=Sm,
            on_click=emit(SettingsTabChosen(Mounts)),
            "Refresh",
          )
        None => @html.nothing
      },
    ],
  )
  let content : @html.Html = match active_ws {
    None =>
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:1rem;display:flex;flex-direction:column;gap:0.5rem;font-size:0.8125rem",
        ],
        [
          @html.strong("No open workspace"),
          @html.p(
            style=[text_style, "margin:0"],
            "Open a project from the sidebar to inspect its in-tree OpenSpec, OKF, and dictionary folders together with configured mounts.",
          ),
        ],
      )
    Some(ws) =>
      match model.sources_load(ws.id) {
        Idle | Loading =>
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:1rem;font-size:0.8125rem;color:var(--rui-muted-foreground)",
            ],
            if model.connection is Connected {
              @ui.loading_inline("Loading workspace sources…")
            } else {
              @html.span(
                "Waiting for server connection to load workspace sources…",
              )
            },
          )
        Failed(msg) =>
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:1rem;display:flex;flex-direction:column;gap:0.5rem;border-color:var(--mc-wait)",
            ],
            [
              @html.strong(
                class="mc-warning",
                "Could not load workspace sources",
              ),
              @html.p(style=[text_style, "margin:0"], msg),
              @html.div([
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  on_click=emit(SettingsTabChosen(Mounts)),
                  "Try again",
                ),
              ]),
            ],
          )
        Ready(ws_sources) => {
          let in_tree_items : Array[@app.InTreeSource] = []
          let mount_items : Array[@app.MountedSource] = []
          let bundle_items : Array[@app.BundleSource] = []
          for src in ws_sources.sources {
            match src {
              InTree(it) => in_tree_items.push(it)
              Mounted(m) => mount_items.push(m)
              Bundle(b) => bundle_items.push(b)
            }
          }
          let problems_section : @html.Html = if ws_sources.problems.is_empty() {
            @html.nothing
          } else {
            let problem_rows = ws_sources.problems
              .iter()
              .map(p => {
                let (origin, detail) = source_problem_summary(
                  p,
                  ws_sources.sources,
                )
                @html.div(
                  style=[
                    "display:flex;flex-direction:column;gap:0.2rem;padding:0.5rem 0.625rem;border-radius:0.45rem;background:var(--mc-wait-surface);border:1px solid var(--mc-wait)",
                  ],
                  [
                    @html.span(
                      class="mc-warning",
                      style=["font-size:0.75rem;font-weight:600"],
                      detail,
                    ),
                    @html.span(
                      style=[
                        "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                      ],
                      origin,
                    ),
                  ],
                )
              })
              .to_array()
            @html.div(
              class="mc-surface-card",
              style=[
                "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.625rem;border-color:var(--mc-wait)",
              ],
              [
                @html.div(
                  style=[
                    "display:flex;align-items:center;justify-content:space-between;gap:0.5rem",
                  ],
                  [
                    @html.strong(
                      style=["font-size:0.8125rem"],
                      "Configuration Problems",
                    ),
                    @html.span(
                      class="mc-pill-warn",
                      "\{ws_sources.problems.length()} problem(s)",
                    ),
                  ],
                ),
                @html.div(
                  style=["display:flex;flex-direction:column;gap:0.45rem"],
                  problem_rows,
                ),
              ],
            )
          }
          let in_tree_body : @html.Html = if in_tree_items.is_empty() {
            @html.p(
              style=[text_style, "margin:0;font-size:0.75rem"],
              "No recognized in-tree sources discovered (`openspec/`, OKF `index.md`, or `.mission-control/dictionary/`).",
            )
          } else {
            let rows = in_tree_items
              .iter()
              .map(src => {
                let (status_class, status_label) = match src.status {
                  Available => ("mc-pill-good", "Available")
                  EscapesWorkspace => ("mc-pill-warn", "Escapes workspace")
                  Unavailable(reason) =>
                    ("mc-pill-warn", "Unavailable: \{reason}")
                }
                @html.div(
                  style=[
                    "display:flex;flex-direction:column;gap:0.35rem;padding:0.625rem 0.75rem;border-radius:0.5rem;background:var(--rui-background);border:1px solid var(--rui-border)",
                  ],
                  [
                    @html.div(
                      style=[
                        "display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:0.5rem",
                      ],
                      [
                        @html.div(
                          style=[
                            "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                          ],
                          [
                            @html.strong(
                              style=["font-size:0.8125rem"],
                              src.name.to_string(),
                            ),
                            @html.span(
                              class="mc-chip-tag",
                              src.role.wire_name(),
                            ),
                            @html.span(
                              class="mc-chip-tag",
                              src.adapter.to_string(),
                            ),
                            @html.span(
                              class="mc-chip-tag",
                              src.access.wire_name(),
                            ),
                          ],
                        ),
                        @html.span(class=status_class, status_label),
                      ],
                    ),
                    @html.span(
                      style=[
                        "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);word-break:break-all",
                      ],
                      src.path,
                    ),
                  ],
                )
              })
              .to_array()
            @html.div(
              style=["display:flex;flex-direction:column;gap:0.5rem"],
              rows,
            )
          }
          let mounts_body : @html.Html = if mount_items.is_empty() {
            @html.div(style=["display:flex;flex-direction:column;gap:0.5rem"], [
              @html.p(
                style=[text_style, "margin:0;font-size:0.75rem"],
                "No configured mounts for this workspace. Add a mount in `mission-control.toml` to attach shared knowledge bases or dictionaries:",
              ),
              code_viewer(
                mount_example_toml,
                lang=Toml,
                label="Example mission-control.toml mount configuration",
                copy_id="mc-copy-mount-toml",
                word_wrap=model.word_wrap,
                on_toggle_wrap=emit(WordWrapToggled),
                emit,
                compact=true,
              ),
            ])
          } else {
            let rows = mount_items
              .iter()
              .map(m => {
                match m {
                  Resolved(r) => {
                    let (status_class, status_label) = match r.status {
                      Available => ("mc-pill-good", "Available")
                      Missing => ("mc-pill-warn", "Missing")
                      Unavailable(reason) =>
                        ("mc-pill-warn", "Unavailable: \{reason}")
                    }
                    @html.div(
                      style=[
                        "display:flex;flex-direction:column;gap:0.35rem;padding:0.625rem 0.75rem;border-radius:0.5rem;background:var(--rui-background);border:1px solid var(--rui-border)",
                      ],
                      [
                        @html.div(
                          style=[
                            "display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:0.5rem",
                          ],
                          [
                            @html.div(
                              style=[
                                "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                              ],
                              [
                                @html.strong(
                                  style=["font-size:0.8125rem"],
                                  r.name.to_string(),
                                ),
                                @html.span(
                                  class="mc-pill-brand",
                                  trust_tier_label(r.trust),
                                ),
                                @html.span(
                                  class="mc-chip-tag",
                                  r.role.wire_name(),
                                ),
                                @html.span(
                                  class="mc-chip-tag",
                                  r.access.wire_name(),
                                ),
                              ],
                            ),
                            @html.span(class=status_class, status_label),
                          ],
                        ),
                        @html.span(
                          style=[
                            "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-foreground);word-break:break-all",
                          ],
                          r.resolved_path,
                        ),
                        @html.span(
                          style=[
                            "font-family:var(--mc-mono);font-size:0.65rem;color:var(--rui-muted-foreground);word-break:break-all",
                          ],
                          "Origin: \{r.origin}",
                        ),
                        bundle_list(
                          "Bundles in this mount",
                          bundles_in(bundle_items, Mount(r.id)),
                        ),
                      ],
                    )
                  }
                  Refused(r) => {
                    let reason_text = r.reason.summary()
                    @html.div(
                      style=[
                        "display:flex;flex-direction:column;gap:0.35rem;padding:0.625rem 0.75rem;border-radius:0.5rem;background:var(--mc-wait-surface);border:1px solid var(--mc-wait)",
                      ],
                      [
                        @html.div(
                          style=[
                            "display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:0.5rem",
                          ],
                          [
                            @html.div(
                              style=[
                                "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                              ],
                              [
                                @html.strong(
                                  style=["font-size:0.8125rem"],
                                  r.name.to_string(),
                                ),
                                @html.span(
                                  class="mc-pill-brand",
                                  trust_tier_label(r.trust),
                                ),
                                match r.role {
                                  Some(role) =>
                                    @html.span(
                                      class="mc-chip-tag",
                                      role.wire_name(),
                                    )
                                  None => @html.nothing
                                },
                              ],
                            ),
                            @html.span(class="mc-pill-warn", "Refused"),
                          ],
                        ),
                        @html.span(
                          class="mc-warning",
                          style=["font-size:0.75rem;font-weight:600"],
                          "Refused: \{reason_text}",
                        ),
                        match r.target {
                          Some(target) =>
                            @html.span(
                              style=[
                                "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);word-break:break-all",
                              ],
                              "Target: \{target}",
                            )
                          None => @html.nothing
                        },
                        @html.span(
                          style=[
                            "font-family:var(--mc-mono);font-size:0.65rem;color:var(--rui-muted-foreground);word-break:break-all",
                          ],
                          "Origin: \{r.origin}",
                        ),
                      ],
                    )
                  }
                }
              })
              .to_array()
            @html.div(
              style=["display:flex;flex-direction:column;gap:0.5rem"],
              rows,
            )
          }
          @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
            problems_section,
            @html.div(
              class="mc-surface-card",
              style=[
                "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.625rem",
              ],
              [
                @html.div(
                  style=[
                    "display:flex;align-items:center;justify-content:space-between;gap:0.5rem",
                  ],
                  [
                    @html.strong(
                      style=["font-size:0.8125rem"],
                      "In-Tree Sources",
                    ),
                    @html.span(class="mc-chip-tag", "\{in_tree_items.length()}"),
                  ],
                ),
                in_tree_body,
                bundle_list(
                  "Workspace bundles",
                  bundles_in(bundle_items, Workspace),
                ),
              ],
            ),
            @html.div(
              class="mc-surface-card",
              style=[
                "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.625rem",
              ],
              [
                @html.div(
                  style=[
                    "display:flex;align-items:center;justify-content:space-between;gap:0.5rem",
                  ],
                  [
                    @html.strong(
                      style=["font-size:0.8125rem"],
                      "Configured Mounts",
                    ),
                    @html.span(class="mc-chip-tag", "\{mount_items.length()}"),
                  ],
                ),
                mounts_body,
              ],
            ),
          ])
        }
      }
  }
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;max-width:76rem;width:100%",
    ],
    [header, content],
  )
}

///|
fn settings_summary_tab(
  tab : SettingsTab,
  project_name : String,
  ws : MockupWorkspace,
) -> @html.Html {
  let shortcuts = @state.StripItem::all()
    .iter()
    .map(item => "\{item.key()} \{item.label()}")
    .collect()
    .join(" · ")
  let heading = match tab {
    Adapters => "Intent & SDD Adapter"
    Scorecards => "Scorecards & Rego"
    Perspectives => "Perspectives & Keyboard Shortcuts"
    Workflow
    | Studio
    | Attestations
    | FeatureFlags
    | Mounts
    | Appearance
    | Dictionary
    | Reading
    | ClaudeCode => "Settings"
  }
  @html.div(
    style=["display:flex;flex-direction:column;gap:0.875rem;max-width:46rem"],
    [
      @html.h2(style=["margin:0;font-size:1.125rem;font-weight:700"], heading),
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:1rem;display:flex;flex-direction:column;gap:0.5rem;font-size:0.8125rem",
        ],
        [
          @html.div("Project: \{project_name}"),
          @html.div("Active workflow preset: \{ws.preset().title()} (preview)"),
          @html.div("Verify Gate floor: Score >= \{ws.min_scorecard().value()}"),
          @html.div(
            "Shortcuts: \{shortcuts} · Alt+Left/Right History · Ctrl/Cmd+K Palette · Ctrl/Cmd+B Sidebar · Esc Close overlay",
          ),
        ],
      ),
    ],
  )
}

///|
fn settings_reading_tab(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let sec_time_btns = [@ui.SectionReadingTime::Hidden, Shown]
    .iter()
    .map(mode => {
      let active = model.section_reading_time == mode
      @html.button(
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(ActionChosen(ToggleSectionReadingTime(mode))),
        mode.label(),
      )
    })
    .to_array()
  let narration_btns = [@ui.VoiceNarration::Enabled, Disabled]
    .iter()
    .map(mode => {
      let active = model.voice_narration == mode
      @html.button(
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(ActionChosen(ToggleVoiceNarration(mode))),
        mode.label(),
      )
    })
    .to_array()
  let narration_enabled = model.voice_narration.is_enabled()
  let rate_btns = @ui.SpeechRate::all()
    .iter()
    .map(rate => {
      let active = model.speech_rate == rate
      @html.button(
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=enabled_attrs(narration_enabled).aria_pressed(active.to_string()),
        on_click=if narration_enabled {
          emit(SpeechRateChosen(rate))
        } else {
          @cmd.none
        },
        rate.label(),
      )
    })
    .to_array()
  let sample_script = @ui.build_speech_script(
    doc_key="settings:voice-preview",
    doc_title="Voice Preview",
    lines=[
      "Mission Control voice narration is ready to read your specifications and knowledge documents aloud.",
    ],
    has_frontmatter=false,
  )
  let availability_view : @html.Html = match model.narration.availability {
    Unavailable(failure) =>
      @html.div(
        class="mc-narration-notice",
        attrs=@html.Attrs::build().role("status"),
        [
          @assets.decorative_icon(Warning, size=Xs),
          @html.span(failure.message()),
        ],
      )
    Unknown =>
      @html.span(
        style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
        "Checking browser speech synthesis voices…",
      )
    Available(voices) => {
      let pref_tag = model.browser_lang.primary()
      let has_pref_voices = !pref_tag.is_empty() &&
        voices.iter().any(v => v.lang().primary() == pref_tag)
      let show_default_row = model.voice_query.trim().is_empty()
      let voice_limit = if show_default_row { 59 } else { 60 }
      let (visible_voices, total_matching) = @ui.filter_speech_voices(
        voices,
        browser_lang=model.browser_lang,
        lang_filter=model.voice_lang_filter,
        query=model.voice_query,
        selected=model.voice_choice,
        limit=voice_limit,
      )
      let radio_disabled_attrs = if narration_enabled {
        @html.Attrs::build()
      } else {
        @html.Attrs::build().disabled(true)
      }
      let rows : Array[@html.Html] = []
      if show_default_row {
        let is_default_selected = model.voice_choice is SystemDefault
        let row_cls = match (is_default_selected, narration_enabled) {
          (true, true) => "mc-voice-opt active"
          (true, false) => "mc-voice-opt active disabled"
          (false, true) => "mc-voice-opt"
          (false, false) => "mc-voice-opt disabled"
        }
        rows.push(
          @html.label(class=row_cls, [
            @html.span(
              style=[
                "display:inline-flex;align-items:center;gap:0.45rem;min-width:0",
              ],
              [
                @html.input(
                  input_type=Radio,
                  name="mc-speech-voice",
                  value="",
                  checked=is_default_selected,
                  class="mc-voice-radio",
                  attrs=radio_disabled_attrs,
                  on_change=@cmd.Emit(_ => {
                    if narration_enabled {
                      emit(VoiceChoiceChosen(SystemDefault))
                    } else {
                      @cmd.none
                    }
                  }),
                ),
                @html.span(
                  style=["font-size:0.775rem;font-weight:550"],
                  "System default voice",
                ),
              ],
            ),
            @html.span(class="mc-chip-tag", "Auto"),
          ]),
        )
      }
      for v in visible_voices {
        let active = model.voice_choice == @ui.NamedVoice(v.uri())
        let row_cls = match (active, narration_enabled) {
          (true, true) => "mc-voice-opt active"
          (true, false) => "mc-voice-opt active disabled"
          (false, true) => "mc-voice-opt"
          (false, false) => "mc-voice-opt disabled"
        }
        let voice_uri = v.uri()
        rows.push(
          @html.label(class=row_cls, [
            @html.span(
              style=[
                "display:inline-flex;align-items:center;gap:0.45rem;min-width:0",
              ],
              [
                @html.input(
                  input_type=Radio,
                  name="mc-speech-voice",
                  value=voice_uri.as_str(),
                  checked=active,
                  class="mc-voice-radio",
                  attrs=radio_disabled_attrs,
                  on_change=@cmd.Emit(_ => {
                    if narration_enabled {
                      emit(VoiceChoiceChosen(NamedVoice(voice_uri)))
                    } else {
                      @cmd.none
                    }
                  }),
                ),
                @html.span(
                  class="mc-cut",
                  style=["font-size:0.775rem"],
                  v.name(),
                ),
              ],
            ),
            @html.span(
              style=[
                "display:inline-flex;align-items:center;gap:0.25rem;flex:none",
              ],
              [
                if !v.lang().is_empty() {
                  @html.span(class="mc-chip-tag", v.lang().as_str())
                } else {
                  @html.nothing
                },
                if v.is_default() {
                  @html.span(class="mc-pill-brand", "Default")
                } else {
                  @html.nothing
                },
              ],
            ),
          ]),
        )
      }
      if rows.is_empty() {
        rows.push(
          @html.span(
            style=[
              "padding:0.5rem 0.6rem;font-size:0.75rem;color:var(--rui-muted-foreground)",
            ],
            "No voices match \"\{model.voice_query}\".",
          ),
        )
      }
      let lang_chips : @html.Html = if has_pref_voices && voices.length() > 1 {
        let pref_active = model.voice_lang_filter is PreferredLanguage &&
          model.voice_query.trim().is_empty()
        let all_active = model.voice_lang_filter is AllLanguages &&
          model.voice_query.trim().is_empty()
        @html.div(
          class="mc-seg",
          attrs=@html.Attrs::build()
            .role("group")
            .aria_label("Filter voices by language"),
          [
            @html.button(
              type_="button",
              class=if pref_active { "mc-seg-btn active" } else { "mc-seg-btn" },
              attrs=enabled_attrs(narration_enabled).aria_pressed(
                pref_active.to_string(),
              ),
              on_click=if narration_enabled {
                emit(VoiceLangFilterChosen(PreferredLanguage))
              } else {
                @cmd.none
              },
              "My language (\{pref_tag})",
            ),
            @html.button(
              type_="button",
              class=if all_active { "mc-seg-btn active" } else { "mc-seg-btn" },
              attrs=enabled_attrs(narration_enabled).aria_pressed(
                all_active.to_string(),
              ),
              on_click=if narration_enabled {
                emit(VoiceLangFilterChosen(AllLanguages))
              } else {
                @cmd.none
              },
              "All (\{voices.length()})",
            ),
          ],
        )
      } else {
        @html.nothing
      }
      let cap_note : @html.Html = if total_matching > visible_voices.length() {
        @html.span(
          style=["font-size:0.7rem;color:var(--rui-muted-foreground)"],
          "Showing \{visible_voices.length()} of \{total_matching} matching voices — type to narrow the list.",
        )
      } else {
        @html.nothing
      }
      @html.div(style=["display:flex;flex-direction:column;gap:0.5rem"], [
        if voices.is_empty() {
          @html.p(
            style=[text_style, "font-size:0.75rem"],
            "This browser has not exposed a voice catalog yet. Mission Control will use the browser default voice when you click Listen.",
          )
        } else {
          @html.fragment([
            @html.div(
              style=[
                "display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap",
              ],
              [
                @rui.input(
                  value=model.voice_query,
                  placeholder="Filter voices by name or language…",
                  attrs=radio_disabled_attrs
                    .aria_label("Filter speech voices")
                    .spellcheck(false),
                  style=["flex:1 1 12rem;min-width:0"],
                  on_input=@cmd.Emit(text => {
                    if narration_enabled {
                      emit(VoiceQueryChanged(text))
                    } else {
                      @cmd.none
                    }
                  }),
                ),
                lang_chips,
              ],
            ),
            @html.div(
              class="mc-voice-list",
              attrs=@html.Attrs::build()
                .role("radiogroup")
                .aria_label("Speech synthesis voice"),
              rows,
            ),
            cap_note,
          ])
        },
      ])
    }
  }
  let can_preview = model.voice_narration.is_enabled() &&
    model.narration.can_speak()
  @html.div(
    style=["display:flex;flex-direction:column;gap:1rem;max-width:44rem"],
    [
      @html.h2(
        style=["margin:0;font-size:1.125rem;font-weight:700"],
        "Reading & Voice Narration",
      ),
      @html.div(
        class="mc-surface-card",
        style=["padding:1rem;display:flex;flex-direction:column;gap:0.75rem"],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
            ],
            [
              @html.div([
                @html.strong("Per-Section Reading Times"),
                @html.p(
                  style=[text_style, "font-size:0.75rem"],
                  "Show estimated reading time badges on section cards, headings, and outlines. Document total reading time is always shown.",
                ),
              ]),
              @html.div(
                class="mc-seg",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Per-section reading times"),
                sec_time_btns,
              ),
            ],
          ),
        ],
      ),
      @html.div(
        class="mc-surface-card",
        style=["padding:1rem;display:flex;flex-direction:column;gap:0.875rem"],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem",
            ],
            [
              @html.div([
                @html.strong("Voice Narration"),
                @html.p(
                  style=[text_style, "font-size:0.75rem"],
                  "Read documents aloud using your browser's speech synthesis. Turning this off hides read-aloud controls and stops any active playback.",
                ),
              ]),
              @html.div(
                class="mc-seg",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Voice narration"),
                narration_btns,
              ),
            ],
          ),
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.75rem;padding-top:0.75rem;border-top:1px solid var(--rui-border)",
            ],
            [
              @html.div([
                @html.strong("Playback Speed"),
                @html.p(
                  style=[text_style, "font-size:0.75rem"],
                  "Kept in this browser for the next page.",
                ),
              ]),
              @html.div(
                class="mc-seg",
                attrs=@html.Attrs::build()
                  .role("group")
                  .aria_label("Playback speed"),
                rate_btns,
              ),
            ],
          ),
          @html.div(
            style=[
              "display:flex;flex-direction:column;gap:0.5rem;padding-top:0.75rem;border-top:1px solid var(--rui-border)",
            ],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem",
                ],
                [
                  @html.strong("Voice"),
                  @html.div(
                    style=["display:inline-flex;align-items:center;gap:0.35rem"],
                    [
                      if model.narration.is_active() {
                        @rui.button(
                          variant=Outline,
                          size=Sm,
                          on_click=emit(NarrationStopRequested),
                          [
                            @assets.decorative_icon(Square, size=Xs),
                            @html.span("Stop"),
                          ],
                        )
                      } else {
                        @html.nothing
                      },
                      @rui.button(
                        id=@ui.settings_test_voice_button_id,
                        variant=Outline,
                        size=Sm,
                        attrs=enabled_attrs(can_preview),
                        on_click=if can_preview {
                          emit(
                            NarrationStartRequested(sample_script, VoicePreview),
                          )
                        } else {
                          @cmd.none
                        },
                        [
                          @assets.decorative_icon(Volume2, size=Xs),
                          @html.span("Test Voice"),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              if can_preview && model.narration.last_error is Some(error) {
                @html.div(
                  class="mc-narration-notice",
                  attrs=@html.Attrs::build().role("status"),
                  [
                    @assets.decorative_icon(Warning, size=Xs),
                    @html.span(error.message()),
                  ],
                )
              } else {
                @html.nothing
              },
              availability_view,
            ],
          ),
        ],
      ),
    ],
  )
}
