// Knowledge perspective: RDF/SKOS Data Dictionary workbench, live Prose Term
// Audit, and OKF Knowledge Base browser.

///|
/// Segmented switch between Data Dictionary, Knowledge Base, and Rules in the
/// project strip. Uses the shared `SetKnowledgeView` action (UI-5).
pub fn view_switch(
  current : KnowledgeView,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let item = (view : KnowledgeView) => {
    let active = current == view
    @html.button(
      type_="button",
      class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
      attrs=@html.Attrs::build().aria_pressed(active.to_string()),
      on_click=emit(ActionChosen(SetKnowledgeView(view))),
      view.label(),
    )
  }
  @html.div(
    class="mc-seg",
    attrs=@html.Attrs::build().role("group").aria_label("Knowledge view"),
    [item(Dictionary), item(KnowledgeBase), item(Rules)],
  )
}

///|
/// A card for a knowledge-base mount that is not available: its name, its
/// status and its path.
fn kb_mount_status_card(
  name : @app.SourceName,
  status : String,
  path : String,
) -> @html.Html {
  @html.div(
    class="mc-surface-card",
    style=[
      "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.35rem",
    ],
    [
      @html.div(
        style=[
          "display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:0.5rem",
        ],
        [
          @html.div(
            style=["display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap"],
            [
              @html.strong(style=["font-size:0.8125rem"], name.to_string()),
              @html.span(class="mc-chip-tag", "Mount"),
            ],
          ),
          @html.span(class="mc-pill-warn", status),
        ],
      ),
      @html.span(
        style=[
          "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);word-break:break-all",
        ],
        path,
      ),
    ],
  )
}

///|
/// The status card of a knowledge-base mount that is not available, or `None`
/// for another source. An available mount shows its bundles instead.
fn kb_mount_card(source : @app.WorkspaceSource) -> @html.Html? {
  match source {
    Mounted(Resolved(m)) if m.role is KnowledgeBase =>
      match m.status {
        Available => None
        Missing =>
          Some(kb_mount_status_card(m.name, "Missing", m.resolved_path))
        Unavailable(reason) =>
          Some(
            kb_mount_status_card(
              m.name,
              "Unavailable: \{reason}",
              m.resolved_path,
            ),
          )
      }
    Mounted(Refused(m)) if m.role is Some(KnowledgeBase) =>
      Some(
        kb_mount_status_card(
          m.name,
          "Refused: \{m.reason.summary()}",
          m.target.unwrap_or("-"),
        ),
      )
    _ => None
  }
}

///|
/// Live Knowledge Base workbench: renders the full three-pane document browser
/// once `list_workspace_knowledge` has loaded, falling back gracefully to
/// loading progress or source/mount status cards while loading or unavailable.
fn live_kb_workbench(
  model : Model,
  workspace : @app.Workspace,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> PerspectiveView {
  let ws_sources_opt : @app.WorkspaceSources? = match
    model.sources_load(workspace.id) {
    Ready(s) => Some(s)
    Idle | Loading | Failed(_) => None
  }
  // Only the reader of loaded documents has a panel for the secondary sidebar.
  let canvas : @html.Html = match model.knowledge_load(workspace.id) {
    Ready(kb) =>
      return live_kb_ready_workbench(
        model, kb, ws_sources_opt, emit, diagram_host,
      )
    Failed(err) =>
      live_intent_status_view("Could not load Knowledge Base documents", err)
    Loading if ws_sources_opt is None => {
      let stages = model.workspace_loading_stages(workspace.id)
      match model.connection {
        Connected =>
          @ui.loading_progress_card(
            "Loading workspace Knowledge Base documents…",
            "Inspecting \{workspace.path} and configured knowledge bundles.",
            stages~,
          )
        Connecting | Reconnecting =>
          @ui.loading_progress_card(
            "Reconnecting to Mission Control…",
            "Connection was interrupted while loading \{workspace.path}. Loading will resume automatically once reconnected.",
            stages~,
            interrupted=true,
          )
        Restarted | Stopped =>
          @ui.loading_progress_card(
            "Server disconnected",
            "Mission Control is no longer connected, so \{workspace.path} could not finish loading.",
            stages~,
            interrupted=true,
          )
      }
    }
    Idle | Loading =>
      match model.sources_load(workspace.id) {
        Idle | Loading => {
          let stages = model.workspace_loading_stages(workspace.id)
          match model.connection {
            Connected =>
              @ui.loading_progress_card(
                "Loading workspace Knowledge Base sources…",
                "Inspecting \{workspace.path} and configured workspace mounts.",
                stages~,
              )
            Connecting | Reconnecting =>
              @ui.loading_progress_card(
                "Reconnecting to Mission Control…",
                "Connection was interrupted while loading \{workspace.path}. Loading will resume automatically once reconnected.",
                stages~,
                interrupted=true,
              )
            Restarted | Stopped =>
              @ui.loading_progress_card(
                "Server disconnected",
                "Mission Control is no longer connected, so \{workspace.path} could not finish loading.",
                stages~,
                interrupted=true,
              )
          }
        }
        Failed(err) =>
          live_intent_status_view("Could not load Knowledge Base sources", err)
        Ready(ws_sources) => {
          let kb_cards : Array[@html.Html] = []
          for src in ws_sources.sources {
            match src {
              Bundle(b) => kb_cards.push(@ui.bundle_row(b, card=true))
              _ => if kb_mount_card(src) is Some(card) { kb_cards.push(card) }
            }
          }
          @html.div(
            style=[
              "flex:1;min-height:0;overflow:auto;padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:1rem",
            ],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
                ],
                [
                  @html.span(
                    class="mc-kicker",
                    "Workspace Knowledge Base Sources (\{kb_cards.length()})",
                  ),
                  @rui.button(
                    variant=Outline,
                    size=Sm,
                    on_click=emit(ActionChosen(OpenSettings)),
                    "Configure Mounts in Settings",
                  ),
                ],
              ),
              if model.knowledge_load(workspace.id) is Loading {
                @html.p("Loading workspace Knowledge Base documents…")
              } else {
                @html.nothing
              },
              if kb_cards.is_empty() {
                @html.div(
                  class="mc-surface-card",
                  style=[
                    "max-width:36rem;padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:0.5rem",
                  ],
                  [
                    @html.h2(
                      style=["margin:0;font-size:1rem;font-weight:650"],
                      "No Knowledge Base sources configured for this workspace",
                    ),
                    @html.p(
                      style=[
                        "margin:0;font-size:0.8125rem;line-height:1.5;color:var(--rui-muted-foreground)",
                      ],
                      "Add an OKF `index.md`, declare a folder under `[workspace.bundles.<name>]`, or add a `knowledge-base` mount in mission-control.toml to inspect runbooks, ADRs, and OKF knowledge bundles here.",
                    ),
                  ],
                )
              } else {
                @html.div(
                  style=[
                    "display:grid;grid-template-columns:repeat(auto-fill,minmax(18rem,1fr));gap:0.75rem",
                  ],
                  kb_cards,
                )
              },
            ],
          )
        }
      }
  }
  PerspectiveView::of_canvas(canvas)
}

///|
/// Top-level Knowledge perspective dispatching between Data Dictionary and Knowledge
/// Base. A reader gives its list as a panel for the secondary sidebar of the shell.
pub fn view(
  model : Model,
  ws : MockupWorkspace,
  emit : @cmd.Emit[Msg],
  diagram_host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
) -> PerspectiveView {
  let active_ws = model.active_workspace_value()
  match model.knowledge_view {
    Dictionary =>
      match (active_ws, model.active_dictionary_load()) {
        (_, Ready(dict)) => live_dictionary_workbench(model, dict, emit)
        (Some(live), Loading | Idle) => {
          let stages = model.workspace_loading_stages(live.id)
          PerspectiveView::of_canvas(
            match model.connection {
              Connected =>
                @ui.loading_progress_card(
                  "Loading workspace Data Dictionary…",
                  "Inspecting \{live.path}/.mission-control/dictionary and mounted dictionary graphs.",
                  stages~,
                )
              Connecting | Reconnecting =>
                @ui.loading_progress_card(
                  "Reconnecting to Mission Control…",
                  "Connection was interrupted while loading \{live.path}. Loading will resume automatically once reconnected.",
                  stages~,
                  interrupted=true,
                )
              Restarted | Stopped =>
                @ui.loading_progress_card(
                  "Server disconnected",
                  "Mission Control is no longer connected, so \{live.path} could not finish loading.",
                  stages~,
                  interrupted=true,
                )
            },
          )
        }
        (Some(_), Failed(err)) =>
          PerspectiveView::of_canvas(
            live_intent_status_view("Could not load Data Dictionary", err),
          )
        (None, _) => dictionary_workbench(model, ws, emit)
      }
    KnowledgeBase =>
      match active_ws {
        Some(live) => live_kb_workbench(model, live, emit, diagram_host)
        None => kb_workbench(model, ws, emit)
      }
    Rules => rules_workbench(model, emit)
  }
}

///|
fn concept_relation_row(
  heading : String,
  ids : ReadOnlyArray[ConceptId],
  ws : MockupWorkspace,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if ids.is_empty() {
    return @html.nothing
  }
  let buttons = ids
    .iter()
    .map(id => {
      let label = ws.concept(id).unwrap_or(default_concept_card()).label.as_str()
      @html.button(
        class="mc-chip-btn",
        on_click=emit(ConceptSelected(id)),
        label,
      )
    })
    .to_array()
  @html.div(
    style=[
      "display:flex;align-items:center;gap:0.375rem;flex-wrap:wrap;font-size:0.75rem",
    ],
    [
      @html.span(
        style=[
          "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);min-width:5rem",
        ],
        heading,
      ),
      @html.fragment(buttons),
    ],
  )
}

///|
/// Three-pane RDF/SKOS Data Dictionary workbench: graph & concept explorer,
/// Structured/Turtle/JSON-LD inspector, and live Prose Term Audit companion.
fn dictionary_workbench(
  model : Model,
  ws : MockupWorkspace,
  emit : @cmd.Emit[Msg],
) -> PerspectiveView {
  let all_concepts = ws.all_concepts()
  let filtered = all_concepts.filter(c => {
    concept_matches_filter(c, model.dict_graph, model.dict_query)
  })
  let concept = ws
    .concept(ws.active_concept())
    .unwrap_or(default_concept_card())
  let lookup = (id : ConceptId) => ws.concept(id)

  let graph_chips = [
      NamedGraphFilter::AllGraphs,
      @state.NamedGraphFilter::Graph(MountedPci),
      Graph(LocalPayments),
    ]
    .iter()
    .map(filter => {
      let active = model.dict_graph == filter
      @html.button(
        class=if active { "mc-chip-btn active" } else { "mc-chip-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(DictGraphChosen(filter)),
        filter.label(),
      )
    })
    .to_array()

  let concept_rows = if filtered.is_empty() {
    [
      @html.p(
        style=[
          "margin:0;padding:0.75rem;font-size:0.75rem;color:var(--rui-muted-foreground)",
        ],
        "No concepts match the active filter.",
      ),
    ]
  } else {
    filtered
    .iter()
    .map(card => {
      let active = card.id == concept.id
      @html.button(
        class=if active { "mc-out-item active" } else { "mc-out-item" },
        attrs=if active {
          @html.Attrs::build().aria_current("true")
        } else {
          @html.Attrs::build()
        },
        on_click=emit(ConceptSelected(card.id)),
        [
          @html.span(
            style=[
              "display:flex;flex-direction:column;gap:0.1875rem;min-width:0;flex:1;text-align:left",
            ],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.375rem",
                ],
                [
                  @html.span(
                    class="mc-cut",
                    style=["font-size:0.75rem;font-weight:600"],
                    card.label.as_str(),
                  ),
                  @html.span(
                    class=if card.is_deprecated() {
                      "mc-pill-warn"
                    } else {
                      "mc-pill-good"
                    },
                    if card.is_deprecated() {
                      "Deprecated"
                    } else {
                      "Active"
                    },
                  ),
                ],
              ),
              @html.span(
                class="mc-cut",
                style=[
                  "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
                ],
                "\{card.graph.label()} · \{card.access().label()}",
              ),
            ],
          ),
        ],
      )
    })
    .to_array()
  }

  let format_switch = {
    let item = (fmt : DictFormat) => {
      let active = model.dict_format == fmt
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(DictFormatChosen(fmt)),
        fmt.label(),
      )
    }
    @html.div(
      class="mc-seg",
      attrs=@html.Attrs::build()
        .role("group")
        .aria_label("Concept serialization format"),
      [item(DictStructured), item(DictTurtle), item(DictJsonLd)],
    )
  }

  let has_relations = !concept.broader.is_empty() ||
    !concept.narrower.is_empty() ||
    !concept.related.is_empty()

  let inspector_body = match model.dict_format {
    DictStructured =>
      @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.span(class="mc-kicker", "SKOS Definition"),
            @html.p(
              style=[
                "margin:0;font-size:0.875rem;line-height:1.65;color:var(--rui-foreground)",
              ],
              concept.definition.as_str(),
            ),
            if concept.alt_labels.is_empty() {
              @html.nothing
            } else {
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.375rem;flex-wrap:wrap;padding-top:0.375rem;border-top:1px solid var(--rui-border)",
                ],
                [
                  @html.span(
                    style=[
                      "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                    ],
                    "skos:altLabel",
                  ),
                  @html.fragment(
                    concept.alt_labels
                    .iter()
                    .map(alt => @html.span(class="mc-pill-brand", alt))
                    .to_array(),
                  ),
                ],
              )
            },
          ],
        ),
        if has_relations {
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
            ],
            [
              @html.span(class="mc-kicker", "SKOS Taxonomy & Relations"),
              concept_relation_row("skos:broader", concept.broader, ws, emit),
              concept_relation_row("skos:narrower", concept.narrower, ws, emit),
              concept_relation_row("skos:related", concept.related, ws, emit),
            ],
          )
        } else {
          @html.nothing
        },
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.375rem",
          ],
          [
            @html.span(class="mc-kicker", "SHACL & Policy Constraint"),
            @html.p(
              style=[
                "margin:0;font-size:0.8125rem;line-height:1.55;color:var(--rui-foreground)",
              ],
              concept.shacl,
            ),
          ],
        ),
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.span(class="mc-kicker", "Cross-Document Backlinks"),
            if concept.backlinks.is_empty() {
              @html.p(
                style=[
                  "margin:0;font-size:0.75rem;color:var(--rui-muted-foreground)",
                ],
                "No linked Review documents yet.",
              )
            } else {
              @html.div(
                style=["display:flex;flex-direction:column;gap:0.375rem"],
                concept.backlinks
                .iter()
                .map(bl => {
                  @html.button(
                    class="mc-out-item",
                    on_click=emit(OpenBacklinkInReview(bl.item, bl.doc)),
                    [
                      @html.span(
                        class="mc-cut",
                        style=[
                          "flex:1;text-align:left;font-size:0.75rem;font-weight:500",
                        ],
                        bl.label,
                      ),
                      @html.span(
                        style=[
                          "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--mc-cobalt)",
                        ],
                        "Review ->",
                      ),
                    ],
                  )
                })
                .to_array(),
              )
            },
          ],
        ),
      ])
    DictTurtle =>
      code_viewer(
        concept.to_turtle(lookup),
        lang=Turtle,
        label="Concept Turtle source",
        copy_id="mc-copy-concept-turtle",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        emit,
        fill=true,
      )
    DictJsonLd =>
      code_viewer(
        concept.to_json_ld(lookup),
        lang=JsonLd,
        label="Concept JSON-LD source",
        copy_id="mc-copy-concept-jsonld",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        emit,
        fill=true,
      )
  }

  let audits = ws.term_audits()
  let open_audits = audits.iter().filter(a => !a.status.is_resolved()).count()
  let audit_cards = audits
    .iter()
    .map(audit => {
      let (kind_label, kind_class, target, action_label) = match audit.kind {
        DeprecatedSynonym(target~) => {
          let target_label = ws
          .concept(target)
          .unwrap_or(default_concept_card()).label.as_str()
          ("Deprecated", "mc-pill-warn", target, "Normalize -> \{target_label}")
        }
        UnlinkedMention(target~) => {
          let target_label = ws
          .concept(target)
          .unwrap_or(default_concept_card()).label.as_str()
          (
            "Unlinked",
            "mc-pill-brand",
            target,
            "Accept link -> \{target_label}",
          )
        }
      }
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:0.625rem 0.75rem;display:flex;flex-direction:column;gap:0.375rem",
        ],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;gap:0.375rem",
            ],
            [
              @html.strong(style=["font-size:0.75rem"], "\"\{audit.mention}\""),
              @html.span(
                class=if audit.status.is_resolved() {
                  "mc-pill-good"
                } else {
                  kind_class
                },
                if audit.status.is_resolved() {
                  "Resolved"
                } else {
                  kind_label
                },
              ),
            ],
          ),
          @html.button(
            class="mc-dict-term",
            style=[
              "align-self:flex-start;font-family:var(--mc-mono);font-size:0.625rem;text-align:left",
            ],
            on_click=emit(OpenBacklinkInReview(audit.item, audit.doc)),
            audit.location,
          ),
          if audit.status.is_resolved() {
            @html.span(
              style=[
                "font-size:0.6875rem;font-weight:600;color:var(--mc-good-fg)",
              ],
              "✓ Resolved in workspace",
            )
          } else {
            @html.div(
              style=[
                "display:flex;flex-wrap:wrap;gap:0.375rem;align-items:center",
              ],
              [
                @rui.button(
                  variant=match audit.kind {
                    DeprecatedSynonym(..) => Default
                    UnlinkedMention(..) => Outline
                  },
                  size=Sm,
                  on_click=emit(TermAuditResolved(audit.id)),
                  action_label,
                ),
                @html.button(
                  class="mc-chip-btn",
                  on_click=emit(ConceptSelected(target)),
                  "Inspect",
                ),
              ],
            )
          },
        ],
      )
    })
    .to_array()

  // Navigation dock panel for the mockup Data Dictionary.
  let navigation : DockPanel = {
    id: "dictionary",
    icon: Database,
    label: "Dictionary",
    title: "Data dictionary",
    count: "\{filtered.length()}/\{all_concepts.length()}",
    content: [
      side_panel_header(
        title="Data dictionary",
        count="\{filtered.length()}/\{all_concepts.length()}",
        extras=[
          @html.div(
            style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
            attrs=@html.Attrs::build()
              .role("group")
              .aria_label("Named graph filter"),
            graph_chips,
          ),
          @rui.input(
            value=model.dict_query,
            placeholder="Filter concepts, IRI, synonym…",
            attrs=@html.Attrs::build().aria_label("Filter dictionary concepts"),
            on_input=@cmd.Emit(text => emit(DictQueryChanged(text))),
          ),
        ],
      ),
      @html.div(
        style=[
          "flex:1;overflow:auto;padding:0.5rem;display:flex;flex-direction:column;gap:0.25rem",
        ],
        concept_rows,
      ),
      @html.div(
        style=[
          "padding:0.75rem;border-top:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.375rem",
        ],
        [
          @html.span(class="mc-pane-title", "Add local concept"),
          @rui.input(
            value=model.dict_draft_label,
            placeholder="Concept label…",
            attrs=@html.Attrs::build().aria_label("New concept label"),
            on_input=@cmd.Emit(text => emit(DictDraftLabelChanged(text))),
          ),
          @rui.input(
            value=model.dict_draft_def,
            placeholder="Short SKOS definition…",
            attrs=@html.Attrs::build().aria_label("New concept definition"),
            on_input=@cmd.Emit(text => emit(DictDraftDefChanged(text))),
          ),
          match model.dict_draft_error {
            Some(err) =>
              @html.p(
                class="mc-warning",
                style=["margin:0;font-size:0.6875rem;font-weight:500"],
                err,
              )
            None => @html.nothing
          },
          @rui.button(
            size=Sm,
            on_click=emit(DictConceptSubmitted),
            "+ Add local concept",
          ),
        ],
      ),
    ],
  }
  let canvas = @html.div(
    class=if model.dict_format is (DictTurtle | DictJsonLd) {
      "mc-review-canvas code-mode"
    } else {
      "mc-review-canvas"
    },
    @html.article(
      style=if model.dict_format is (DictTurtle | DictJsonLd) {
        [
          "width:100%;flex:1;min-height:100%;display:flex;flex-direction:column;gap:0.875rem",
        ]
      } else {
        [
          "max-width:44rem;margin:0 auto;display:flex;flex-direction:column;gap:1rem",
        ]
      },
      [
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap;padding-bottom:0.75rem;border-bottom:1px solid var(--rui-border)",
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
                    @html.h2(
                      style=["margin:0;font-size:1.25rem;font-weight:700"],
                      concept.label.as_str(),
                    ),
                    @html.span(
                      class=if concept.is_deprecated() {
                        "mc-pill-warn"
                      } else {
                        "mc-pill-good"
                      },
                      if concept.is_deprecated() {
                        "Deprecated"
                      } else {
                        "Active"
                      },
                    ),
                    @html.span(class="mc-pill-brand", concept.access().label()),
                  ],
                ),
                @html.span(
                  style=[
                    "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--mc-cobalt);overflow-wrap:anywhere",
                  ],
                  "<\{concept.iri.as_str()}>",
                ),
                @html.span(
                  style=[
                    "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                  ],
                  "Graph: \{concept.graph_display()}",
                ),
              ],
            ),
            format_switch,
          ],
        ),
        inspector_body,
      ],
    ),
  )
  let inspector : DockPanel = {
    id: "audit",
    icon: Shield,
    label: "Audit",
    title: "Prose term audit",
    count: if open_audits == 0 {
      "Clean"
    } else {
      "\{open_audits} open"
    },
    content: [@html.div(class="mc-companion-body", audit_cards)],
  }
  { navigation: Some(navigation), canvas, inspector: [inspector], }
}

///|
/// Three-pane OKF Knowledge Base browser: source filter & doc list,
/// Preview/Source reader with clickable dictionary terms, and Link Neighborhood.
fn kb_workbench(
  model : Model,
  ws : MockupWorkspace,
  emit : @cmd.Emit[Msg],
) -> PerspectiveView {
  let all_docs = kb_documents()
  let filtered = all_docs.filter(doc => {
    kb_doc_matches_filter(doc, model.kb_source, model.kb_query)
  })
  let doc = kb_document(model.kb_doc)

  let source_chips = [
      KbSourceFilter::AllKbSources,
      @state.KbSourceFilter::Source(LocalOkf),
      Source(MountedRo),
    ]
    .iter()
    .map(src => {
      let active = model.kb_source == src
      @html.button(
        class=if active { "mc-chip-btn active" } else { "mc-chip-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(KbSourceChosen(src)),
        src.label(),
      )
    })
    .to_array()

  let doc_rows = if filtered.is_empty() {
    [
      @html.p(
        style=[
          "margin:0;padding:0.75rem;font-size:0.75rem;color:var(--rui-muted-foreground)",
        ],
        "No Knowledge Base documents match the active filter.",
      ),
    ]
  } else {
    filtered
    .iter()
    .map(d => {
      let active = d.id == doc.id
      @html.button(
        class=if active { "mc-out-item active" } else { "mc-out-item" },
        attrs=if active {
          @html.Attrs::build().aria_current("true")
        } else {
          @html.Attrs::build()
        },
        on_click=emit(KbDocChosen(d.id)),
        [
          @html.span(
            style=[
              "display:flex;flex-direction:column;gap:0.1875rem;min-width:0;flex:1;text-align:left",
            ],
            [
              @html.span(
                class="mc-cut",
                style=["font-size:0.75rem;font-weight:600"],
                d.title,
              ),
              @html.span(
                class="mc-cut",
                style=[
                  "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
                ],
                "\{d.kind.label()} · \{d.trust_tier}",
              ),
            ],
          ),
        ],
      )
    })
    .to_array()
  }

  let read_toggle = {
    let item = (mode : KbReadMode) => {
      let active = model.kb_read_mode == mode
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(KbReadModeChosen(mode)),
        mode.label(),
      )
    }
    @html.div(
      class="mc-seg",
      attrs=@html.Attrs::build()
        .role("group")
        .aria_label("Knowledge base reading mode"),
      [item(KbStructured), item(KbPreview), item(KbSource)],
    )
  }

  let mock_kb_key = "kb-mock:\{doc.path}"
  let mock_kb_reading = model.document_reading(
    doc_key=mock_kb_key,
    doc_title=doc.title,
    lines=doc.source_lines,
    has_frontmatter=true,
  )
  if model.focus_mode is Reading(_) {
    let entries = filtered
      .iter()
      .map(d => @reader.Entry(d.title, d.id == doc.id, emit(KbDocChosen(d.id))))
      .to_array()
    return PerspectiveView::of_canvas(
      @reader.view(model, mock_kb_reading, entries, emit),
    )
  }
  let mock_kb_estimate = mock_kb_reading.estimate()
  let mock_kb_script = mock_kb_reading.script()
  let mock_kb_narration : @ui.SectionNarration = if !model.voice_narration.is_enabled() ||
    !model.narration.can_speak() ||
    mock_kb_script.is_empty() {
    Hidden
  } else {
    Ready(
      active_section=model.active_narration_section(mock_kb_script.doc_key()),
      speakable_sections=mock_kb_script.speakable_sections(),
      on_read_section=sec_idx => {
        emit(NarrationStartRequested(mock_kb_script, FromSection(sec_idx)))
      },
    )
  }
  let mock_kb_reading_controls = @ui.reading_controls_bar(
    mock_kb_estimate,
    show_section_times=model.section_reading_time,
    on_toggle_section_times=emit(
      ActionChosen(ToggleSectionReadingTime(model.section_reading_time.other())),
    ),
    voice_narration=model.voice_narration,
    speech_availability=model.narration.availability,
    narration_status=model.narration_view_status(mock_kb_script.doc_key()),
    narration_error=model.narration.last_error,
    rate=model.speech_rate,
    has_speakable_content=!mock_kb_script.is_empty(),
    on_start=emit(NarrationStartRequested(mock_kb_script, FromDocument)),
    on_pause=emit(NarrationPauseRequested),
    on_resume=emit(NarrationResumeRequested),
    on_stop=emit(NarrationStopRequested),
    on_prev_section=emit(NarrationStepSection(Previous)),
    on_next_section=emit(NarrationStepSection(Next)),
    on_cycle_rate=emit(SpeechRateChosen(model.speech_rate.next())),
  )
  let doc_body = match model.kb_read_mode {
    KbStructured =>
      @ui.render_md_structured_sections(
        mock_kb_reading.sections(),
        "kb-mock-\{doc.path}",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        on_copy=(src, btn_id) => emit(CopyCodeRequested(src, btn_id)),
        appearance=model.appearance,
        diagram_zoom=id => model.diagram_zoom(id),
        on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
        on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
        show_section_times=model.section_reading_time,
        narration=mock_kb_narration,
        section_estimates=mock_kb_estimate.sections(),
      )
    KbPreview => {
      let render_kb_spans = (spans : ReadOnlyArray[@state.ProseSpan]) => {
        spans
        .iter()
        .map(span => {
          match span {
            Plain(text) => @html.text(text)
            Keyword(kw) => @html.span(class="mc-ears-kw", kw)
            Term(concept, label, deprecated~) =>
              @html.button(
                class=if deprecated {
                  "mc-dict-term deprecated"
                } else {
                  "mc-dict-term"
                },
                on_click=emit(OpenConceptInDictionary(concept)),
                label,
              )
          }
        })
        .to_array()
      }
      let para_nodes : Array[@html.Html] = doc.paragraphs
        .iter()
        .map(spans => {
          @html.p(
            style=[
              "margin:0;font-size:0.9375rem;line-height:1.8;color:var(--rui-foreground)",
            ],
            render_kb_spans(spans),
          )
        })
        .to_array()
      match mock_kb_estimate.sections().get(0) {
        Some(sec0) => {
          let sec_idx = sec0.index()
          let is_speaking = match mock_kb_narration {
            Ready(active_section=Some(active), ..) => active == sec_idx
            _ => false
          }
          let badge_node : @html.Html = if model.section_reading_time.is_shown() {
            let lbl = sec0.duration().section_label()
            if lbl.is_empty() {
              @html.nothing
            } else {
              @html.span(class="mc-section-time-badge", [
                @assets.decorative_icon(Clock, size=Xs),
                @html.span(lbl),
              ])
            }
          } else {
            @html.nothing
          }
          let listen_btn : @html.Html = match mock_kb_narration {
            Ready(on_read_section~, speakable_sections~, ..) if speakable_sections.contains(
                sec_idx,
              ) =>
              @html.button(
                type_="button",
                class=if is_speaking {
                  "mc-section-speak-btn active"
                } else {
                  "mc-section-speak-btn"
                },
                title=if is_speaking {
                  "Reading \"\{sec0.title()}\" aloud"
                } else {
                  "Read \"\{sec0.title()}\" aloud"
                },
                attrs=@html.Attrs::build().aria_label(
                  if is_speaking {
                    "Reading \{sec0.title()} aloud"
                  } else {
                    "Read \{sec0.title()} aloud"
                  },
                ),
                on_click=on_read_section(sec_idx),
                @assets.decorative_icon(
                  if is_speaking {
                    Volume2
                  } else {
                    Play
                  },
                  size=Xs,
                ),
              )
            _ => @html.nothing
          }
          let base_attrs = @html.Attrs::build().data_set(
            "speech-section",
            "\{sec_idx.as_int()}",
          )
          let sec_attrs = if is_speaking {
            base_attrs.aria_current("true")
          } else {
            base_attrs
          }
          @html.div(
            class=if is_speaking {
              "mc-struct-section speaking"
            } else {
              "mc-struct-section"
            },
            attrs=sec_attrs,
            [
              @html.div(class="mc-struct-heading", [
                @html.h3(class="mc-struct-title", sec0.title()),
                @html.span(class="mc-struct-heading-tools", [
                  badge_node, listen_btn,
                ]),
              ]),
              ..para_nodes,
            ],
          )
        }
        None =>
          @html.div(
            style=["display:flex;flex-direction:column;gap:0.75rem"],
            para_nodes,
          )
      }
    }
    KbSource =>
      source_view(
        doc.source_lines.iter().join("\n"),
        lang=Markdown,
        label="Line-numbered knowledge base source",
        copy_id="mc-copy-kb-source",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        model,
        emit,
        fill=true,
      )
  }

  let incoming = all_docs.filter(other => {
    other.id != doc.id && other.links.contains(doc.id)
  })

  // Navigation dock panel for the mockup Knowledge Base.
  let navigation : DockPanel = {
    id: "docs",
    icon: BookOpen,
    label: "Docs",
    title: "Knowledge base",
    count: "\{filtered.length()}/\{all_docs.length()}",
    content: [
      side_panel_header(
        title="Knowledge base",
        count="\{filtered.length()}/\{all_docs.length()}",
        extras=[
          @html.div(
            style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
            attrs=@html.Attrs::build()
              .role("group")
              .aria_label("Knowledge base source filter"),
            source_chips,
          ),
          @rui.input(
            value=model.kb_query,
            placeholder="Search knowledge base…",
            attrs=@html.Attrs::build().aria_label("Search knowledge base"),
            on_input=@cmd.Emit(text => emit(KbQueryChanged(text))),
          ),
        ],
      ),
      @html.div(
        style=[
          "flex:1;overflow:auto;padding:0.5rem;display:flex;flex-direction:column;gap:0.25rem",
        ],
        doc_rows,
      ),
    ],
  }
  let canvas = @html.div(
    class=if model.kb_read_mode is KbSource {
      "mc-review-canvas code-mode"
    } else {
      "mc-review-canvas"
    },
    @html.article(
      style=if model.kb_read_mode is KbSource {
        [
          "width:100%;flex:1;min-height:100%;display:flex;flex-direction:column;gap:0.875rem",
        ]
      } else {
        [
          "max-width:44rem;margin:0 auto;display:flex;flex-direction:column;gap:1rem",
        ]
      },
      [
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap;padding-bottom:0.75rem;border-bottom:1px solid var(--rui-border)",
          ],
          [
            @html.div(
              style=[
                "display:flex;flex-direction:column;gap:0.25rem;min-width:0;flex:1",
              ],
              [
                @html.span(
                  style=[
                    "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                  ],
                  doc.path,
                ),
                @html.div(
                  style=[
                    "display:flex;align-items:center;gap:0.375rem;flex-wrap:wrap",
                  ],
                  [
                    @html.h2(
                      style=["margin:0;font-size:1.25rem;font-weight:700"],
                      doc.title,
                    ),
                    @html.span(class="mc-pill-brand", doc.kind.label()),
                    @html.span(class="mc-pill-good", doc.trust_tier),
                  ],
                ),
                @html.p(
                  style=[
                    "margin:0;font-size:0.8125rem;font-style:italic;color:var(--rui-muted-foreground)",
                  ],
                  doc.summary,
                ),
              ],
            ),
            read_toggle,
          ],
        ),
        mock_kb_reading_controls,
        doc_body,
      ],
    ),
  )
  let inspector : DockPanel = {
    id: "links",
    icon: Link,
    label: "Links",
    title: "Link neighborhood",
    count: "",
    content: [
      @html.div(class="mc-companion-body", [
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:center;gap:0.4rem",
          ],
          [
            @html.span(class="mc-kicker", "Reading Time"),
            @html.span(
              style=[
                "font-family:var(--mc-mono);font-size:0.65rem;color:var(--rui-muted-foreground)",
              ],
              title=mock_kb_estimate.detail_tooltip(),
              mock_kb_estimate.duration().document_label(),
            ),
          ],
        ),
        @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
          @html.span(class="mc-kicker", "Linked Documents"),
          if doc.links.is_empty() {
            @html.span(
              style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
              "None",
            )
          } else {
            @html.fragment(
              doc.links
              .iter()
              .map(target_id => {
                let target = kb_document(target_id)
                @html.button(
                  class="mc-out-item",
                  on_click=emit(KbDocChosen(target.id)),
                  [
                    @html.span(
                      class="mc-cut",
                      style=["font-size:0.75rem;font-weight:500"],
                      target.title,
                    ),
                  ],
                )
              })
              .to_array(),
            )
          },
        ]),
        @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
          @html.span(class="mc-kicker", "Incoming Backlinks"),
          if incoming.is_empty() {
            @html.span(
              style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
              "None",
            )
          } else {
            @html.fragment(
              incoming
              .iter()
              .map(other => {
                @html.button(
                  class="mc-out-item",
                  on_click=emit(KbDocChosen(other.id)),
                  [
                    @html.span(
                      class="mc-cut",
                      style=["font-size:0.75rem;font-weight:500"],
                      other.title,
                    ),
                  ],
                )
              })
              .to_array(),
            )
          },
        ]),
        @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
          @html.span(class="mc-kicker", "Dictionary Terms"),
          @html.div(
            style=["display:flex;flex-wrap:wrap;gap:0.375rem"],
            doc.concepts
            .iter()
            .map(cid => {
              let card = ws.concept(cid).unwrap_or(default_concept_card())
              @html.button(
                class="mc-chip-btn",
                on_click=emit(OpenConceptInDictionary(cid)),
                card.label.as_str(),
              )
            })
            .to_array(),
          ),
        ]),
      ]),
    ],
  }
  { navigation: Some(navigation), canvas, inspector: [inspector], }
}
