// Pure Rabbita views for inline diagram cards and the diagram lightbox overlay.
// Browser side effects (measuring fit zoom, fullscreen, opening standalone tab,
// copying source) are injected via `DiagramHost` callbacks by the shell.

///|
/// Pure callback record bridging diagram view buttons to imperative browser commands.
pub struct DiagramHost {
  priv on_step_zoom_in : (String, Double, (DiagramZoom) -> @cmd.Cmd) -> @cmd.Cmd
  priv on_step_zoom_out : (String, Double, (DiagramZoom) -> @cmd.Cmd) -> @cmd.Cmd
  priv on_toggle_fullscreen : (String) -> @cmd.Cmd
  priv on_open_tab : (String) -> @cmd.Cmd
  priv on_copy : (String, String) -> @cmd.Cmd
}

///|
/// Constructs a `DiagramHost` with explicit effect callbacks from the browser shell.
pub fn DiagramHost::DiagramHost(
  on_step_zoom_in~ : (String, Double, (DiagramZoom) -> @cmd.Cmd) -> @cmd.Cmd,
  on_step_zoom_out~ : (String, Double, (DiagramZoom) -> @cmd.Cmd) -> @cmd.Cmd,
  on_toggle_fullscreen~ : (String) -> @cmd.Cmd,
  on_open_tab~ : (String) -> @cmd.Cmd,
  on_copy~ : (String, String) -> @cmd.Cmd,
) -> DiagramHost {
  {
    on_step_zoom_in,
    on_step_zoom_out,
    on_toggle_fullscreen,
    on_open_tab,
    on_copy,
  }
}

///|
/// Returns a pure no-op `DiagramHost` suitable for unit tests outside a browser DOM.
pub fn DiagramHost::noop() -> DiagramHost {
  {
    on_step_zoom_in: (_, _, on_zoom) => on_zoom(DiagramZoom::step_in_from(100)),
    on_step_zoom_out: (_, _, on_zoom) => {
      on_zoom(DiagramZoom::step_out_from(100))
    },
    on_toggle_fullscreen: _ => @cmd.none,
    on_open_tab: _ => @cmd.none,
    on_copy: (_, _) => @cmd.none,
  }
}

///|
/// Shared zoom control cluster (`−`, range slider, `+`, readout, `Fit`, `100%`)
/// used by both inline diagram cards and the large diagram overlay.
pub fn diagram_zoom_controls(
  img_id : String,
  nat_w : Double,
  zoom : DiagramZoom,
  on_zoom : (DiagramZoom) -> @cmd.Cmd,
  host~ : DiagramHost = DiagramHost::noop(),
) -> @html.Html {
  let is_fit = zoom is Fit
  let is_100 = zoom == DiagramZoom::percent(100)
  let zoom_out_attrs = if zoom.can_zoom_out() {
    @html.Attrs::build().aria_label("Zoom out diagram").title("Zoom out")
  } else {
    @html.Attrs::build()
    .aria_label("Zoom out diagram")
    .title("Minimum zoom reached")
    .disabled(true)
  }
  let zoom_in_attrs = if zoom.can_zoom_in() {
    @html.Attrs::build().aria_label("Zoom in diagram").title("Zoom in")
  } else {
    @html.Attrs::build()
    .aria_label("Zoom in diagram")
    .title("Maximum zoom reached")
    .disabled(true)
  }
  let on_zoom_out = match zoom {
    Fit => (host.on_step_zoom_out)(img_id, nat_w, on_zoom)
    Percent(_) => on_zoom(zoom.zoom_out())
  }
  let on_zoom_in = match zoom {
    Fit => (host.on_step_zoom_in)(img_id, nat_w, on_zoom)
    Percent(_) => on_zoom(zoom.zoom_in())
  }
  @html.div(
    class="mc-diagram-zoom-group",
    attrs=@html.Attrs::build().role("group").aria_label("Diagram zoom controls"),
    [
      @html.button(
        class="mc-code-tool-btn mc-diagram-zoom-btn",
        type_="button",
        attrs=zoom_out_attrs,
        on_click=on_zoom_out,
        "−",
      ),
      @html.input(
        input_type=Range,
        class="mc-diagram-zoom-slider",
        min=DiagramZoomMin,
        max=DiagramZoomMax,
        step=DiagramZoomSliderStep,
        value=zoom.slider_value().to_string(),
        title="Zoom (\{zoom.label()})",
        attrs=@html.Attrs::build().aria_label("Diagram zoom level"),
        on_input=@cmd.Emit(val => on_zoom(DiagramZoom::of_slider(val))),
      ),
      @html.button(
        class="mc-code-tool-btn mc-diagram-zoom-btn",
        type_="button",
        attrs=zoom_in_attrs,
        on_click=on_zoom_in,
        "+",
      ),
      @html.span(class="mc-diagram-zoom-readout", zoom.label()),
      @html.button(
        class=if is_fit {
          "mc-code-tool-btn active"
        } else {
          "mc-code-tool-btn"
        },
        type_="button",
        attrs=@html.Attrs::build()
          .aria_pressed(is_fit.to_string())
          .aria_label("Fit diagram to panel")
          .title("Fit diagram to panel"),
        on_click=on_zoom(Fit),
        "Fit",
      ),
      @html.button(
        class=if is_100 {
          "mc-code-tool-btn active"
        } else {
          "mc-code-tool-btn"
        },
        type_="button",
        attrs=@html.Attrs::build()
          .aria_pressed(is_100.to_string())
          .aria_label("Reset diagram zoom to 100%")
          .title("Actual size (100%)"),
        on_click=on_zoom(DiagramZoom::percent(100)),
        "100%",
      ),
    ],
  )
}

///|
/// Renders a fenced diagram block as an inline SVG card (with zoom controls,
/// overlay trigger, fullscreen, open in new tab, copy, and expandable source),
/// or falls back cleanly to a diagnostic banner and source viewer.
pub fn diagram_block_view(
  kind : DiagramFenceKind,
  source : String,
  copy_id~ : String,
  appearance~ : @theme.Appearance,
  zoom~ : DiagramZoom,
  on_zoom~ : (DiagramZoom) -> @cmd.Cmd,
  on_open_overlay~ : (DiagramOverlay) -> @cmd.Cmd,
  render_source~ : (String) -> @html.Html,
  host~ : DiagramHost = DiagramHost::noop(),
) -> @html.Html {
  let lang_label = kind.label()
  match render_fenced_diagram(kind, source, appearance~, id_prefix=copy_id) {
    RenderedSvg(svg) => {
      let (nat_w, _) = parse_svg_dimensions(svg)
      let is_fit = zoom is Fit
      let card_id = "\{copy_id}-card"
      let img_id = "\{copy_id}-img"
      let data_uri = svg_data_uri(svg)
      let tab_html = standalone_diagram_tab_html(
        data_uri,
        "\{lang_label} diagram",
      )
      let open_overlay_cmd = on_open_overlay({
        id: copy_id,
        kind,
        source,
        zoom: Fit,
      })
      let img_node = match zoom {
        Fit =>
          @html.img(
            id=img_id,
            class="mc-diagram-img fit",
            src=data_uri,
            alt="Rendered \{lang_label} diagram",
            attrs=@html.Attrs::build().attribute("draggable", "false"),
          )
        Percent(pct) => {
          let raw_w = (nat_w * pct.value().to_double() / 100.0).to_int()
          let scaled_w = if raw_w < 80 { 80 } else { raw_w }
          @html.img(
            id=img_id,
            class="mc-diagram-img zoomed",
            style=["width:\{scaled_w}px"],
            src=data_uri,
            alt="Rendered \{lang_label} diagram",
            attrs=@html.Attrs::build().attribute("draggable", "false"),
          )
        }
      }
      @html.figure(
        id=card_id,
        class="mc-diagram-card",
        attrs=@html.Attrs::build()
          .data_set("diagram-kind", kind.data_value())
          .data_set("diagram-zoom", zoom.label()),
        [
          @html.div(class="mc-diagram-card-bar", [
            @html.div(
              style=["display:flex;align-items:center;gap:0.5rem;min-width:0"],
              [
                @html.span(class="mc-code-lang-pill", lang_label),
                @html.span(class="mc-code-meta", "Diagram"),
              ],
            ),
            @html.div(class="mc-diagram-controls", [
              diagram_zoom_controls(img_id, nat_w, zoom, on_zoom, host~),
              @html.div(class="mc-diagram-action-group", [
                @html.button(
                  class="mc-code-tool-btn",
                  type_="button",
                  attrs=@html.Attrs::build()
                    .aria_label("Open diagram in overlay")
                    .title("Open large diagram overlay"),
                  on_click=open_overlay_cmd,
                  "Expand",
                ),
                @html.button(
                  class="mc-code-tool-btn",
                  type_="button",
                  attrs=@html.Attrs::build()
                    .aria_label("Toggle fullscreen diagram")
                    .title("Toggle fullscreen"),
                  on_click=(host.on_toggle_fullscreen)(card_id),
                  "Fullscreen",
                ),
                @html.button(
                  class="mc-code-tool-btn",
                  type_="button",
                  attrs=@html.Attrs::build()
                    .aria_label("Open diagram in new tab")
                    .title("Open standalone diagram in new tab"),
                  on_click=(host.on_open_tab)(tab_html),
                  "New tab",
                ),
                @html.button(
                  id=copy_id,
                  class="mc-code-copy-btn mc-code-tool-btn",
                  type_="button",
                  attrs=@html.Attrs::build().aria_label(
                    "Copy \{lang_label} diagram source",
                  ),
                  on_click=(host.on_copy)(source, copy_id),
                  "Copy",
                ),
              ]),
            ]),
          ]),
          @html.div(
            class=if is_fit {
              "mc-diagram-canvas fit"
            } else {
              "mc-diagram-canvas zoomed"
            },
            attrs=@html.Attrs::build()
              .data_set("diagram-pan", "true")
              .role("region")
              .aria_label(
                "\{lang_label} diagram viewport — drag or use arrow keys to pan",
              )
              .tabindex(0),
            [
              @html.button(
                class="mc-diagram-img-trigger",
                type_="button",
                title="Click to inspect full diagram, or drag to pan when zoomed",
                attrs=@html.Attrs::build().aria_label(
                  "Inspect \{lang_label} diagram in overlay",
                ),
                on_click=open_overlay_cmd,
                [img_node],
              ),
            ],
          ),
          if !is_fit {
            @html.div(
              class="mc-diagram-nav-hint",
              "Drag or use Arrow keys to pan · Shift+Arrows faster · + / − zoom · 0 fit",
            )
          } else {
            @html.nothing
          },
          @html.details(class="mc-diagram-source", [
            @html.summary(
              class="mc-diagram-source-summary",
              "View diagram source",
            ),
            @html.div(class="mc-diagram-source-body", [
              render_source("\{copy_id}-src"),
            ]),
          ]),
        ],
      )
    }
    RenderFailed(diagnostics) => {
      let reason = if diagnostics.is_empty() {
        "Unable to render diagram preview; showing source instead."
      } else {
        diagnostics[0]
      }
      @html.div(
        class="mc-diagram-fallback",
        attrs=@html.Attrs::build().data_set("diagram-kind", kind.data_value()),
        [
          @html.div(class="mc-diagram-fallback-note", [
            @html.strong("\{lang_label} diagram preview unavailable"),
            @html.span(" — \{reason}"),
          ]),
          render_source(copy_id),
        ],
      )
    }
  }
}

///|
/// Large modal lightbox overlay showing a rendered diagram at full viewport
/// scale with its own zoom controls, Fullscreen toggle, Open in new tab, Copy,
/// and Close / Escape dismissal.
pub fn diagram_overlay_view(
  overlay : DiagramOverlay?,
  appearance~ : @theme.Appearance,
  on_zoom~ : (DiagramZoom) -> @cmd.Cmd,
  on_close~ : @cmd.Cmd,
  host~ : DiagramHost = DiagramHost::noop(),
) -> @html.Html {
  guard overlay is Some(overlay) else { return @html.nothing }
  let lang_label = overlay.kind.label()
  guard render_fenced_diagram(
      overlay.kind,
      overlay.source,
      appearance~,
      id_prefix="\{overlay.id}-overlay",
    )
    is RenderedSvg(svg) else {
    return @html.nothing
  }
  let (nat_w, _) = parse_svg_dimensions(svg)
  let is_fit = overlay.zoom is Fit
  let data_uri = svg_data_uri(svg)
  let tab_html = standalone_diagram_tab_html(data_uri, "\{lang_label} diagram")
  let img_node = match overlay.zoom {
    Fit =>
      @html.img(
        id=DiagramOverlayImgId,
        class="mc-diagram-img overlay-fit",
        src=data_uri,
        alt="Rendered \{lang_label} diagram",
        attrs=@html.Attrs::build().attribute("draggable", "false"),
      )
    Percent(pct) => {
      let raw_w = (nat_w * pct.value().to_double() / 100.0).to_int()
      let scaled_w = if raw_w < 80 { 80 } else { raw_w }
      @html.img(
        id=DiagramOverlayImgId,
        class="mc-diagram-img zoomed",
        style=["width:\{scaled_w}px"],
        src=data_uri,
        alt="Rendered \{lang_label} diagram",
        attrs=@html.Attrs::build().attribute("draggable", "false"),
      )
    }
  }
  let copy_id = "mc-diagram-overlay-copy"
  @html.div(class="mc-diagram-overlay-root", [
    @html.div(
      class="mc-diagram-overlay-backdrop",
      attrs=@html.Attrs::build().aria_hidden("true"),
      on_click=on_close,
      @html.nothing,
    ),
    @html.div(
      id=DiagramOverlayPanelId,
      class="mc-diagram-overlay-panel",
      attrs=@html.Attrs::build()
        .role("dialog")
        .aria_modal("true")
        .aria_label("Diagram viewer")
        .data_set("diagram-kind", overlay.kind.data_value())
        .data_set("diagram-zoom", overlay.zoom.label()),
      [
        @html.div(class="mc-diagram-card-bar", [
          @html.div(
            style=["display:flex;align-items:center;gap:0.5rem;min-width:0"],
            [
              @html.span(class="mc-code-lang-pill", lang_label),
              @html.span(class="mc-code-meta", "Diagram viewer"),
            ],
          ),
          @html.div(class="mc-diagram-controls", [
            diagram_zoom_controls(
              DiagramOverlayImgId,
              nat_w,
              overlay.zoom,
              on_zoom,
              host~,
            ),
            @html.div(class="mc-diagram-action-group", [
              @html.button(
                class="mc-code-tool-btn",
                type_="button",
                attrs=@html.Attrs::build()
                  .aria_label("Toggle fullscreen diagram")
                  .title("Toggle fullscreen"),
                on_click=(host.on_toggle_fullscreen)(DiagramOverlayPanelId),
                "Fullscreen",
              ),
              @html.button(
                class="mc-code-tool-btn",
                type_="button",
                attrs=@html.Attrs::build()
                  .aria_label("Open diagram in new tab")
                  .title("Open standalone diagram in new tab"),
                on_click=(host.on_open_tab)(tab_html),
                "New tab",
              ),
              @html.button(
                id=copy_id,
                class="mc-code-copy-btn mc-code-tool-btn",
                type_="button",
                attrs=@html.Attrs::build().aria_label(
                  "Copy \{lang_label} diagram source",
                ),
                on_click=(host.on_copy)(overlay.source, copy_id),
                "Copy",
              ),
              @html.button(
                class="mc-code-tool-btn",
                type_="button",
                attrs=@html.Attrs::build()
                  .aria_label("Close diagram overlay")
                  .title("Close (Esc)"),
                on_click=on_close,
                "Close",
              ),
            ]),
          ]),
        ]),
        @html.div(
          id=DiagramOverlayCanvasId,
          class=if is_fit {
            "mc-diagram-overlay-canvas fit"
          } else {
            "mc-diagram-overlay-canvas zoomed"
          },
          attrs=@html.Attrs::build()
            .data_set("diagram-pan", "true")
            .role("region")
            .aria_label(
              "\{lang_label} diagram viewer canvas — drag or use arrow keys to pan",
            )
            .tabindex(0),
          [img_node],
        ),
        @html.div(
          class="mc-diagram-nav-hint",
          "Drag or use Arrow keys to pan · Shift+Arrows faster · + / − zoom · 0 fit · Esc close",
        ),
      ],
    ),
  ])
}
