// Pure Plan perspective views: board, intents and specifications
// for both mockup and live OpenSpec workspaces.

///|
/// Segmented view switcher for the Plan perspective (`Board`, `Intents`,
/// `Specifications`).
pub fn view_switch(
  current : @state.PlanView,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let item = (view : @state.PlanView, label : String) => {
    let active = current == view
    @html.button(
      class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
      attrs=@html.Attrs::build().aria_pressed(active.to_string()),
      on_click=emit(@state.PlanViewChosen(view)),
      label,
    )
  }
  @html.div(
    class="mc-seg",
    attrs=@html.Attrs::build().role("group").aria_label("Plan view"),
    [
      item(Board, "Board"),
      item(Intents, "Intents"),
      item(Specs, "Specifications"),
    ],
  )
}

///|
/// Mockup Plan perspective for the demonstration workspace.
pub fn mockup_view(
  _project : @app.Project,
  ws : @state.MockupWorkspace,
  view : @state.PlanView,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let content = match view {
    Board => {
      let cols = ws
        .stages()
        .iter()
        .map(stage => {
          let cards = ws.items().filter(item => item.stage == stage.id)
          let out_hint = match stage.outputs.get(0) {
            Some(first) => "Out: \{first}"
            None => ""
          }
          @html.div(
            class="mc-zen-col",
            style=["--col-accent:\{@state.stage_accent(stage.id)}"],
            [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.375rem",
                ],
                [
                  @html.span(style=["font-size:0.8125rem;font-weight:650"], [
                    @html.text(stage.id.label()),
                    @html.span(
                      style=[
                        "margin-inline-start:0.375rem;color:var(--rui-muted-foreground);font-weight:500",
                      ],
                      "\{cards.length()}",
                    ),
                  ]),
                  if stage.id.is_gate() {
                    @html.span(class="mc-pill-warn", "Gate")
                  } else {
                    @html.nothing
                  },
                ],
              ),
              @html.div(
                style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
                out_hint,
              ),
              @html.div(
                style=["display:flex;flex-direction:column;gap:0.5rem"],
                cards.iter().map(card => zen_card(card, ws, emit)).to_array(),
              ),
            ],
          )
        })
        .to_array()
      @html.div(class="mc-zen-board", cols)
    }
    Intents => mockup_intents_view(ws, emit)
    Specs =>
      @ui.status_notice_card(
        "Workspace Specifications", "Open a live OpenSpec workspace with committed openspec/specs/ documents to browse and filter its specifications here.",
      )
    StateMachine | Bpmn => @html.nothing
  }
  @html.div(
    class="mc-plan-scroll",
    style=[
      "flex:1;min-height:0;overflow:auto;padding:1rem 1.25rem 1.5rem;display:flex;flex-direction:column;gap:1rem",
    ],
    content,
  )
}

///|
fn zen_card(
  card : @state.WorkflowItem,
  ws : @state.MockupWorkspace,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let eval = ws.evaluate_gates(card)
  let ready = eval.target is Some(_) && eval.all_passed()
  let clean_count = card.artifacts.iter().filter(a => a.status == Clean).count()
  let selected = card.id == ws.selected_item() && ws.inspector_open()
  let status_text = match eval.target {
    None => "Synced & archived"
    Some(next) =>
      if ready {
        "Ready -> \{next.label()}"
      } else {
        "\{eval.open_count()} gates open"
      }
  }
  let status_color = if card.stage == Archived {
    "var(--rui-muted-foreground)"
  } else if ready {
    "var(--mc-good-fg)"
  } else {
    "var(--mc-wait-fg)"
  }
  let kind_label = match card.kind {
    Change => "CHANGE"
    Intent => "INTENT"
  }
  let kind_color = match card.kind {
    Change => "var(--mc-cobalt)"
    Intent => "var(--mc-brand-fg)"
  }
  let segments = card.artifacts
    .iter()
    .map(art => {
      let cls = match art.status {
        Clean => "mc-seg-ok"
        Warning => "mc-seg-warn"
        Missing => "mc-seg-miss"
      }
      @html.span(class=cls, title="\{art.kind.label()}", @html.nothing)
    })
    .to_array()
  @html.button(
    id=@state.workflow_item_trigger_id(Plan, Board, card.id),
    class=if selected { "mc-zen-card selected" } else { "mc-zen-card" },
    attrs=@html.Attrs::build().aria_expanded(selected.to_string()),
    on_click=emit(@state.ItemSelected(card.id)),
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.375rem;width:100%",
        ],
        [
          @html.span(
            style=[
              "font-size:0.625rem;font-weight:700;letter-spacing:0.05em;color:\{kind_color}",
            ],
            "• \{kind_label}",
          ),
          @html.span(
            class=@ui.grade_badge_class(card.grade().label()),
            "\{card.grade().label()} · \{card.score.value()}",
          ),
        ],
      ),
      @html.div(
        style=[
          "font-size:0.8125rem;font-weight:650;line-height:1.3;text-align:left",
        ],
        card.title,
      ),
      @html.div(
        style=[
          "font-size:0.6875rem;color:var(--rui-muted-foreground);text-align:left",
        ],
        card.intent,
      ),
      @html.div(class="mc-seg-bar", segments),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;font-size:0.6875rem;color:var(--rui-muted-foreground);width:100%",
        ],
        [
          @html.span(
            "\{clean_count}/\{card.artifacts.length()} artifacts clean",
          ),
          if card.progress.total() > 0 {
            @html.span("\{card.progress.done()}/\{card.progress.total()} tasks")
          } else {
            @html.nothing
          },
        ],
      ),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;padding-top:0.375rem;border-top:1px solid var(--rui-border);font-size:0.6875rem;width:100%",
        ],
        [
          @html.span(
            style=["font-weight:600;color:\{status_color}"],
            status_text,
          ),
          @html.span(
            style=["color:var(--rui-muted-foreground);font-size:0.625rem"],
            card.adapter.label(),
          ),
        ],
      ),
    ],
  )
}

///|
fn live_plan_card(
  source : String,
  item : @app.WireIntentItem,
  eval : @app.WireItemEvaluation?,
  selected : Bool,
  inspector_open : Bool,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let (status_text, status_color) = match eval {
    Some(ev) =>
      if ev.gates_passed {
        ("Rego Gates Passed", "var(--mc-good-fg)")
      } else {
        let open = ev.gates.iter().filter(g => !g.passed).count()
        ("\{open} Rego gate(s) open", "var(--mc-wait-fg)")
      }
    None => @state.live_status_label(item.status)
  }
  let score_badge = match eval {
    Some(ev) =>
      match ev.outcome {
        Scored(score~, grade~) =>
          @html.span(
            class=@ui.grade_badge_class(grade.to_string()),
            "\{grade} · \{@state.format_shown_score(score)}",
          )
        Unscored => @html.span(class="mc-pill-muted", "No score")
      }
    None => @html.span(class="mc-pill-good", source)
  }
  let segments = item.packet.documents
    .iter()
    .map(doc => {
      @html.span(
        class="mc-seg-ok",
        title="\{doc.role.label()}: \{doc.path}",
        @html.nothing,
      )
    })
    .to_array()
  let trigger_id = @state.live_item_trigger_id(Plan, Board, item.id)
  let is_expanded = selected && inspector_open
  @html.button(
    id=trigger_id,
    class=if selected { "mc-zen-card selected" } else { "mc-zen-card" },
    attrs=@html.Attrs::build().aria_expanded(is_expanded.to_string()),
    on_click=emit(@state.LiveIntentOpened(item.id, trigger_id)),
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.375rem;width:100%",
        ],
        [
          @html.span(
            style=[
              "font-size:0.625rem;font-weight:700;letter-spacing:0.05em;color:var(--mc-cobalt)",
            ],
            "• CHANGE",
          ),
          score_badge,
        ],
      ),
      @html.div(
        style=[
          "font-size:0.8125rem;font-weight:650;line-height:1.3;text-align:left",
        ],
        item.title,
      ),
      @html.div(
        style=[
          "font-size:0.6875rem;font-family:var(--mc-mono);color:var(--rui-muted-foreground);text-align:left",
        ],
        item.slug,
      ),
      if !segments.is_empty() {
        @html.div(class="mc-seg-bar", segments)
      } else {
        @html.nothing
      },
      @html.div(
        style=[
          "display:flex;justify-content:space-between;font-size:0.6875rem;color:var(--rui-muted-foreground);width:100%",
        ],
        [
          @html.span("\{item.packet.documents.length()} artifacts"),
          if item.task_progress.total > 0 {
            @html.span(
              "\{item.task_progress.completed}/\{item.task_progress.total} tasks",
            )
          } else {
            @html.nothing
          },
        ],
      ),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;padding-top:0.375rem;border-top:1px solid var(--rui-border);font-size:0.6875rem;width:100%",
        ],
        [
          @html.span(
            style=["font-weight:600;color:\{status_color}"],
            status_text,
          ),
          @html.span(
            style=["color:var(--rui-muted-foreground);font-size:0.625rem"],
            item.adapter.to_string(),
          ),
        ],
      ),
    ],
  )
}

///|
fn short_plan_spec_domain(path : String) -> String {
  let trimmed = match path.strip_prefix("openspec/specs/") {
    Some(rest) => rest.to_owned()
    None => path
  }
  match trimmed.strip_suffix("/spec.md") {
    Some(rest) => rest.to_owned()
    None =>
      match trimmed.strip_suffix(".md") {
        Some(rest) => rest.to_owned()
        None => trimmed
      }
  }
}

///|
fn clean_spec_summary(raw : String) -> String {
  raw
  .trim()
  .to_owned()
  .replace_all(old="`", new="")
  .replace_all(old="**", new="")
}

///|
priv enum SpecDomainTone {
  Brand
  Cobalt
  Good
  Wait
}

///|
fn SpecDomainTone::css_class(self : SpecDomainTone) -> String {
  match self {
    Brand => "tone-brand"
    Cobalt => "tone-cobalt"
    Good => "tone-good"
    Wait => "tone-wait"
  }
}

///|
fn spec_domain_visual(domain : String) -> (@assets.Icon, SpecDomainTone) {
  if domain.has_prefix("app/") || domain == "app" {
    (@assets.Monitor, Brand)
  } else if domain.has_prefix("cli/") || domain == "cli" {
    (@assets.Terminal, Cobalt)
  } else if domain.has_prefix("rego/") || domain == "rego" {
    (@assets.Shield, Wait)
  } else if domain.has_prefix("okf/") ||
    domain == "okf" ||
    domain.has_prefix("docs-") {
    (@assets.BookOpen, Good)
  } else if domain.has_prefix("rdf/") || domain == "rdf" {
    (@assets.Database, Cobalt)
  } else if domain.has_prefix("ears/") || domain.has_prefix("mdc/") {
    (@assets.FileText, Brand)
  } else if domain.has_prefix("contracts/") || domain == "contracts" {
    (@assets.Link, Cobalt)
  } else if domain.has_prefix("tooling/") || domain.has_prefix("tools/") {
    (@assets.Wrench, Wait)
  } else {
    (@assets.Layers, Good)
  }
}

///|
fn spec_glyph_tile(
  domain : String,
  compact~ : Bool = false,
) -> (@html.Html, String) {
  let (icon, tone) = spec_domain_visual(domain)
  let tone_cls = tone.css_class()
  let size : @assets.IconSize = if compact { Lg } else { Icon }
  let cls = if compact {
    "mc-spec-glyph sm \{tone_cls}"
  } else {
    "mc-spec-glyph \{tone_cls}"
  }
  (@html.span(class=cls, @assets.decorative_icon(icon, size~)), tone_cls)
}

///|
fn intent_stage_visual(
  stage : @state.StageId,
) -> (@assets.Icon, SpecDomainTone) {
  match stage {
    Explore => (@assets.Search, Brand)
    Propose => (@assets.FileText, Cobalt)
    Implement => (@assets.Wrench, Cobalt)
    VerifyGate | SecurityGate => (@assets.Shield, Wait)
    Archived => (@assets.Check, Good)
  }
}

///|
fn intent_glyph_tile(
  stage : @state.StageId,
  compact~ : Bool = false,
) -> (@html.Html, String) {
  let (icon, tone) = intent_stage_visual(stage)
  let tone_cls = tone.css_class()
  let size : @assets.IconSize = if compact { Lg } else { Icon }
  let cls = if compact {
    "mc-spec-glyph sm \{tone_cls}"
  } else {
    "mc-spec-glyph \{tone_cls}"
  }
  (@html.span(class=cls, @assets.decorative_icon(icon, size~)), tone_cls)
}

///|
fn live_intent_summary(item : @app.WireIntentItem) -> String {
  for doc in item.packet.documents {
    let cleaned = clean_spec_summary(doc.summary)
    if !cleaned.is_empty() {
      return cleaned
    }
  }
  item.origin_path
}

///|
fn mockup_intents_view(
  ws : @state.MockupWorkspace,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let items = ws.items()
  if items.is_empty() {
    return @ui.status_notice_card(
      "No Active Intents or Changes", "Add an active change or intent item through a configured workflow adapter to browse, inspect gates, and track SDLC progress here.",
    )
  }
  let cards = items
    .iter()
    .map(card => {
      let eval = ws.evaluate_gates(card)
      let ready = eval.target is Some(_) && eval.all_passed()
      let (glyph, tone_cls) = intent_glyph_tile(card.stage)
      let selected = card.id == ws.selected_item() && ws.inspector_open()
      let kind_label = match card.kind {
        Change => "Change"
        Intent => "Intent"
      }
      let status_text = match eval.target {
        None => "Archived"
        Some(next) =>
          if ready {
            "Ready -> \{next.label()}"
          } else {
            "\{eval.open_count()} gates open"
          }
      }
      @html.button(
        id=@state.workflow_item_trigger_id(Plan, Intents, card.id),
        type_="button",
        class="mc-surface-card mc-spec-small-card \{tone_cls}",
        title="Inspect \{card.title}",
        attrs=@html.Attrs::build().aria_expanded(selected.to_string()),
        on_click=emit(@state.ItemSelected(card.id)),
        [
          @html.div(class="mc-spec-small-head", [
            glyph,
            @html.div(class="mc-spec-small-heading", [
              @html.span(class="mc-cut mc-spec-small-title", card.title),
              @html.span(
                class="mc-cut mc-spec-small-domain",
                "\{kind_label} · \{card.stage.label()} · \{card.adapter.label()}",
              ),
            ]),
            @html.span(
              class=@ui.grade_badge_class(card.grade().label()),
              "\{card.grade().label()} · \{card.score.value()}",
            ),
          ]),
          @html.span(class="mc-spec-small-summary", card.intent),
          @html.div(class="mc-spec-small-foot", [
            @html.div(class="mc-spec-small-metrics", [
              @html.span(class="mc-spec-micro-meta", status_text),
              if card.progress.total() > 0 {
                @html.span(
                  class="mc-spec-micro-meta",
                  "\{card.progress.done()}/\{card.progress.total()} tasks",
                )
              } else {
                @html.nothing
              },
            ]),
            @html.span(
              class="mc-spec-small-arrow",
              @assets.decorative_icon(@assets.ChevronRight, size=Lg),
            ),
          ]),
        ],
      )
    })
    .to_array()
  @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
    @html.div(style=["display:flex;flex-direction:column;gap:0.15rem"], [
      @html.span(
        class="mc-kicker",
        "Active Intents & Changes (\{items.length()})",
      ),
      @html.span(
        style=[
          "font-size:0.75rem;color:var(--rui-muted-foreground);font-variant-numeric:tabular-nums",
        ],
        "\{items.length()} workflow items across configured intent adapters",
      ),
    ]),
    @html.div(class="mc-specs-small-grid", cards),
  ])
}

///|
fn live_intents_view(
  source : String,
  items : ReadOnlyArray[@app.WireIntentItem],
  live_sdlc : @app.WorkspaceSdlc?,
  selected_id : String,
  inspector_open : Bool,
  query : String,
  layout : @state.SpecsLayout,
  preferred_cols : @state.SpecsPanelColumns,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  if items.is_empty() {
    return @ui.status_notice_card(
      "No Active Intents or Changes", "Add an active change or intent item through a configured workflow adapter (such as openspec/changes/<slug>/) to browse, filter, inspect gates, and open its reading packet here.",
    )
  }
  let q = query.trim().to_owned().to_lower()
  let mut total_artifacts = 0
  let mut total_tasks = 0
  let mut completed_tasks = 0
  let filtered : Array[(Int32, @app.WireIntentItem, @state.StageId, String)] = []
  for idx = 0; idx < items.length(); idx = idx + 1 {
    let item = items[idx]
    let stage = @state.live_stage_of(item.stage)
    let summary = live_intent_summary(item)
    total_artifacts += item.packet.documents.length()
    total_tasks += item.task_progress.total
    completed_tasks += item.task_progress.completed
    let adapter_name = item.adapter.to_string()
    let matches = q.is_empty() ||
      item.title.to_lower().contains(q) ||
      item.slug.to_lower().contains(q) ||
      item.stage.to_lower().contains(q) ||
      stage.label().to_lower().contains(q) ||
      adapter_name.to_lower().contains(q) ||
      item.origin_path.to_lower().contains(q) ||
      summary.to_lower().contains(q)
    if matches {
      filtered.push((idx, item, stage, summary))
    }
  }
  let is_cards = layout is SmallCards
  let is_grid = layout is DataGrid
  let is_panels = layout is CardPanels(_)
  let active_cols : @state.SpecsPanelColumns = match layout {
    CardPanels(cols) => cols
    SmallCards | DataGrid => preferred_cols
  }
  let mode_btn = (
    active : Bool,
    target : @state.SpecsLayout,
    icon : @assets.Icon,
    label : String,
  ) => {
    @html.button(
      type_="button",
      class=if active {
        "mc-seg-btn mc-seg-btn-icon active"
      } else {
        "mc-seg-btn mc-seg-btn-icon"
      },
      attrs=@html.Attrs::build().aria_pressed(active.to_string()),
      on_click=emit(@state.PlanIntentsLayoutChosen(target)),
      [@assets.decorative_icon(icon, size=Md), @html.span(label)],
    )
  }
  let col_picker : @html.Html = if is_panels {
    let col_btn = (cols : @state.SpecsPanelColumns, label : String) => {
      let active = active_cols == cols
      @html.button(
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        title="Show \{cols.count()} intent panel(s) per row",
        attrs=@html.Attrs::build()
          .aria_label("\{cols.count()} columns")
          .aria_pressed(active.to_string()),
        on_click=emit(@state.PlanIntentsLayoutChosen(CardPanels(cols))),
        label,
      )
    }
    @html.div(
      class="mc-seg",
      attrs=@html.Attrs::build()
        .role("group")
        .aria_label("Visible intent panel columns"),
      [col_btn(OneCol, "1"), col_btn(TwoCols, "2"), col_btn(ThreeCols, "3")],
    )
  } else {
    @html.nothing
  }
  let layout_controls = @html.div(
    style=["display:inline-flex;align-items:center;gap:0.45rem;flex-wrap:wrap"],
    [
      @html.div(
        class="mc-seg",
        attrs=@html.Attrs::build().role("group").aria_label("Intents layout"),
        [
          mode_btn(is_cards, SmallCards, @assets.LayoutGrid, "Cards"),
          mode_btn(is_grid, DataGrid, @assets.List, "Grid"),
          mode_btn(
            is_panels,
            CardPanels(active_cols),
            @assets.Columns,
            "Panels",
          ),
        ],
      ),
      col_picker,
    ],
  )
  let item_status_info = (item : @app.WireIntentItem) => {
    let eval = @state.live_eval_for(live_sdlc, item.id)
    let (status_text, status_color) = match eval {
      Some(ev) =>
        if ev.gates_passed {
          ("Rego Gates Passed", "var(--mc-good-fg)")
        } else {
          let open = ev.gates.iter().filter(g => !g.passed).count()
          ("\{open} Rego gate(s) open", "var(--mc-wait-fg)")
        }
      None => @state.live_status_label(item.status)
    }
    let score_badge = match eval {
      Some(ev) =>
        match ev.outcome {
          Scored(score~, grade~) =>
            @html.span(
              class=@ui.grade_badge_class(grade.to_string()),
              "\{grade} · \{@state.format_shown_score(score)}",
            )
          Unscored => @html.span(class="mc-pill-muted", "No score")
        }
      None => @html.span(class="mc-pill-good", source)
    }
    (status_text, status_color, score_badge)
  }
  let body : @html.Html = if filtered.is_empty() {
    @html.div(
      class="mc-surface-card",
      style=[
        "padding:1rem 1.25rem;font-size:0.8125rem;color:var(--rui-muted-foreground)",
      ],
      "No intents or changes match \"\{query}\".",
    )
  } else {
    match layout {
      SmallCards => {
        let cards = filtered
          .iter()
          .map(entry => {
            let (_, item, stage, summary) = entry
            let (glyph, tone_cls) = intent_glyph_tile(stage)
            let (status_text, status_color, score_badge) = item_status_info(
              item,
            )
            let trigger_id = @state.live_item_trigger_id(Plan, Intents, item.id)
            let is_expanded = item.id == selected_id && inspector_open
            let segments = item.packet.documents
              .iter()
              .map(doc => {
                @html.span(
                  class="mc-seg-ok",
                  title="\{doc.role.label()}: \{doc.path}",
                  @html.nothing,
                )
              })
              .to_array()
            @html.button(
              id=trigger_id,
              type_="button",
              class="mc-surface-card mc-spec-small-card \{tone_cls}",
              title="Inspect \{item.title} (\{item.slug})",
              attrs=@html.Attrs::build().aria_expanded(is_expanded.to_string()),
              on_click=emit(@state.LiveIntentOpened(item.id, trigger_id)),
              [
                @html.div(class="mc-spec-small-head", [
                  glyph,
                  @html.div(class="mc-spec-small-heading", [
                    @html.span(class="mc-cut mc-spec-small-title", item.title),
                    @html.span(
                      class="mc-cut mc-spec-small-domain",
                      "\{stage.label()} · \{item.adapter.to_string()} · \{item.slug}",
                    ),
                  ]),
                  score_badge,
                ]),
                if !summary.is_empty() {
                  @html.span(class="mc-spec-small-summary", summary)
                } else {
                  @html.nothing
                },
                if !segments.is_empty() {
                  @html.div(class="mc-seg-bar", segments)
                } else {
                  @html.nothing
                },
                @html.div(class="mc-spec-small-foot", [
                  @html.div(class="mc-spec-small-metrics", [
                    @html.span(
                      class="mc-spec-micro-meta",
                      style=["font-weight:600;color:\{status_color}"],
                      status_text,
                    ),
                    @html.span(
                      class="mc-spec-micro-meta",
                      "\{item.packet.documents.length()} artifacts",
                    ),
                    if item.task_progress.total > 0 {
                      @html.span(
                        class="mc-spec-micro-meta",
                        "\{item.task_progress.completed}/\{item.task_progress.total} tasks",
                      )
                    } else {
                      @html.nothing
                    },
                  ]),
                  @html.span(
                    class="mc-spec-small-arrow",
                    @assets.decorative_icon(@assets.ChevronRight, size=Lg),
                  ),
                ]),
              ],
            )
          })
          .to_array()
        @html.div(class="mc-specs-small-grid", cards)
      }
      DataGrid => {
        let rows = filtered
          .iter()
          .map(entry => {
            let (idx, item, stage, summary) = entry
            let (glyph, _) = intent_glyph_tile(stage, compact=true)
            let (status_text, status_color, score_badge) = item_status_info(
              item,
            )
            let trigger_id = @state.live_item_trigger_id(Plan, Intents, item.id)
            let is_expanded = item.id == selected_id && inspector_open
            let progress_text = if item.task_progress.total > 0 {
              "\{item.task_progress.completed}/\{item.task_progress.total} tasks"
            } else {
              "\{item.packet.documents.length()} artifacts"
            }
            @html.tr(class="mc-specs-grid-row", [
              @html.td(class="mc-specs-grid-num", "\{idx + 1}"),
              @html.td(class="mc-specs-grid-title-cell", [
                @html.button(
                  id=trigger_id,
                  type_="button",
                  class="mc-specs-grid-title-btn",
                  attrs=@html.Attrs::build().aria_expanded(
                    is_expanded.to_string(),
                  ),
                  on_click=emit(@state.LiveIntentOpened(item.id, trigger_id)),
                  [
                    glyph,
                    @html.span(class="mc-specs-grid-title-stack", [
                      @html.span(class="mc-specs-grid-title", item.title),
                      @html.span(
                        class="mc-cut mc-specs-grid-sub",
                        if !summary.is_empty() {
                          summary
                        } else {
                          item.slug
                        },
                      ),
                    ]),
                  ],
                ),
              ]),
              @html.td(class="mc-specs-grid-metric", [
                @html.span(class="mc-chip-tag", stage.label()),
              ]),
              @html.td(class="mc-specs-grid-domain", item.adapter.to_string()),
              @html.td(class="mc-specs-grid-metric", progress_text),
              @html.td(class="mc-specs-grid-metric", [
                @html.div(
                  style=["display:inline-flex;align-items:center;gap:0.35rem"],
                  [
                    score_badge,
                    @html.span(
                      style=[
                        "font-size:0.75rem;font-weight:600;color:\{status_color}",
                      ],
                      status_text,
                    ),
                  ],
                ),
              ]),
              @html.td(class="mc-specs-grid-action", [
                @rui.button(
                  variant=Ghost,
                  size=Sm,
                  on_click=emit(@state.LivePacketOpened(item.id, 0)),
                  "Review →",
                ),
              ]),
            ])
          })
          .to_array()
        @html.div(class="mc-specs-table-wrap", [
          @html.table(class="mc-specs-table", [
            @html.thead([
              @html.tr([
                @html.th("#"),
                @html.th("Intent / Change"),
                @html.th("Stage"),
                @html.th("Adapter"),
                @html.th("Progress"),
                @html.th("Gates & Status"),
                @html.th(""),
              ]),
            ]),
            @html.tbody(rows),
          ]),
        ])
      }
      CardPanels(cols) => {
        let cols_cls = match cols {
          OneCol => "mc-specs-panels cols-1"
          TwoCols => "mc-specs-panels cols-2"
          ThreeCols => "mc-specs-panels cols-3"
        }
        let max_preview = match cols {
          OneCol => 8
          TwoCols => 5
          ThreeCols => 4
        }
        let panels = filtered
          .iter()
          .map(entry => {
            let (_, item, stage, summary) = entry
            let (glyph, tone_cls) = intent_glyph_tile(stage)
            let (status_text, status_color, score_badge) = item_status_info(
              item,
            )
            let trigger_id = @state.live_item_trigger_id(Plan, Intents, item.id)
            let is_expanded = item.id == selected_id && inspector_open
            let doc_count = item.packet.documents.length()
            let preview_limit = if doc_count < max_preview {
              doc_count
            } else {
              max_preview
            }
            let doc_rows : Array[@html.Html] = []
            for d_idx = 0; d_idx < preview_limit; d_idx = d_idx + 1 {
              let doc = item.packet.documents[d_idx]
              doc_rows.push(
                @html.div(class="mc-spec-panel-req-row", [
                  @html.span(class="mc-spec-req-num", doc.role.label()),
                  @html.span(class="mc-cut mc-spec-panel-req-title", doc.title),
                  @html.span(
                    class="mc-spec-panel-req-sc",
                    "\{doc.source_lines.length()}L",
                  ),
                ]),
              )
            }
            if doc_count > preview_limit {
              doc_rows.push(
                @html.div(
                  class="mc-spec-panel-req-more",
                  "+\{doc_count - preview_limit} more artifact(s)",
                ),
              )
            }
            @html.article(class="mc-spec-panel-card \{tone_cls}", [
              @html.header(class="mc-spec-panel-head", [
                @html.div(class="mc-spec-panel-head-top", [
                  @html.div(class="mc-spec-panel-title-wrap", [
                    glyph,
                    @html.div(style=["min-width:0;flex:1"], [
                      @html.h3(class="mc-spec-panel-title", item.title),
                      @html.span(class="mc-spec-panel-path", item.origin_path),
                    ]),
                  ]),
                  @html.div(class="mc-spec-panel-badges", [
                    @html.span(class="mc-chip-tag", stage.label()),
                    score_badge,
                    @html.span(
                      class="mc-activity-chip",
                      item.adapter.to_string(),
                    ),
                  ]),
                ]),
              ]),
              @html.div(class="mc-spec-panel-body", [
                if !summary.is_empty() && summary != item.origin_path {
                  @html.p(class="mc-spec-panel-summary", summary)
                } else {
                  @html.nothing
                },
                @html.div(
                  style=[
                    "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap;font-size:0.75rem",
                  ],
                  [
                    @html.span(
                      style=["font-weight:600;color:\{status_color}"],
                      status_text,
                    ),
                    @html.span(
                      style=[
                        "color:var(--rui-muted-foreground);font-variant-numeric:tabular-nums",
                      ],
                      if item.task_progress.total > 0 {
                        "\{doc_count} artifacts · \{item.task_progress.completed}/\{item.task_progress.total} tasks"
                      } else {
                        "\{doc_count} artifacts"
                      },
                    ),
                  ],
                ),
                if !doc_rows.is_empty() {
                  @html.div(class="mc-spec-panel-reqs", doc_rows)
                } else {
                  @html.nothing
                },
              ]),
              @html.footer(class="mc-spec-panel-foot", [
                @html.span(class="mc-spec-panel-domain", item.slug),
                @html.div(
                  style=["display:inline-flex;align-items:center;gap:0.4rem"],
                  [
                    @rui.button(
                      id=trigger_id,
                      variant=Ghost,
                      size=Sm,
                      attrs=@html.Attrs::build().aria_expanded(
                        is_expanded.to_string(),
                      ),
                      on_click=emit(
                        @state.LiveIntentOpened(item.id, trigger_id),
                      ),
                      "Inspect",
                    ),
                    @rui.button(
                      variant=Outline,
                      size=Sm,
                      on_click=emit(@state.LivePacketOpened(item.id, 0)),
                      "Open in Review →",
                    ),
                  ],
                ),
              ]),
            ])
          })
          .to_array()
        @html.div(class=cols_cls, panels)
      }
    }
  }
  let shown_text = if q.is_empty() {
    if total_tasks > 0 {
      "\{items.length()} active · \{total_artifacts} artifacts · \{completed_tasks}/\{total_tasks} tasks"
    } else {
      "\{items.length()} active · \{total_artifacts} artifacts"
    }
  } else {
    "Showing \{filtered.length()} of \{items.length()} active intents & changes"
  }
  @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
    @html.div(
      style=[
        "display:flex;justify-content:space-between;align-items:center;gap:0.75rem;flex-wrap:wrap",
      ],
      [
        @html.div(style=["display:flex;flex-direction:column;gap:0.15rem"], [
          @html.span(
            class="mc-kicker",
            "Active Intents & Changes (\{items.length()})",
          ),
          @html.span(
            style=[
              "font-size:0.75rem;color:var(--rui-muted-foreground);font-variant-numeric:tabular-nums",
            ],
            shown_text,
          ),
        ]),
        @html.div(
          style=["display:flex;align-items:center;gap:0.6rem;flex-wrap:wrap"],
          [
            layout_controls,
            @html.input(
              id="mc-plan-intents-filter",
              class="mc-review-filter",
              style=["width:16rem;max-width:100%"],
              input_type=Search,
              value=query,
              placeholder="Filter \{items.length()} intents & changes…",
              attrs=@html.Attrs::build()
                .aria_label("Filter intents and changes")
                .spellcheck(false),
              on_input=@cmd.Emit(text => {
                emit(@state.PlanIntentsQueryTyped(text))
              }),
            ),
          ],
        ),
      ],
    ),
    body,
  ])
}

///|
fn live_current_specs_view(
  specs : ReadOnlyArray[@app.WirePacketDocument],
  query : String,
  layout : @state.SpecsLayout,
  preferred_cols : @state.SpecsPanelColumns,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  if specs.is_empty() {
    return @ui.status_notice_card(
      "No current specifications", "Add specifications under openspec/specs/<domain>/spec.md to browse, filter, and open them in Review.",
    )
  }
  let q = query.trim().to_owned().to_lower()
  let mut total_reqs = 0
  let mut total_scenarios = 0
  let filtered : Array[(Int32, @app.WirePacketDocument, Int32, String)] = []
  for idx = 0; idx < specs.length(); idx = idx + 1 {
    let spec = specs[idx]
    let req_count = spec.requirements.length()
    total_reqs += req_count
    let mut sc_count = 0
    for r in spec.requirements {
      sc_count += r.scenarios.length()
    }
    total_scenarios += sc_count
    let clean_summary = clean_spec_summary(spec.summary)
    let matches = q.is_empty() ||
      spec.title.to_lower().contains(q) ||
      spec.path.to_lower().contains(q) ||
      clean_summary.to_lower().contains(q)
    if matches {
      filtered.push((idx, spec, sc_count, clean_summary))
    }
  }
  let is_cards = layout is SmallCards
  let is_grid = layout is DataGrid
  let is_panels = layout is CardPanels(_)
  let active_cols : @state.SpecsPanelColumns = match layout {
    CardPanels(cols) => cols
    SmallCards | DataGrid => preferred_cols
  }
  let mode_btn = (
    active : Bool,
    target : @state.SpecsLayout,
    icon : @assets.Icon,
    label : String,
  ) => {
    @html.button(
      type_="button",
      class=if active {
        "mc-seg-btn mc-seg-btn-icon active"
      } else {
        "mc-seg-btn mc-seg-btn-icon"
      },
      attrs=@html.Attrs::build().aria_pressed(active.to_string()),
      on_click=emit(@state.PlanSpecsLayoutChosen(target)),
      [@assets.decorative_icon(icon, size=Md), @html.span(label)],
    )
  }
  let col_picker : @html.Html = if is_panels {
    let col_btn = (cols : @state.SpecsPanelColumns, label : String) => {
      let active = active_cols == cols
      @html.button(
        type_="button",
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        title="Show \{cols.count()} specification panel(s) per row",
        attrs=@html.Attrs::build()
          .aria_label("\{cols.count()} columns")
          .aria_pressed(active.to_string()),
        on_click=emit(@state.PlanSpecsLayoutChosen(CardPanels(cols))),
        label,
      )
    }
    @html.div(
      class="mc-seg",
      attrs=@html.Attrs::build()
        .role("group")
        .aria_label("Visible specification panel columns"),
      [col_btn(OneCol, "1"), col_btn(TwoCols, "2"), col_btn(ThreeCols, "3")],
    )
  } else {
    @html.nothing
  }
  let layout_controls = @html.div(
    style=["display:inline-flex;align-items:center;gap:0.45rem;flex-wrap:wrap"],
    [
      @html.div(
        class="mc-seg",
        attrs=@html.Attrs::build()
          .role("group")
          .aria_label("Specifications layout"),
        [
          mode_btn(is_cards, SmallCards, @assets.LayoutGrid, "Cards"),
          mode_btn(is_grid, DataGrid, @assets.List, "Grid"),
          mode_btn(
            is_panels,
            CardPanels(active_cols),
            @assets.Columns,
            "Panels",
          ),
        ],
      ),
      col_picker,
    ],
  )
  let body : @html.Html = if filtered.is_empty() {
    @html.div(
      class="mc-surface-card",
      style=[
        "padding:1rem 1.25rem;font-size:0.8125rem;color:var(--rui-muted-foreground)",
      ],
      "No specifications match \"\{query}\".",
    )
  } else {
    match layout {
      SmallCards => {
        let cards = filtered
          .iter()
          .map(entry => {
            let (idx, spec, sc_count, clean_summary) = entry
            let req_count = spec.requirements.length()
            let line_count = spec.source_lines.length()
            let domain = short_plan_spec_domain(spec.path)
            let (glyph, tone_cls) = spec_glyph_tile(domain)
            @html.button(
              type_="button",
              class="mc-surface-card mc-spec-small-card \{tone_cls}",
              title="Open \{spec.title} (\{spec.path}) in Review",
              on_click=emit(@state.LiveSpecOpened(idx)),
              [
                @html.div(class="mc-spec-small-head", [
                  glyph,
                  @html.div(class="mc-spec-small-heading", [
                    @html.span(class="mc-cut mc-spec-small-title", spec.title),
                    @html.span(class="mc-cut mc-spec-small-domain", domain),
                  ]),
                ]),
                if !clean_summary.is_empty() {
                  @html.span(class="mc-spec-small-summary", clean_summary)
                } else {
                  @html.nothing
                },
                @html.div(class="mc-spec-small-foot", [
                  @html.div(class="mc-spec-small-metrics", [
                    if req_count > 0 {
                      @html.span(class="mc-pill-good mc-spec-metric-pill", [
                        @assets.decorative_icon(@assets.Check, size=Xs),
                        @html.span("\{req_count} req"),
                      ])
                    } else {
                      @html.span(class="mc-pill-brand mc-spec-metric-pill", [
                        @assets.decorative_icon(@assets.FileText, size=Xs),
                        @html.span("Spec"),
                      ])
                    },
                    if sc_count > 0 {
                      @html.span(
                        class="mc-spec-micro-meta",
                        title="\{sc_count} scenario(s)",
                        [
                          @assets.decorative_icon(@assets.Play, size=Xs),
                          @html.span("\{sc_count} sc"),
                        ],
                      )
                    } else {
                      @html.nothing
                    },
                    if line_count > 0 {
                      @html.span(
                        class="mc-spec-micro-meta",
                        title="\{line_count} source lines",
                        [
                          @assets.decorative_icon(@assets.FileText, size=Xs),
                          @html.span("\{line_count}L"),
                        ],
                      )
                    } else {
                      @html.nothing
                    },
                  ]),
                  @html.span(
                    class="mc-spec-small-arrow",
                    @assets.decorative_icon(@assets.ChevronRight, size=Lg),
                  ),
                ]),
              ],
            )
          })
          .to_array()
        @html.div(class="mc-specs-small-grid", cards)
      }
      DataGrid => {
        let rows = filtered
          .iter()
          .map(entry => {
            let (idx, spec, sc_count, clean_summary) = entry
            let req_count = spec.requirements.length()
            let domain = short_plan_spec_domain(spec.path)
            let (glyph, _) = spec_glyph_tile(domain, compact=true)
            @html.tr(class="mc-specs-grid-row", [
              @html.td(class="mc-specs-grid-num", "\{idx + 1}"),
              @html.td(class="mc-specs-grid-title-cell", [
                @html.button(
                  type_="button",
                  class="mc-specs-grid-title-btn",
                  on_click=emit(@state.LiveSpecOpened(idx)),
                  [
                    glyph,
                    @html.span(class="mc-specs-grid-title-stack", [
                      @html.span(class="mc-specs-grid-title", spec.title),
                      if !clean_summary.is_empty() {
                        @html.span(
                          class="mc-cut mc-specs-grid-sub",
                          clean_summary,
                        )
                      } else {
                        @html.nothing
                      },
                    ]),
                  ],
                ),
              ]),
              @html.td(class="mc-specs-grid-domain", domain),
              @html.td(class="mc-specs-grid-metric", [
                if req_count > 0 {
                  @html.span(class="mc-pill-good", "\{req_count} req")
                } else {
                  @html.span(class="mc-specs-grid-muted", "—")
                },
              ]),
              @html.td(
                class="mc-specs-grid-metric",
                if sc_count > 0 {
                  "\{sc_count}"
                } else {
                  "—"
                },
              ),
              @html.td(
                class="mc-specs-grid-metric",
                "\{spec.source_lines.length()}",
              ),
              @html.td(class="mc-specs-grid-action", [
                @rui.button(
                  variant=Ghost,
                  size=Sm,
                  on_click=emit(@state.LiveSpecOpened(idx)),
                  "Review →",
                ),
              ]),
            ])
          })
          .to_array()
        @html.div(class="mc-specs-table-wrap", [
          @html.table(class="mc-specs-table", [
            @html.thead([
              @html.tr([
                @html.th("#"),
                @html.th("Requirements specification"),
                @html.th("Domain"),
                @html.th("Requirements"),
                @html.th("Scenarios"),
                @html.th("Lines"),
                @html.th(""),
              ]),
            ]),
            @html.tbody(rows),
          ]),
        ])
      }
      CardPanels(cols) => {
        let cols_cls = match cols {
          OneCol => "mc-specs-panels cols-1"
          TwoCols => "mc-specs-panels cols-2"
          ThreeCols => "mc-specs-panels cols-3"
        }
        let max_preview = match cols {
          OneCol => 8
          TwoCols => 5
          ThreeCols => 4
        }
        let panels = filtered
          .iter()
          .map(entry => {
            let (idx, spec, sc_count, clean_summary) = entry
            let req_count = spec.requirements.length()
            let domain = short_plan_spec_domain(spec.path)
            let (glyph, tone_cls) = spec_glyph_tile(domain)
            let preview_limit = if req_count < max_preview {
              req_count
            } else {
              max_preview
            }
            let req_rows : Array[@html.Html] = []
            for r_idx = 0; r_idx < preview_limit; r_idx = r_idx + 1 {
              let req = spec.requirements[r_idx]
              let r_sc = req.scenarios.length()
              req_rows.push(
                @html.div(class="mc-spec-panel-req-row", [
                  @html.span(class="mc-spec-req-num", "R\{r_idx + 1}"),
                  @html.span(class="mc-cut mc-spec-panel-req-title", req.title),
                  if r_sc > 0 {
                    @html.span(class="mc-spec-panel-req-sc", "\{r_sc} sc")
                  } else {
                    @html.nothing
                  },
                ]),
              )
            }
            if req_count > preview_limit {
              req_rows.push(
                @html.div(
                  class="mc-spec-panel-req-more",
                  "+\{req_count - preview_limit} more requirement(s)",
                ),
              )
            }
            @html.article(class="mc-spec-panel-card \{tone_cls}", [
              @html.header(class="mc-spec-panel-head", [
                @html.div(class="mc-spec-panel-head-top", [
                  @html.div(class="mc-spec-panel-title-wrap", [
                    glyph,
                    @html.div(style=["min-width:0;flex:1"], [
                      @html.h3(class="mc-spec-panel-title", spec.title),
                      @html.span(class="mc-spec-panel-path", spec.path),
                    ]),
                  ]),
                  @html.div(class="mc-spec-panel-badges", [
                    if req_count > 0 {
                      @html.span(class="mc-pill-good mc-spec-metric-pill", [
                        @assets.decorative_icon(@assets.Check, size=Xs),
                        @html.span("\{req_count} req"),
                      ])
                    } else {
                      @html.span(class="mc-pill-brand", "Spec")
                    },
                    if sc_count > 0 {
                      @html.span(class="mc-activity-chip", "\{sc_count} sc")
                    } else {
                      @html.nothing
                    },
                    @html.span(
                      class="mc-activity-chip",
                      "\{spec.source_lines.length()} lines",
                    ),
                  ]),
                ]),
              ]),
              @html.div(class="mc-spec-panel-body", [
                if !clean_summary.is_empty() {
                  @html.p(class="mc-spec-panel-summary", clean_summary)
                } else {
                  @html.nothing
                },
                if !req_rows.is_empty() {
                  @html.div(class="mc-spec-panel-reqs", req_rows)
                } else {
                  @html.nothing
                },
              ]),
              @html.footer(class="mc-spec-panel-foot", [
                @html.span(class="mc-spec-panel-domain", domain),
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  on_click=emit(@state.LiveSpecOpened(idx)),
                  "Open in Review →",
                ),
              ]),
            ])
          })
          .to_array()
        @html.div(class=cols_cls, panels)
      }
    }
  }
  let shown_text = if q.is_empty() {
    "\{specs.length()} specifications · \{total_reqs} requirements · \{total_scenarios} scenarios"
  } else {
    "Showing \{filtered.length()} of \{specs.length()} specifications"
  }
  @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
    @html.div(
      style=[
        "display:flex;justify-content:space-between;align-items:center;gap:0.75rem;flex-wrap:wrap",
      ],
      [
        @html.div(style=["display:flex;flex-direction:column;gap:0.15rem"], [
          @html.span(
            class="mc-kicker",
            "Current specifications (\{specs.length()})",
          ),
          @html.span(
            style=[
              "font-size:0.75rem;color:var(--rui-muted-foreground);font-variant-numeric:tabular-nums",
            ],
            shown_text,
          ),
        ]),
        @html.div(
          style=["display:flex;align-items:center;gap:0.6rem;flex-wrap:wrap"],
          [
            layout_controls,
            @html.input(
              id="mc-plan-specs-filter",
              class="mc-review-filter",
              style=["width:16rem;max-width:100%"],
              input_type=Search,
              value=query,
              placeholder="Filter \{specs.length()} specifications…",
              attrs=@html.Attrs::build()
                .aria_label("Filter specifications")
                .spellcheck(false),
              on_input=@cmd.Emit(text => emit(@state.PlanSpecsQueryTyped(text))),
            ),
          ],
        ),
      ],
    ),
    body,
  ])
}

///|
/// Live Plan perspective board displaying real OpenSpec changes from the server.
pub fn live_view(
  project : @app.Project,
  _ws : @state.MockupWorkspace,
  intent : @app.WorkspaceIntent,
  model : @state.Model,
  view : @state.PlanView,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let source = if project.demo { "Sample" } else { "Live" }
  let selected_item = model.selected_live_intent_item(intent)
  let selected_id = selected_item.map(i => i.id).unwrap_or("")
  let live_sdlc = model.active_live_sdlc()
  let content = match view {
    Board => {
      let cols : Array[@html.Html] = []
      let by_stage : Map[String, Array[@app.WireIntentItem]] = Map([])
      for item in intent.items {
        by_stage.get_or_init(item.stage, () => []).push(item)
      }
      let gated : Set[String] = Set([])
      if live_sdlc is Some(reply) {
        for edge in reply.effective_workflow.transitions {
          if edge.gate is Some(_) {
            gated.insert(edge.from.to_string())
          }
        }
      }
      let lane = (label : String, key : String, stage : @app.WireWorkflowStage?) => {
        let cards = by_stage.get(key).unwrap_or([])
        by_stage.remove(key)
        let accent = match stage {
          Some(stage) => @ui.workflow_stage_accent(stage.id)
          None => "var(--rui-border)"
        }
        let output = stage.bind(s => {
          s.produces.iter().find_first(entry => !entry.waived)
        })
        @html.div(class="mc-zen-col", style=["--col-accent:\{accent}"], [
          @html.div(
            style=["display:flex;align-items:center;gap:.4rem;flex-wrap:wrap"],
            [
              match stage {
                Some(s) =>
                  @html.button(
                    id=@state.lane_trigger_id(s.id),
                    type_="button",
                    class="mc-lane-link",
                    attrs=@html.Attrs::build().aria_label(
                      "\{label} — View stage in Processes",
                    ),
                    on_click=emit(WorkflowOpened(Some(s.id))),
                    label,
                  )
                None => @html.strong(label)
              },
              if !cards.is_empty() {
                @html.span(
                  style=["font-size:.75rem;color:var(--rui-muted-foreground)"],
                  cards.length().to_string(),
                )
              } else {
                @html.nothing
              },
              if gated.contains(key) {
                @html.span(class="mc-pill-warn", "Gate")
              } else {
                @html.nothing
              },
            ],
          ),
          match output {
            Some(entry) =>
              @html.div(
                style=["font-size:.7rem;color:var(--rui-muted-foreground)"],
                "Out: \{entry.artifact_kind.label}",
              )
            None => @html.nothing
          },
          @html.div(
            style=["display:flex;flex-direction:column;gap:.5rem"],
            cards.map(item => {
              live_plan_card(
                source,
                item,
                @state.live_eval_for(live_sdlc, item.id),
                item.id == selected_id,
                model.is_live_inspector_open(),
                emit,
              )
            }),
          ),
        ])
      }
      if live_sdlc is Some(reply) {
        for stage in reply.effective_workflow.stages {
          if stage.enabled {
            cols.push(lane(stage.label, stage.id.to_string(), Some(stage)))
          }
        }
      }
      // Lanes that come in two steps move a card under the pointer, and the card then
      // gets no click. So the board waits for the workflow. The summary bar has the
      // links to the work during that time.
      let lanes_load = model.connection is Connected &&
        model.active_sdlc_load() is Loading
      // Keep unmatched work reachable after a failed load or after a pack change.
      for key in by_stage.keys().collect() {
        cols.push(lane(key, key, None))
      }
      let summary_bar = @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap;font-size:0.75rem;color:var(--rui-muted-foreground)",
        ],
        [
          if model.feedback_return is Some(_) && selected_item is None {
            @html.span(
              attrs=@html.Attrs::build().role("status"),
              "Linked intent unavailable in this workspace.",
            )
          } else {
            @html.nothing
          },
          @html.span(
            style=[
              "display:inline-flex;align-items:center;gap:0.25rem;flex-wrap:wrap",
            ],
            [
              if !intent.items.is_empty() {
                @html.button(
                  type_="button",
                  class="mc-md-link mc-md-link-btn",
                  on_click=emit(@state.PlanViewChosen(Intents)),
                  "\{intent.items.length()} active change(s)",
                )
              } else {
                @html.nothing
              },
              if !intent.items.is_empty() && !intent.specs.is_empty() {
                @html.text(" · ")
              } else {
                @html.nothing
              },
              if !intent.specs.is_empty() {
                @html.button(
                  type_="button",
                  class="mc-md-link mc-md-link-btn",
                  on_click=emit(@state.PlanViewChosen(Specs)),
                  "\{intent.specs.length()} current specification(s)",
                )
              } else {
                @html.nothing
              },
            ],
          ),
          if !intent.items.is_empty() {
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(@state.ActionChosen(SetPerspective(Review))),
              "Open Reading Packet ->",
            )
          } else {
            @html.nothing
          },
        ],
      )
      let empty_notice = if intent.items.is_empty() {
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:1rem 1.25rem;display:flex;justify-content:space-between;align-items:center;gap:0.75rem;flex-wrap:wrap",
          ],
          [
            @html.div(
              style=["display:flex;flex-direction:column;gap:0.35rem"],
              [
                @html.span(class="mc-kicker", "No Active Changes"),
                @html.p(
                  style=[
                    "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
                  ],
                  "This workspace currently has no unarchived changes under openspec/changes/. Propose a new change to track it on the SDLC board.",
                ),
              ],
            ),
            if !intent.specs.is_empty() {
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(@state.PlanViewChosen(Specs)),
                "Browse \{intent.specs.length()} Specifications",
              )
            } else {
              @html.nothing
            },
          ],
        )
      } else {
        @html.nothing
      }
      @html.div(
        style=["display:flex;flex-direction:column;gap:0.875rem;flex:1"],
        [
          if intent.items.is_empty() && intent.specs.is_empty() {
            @html.nothing
          } else {
            summary_bar
          },
          empty_notice,
          if lanes_load {
            @html.p(
              attrs=@html.Attrs::build().role("status"),
              style=[
                "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
              ],
              "Loading the workflow stages…",
            )
          } else {
            @html.div(class="mc-zen-board", cols)
          },
        ],
      )
    }
    Intents =>
      live_intents_view(
        source,
        intent.items,
        live_sdlc,
        selected_id,
        model.is_live_inspector_open(),
        model.plan_intents_query,
        model.plan_intents_layout,
        model.plan_intents_panel_cols,
        emit,
      )
    Specs =>
      live_current_specs_view(
        intent.specs,
        model.plan_specs_query,
        model.plan_specs_layout,
        model.plan_specs_panel_cols,
        emit,
      )
    StateMachine | Bpmn => @html.nothing
  }
  @html.div(
    class="mc-plan-scroll",
    style=[
      "flex:1;min-height:0;overflow:auto;padding:1rem 1.25rem 1.5rem;display:flex;flex-direction:column;gap:1rem",
    ],
    content,
  )
}
