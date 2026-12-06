// Pure shared UI primitives reused across perspectives and shell chrome:
// shortcut hints, grade badges, status notice cards, pane rails/splitters,
// and brand emblem controls.

///|
/// Renders a visual keyboard shortcut badge hidden from screen readers
/// (`aria-keyshortcuts` carries the accessible announcement on the control).
pub fn shortcut_kbd(text : String) -> @html.Html {
  @rui.kbd(
    style=["margin-inline-start:auto"],
    attrs=@html.Attrs::build().aria_hidden("true"),
    text,
  )
}

///|
/// Returns the CSS class pairing for a letter grade badge (`A`/`B` good, `C` warn, else bad).
pub fn grade_badge_class(grade : String) -> String {
  match grade {
    "A" | "B" => "mc-grade mc-grade-good"
    "C" => "mc-grade mc-grade-warn"
    _ => "mc-grade mc-grade-bad"
  }
}

///|
/// Status of one concrete workspace loading stage.
#derive(Eq, Debug)
pub(all) enum LoadingStageStatus {
  StagePending
  StageActive
  StageDone
  StageFailed
}

///|
pub extend LoadingStageStatus with Eq::{equal, not_equal}

///|
pub extend LoadingStageStatus with @debug.Debug::{to_repr}

///|
/// One concrete stage shown inside `loading_progress_card`.
#derive(Eq, Debug)
pub(all) struct LoadingStage {
  label : String
  status : LoadingStageStatus
}

///|
pub extend LoadingStage with Eq::{equal, not_equal}

///|
pub extend LoadingStage with @debug.Debug::{to_repr}

///|
/// Renders an inline spinner beside a short loading label.
pub fn loading_inline(label : String) -> @html.Html {
  @html.span(style=["display:inline-flex;align-items:center;gap:0.45rem"], [
    @rui.spinner(label~, style=[
      "width:0.875rem;height:0.875rem;color:var(--mc-brand);flex-shrink:0",
    ]),
    @html.span(label),
  ])
}

///|
/// Renders a centered loading card with a live spinner and, when concrete
/// stages are supplied, a determinate `@rui.progress` bar and stage checklist.
/// When `interrupted` is `true` (e.g. connection lost), replaces active motion
/// with a warning state so loading never appears silently hung.
pub fn loading_progress_card(
  title : String,
  detail : String,
  stages~ : ReadOnlyArray[LoadingStage] = [],
  interrupted~ : Bool = false,
) -> @html.Html {
  let header_indicator : @html.Html = if interrupted {
    @html.span(
      style=[
        "display:inline-flex;align-items:center;color:var(--mc-wait);flex-shrink:0",
      ],
      [@assets.decorative_icon(Warning, size=Md)],
    )
  } else {
    @rui.spinner(label=title, style=[
      "width:1rem;height:1rem;color:var(--mc-brand);flex-shrink:0",
    ])
  }
  let body_children : Array[@html.Html] = [
    @html.div(style=["display:flex;align-items:center;gap:0.55rem"], [
      header_indicator,
      @html.h2(style=["margin:0;font-size:1rem;font-weight:650"], title),
    ]),
    @html.p(
      style=[
        "margin:0;font-size:0.875rem;line-height:1.55;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
      ],
      detail,
    ),
  ]
  if !stages.is_empty() {
    let total = stages.length()
    let mut done = 0
    for st in stages {
      if st.status is StageDone {
        done += 1
      }
    }
    let stage_rows = stages
      .iter()
      .map(st => {
        let (icon, color) : (@html.Html, String) = match st.status {
          StageDone =>
            (
              @html.span(
                style=[
                  "display:inline-flex;align-items:center;color:var(--mc-good);flex-shrink:0",
                ],
                [@assets.decorative_icon(Check, size=Xs)],
              ),
              "var(--rui-muted-foreground)",
            )
          StageActive =>
            if interrupted {
              (
                @html.span(
                  style=[
                    "display:inline-flex;align-items:center;justify-content:center;width:0.75rem;color:var(--mc-wait);flex-shrink:0",
                  ],
                  "•",
                ),
                "var(--rui-muted-foreground)",
              )
            } else {
              (
                @rui.spinner(label="Loading \{st.label}", style=[
                  "width:0.75rem;height:0.75rem;color:var(--mc-brand);flex-shrink:0",
                ]),
                "var(--rui-foreground)",
              )
            }
          StagePending =>
            (
              @html.span(
                style=[
                  "display:inline-flex;align-items:center;justify-content:center;width:0.75rem;color:var(--rui-muted-foreground);opacity:0.55;flex-shrink:0",
                ],
                "•",
              ),
              "var(--rui-muted-foreground)",
            )
          StageFailed =>
            (
              @html.span(
                style=[
                  "display:inline-flex;align-items:center;color:var(--mc-bad-fg);flex-shrink:0",
                ],
                [@assets.decorative_icon(Warning, size=Xs)],
              ),
              "var(--mc-bad-fg)",
            )
        }
        @html.div(
          style=[
            "display:flex;align-items:center;gap:0.45rem;font-size:0.78rem;color:\{color}",
          ],
          [icon, @html.span(st.label)],
        )
      })
      .to_array()
    body_children.push(
      @html.div(
        style=[
          "display:flex;flex-direction:column;gap:0.55rem;margin-top:0.35rem;padding-top:0.75rem;border-top:1px solid var(--rui-border)",
        ],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;font-size:0.75rem;color:var(--rui-muted-foreground)",
            ],
            [
              @html.span(
                if interrupted {
                  "Paused until reconnected"
                } else {
                  "Workspace load progress"
                },
              ),
              @html.span(
                style=["font-variant-numeric:tabular-nums;font-weight:600"],
                "\{done} / \{total}",
              ),
            ],
          ),
          @rui.progress(
            value=done,
            min=0,
            max=total,
            aria_label=title,
            aria_value_text="\{done} of \{total} workspace stages loaded",
          ),
          @html.div(
            style=[
              "display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:0.35rem 0.75rem;margin-top:0.15rem",
            ],
            stage_rows,
          ),
        ],
      ),
    )
  }
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:1.5rem;display:flex;align-items:flex-start;justify-content:center",
    ],
    [
      @html.div(
        class="mc-surface-card",
        style=[
          "max-width:34rem;width:100%;padding:1.25rem 1.375rem;display:flex;flex-direction:column;gap:0.5rem",
        ],
        body_children,
      ),
    ],
  )
}

///|
/// Renders a centered status notice card for loading, empty, or error states.
pub fn status_notice_card(title : String, detail : String) -> @html.Html {
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:1.5rem;display:flex;align-items:flex-start;justify-content:center",
    ],
    [
      @html.div(
        class="mc-surface-card",
        style=[
          "max-width:34rem;width:100%;padding:1.25rem 1.375rem;display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @html.h2(style=["margin:0;font-size:1rem;font-weight:650"], title),
          @html.p(
            style=[
              "margin:0;font-size:0.875rem;line-height:1.55;color:var(--rui-muted-foreground)",
            ],
            detail,
          ),
        ],
      ),
    ],
  )
}

///|
/// Renders a draggable, keyboard-accessible vertical splitter separator.
pub fn vertical_splitter(
  id~ : String,
  extra_class~ : String = "",
  title~ : String,
  aria_label~ : String,
  min_px~ : Int32,
  max_px~ : Int32,
  now_px~ : Int32,
  on_keydown~ : (@html.Keyboard) -> @cmd.Cmd,
) -> @html.Html {
  let cls = if extra_class.is_empty() {
    "mc-sidebar-splitter"
  } else {
    "mc-sidebar-splitter \{extra_class}"
  }
  @html.div(
    id~,
    class=cls,
    title~,
    attrs=@html.Attrs::build()
      .role("separator")
      .aria_orientation("vertical")
      .aria_label(aria_label)
      .aria_valuemin(min_px.to_string())
      .aria_valuemax(max_px.to_string())
      .aria_valuenow(now_px.to_string())
      .aria_valuetext("\{now_px}px")
      .tabindex(0),
    on_keydown=@cmd.Emit(on_keydown),
    @html.nothing,
  )
}

///|
/// Renders a draggable, keyboard-accessible horizontal splitter separator.
pub fn horizontal_splitter(
  id~ : String,
  extra_class~ : String = "",
  title~ : String,
  aria_label~ : String,
  min_px~ : Int32,
  max_px~ : Int32,
  now_px~ : Int32,
  on_keydown~ : (@html.Keyboard) -> @cmd.Cmd,
) -> @html.Html {
  let cls = if extra_class.is_empty() {
    "mc-diag-splitter"
  } else {
    "mc-diag-splitter \{extra_class}"
  }
  @html.div(
    id~,
    class=cls,
    title~,
    attrs=@html.Attrs::build()
      .role("separator")
      .aria_orientation("horizontal")
      .aria_label(aria_label)
      .aria_valuemin(min_px.to_string())
      .aria_valuemax(max_px.to_string())
      .aria_valuenow(now_px.to_string())
      .aria_valuetext("\{now_px}px")
      .tabindex(0),
    on_keydown=@cmd.Emit(on_keydown),
    @html.nothing,
  )
}

///|
/// Renders the collapsed vertical rail strip for a left secondary sidebar.
pub fn collapsed_left_rail(
  title~ : String,
  on_expand~ : @cmd.Cmd,
) -> @html.Html {
  @html.div(class="mc-pane-rail left", [
    @html.button(
      class="mc-pane-rail-btn",
      type_="button",
      title="Expand \{title} sidebar",
      attrs=@html.Attrs::build()
        .aria_label("Expand \{title} sidebar")
        .aria_expanded("false"),
      on_click=on_expand,
      [
        @assets.decorative_icon(ChevronRight),
        @html.span(class="mc-pane-rail-label", title),
      ],
    ),
  ])
}

///|
/// Renders the collapsed vertical rail strip for a right companion panel.
pub fn collapsed_right_rail(
  title~ : String,
  on_expand~ : @cmd.Cmd,
) -> @html.Html {
  @html.div(class="mc-pane-rail right", [
    @html.button(
      class="mc-pane-rail-btn",
      type_="button",
      title="Expand \{title} panel",
      attrs=@html.Attrs::build()
        .aria_label("Expand \{title} panel")
        .aria_expanded("false"),
      on_click=on_expand,
      [
        @assets.decorative_icon(ChevronLeft),
        @html.span(class="mc-pane-rail-label", title),
      ],
    ),
  ])
}

///|
/// Renders the collapse icon button inside an expanded right companion header.
pub fn companion_collapse_btn(
  title~ : String,
  on_collapse~ : @cmd.Cmd,
) -> @html.Html {
  @html.button(
    class="mc-pane-toggle-btn",
    type_="button",
    title="Collapse \{title} panel",
    attrs=@html.Attrs::build()
      .aria_label("Collapse \{title} panel")
      .aria_expanded("true"),
    on_click=on_collapse,
    @assets.decorative_icon(ChevronRight),
  )
}

///|
/// Renders a secondary sidebar header with title, item count, collapse control,
/// and optional extra controls (such as search inputs or filter chips).
pub fn secondary_pane_header(
  title~ : String,
  count~ : String,
  on_collapse~ : @cmd.Cmd,
  extras~ : Array[@html.Html],
) -> @html.Html {
  let header_children : Array[@html.Html] = [
    @html.div(class="mc-pane-head-row", [
      @html.div(
        style=[
          "display:flex;align-items:baseline;gap:0.45rem;min-width:0;flex:1",
        ],
        [
          @html.span(class="mc-pane-title", title),
          @html.span(class="mc-pane-count", count),
        ],
      ),
      @html.button(
        class="mc-pane-toggle-btn",
        type_="button",
        title="Collapse \{title} sidebar",
        attrs=@html.Attrs::build()
          .aria_label("Collapse \{title} sidebar")
          .aria_expanded("true"),
        on_click=on_collapse,
        @assets.decorative_icon(ChevronLeft),
      ),
    ]),
  ]
  for extra in extras {
    header_children.push(extra)
  }
  @html.div(class="mc-pane-header", header_children)
}

///|
/// Pure visual specification of a brand emblem rendered in the sidebar header,
/// mobile bar, and Settings branding preview.
#derive(Eq, Debug)
pub(all) enum BrandEmblemKind {
  /// Default Moonrockz icon: uses the startup page icon URL when present, or
  /// falls back to the built-in Moonrockz vector SVG emblem.
  DefaultMoonrockz(String?)
  /// Colored monogram badge (1..=3 chars).
  MonogramText(String)
  /// Single emoji mark.
  EmojiText(String)
  /// Validated uploaded image data URL.
  CustomImageUrl(String)
}

///|
pub extend BrandEmblemKind with Eq::{equal, not_equal}

///|
pub extend BrandEmblemKind with @debug.Debug::{to_repr}

///|
/// Renders a pure decorative brand emblem without reading `document` from view code.
pub fn brand_emblem_view(kind : BrandEmblemKind) -> @html.Html {
  match kind {
    DefaultMoonrockz(Some(href)) if !href.is_empty() =>
      @html.span(
        class="mc-brand-mark",
        attrs=@html.Attrs::build().aria_hidden("true"),
        @html.img(src=href, alt=""),
      )
    DefaultMoonrockz(_) => @assets.moonrockz_emblem()
    MonogramText(mono) =>
      @html.span(
        class="mc-brand-mark monogram",
        attrs=@html.Attrs::build().aria_hidden("true"),
        mono,
      )
    EmojiText(emoji) =>
      @html.span(
        class="mc-brand-mark emoji",
        attrs=@html.Attrs::build().aria_hidden("true"),
        emoji,
      )
    CustomImageUrl(src) =>
      @html.span(
        class="mc-brand-mark",
        attrs=@html.Attrs::build().aria_hidden("true"),
        @html.img(src~, alt=""),
      )
  }
}

///|
/// Clickable brand emblem and title button shown in the sidebar header and mobile bar.
pub fn brand_header_button(
  title~ : String,
  emblem~ : BrandEmblemKind,
  on_click~ : @cmd.Cmd,
) -> @html.Html {
  @html.button(
    class="mc-brand-btn",
    title="Customize appearance and branding",
    attrs=@html.Attrs::build().aria_label(
      "\{title} — Customize appearance and branding",
    ),
    on_click~,
    [
      brand_emblem_view(emblem),
      @html.span(
        class="mc-cut",
        style=["font-size:0.875rem;font-weight:650"],
        title,
      ),
    ],
  )
}

///|
/// Attributes for a button that can be enabled or disabled while staying focusable.
pub fn enabled_attrs(enabled : Bool) -> @html.Attrs {
  if enabled {
    @html.Attrs::build()
  } else {
    @html.Attrs::build().aria_disabled("true")
  }
}

///|
/// Renders an EARS requirement keyword badge inside prose.
pub fn ears_keyword_span(kw : String) -> @html.Html {
  @html.span(class="mc-ears-kw", kw)
}

///|
/// Renders an inline clickable dictionary term inside prose.
pub fn prose_term_button(
  label : String,
  deprecated~ : Bool,
  on_click~ : @cmd.Cmd,
) -> @html.Html {
  @html.button(
    class=if deprecated { "mc-dict-term deprecated" } else { "mc-dict-term" },
    on_click~,
    label,
  )
}

///|
/// Renders a collapsible secondary left sidebar (or its collapsed vertical rail)
/// paired with its draggable vertical splitter when expanded.
pub fn secondary_sidebar_pane(
  shown~ : Bool,
  title~ : String,
  count~ : String,
  splitter~ : @html.Html,
  on_toggle~ : @cmd.Cmd,
  header_extras~ : Array[@html.Html],
  body~ : Array[@html.Html],
) -> @html.Html {
  if !shown {
    return collapsed_left_rail(title~, on_expand=on_toggle)
  }
  let aside_children : Array[@html.Html] = [
    secondary_pane_header(
      title~,
      count~,
      on_collapse=on_toggle,
      extras=header_extras,
    ),
  ]
  for child in body {
    aside_children.push(child)
  }
  @html.fragment([
    @html.aside(class="mc-review-outline", aside_children),
    splitter,
  ])
}

///|
/// Renders a collapsible right companion panel (or its collapsed vertical rail).
pub fn companion_panel(
  shown~ : Bool,
  title~ : String,
  on_expand~ : @cmd.Cmd,
  content~ : Array[@html.Html],
) -> @html.Html {
  if !shown {
    collapsed_right_rail(title~, on_expand~)
  } else {
    @html.aside(class="mc-review-companion", content)
  }
}

///|
/// Shared inline style for main area section titles.
pub let title_style : String = "margin:0;font-size:1.125rem;line-height:1.625rem;font-weight:600;overflow-wrap:anywhere"

///|
/// Shared inline style for secondary body copy.
pub let text_style : String = "margin:0;color:var(--rui-muted-foreground);font-size:0.875rem;line-height:1.375rem;text-wrap:pretty"

///|
/// Label for the kind of a bundle: `OKF 0.3` for an OKF bundle, else `Folder`.
pub fn bundle_kind_label(kind : @app.BundleKind) -> String {
  match kind {
    Okf(version~) => "OKF \{version}"
    Folder => "Folder"
  }
}

///|
/// Strategy names that found a bundle, in strategy order, joined by `, `.
pub fn bundle_strategies_label(
  found_by : ReadOnlyArray[@app.StrategyId],
) -> String {
  found_by.iter().map(id => id.to_string()).to_array().join(", ")
}

///|
/// Status pill class and text for a bundle.
pub fn bundle_status_pill(status : @app.BundleStatus) -> (String, String) {
  match status {
    Available => ("mc-pill-good", "Available")
    EscapesContainer => ("mc-pill-warn", "Escapes container")
    Unavailable(reason) => ("mc-pill-warn", "Unavailable: \{reason}")
  }
}

///|
/// One row for a bundle: name, kind, strategies, access, status and path.
/// Used by the Knowledge Base source cards and the Settings mount listing.
pub fn bundle_row(
  bundle : @app.BundleSource,
  card~ : Bool = false,
) -> @html.Html {
  let (status_class, status_label) = bundle_status_pill(bundle.status)
  let container_style = if card {
    "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.35rem"
  } else {
    "display:flex;flex-direction:column;gap:0.35rem;padding:0.625rem 0.75rem;border-radius:0.5rem;background:var(--rui-background);border:1px solid var(--rui-border)"
  }
  @html.div(
    class=if card { "mc-surface-card" } else { "" },
    style=[container_style],
    [
      @html.div(
        style=[
          "display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:0.5rem",
        ],
        [
          @html.div(
            style=["display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap"],
            [
              @html.strong(
                style=["font-size:0.8125rem"],
                bundle.name.to_string(),
              ),
              @html.span(class="mc-pill-brand", bundle_kind_label(bundle.kind)),
              @html.span(
                class="mc-chip-tag",
                bundle_strategies_label(bundle.found_by),
              ),
              @html.span(class="mc-chip-tag", bundle.access.wire_name()),
            ],
          ),
          @html.span(class=status_class, status_label),
        ],
      ),
      @html.span(
        style=[
          "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);word-break:break-all",
        ],
        bundle.path,
      ),
    ],
  )
}
