// Pure Rabbita view for the `Products` strip item (design UI-2).
//
// Renders the workspace Landscape Graph, declared product / suite details,
// standalone component details, `Overview | Graph` switcher, accessible
// `Connections` tables, empty workspace guidance, and loading/error states.
// Zero `extern "js"` — all interactions dispatch `@state.Msg` or `@diagrams.DiagramHost`.

///|
fn diagram_panel(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
  host : @diagrams.DiagramHost,
  diagram_id : String,
  source : String,
) -> @html.Html {
  @diagrams.diagram_block_view(
    Mermaid,
    source,
    copy_id=diagram_id,
    appearance=model.appearance,
    zoom=model.diagram_zoom(diagram_id),
    on_zoom=z => emit(DiagramZoomChanged(diagram_id, z)),
    on_open_overlay=ov => emit(DiagramOverlayOpened(ov)),
    host~,
    render_source=src_copy_id => {
      @ui.code_viewer(
        source,
        lang=Mermaid,
        label="Mermaid diagram source",
        copy_id=src_copy_id,
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        on_copy=(id, text) => emit(CopyCodeRequested(id, text)),
        fill=false,
      )
    },
  )
}

///|
fn lifecycle_pill(lifecycle : @app.ProductLifecycle?) -> @html.Html {
  match lifecycle {
    None => @html.nothing
    Some(lc) => {
      let cls = match lc {
        Active => "mc-pill-good"
        Experimental => "mc-pill-brand"
        Deprecated => "mc-pill-warn"
        Custom(_) => "mc-chip-tag"
      }
      @html.span(class=cls, lc.label())
    }
  }
}

///|
/// The type of a resource at the top of its detail view. A resource of a
/// declared type shows the label of that type first and its built-in type
/// after it, because the built-in type decides its rules.
fn type_pills(declared : @app.DeclaredType?, builtin : String) -> @html.Html {
  match declared {
    None => @html.span(class="mc-pill-brand", builtin)
    Some(declared) =>
      @html.fragment([
        @html.span(class="mc-pill-brand", title=declared.iri, declared.label),
        @html.span(class="mc-chip-tag", builtin),
      ])
  }
}

///|
/// The label of a declared type next to the title of a resource, or nothing
/// for a resource of a built-in type.
fn declared_type_tag(declared : @app.DeclaredType?) -> @html.Html {
  match declared {
    None => @html.nothing
    Some(declared) =>
      @html.span(class="mc-chip-tag", title=declared.iri, declared.label)
  }
}

///|
fn version_pill(
  version : String?,
  strategy : @app.VersioningStrategy?,
) -> @html.Html {
  match (version, strategy) {
    (Some(v), Some(s)) =>
      @html.span(class="mc-chip-tag", "v\{v} · \{s.label()}")
    (Some(v), None) => @html.span(class="mc-chip-tag", v)
    (None, Some(s)) => @html.span(class="mc-chip-tag", s.label())
    (None, None) => @html.nothing
  }
}

///|
fn attributes_strip(
  attributes : ReadOnlyArray[@app.ResourceAttribute],
) -> @html.Html {
  if attributes.is_empty() {
    return @html.nothing
  }
  let chips = attributes
    .iter()
    .map(attr => {
      @html.span(
        class="mc-chip-tag",
        style=["font-family:var(--mc-mono);font-size:0.7rem"],
        "\{attr.key}=\{attr.value}",
      )
    })
    .collect()
  @html.div(
    style=[
      "display:flex;align-items:center;gap:0.375rem;flex-wrap:wrap;padding-top:0.25rem",
    ],
    [@html.span(class="mc-kicker", "Attributes"), @html.fragment(chips)],
  )
}

///|
fn charter_card(
  status : @app.CharterStatus,
  owner_bundle_label : String,
  emit : @cmd.Emit[@state.Msg],
  on_write_charter~ : @cmd.Cmd? = None,
) -> @html.Html {
  match status {
    Missing =>
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem;border-color:var(--mc-wait)",
        ],
        [
          @html.div(
            style=[
              "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
            ],
            [
              @html.span(class="mc-kicker", "Charter"),
              @html.div(style=["display:flex;align-items:center;gap:0.4rem"], [
                @html.span(class="mc-pill-warn", "Missing"),
                match on_write_charter {
                  Some(cmd) =>
                    @html.button(
                      type_="button",
                      class="mc-prod-btn mc-prod-btn-primary",
                      on_click=cmd,
                      "Write charter",
                    )
                  None => @html.nothing
                },
              ]),
            ],
          ),
          @html.p(
            style=[
              "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
            ],
            "Add an inline `## Charter` section or link a `type: Charter` document via `charter:` in frontmatter.",
          ),
        ],
      )
    Present(summary) => {
      let source_label = match summary.source {
        InlineSection => "Inline"
        LinkedDocument(bundle_label~, document_path~) =>
          if bundle_label == owner_bundle_label {
            "Linked · \{document_path}"
          } else {
            "Linked · \{bundle_label}:\{document_path}"
          }
      }
      let extra_fields : Array[@html.Html] = []
      fn add_field(label : String, value : String?) {
        if value is Some(text) && !text.is_empty() {
          extra_fields.push(
            @html.div(
              style=["display:flex;flex-direction:column;gap:0.15rem"],
              [
                @html.span(class="mc-kicker", label),
                @html.p(
                  style=["margin:0;font-size:0.8125rem;line-height:1.5"],
                  text,
                ),
              ],
            ),
          )
        }
      }
      add_field("Why it exists", summary.why_it_exists)
      add_field("Who it serves", summary.who_it_serves)
      add_field("What it does not do", summary.what_it_does_not_do)
      let main_text = if extra_fields.is_empty() {
        summary.body
      } else {
        summary.preamble
      }
      let open_linked_btn : @html.Html = match summary.source {
        LinkedDocument(bundle_label~, document_path~) =>
          @html.button(
            type_="button",
            class="mc-chip-btn",
            on_click=emit(
              ProductsOpenLinkedDocument(Some(bundle_label), document_path),
            ),
            "Open in Knowledge",
          )
        InlineSection => @html.nothing
      }
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.625rem",
        ],
        [
          @html.div(
            style=[
              "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
            ],
            [
              @html.span(class="mc-kicker", "Charter"),
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                ],
                [
                  @html.span(class="mc-pill-good", source_label),
                  open_linked_btn,
                ],
              ),
            ],
          ),
          if !main_text.is_empty() {
            @html.p(
              style=[
                "margin:0;font-size:0.875rem;line-height:1.6;white-space:pre-wrap",
              ],
              main_text,
            )
          } else {
            @html.nothing
          },
          if !extra_fields.is_empty() {
            @html.div(
              style=[
                "display:grid;grid-template-columns:repeat(auto-fit,minmax(14rem,1fr));gap:0.75rem;padding-top:0.5rem;border-top:1px solid var(--rui-border)",
              ],
              extra_fields,
            )
          } else {
            @html.nothing
          },
        ],
      )
    }
  }
}

///|
fn requirements_card(
  requirements : ReadOnlyArray[@app.ProductRequirementDoc],
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let body : @html.Html = if requirements.is_empty() {
    @html.p(
      style=["margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)"],
      "No requirements documents linked yet.",
    )
  } else {
    let rows = requirements
      .iter()
      .map(req => {
        @html.tr([
          @html.td(style=["padding:0.4rem 0.5rem;font-weight:500"], [
            @html.button(
              type_="button",
              class="mc-chip-btn",
              on_click=emit(
                ProductsOpenLinkedDocument(
                  Some(req.bundle_label),
                  req.document_path,
                ),
              ),
              req.title,
            ),
            declared_type_tag(req.declared_type),
          ]),
          @html.td(
            style=[
              "padding:0.4rem 0.5rem;font-family:var(--mc-mono);font-size:0.75rem",
            ],
            req.version.unwrap_or("—"),
          ),
          @html.td(
            style=[
              "padding:0.4rem 0.5rem;font-family:var(--mc-mono);font-size:0.75rem",
            ],
            req.date.unwrap_or("—"),
          ),
          @html.td(
            style=["padding:0.4rem 0.5rem;font-size:0.75rem"],
            req.status.unwrap_or("—"),
          ),
          @html.td(
            style=[
              "padding:0.4rem 0.5rem;font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground)",
            ],
            "\{req.bundle_label}:\{req.document_path}",
          ),
        ])
      })
      .collect()
    @html.div(style=["overflow-x:auto"], [
      @html.table(
        style=[
          "width:100%;border-collapse:collapse;font-size:0.8125rem;text-align:left",
        ],
        [
          @html.thead([
            @html.tr(style=["border-bottom:1px solid var(--rui-border)"], [
              @html.th(style=["padding:0.35rem 0.5rem"], "Document"),
              @html.th(style=["padding:0.35rem 0.5rem"], "Version"),
              @html.th(style=["padding:0.35rem 0.5rem"], "Date"),
              @html.th(style=["padding:0.35rem 0.5rem"], "Status"),
              @html.th(style=["padding:0.35rem 0.5rem"], "Location"),
            ]),
          ]),
          @html.tbody(rows),
        ],
      ),
    ])
  }
  @html.div(
    class="mc-surface-card",
    style=[
      "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
    ],
    [
      @html.span(class="mc-kicker", "Requirements (\{requirements.length()})"),
      body,
    ],
  )
}

///|
fn connections_table_card(
  rows : ReadOnlyArray[GraphConnectionRow],
) -> @html.Html {
  let body : @html.Html = if rows.is_empty() {
    @html.p(
      style=["margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)"],
      "No declared connections.",
    )
  } else {
    let trs = rows
      .iter()
      .map(row => {
        @html.tr(style=["border-top:1px solid var(--rui-border)"], [
          @html.td(
            style=["padding:0.4rem 0.5rem;font-weight:500"],
            row.from_title,
          ),
          @html.td(
            style=[
              "padding:0.4rem 0.5rem;font-family:var(--mc-mono);font-size:0.75rem",
            ],
            row.relation,
          ),
          @html.td(
            style=[
              "padding:0.4rem 0.5rem;font-family:var(--mc-mono);font-size:0.75rem",
            ],
            row.protocol.unwrap_or("—"),
          ),
          @html.td(
            style=["padding:0.4rem 0.5rem;font-weight:500"],
            row.to_title,
          ),
          @html.td(
            style=[
              "padding:0.4rem 0.5rem;font-size:0.75rem;color:var(--rui-muted-foreground)",
            ],
            row.description.unwrap_or("—"),
          ),
        ])
      })
      .collect()
    @html.div(style=["overflow-x:auto"], [
      @html.table(
        attrs=@html.Attrs::build().aria_label("Connections"),
        style=[
          "width:100%;border-collapse:collapse;font-size:0.8125rem;text-align:left",
        ],
        [
          @html.thead([
            @html.tr([
              @html.th(style=["padding:0.35rem 0.5rem"], "From"),
              @html.th(style=["padding:0.35rem 0.5rem"], "Relation"),
              @html.th(style=["padding:0.35rem 0.5rem"], "Protocol"),
              @html.th(style=["padding:0.35rem 0.5rem"], "To"),
              @html.th(style=["padding:0.35rem 0.5rem"], "Description"),
            ]),
          ]),
          @html.tbody(trs),
        ],
      ),
    ])
  }
  @html.div(
    class="mc-surface-card",
    style=[
      "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
    ],
    [@html.span(class="mc-kicker", "Connections (\{rows.length()})"), body],
  )
}

///|
fn findings_card(findings : Array[@app.ProductFinding]) -> @html.Html {
  if findings.is_empty() {
    return @html.nothing
  }
  let rows = findings
    .iter()
    .map(f => {
      let pill_cls = match f.severity {
        Error | Warning => "mc-pill-warn"
        Info => "mc-chip-tag"
      }
      @html.div(
        style=[
          "display:flex;flex-direction:column;gap:0.2rem;padding:0.5rem 0.625rem;border-radius:0.45rem;background:var(--rui-background);border:1px solid var(--rui-border)",
        ],
        [
          @html.div(
            style=[
              "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
            ],
            [
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.75rem;font-weight:600",
                ],
                f.rule,
              ),
              @html.span(class=pill_cls, f.severity.label()),
            ],
          ),
          @html.span(style=["font-size:0.8rem"], f.message),
          @html.span(
            style=[
              "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
            ],
            "\{f.bundle_label}:\{f.document_path}",
          ),
        ],
      )
    })
    .collect()
  @html.div(
    class="mc-surface-card",
    style=[
      "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
    ],
    [
      @html.span(
        class="mc-kicker",
        "Validation Findings (\{findings.length()})",
      ),
      @html.div(style=["display:flex;flex-direction:column;gap:0.4rem"], rows),
    ],
  )
}

///|
fn detail_tab_switch(
  active : @state.ProductDetailTab,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let btns = ([Overview, Graph] : Array[@state.ProductDetailTab])
    .iter()
    .map(tab => {
      let is_active = active == tab
      let id = match tab {
        Overview => "mc-product-tab-overview"
        Graph => "mc-product-tab-graph"
      }
      @html.button(
        id~,
        type_="button",
        class=if is_active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(is_active.to_string()),
        on_click=emit(ProductDetailTabChosen(tab)),
        tab.label(),
      )
    })
    .collect()
  @html.div(
    class="mc-seg",
    attrs=@html.Attrs::build().role("group").aria_label("Product detail view"),
    btns,
  )
}

///|
fn landscape_view(
  model : @state.Model,
  report : @app.ProductsReport,
  emit : @cmd.Emit[@state.Msg],
  host : @diagrams.DiagramHost,
) -> @html.Html {
  let suite_count = report.products.iter().filter(p => p.kind == Suite).count()
  let prod_count = report.products.iter().filter(p => p.kind == Product).count()
  let comp_count = report.products
    .iter()
    .fold(init=0, (acc, p) => acc + p.components.length()) +
    report.standalone_components.length()
  let src = landscape_graph_mermaid(report)
  let conn_rows = landscape_connections(report)
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;padding:1.25rem 1.5rem;max-width:72rem;width:100%;box-sizing:border-box",
    ],
    [
      focus_return_banner(model, emit),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.div([
            @html.span(class="mc-kicker", "Products · Workspace Overview"),
            @html.h1(
              id=@state.main_title_id,
              style=[
                "margin:0.2rem 0 0;font-size:1.35rem;font-weight:700;letter-spacing:-0.02em",
              ],
              "Landscape Graph",
            ),
            @html.div(
              style=["display:flex;gap:0.4rem;flex-wrap:wrap;margin-top:0.4rem"],
              [
                if suite_count > 0 {
                  @html.span(
                    class="mc-pill-brand",
                    @ui.count_text(suite_count, "suite", "suites"),
                  )
                } else {
                  @html.nothing
                },
                @html.span(
                  class="mc-chip-tag",
                  @ui.count_text(prod_count, "product", "products"),
                ),
                @html.span(
                  class="mc-chip-tag",
                  @ui.count_text(comp_count, "component", "components"),
                ),
                if !report.capabilities.is_empty() {
                  @html.span(
                    class="mc-chip-tag",
                    @ui.count_text(
                      report.capabilities.length(),
                      "capability",
                      "capabilities",
                    ),
                  )
                } else {
                  @html.nothing
                },
                @html.span(
                  class="mc-chip-tag",
                  @ui.count_text(
                    conn_rows.length(),
                    "connection",
                    "connections",
                  ),
                ),
              ],
            ),
          ]),
          @html.div(
            style=["display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap"],
            [
              products_mode_bar(model, emit),
              new_resource_menu(model, emit),
              @rui.button(
                id="mc-products-refresh",
                variant=Outline,
                size=Sm,
                on_click=emit(ProductsRefreshRequested),
                "Refresh",
              ),
            ],
          ),
        ],
      ),
      products_feedback_banners(model, emit),
      if !report.problems.is_empty() {
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.75rem 1rem;display:flex;flex-direction:column;gap:0.25rem;border-color:var(--mc-wait)",
          ],
          report.problems
          .iter()
          .map(p => {
            @html.p(class="mc-warning", style=["margin:0;font-size:0.8rem"], p)
          })
          .collect(),
        )
      } else {
        @html.nothing
      },
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @html.span(class="mc-kicker", "Relationship Diagram"),
          diagram_panel(model, emit, host, "mc-products-landscape-diagram", src),
        ],
      ),
      connections_table_card(conn_rows),
    ],
  )
}

///|
fn product_detail_view(
  model : @state.Model,
  report : @app.ProductsReport,
  prod : @app.DeclaredProduct,
  emit : @cmd.Emit[@state.Msg],
  host : @diagrams.DiagramHost,
) -> @html.Html {
  let kind_label = match prod.kind {
    Product => "Product"
    Suite => "Suite"
  }
  let conn_rows = product_connections(report, prod)
  let owned_keys : Map[String, Bool] = Map([
    (resource_key(prod.bundle_label, prod.document_path), true),
  ])
  if prod.charter
    is Present({ source: LinkedDocument(bundle_label~, document_path~), .. }) {
    owned_keys[resource_key(bundle_label, document_path)] = true
  }
  for req in prod.requirements {
    owned_keys[resource_key(req.bundle_label, req.document_path)] = true
  }
  for comp in prod.components {
    owned_keys[resource_key(comp.bundle_label, comp.document_path)] = true
    if comp.charter
      is Present({ source: LinkedDocument(bundle_label~, document_path~), .. }) {
      owned_keys[resource_key(bundle_label, document_path)] = true
    }
    for req in comp.requirements {
      owned_keys[resource_key(req.bundle_label, req.document_path)] = true
    }
  }
  let scoped_findings = report.findings
    .iter()
    .filter(f => {
      owned_keys.contains(resource_key(f.bundle_label, f.document_path))
    })
    .collect()

  let writable = !(prod.access is ReadOnly)
  let busy = !(model.products_authoring.pending_mutation is NoPendingMutation)
  let prod_ref : @app.ProductRef = {
    title: prod.title,
    bundle_label: prod.bundle_label,
    document_path: prod.document_path,
  }
  let prod_fp = prod.document_fingerprint.unwrap_or("")
  let member_card : @html.Html = if prod.member_products.is_empty() &&
    !(prod.kind is Suite) {
    @html.nothing
  } else {
    let items = prod.member_products
      .iter()
      .map(m => {
        @html.button(
          type_="button",
          class="mc-chip-btn",
          on_click=emit(
            ProductsSelectionChosen(
              SelectedProduct(m.bundle_label, m.document_path),
            ),
          ),
          m.title,
        )
      })
      .collect()
    @html.div(
      class="mc-surface-card",
      style=[
        "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
      ],
      [
        @html.div(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
          ],
          [
            @html.span(
              class="mc-kicker",
              "Member Products (\{prod.member_products.length()})",
            ),
            if prod.kind is Suite {
              @html.button(
                type_="button",
                class="mc-prod-btn",
                disabled=busy || !writable,
                on_click=emit(
                  ProductsAction(
                    StartCreate(
                      kind=Product,
                      suite=Some(prod_ref),
                      parent_product=None,
                      default_bundle=Some(prod.bundle_label),
                    ),
                  ),
                ),
                "+ New member product",
              )
            } else {
              @html.nothing
            },
          ],
        ),
        if items.is_empty() {
          @html.p(
            style=[
              "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
            ],
            "No member products assigned to this suite yet.",
          )
        } else {
          @html.div(style=["display:flex;gap:0.4rem;flex-wrap:wrap"], items)
        },
      ],
    )
  }

  let add_component_btn : @html.Html = if prod.kind is Product {
    @html.button(
      type_="button",
      class="mc-prod-btn",
      disabled=busy || !writable,
      on_click=emit(
        ProductsAction(
          StartCreate(
            kind=Component,
            suite=None,
            parent_product=Some(prod_ref),
            default_bundle=Some(prod.bundle_label),
          ),
        ),
      ),
      "+ Add component",
    )
  } else {
    @html.nothing
  }

  let components_card : @html.Html = if prod.components.is_empty() {
    @html.div(
      class="mc-surface-card",
      style=[
        "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.45rem",
      ],
      [
        @html.div(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
          ],
          [@html.span(class="mc-kicker", "Components (0)"), add_component_btn],
        ),
        @html.p(
          style=[
            "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
          ],
          "No components declared for this \{kind_label.to_lower()}.",
        ),
      ],
    )
  } else {
    let comp_rows = prod.components
      .iter()
      .map(comp => {
        let comp_writable = !(comp.access is ReadOnly)
        let comp_fp = comp.document_fingerprint.unwrap_or("")
        let charter_badge = match comp.charter {
          Present(_) => @html.span(class="mc-pill-good", "Charter ok")
          Missing => @html.span(class="mc-pill-warn", "Missing charter")
        }
        @html.div(
          style=[
            "display:flex;flex-direction:column;gap:0.35rem;padding:0.625rem 0.75rem;border-radius:0.5rem;background:var(--rui-background);border:1px solid var(--rui-border)",
          ],
          [
            @html.div(
              style=[
                "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
              ],
              [
                @html.div(
                  style=[
                    "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                  ],
                  [
                    @html.strong(style=["font-size:0.875rem"], comp.title),
                    declared_type_tag(comp.declared_type),
                    match comp.kind {
                      Some(k) => @html.span(class="mc-chip-tag", k)
                      None => @html.nothing
                    },
                    version_pill(comp.version, comp.versioning_strategy),
                    lifecycle_pill(comp.lifecycle),
                  ],
                ),
                @html.div(
                  style=[
                    "display:flex;align-items:center;gap:0.35rem;flex-wrap:wrap",
                  ],
                  [
                    charter_badge,
                    if comp.problem_count > 0 {
                      @html.span(
                        class="mc-pill-warn",
                        "\{comp.problem_count} problems",
                      )
                    } else {
                      @html.nothing
                    },
                    @html.button(
                      type_="button",
                      class="mc-prod-btn",
                      disabled=busy || !comp_writable,
                      on_click=emit(
                        ProductsAction(
                          StartEditComponent(
                            bundle_label=comp.bundle_label,
                            document_path=comp.document_path,
                            focus_charter=false,
                          ),
                        ),
                      ),
                      "Edit",
                    ),
                    @html.button(
                      type_="button",
                      class="mc-prod-btn",
                      disabled=busy || !comp_writable || comp_fp.is_empty(),
                      on_click=emit(
                        ProductsAction(
                          RequestArchive(
                            bundle_label=comp.bundle_label,
                            document_path=comp.document_path,
                            title=comp.title,
                            expected_fingerprint=comp_fp,
                            note=None,
                          ),
                        ),
                      ),
                      "Archive",
                    ),
                    @html.button(
                      type_="button",
                      class="mc-prod-btn mc-prod-btn-danger",
                      disabled=busy || !comp_writable || comp_fp.is_empty(),
                      on_click=emit(
                        ProductsAction(
                          RequestBin(
                            bundle_label=comp.bundle_label,
                            document_path=comp.document_path,
                            title=comp.title,
                            expected_fingerprint=comp_fp,
                          ),
                        ),
                      ),
                      "Move to bin",
                    ),
                  ],
                ),
              ],
            ),
            if !comp.description.is_empty() {
              @html.p(
                style=[
                  "margin:0;font-size:0.8rem;color:var(--rui-muted-foreground)",
                ],
                comp.description,
              )
            } else {
              @html.nothing
            },
            @html.span(
              style=[
                "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
              ],
              "\{comp.bundle_label}:\{comp.document_path} · \{comp.requirements.length()} reqs · \{comp.connections.length()} connections",
            ),
            product_projects(
              model,
              comp.title,
              comp.bundle_label,
              comp.document_path,
            ),
            source_paths_strip(comp.source_paths),
            attributes_strip(comp.attributes),
            policy_applicability_card(
              comp.policy,
              title="Policy · \{comp.title}",
            ),
          ],
        )
      })
      .collect()
    @html.div(
      class="mc-surface-card",
      style=[
        "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
      ],
      [
        @html.div(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
          ],
          [
            @html.span(
              class="mc-kicker",
              "Components (\{prod.components.length()})",
            ),
            add_component_btn,
          ],
        ),
        @html.div(
          style=["display:flex;flex-direction:column;gap:0.5rem"],
          comp_rows,
        ),
      ],
    )
  }

  let write_charter_cmd : @cmd.Cmd? = if writable {
    Some(
      emit(
        ProductsAction(
          StartEditProduct(
            bundle_label=prod.bundle_label,
            document_path=prod.document_path,
            focus_charter=true,
          ),
        ),
      ),
    )
  } else {
    None
  }

  let cap_lookup_keys : Map[String, Bool] = Map([])
  for comp in prod.components {
    cap_lookup_keys[resource_key(comp.bundle_label, comp.document_path)] = true
  }
  for sc in prod.shared_components {
    cap_lookup_keys[resource_key(sc.bundle_label, sc.document_path)] = true
  }
  let tab_body : @html.Html = match model.product_detail_tab {
    Overview =>
      @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
        policy_applicability_card(prod.policy),
        charter_card(
          prod.charter,
          prod.bundle_label,
          emit,
          on_write_charter=write_charter_cmd,
        ),
        member_card,
        product_projects(
          model,
          prod.title,
          prod.bundle_label,
          prod.document_path,
        ),
        requirements_card(prod.requirements, emit),
        components_card,
        shared_components_card(report, prod.shared_components, emit),
        contributing_capabilities_card(report, cap_lookup_keys, emit),
        connections_table_card(conn_rows),
        findings_card(scoped_findings),
      ])
    Graph => {
      let src = product_graph_mermaid(report, prod)
      let diag_id = "mc-product-graph-\{@diagrams.sanitize_svg_id_prefix(prod.bundle_label + prod.document_path)}"
      @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.span(class="mc-kicker", "Component Interaction Graph"),
            diagram_panel(model, emit, host, diag_id, src),
          ],
        ),
        connections_table_card(conn_rows),
      ])
    }
  }

  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;padding:1.25rem 1.5rem;max-width:72rem;width:100%;box-sizing:border-box",
    ],
    [
      focus_return_banner(model, emit),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.div(
            style=["display:flex;flex-direction:column;gap:0.35rem;min-width:0"],
            [
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                ],
                [
                  type_pills(prod.declared_type, kind_label),
                  version_pill(prod.version, prod.versioning_strategy),
                  lifecycle_pill(prod.lifecycle),
                  if prod.problem_count > 0 {
                    @html.span(
                      class="mc-pill-warn",
                      "\{prod.problem_count} problems",
                    )
                  } else {
                    @html.nothing
                  },
                ],
              ),
              @html.h1(
                id=@state.main_title_id,
                style=[
                  "margin:0;font-size:1.35rem;font-weight:700;letter-spacing:-0.02em",
                ],
                prod.title,
              ),
              if model.open_project() is Some({ id: p, demo: false, .. }) {
                @rui.button(
                  variant=Ghost,
                  on_click=emit(
                    Improvements(Related(p, "product:" + prod.document_path)),
                  ),
                  "Related feedback",
                )
              } else {
                @html.nothing
              },
              if !prod.description.is_empty() {
                @html.p(
                  style=[
                    "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
                  ],
                  prod.description,
                )
              } else {
                @html.nothing
              },
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.625rem;flex-wrap:wrap;font-size:0.75rem;color:var(--rui-muted-foreground)",
                ],
                [
                  match prod.owner {
                    Some(owner) => @html.span("Owner: \{owner}")
                    None => @html.nothing
                  },
                  @html.span(
                    style=["font-family:var(--mc-mono)"],
                    "\{prod.bundle_label}:\{prod.document_path}",
                  ),
                  match prod.suite {
                    Some(sref) =>
                      @html.button(
                        type_="button",
                        class="mc-chip-btn",
                        on_click=emit(
                          ProductsSelectionChosen(
                            SelectedProduct(
                              sref.bundle_label,
                              sref.document_path,
                            ),
                          ),
                        ),
                        "Suite: \{sref.title}",
                      )
                    None => @html.nothing
                  },
                ],
              ),
              source_paths_strip(prod.source_paths),
              attributes_strip(prod.attributes),
            ],
          ),
          @html.div(
            style=["display:flex;align-items:center;gap:0.45rem;flex-wrap:wrap"],
            [
              products_mode_bar(model, emit),
              detail_tab_switch(model.product_detail_tab, emit),
              @html.button(
                id="mc-product-edit-btn",
                type_="button",
                class="mc-prod-btn",
                disabled=busy || !writable,
                title=if writable {
                  "Edit in studio"
                } else {
                  "Read-only or mounted source"
                },
                on_click=emit(
                  ProductsAction(
                    StartEditProduct(
                      bundle_label=prod.bundle_label,
                      document_path=prod.document_path,
                      focus_charter=false,
                    ),
                  ),
                ),
                [@assets.decorative_icon(Pencil, size=Sm), @html.text("Edit")],
              ),
              @html.button(
                id="mc-product-archive-btn",
                type_="button",
                class="mc-prod-btn",
                disabled=busy || !writable || prod_fp.is_empty(),
                title=if writable {
                  "Archive in Git (keeps path and comments)"
                } else {
                  "Read-only or mounted source"
                },
                on_click=emit(
                  ProductsAction(
                    RequestArchive(
                      bundle_label=prod.bundle_label,
                      document_path=prod.document_path,
                      title=prod.title,
                      expected_fingerprint=prod_fp,
                      note=None,
                    ),
                  ),
                ),
                [
                  @assets.decorative_icon(Archive, size=Sm),
                  @html.text("Archive"),
                ],
              ),
              @html.button(
                id="mc-product-bin-btn",
                type_="button",
                class="mc-prod-btn mc-prod-btn-danger",
                disabled=busy || !writable || prod_fp.is_empty(),
                title=if writable {
                  "Move to local recycle bin"
                } else {
                  "Read-only or mounted source"
                },
                on_click=emit(
                  ProductsAction(
                    RequestBin(
                      bundle_label=prod.bundle_label,
                      document_path=prod.document_path,
                      title=prod.title,
                      expected_fingerprint=prod_fp,
                    ),
                  ),
                ),
                [
                  @assets.decorative_icon(Trash, size=Sm),
                  @html.text("Move to bin"),
                ],
              ),
              new_resource_menu(model, emit),
              @rui.button(
                id="mc-products-refresh",
                variant=Outline,
                size=Sm,
                on_click=emit(ProductsRefreshRequested),
                "Refresh",
              ),
            ],
          ),
        ],
      ),
      products_feedback_banners(model, emit),
      tab_body,
    ],
  )
}

///|
fn standalone_component_detail_view(
  model : @state.Model,
  report : @app.ProductsReport,
  comp : @app.DeclaredComponent,
  emit : @cmd.Emit[@state.Msg],
  host : @diagrams.DiagramHost,
) -> @html.Html {
  let conn_rows = component_connections(report, comp)
  let owned_keys : Map[String, Bool] = Map([
    (resource_key(comp.bundle_label, comp.document_path), true),
  ])
  if comp.charter
    is Present({ source: LinkedDocument(bundle_label~, document_path~), .. }) {
    owned_keys[resource_key(bundle_label, document_path)] = true
  }
  for req in comp.requirements {
    owned_keys[resource_key(req.bundle_label, req.document_path)] = true
  }
  let scoped_findings = report.findings
    .iter()
    .filter(f => {
      owned_keys.contains(resource_key(f.bundle_label, f.document_path))
    })
    .collect()
  let writable = !(comp.access is ReadOnly)
  let busy = !(model.products_authoring.pending_mutation is NoPendingMutation)
  let comp_fp = comp.document_fingerprint.unwrap_or("")
  let write_charter_cmd : @cmd.Cmd? = if writable {
    Some(
      emit(
        ProductsAction(
          StartEditComponent(
            bundle_label=comp.bundle_label,
            document_path=comp.document_path,
            focus_charter=true,
          ),
        ),
      ),
    )
  } else {
    None
  }
  let comp_cap_keys : Map[String, Bool] = Map([
    (resource_key(comp.bundle_label, comp.document_path), true),
  ])
  let tab_body : @html.Html = match model.product_detail_tab {
    Overview =>
      @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
        policy_applicability_card(comp.policy),
        product_projects(
          model,
          comp.title,
          comp.bundle_label,
          comp.document_path,
        ),
        charter_card(
          comp.charter,
          comp.bundle_label,
          emit,
          on_write_charter=write_charter_cmd,
        ),
        requirements_card(comp.requirements, emit),
        contributing_capabilities_card(report, comp_cap_keys, emit),
        connections_table_card(conn_rows),
        findings_card(scoped_findings),
      ])
    Graph => {
      let src = component_graph_mermaid(report, comp)
      let diag_id = "mc-component-graph-\{@diagrams.sanitize_svg_id_prefix(comp.bundle_label + comp.document_path)}"
      @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.span(class="mc-kicker", "Component Interaction Graph"),
            diagram_panel(model, emit, host, diag_id, src),
          ],
        ),
        connections_table_card(conn_rows),
      ])
    }
  }
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;padding:1.25rem 1.5rem;max-width:72rem;width:100%;box-sizing:border-box",
    ],
    [
      focus_return_banner(model, emit),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.div(
            style=["display:flex;flex-direction:column;gap:0.35rem;min-width:0"],
            [
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                ],
                [
                  type_pills(comp.declared_type, "Standalone Component"),
                  match comp.kind {
                    Some(k) => @html.span(class="mc-chip-tag", k)
                    None => @html.nothing
                  },
                  version_pill(comp.version, comp.versioning_strategy),
                  lifecycle_pill(comp.lifecycle),
                  if comp.problem_count > 0 {
                    @html.span(
                      class="mc-pill-warn",
                      "\{comp.problem_count} problems",
                    )
                  } else {
                    @html.nothing
                  },
                ],
              ),
              @html.h1(
                id=@state.main_title_id,
                style=[
                  "margin:0;font-size:1.35rem;font-weight:700;letter-spacing:-0.02em",
                ],
                comp.title,
              ),
              if model.open_project() is Some({ id: p, demo: false, .. }) {
                @rui.button(
                  variant=Ghost,
                  on_click=emit(
                    Improvements(Related(p, "component:" + comp.document_path)),
                  ),
                  "Related feedback",
                )
              } else {
                @html.nothing
              },
              if !comp.description.is_empty() {
                @html.p(
                  style=[
                    "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
                  ],
                  comp.description,
                )
              } else {
                @html.nothing
              },
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.625rem;flex-wrap:wrap;font-size:0.75rem;color:var(--rui-muted-foreground)",
                ],
                [
                  match comp.owner {
                    Some(owner) => @html.span("Owner: \{owner}")
                    None => @html.nothing
                  },
                  @html.span(
                    style=["font-family:var(--mc-mono)"],
                    "\{comp.bundle_label}:\{comp.document_path}",
                  ),
                ],
              ),
              source_paths_strip(comp.source_paths),
              attributes_strip(comp.attributes),
            ],
          ),
          @html.div(
            style=["display:flex;align-items:center;gap:0.45rem;flex-wrap:wrap"],
            [
              products_mode_bar(model, emit),
              detail_tab_switch(model.product_detail_tab, emit),
              @html.button(
                id="mc-component-edit-btn",
                type_="button",
                class="mc-prod-btn",
                disabled=busy || !writable,
                on_click=emit(
                  ProductsAction(
                    StartEditComponent(
                      bundle_label=comp.bundle_label,
                      document_path=comp.document_path,
                      focus_charter=false,
                    ),
                  ),
                ),
                [@assets.decorative_icon(Pencil, size=Sm), @html.text("Edit")],
              ),
              @html.button(
                id="mc-component-archive-btn",
                type_="button",
                class="mc-prod-btn",
                disabled=busy || !writable || comp_fp.is_empty(),
                on_click=emit(
                  ProductsAction(
                    RequestArchive(
                      bundle_label=comp.bundle_label,
                      document_path=comp.document_path,
                      title=comp.title,
                      expected_fingerprint=comp_fp,
                      note=None,
                    ),
                  ),
                ),
                [
                  @assets.decorative_icon(Archive, size=Sm),
                  @html.text("Archive"),
                ],
              ),
              @html.button(
                id="mc-component-bin-btn",
                type_="button",
                class="mc-prod-btn mc-prod-btn-danger",
                disabled=busy || !writable || comp_fp.is_empty(),
                on_click=emit(
                  ProductsAction(
                    RequestBin(
                      bundle_label=comp.bundle_label,
                      document_path=comp.document_path,
                      title=comp.title,
                      expected_fingerprint=comp_fp,
                    ),
                  ),
                ),
                [
                  @assets.decorative_icon(Trash, size=Sm),
                  @html.text("Move to bin"),
                ],
              ),
              new_resource_menu(model, emit),
              @rui.button(
                id="mc-products-refresh",
                variant=Outline,
                size=Sm,
                on_click=emit(ProductsRefreshRequested),
                "Refresh",
              ),
            ],
          ),
        ],
      ),
      products_feedback_banners(model, emit),
      tab_body,
    ],
  )
}

///|
let empty_product_example : String =
  #|---
  #|type: Product
  #|title: Billing
  #|version: "2.1.0"
  #|versioning_strategy: semver
  #|lifecycle: active
  #|owner: finance-team
  #|---
  #|
  #|## Charter
  #|
  #|Billing manages customer invoicing and payment collection.

///|
fn empty_products_view(
  model : @state.Model,
  report : @app.ProductsReport,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;padding:1.5rem;max-width:44rem;width:100%;box-sizing:border-box",
    ],
    [
      focus_return_banner(model, emit),
      policy_applicability_card(
        report.baseline_policy,
        title="Workspace baseline policy",
      ),
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:0.75rem",
        ],
        [
          @html.span(class="mc-kicker", "Products"),
          @html.h1(
            id=@state.main_title_id,
            style=["margin:0;font-size:1.25rem;font-weight:700"],
            "No products are declared in this workspace yet",
          ),
          @html.p(
            style=[
              "margin:0;font-size:0.875rem;line-height:1.6;color:var(--rui-muted-foreground)",
            ],
            "Declare a `type: Product`, `type: Product Suite`, or `type: Component` Markdown document with a `## Charter` section inside a workspace or mounted OKF knowledge bundle (for example `kb/products/billing/product.md`), then refresh.",
          ),
          @ui.code_viewer(
            empty_product_example,
            lang=Markdown,
            label="Example type: Product document",
            copy_id="mc-empty-product-example",
            word_wrap=model.word_wrap,
            on_toggle_wrap=emit(WordWrapToggled),
            on_copy=(id, text) => emit(CopyCodeRequested(id, text)),
            compact=true,
          ),
          @html.div(style=["display:flex;gap:0.5rem;flex-wrap:wrap"], [
            @html.button(
              id="mc-empty-create-product",
              type_="button",
              class="mc-prod-btn mc-prod-btn-primary",
              on_click=emit(
                ProductsAction(
                  StartCreate(
                    kind=Product,
                    suite=None,
                    parent_product=None,
                    default_bundle=None,
                  ),
                ),
              ),
              [
                @assets.decorative_icon(Plus, size=Sm),
                @html.text("Create product"),
              ],
            ),
            @html.button(
              id="mc-empty-create-suite",
              type_="button",
              class="mc-prod-btn",
              on_click=emit(
                ProductsAction(
                  StartCreate(
                    kind=Suite,
                    suite=None,
                    parent_product=None,
                    default_bundle=None,
                  ),
                ),
              ),
              "Create product suite",
            ),
            @html.button(
              id="mc-empty-create-component",
              type_="button",
              class="mc-prod-btn",
              on_click=emit(
                ProductsAction(
                  StartCreate(
                    kind=Component,
                    suite=None,
                    parent_product=None,
                    default_bundle=None,
                  ),
                ),
              ),
              "Create component",
            ),
            @rui.button(
              id="mc-products-refresh",
              variant=Outline,
              size=Sm,
              on_click=emit(ProductsRefreshRequested),
              "Refresh",
            ),
          ]),
          products_feedback_banners(model, emit),
        ],
      ),
    ],
  )
}

///|
/// Renders the main canvas for the `Products` strip item when a project is open.
pub fn view(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
  host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
) -> @html.Html {
  // The plan has its own data, so a catalog that cannot be read does not hide it.
  if model.products_mode is Roadmap {
    return roadmap_view(model, emit)
  }
  match model.active_products_load() {
    Idle | Loading =>
      @html.div(style=["padding:1.5rem;max-width:40rem"], [
        @html.h1(
          id=@state.main_title_id,
          style=["margin:0 0 0.5rem;font-size:1.125rem;font-weight:650"],
          "Products",
        ),
        @html.p(
          style=[
            "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
          ],
          "Reading declared products and components…",
        ),
      ])
    Failed(reason) =>
      @html.div(style=["padding:1.5rem;max-width:44rem"], [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:1.25rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.h1(
              id=@state.main_title_id,
              style=["margin:0;font-size:1.125rem;font-weight:650"],
              "Could not load products",
            ),
            @html.p(
              class="mc-warning",
              style=["margin:0;font-size:0.875rem"],
              reason,
            ),
            @html.div([
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(ProductsRefreshRequested),
                "Try again",
              ),
            ]),
          ],
        ),
      ])
    Ready(Unavailable(reason)) =>
      @html.div(style=["padding:1.5rem;max-width:44rem"], [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:1.25rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.h1(
              id=@state.main_title_id,
              style=["margin:0;font-size:1.125rem;font-weight:650"],
              "Products unavailable",
            ),
            @html.p(
              style=[
                "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
              ],
              reason,
            ),
          ],
        ),
      ])
    Ready(Available(report)) =>
      match model.products_selection {
        CreateDraft | EditDraft(_, _) =>
          match model.products_authoring.draft {
            Some(draft) => studio_view(model, report, draft, emit)
            None =>
              if report.products.is_empty() &&
                report.standalone_components.is_empty() &&
                report.capabilities.is_empty() {
                empty_products_view(model, report, emit)
              } else {
                landscape_view(model, report, emit, host)
              }
          }
        ArchiveList => archive_list_view(model, report, emit)
        ArchivedDetail(_, _) =>
          match model.selected_archived_resource() {
            Some(item) => archived_detail_view(model, item, emit)
            None => archive_list_view(model, report, emit)
          }
        RecycleBin => recycle_bin_view(model, report, emit)
        SelectedCapability(_, _) =>
          match model.selected_capability() {
            Some(cap) => capability_detail_view(model, report, cap, emit)
            None => capabilities_overview_view(model, report, emit)
          }
        _ =>
          if model.products_mode is Capabilities {
            match model.selected_capability() {
              Some(cap) => capability_detail_view(model, report, cap, emit)
              None => capabilities_overview_view(model, report, emit)
            }
          } else if report.products.is_empty() &&
            report.standalone_components.is_empty() {
            empty_products_view(model, report, emit)
          } else {
            match model.products_selection {
              LandscapeGraph => landscape_view(model, report, emit, host)
              SelectedProduct(_, _) =>
                match model.selected_product() {
                  Some(prod) =>
                    product_detail_view(model, report, prod, emit, host)
                  None => landscape_view(model, report, emit, host)
                }
              SelectedStandaloneComponent(_, _) =>
                match model.selected_standalone_component() {
                  Some(comp) =>
                    standalone_component_detail_view(
                      model, report, comp, emit, host,
                    )
                  None => landscape_view(model, report, emit, host)
                }
              _ => landscape_view(model, report, emit, host)
            }
          }
      }
  }
}

///|
fn product_projects(
  model : @state.Model,
  title : String,
  bundle : String,
  document : String,
) -> @html.Html {
  guard model.active_workspace_ref() is Some(target) &&
    model.setup.report is Some(report) else {
    return @html.nothing
  }
  @ui.linked_projects(
    report,
    { name: title, source: Some({ target, bundle, document, }), },
    model.projects.unwrap_or([]),
  )
}
