// In-place Product Authoring Studio, `+ New` menu, Active-Children
// Confirmation banner, Git-committed Archive view, and local Recycle Bin view
// (design UI-AUTH).

///|
fn resource_kind_label(kind : @app.ProductResourceKind) -> String {
  match kind {
    Product => "Product"
    Suite => "Product Suite"
    Component => "Component"
  }
}

///|
/// Renders the `+ New` dropdown menu button (`New Product`, `New Product Suite`,
/// `New Component`).
fn new_resource_menu(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let open = model.products_authoring.new_menu_open
  @html.div(class="mc-prod-new-wrap", [
    @html.button(
      id="mc-products-new-btn",
      type_="button",
      class="mc-prod-btn mc-prod-btn-primary",
      attrs=@html.Attrs::build()
        .aria_haspopup("menu")
        .aria_expanded(if open { "true" } else { "false" }),
      on_click=emit(ProductsAction(ToggleNewMenu)),
      [
        @assets.decorative_icon(Plus, size=Sm),
        @html.text("New"),
        @assets.decorative_icon(ChevronDown, size=Xs),
      ],
    ),
    if open {
      @html.div(
        id="mc-products-new-menu",
        class="mc-prod-new-menu",
        attrs=@html.Attrs::build().role("menu"),
        [
          @html.button(
            type_="button",
            class="mc-prod-new-item",
            attrs=@html.Attrs::build().role("menuitem"),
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
              @assets.decorative_icon(Package, size=Sm),
              @html.text("New Product"),
            ],
          ),
          @html.button(
            type_="button",
            class="mc-prod-new-item",
            attrs=@html.Attrs::build().role("menuitem"),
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
            [
              @assets.decorative_icon(Layers, size=Sm),
              @html.text("New Product Suite"),
            ],
          ),
          @html.button(
            type_="button",
            class="mc-prod-new-item",
            attrs=@html.Attrs::build().role("menuitem"),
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
            [
              @assets.decorative_icon(Wrench, size=Sm),
              @html.text("New Component"),
            ],
          ),
        ],
      )
    } else {
      @html.nothing
    },
  ])
}

///|
/// Renders status/error notices and the active-children confirmation banner
/// when archiving or binning a Suite or Product that owns active children.
fn products_feedback_banners(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let pa = model.products_authoring
  let nodes : Array[@html.Html] = []
  if pa.notice is Some(msg) {
    nodes.push(
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:0.55rem 0.85rem;display:flex;align-items:center;justify-content:space-between;gap:0.5rem;font-size:0.8125rem",
        ],
        [
          @html.span(msg),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            on_click=emit(ProductsAction(DismissProductsBanner)),
            "Dismiss",
          ),
        ],
      ),
    )
  }
  if pa.error is Some(err) && pa.children_prompt is None {
    nodes.push(
      @html.div(
        class="mc-prod-banner-err",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.span(err),
          @html.div(style=["display:flex;gap:0.45rem;flex-wrap:wrap"], [
            if pa.fingerprint_conflict is Some(_) && pa.draft is Some(_) {
              @html.button(
                type_="button",
                class="mc-prod-btn",
                on_click=emit(ProductsAction(ReloadDraftFromReport)),
                "Reload latest from disk",
              )
            } else {
              @html.nothing
            },
            @html.button(
              type_="button",
              class="mc-prod-btn",
              on_click=emit(ProductsAction(DismissProductsBanner)),
              "Dismiss",
            ),
          ]),
        ],
      ),
    )
  }
  if pa.children_prompt is Some(prompt) {
    let verb = match prompt.action {
      ArchiveAction => "archive"
      BinAction => "move to the recycle bin"
    }
    let cascade_label = match prompt.action {
      ArchiveAction => "Archive together"
      BinAction => "Move all to bin"
    }
    let busy = !(pa.pending_mutation is NoPendingMutation)
    let child_items = prompt.children
      .iter()
      .map(c => {
        @html.li([
          @html.strong(c.title),
          @html.text(" "),
          @html.span(
            class="mc-prod-mono",
            "(\{c.bundle_label}:\{c.document_path})",
          ),
        ])
      })
      .collect()
    nodes.push(
      @html.div(
        id="mc-products-children-prompt",
        class="mc-prod-banner-warn",
        attrs=@html.Attrs::build().role("alertdialog"),
        [
          @html.strong(
            "\"\{prompt.title}\" has \{prompt.children.length()} active child resource(s)",
          ),
          if prompt.stale_notice {
            @html.span(
              class="mc-warning",
              "The active children changed on disk. Review the updated list below before confirming.",
            )
          } else {
            @html.span(
              "Choose how to handle active children before you \{verb} \"\{prompt.title}\":",
            )
          },
          @html.ul(
            style=[
              "margin:0.15rem 0;padding-inline-start:1.25rem;font-size:0.8rem",
            ],
            child_items,
          ),
          @html.div(style=["display:flex;gap:0.45rem;flex-wrap:wrap"], [
            @html.button(
              id="mc-children-cascade-btn",
              type_="button",
              class="mc-prod-btn mc-prod-btn-danger",
              disabled=busy,
              on_click=emit(ProductsAction(ConfirmChildrenCascade)),
              cascade_label,
            ),
            @html.button(
              id="mc-children-detach-btn",
              type_="button",
              class="mc-prod-btn",
              disabled=busy,
              on_click=emit(ProductsAction(ConfirmChildrenDetach)),
              "Keep children active",
            ),
            @html.button(
              id="mc-children-cancel-btn",
              type_="button",
              class="mc-prod-btn",
              disabled=busy,
              on_click=emit(ProductsAction(CancelChildrenPrompt)),
              "Cancel",
            ),
          ]),
        ],
      ),
    )
  }
  if nodes.is_empty() {
    @html.nothing
  } else {
    @html.div(style=["display:flex;flex-direction:column;gap:0.6rem"], nodes)
  }
}

///|
fn encode_product_ref_key(r : @app.ProductRef) -> String {
  "\{r.bundle_label}|\{r.document_path}"
}

///|
fn find_product_ref_by_key(
  report : @app.ProductsReport,
  key : String,
) -> @app.ProductRef? {
  if key.is_empty() {
    return None
  }
  for prod in report.products {
    let k = "\{prod.bundle_label}|\{prod.document_path}"
    if k == key {
      return Some({
        title: prod.title,
        bundle_label: prod.bundle_label,
        document_path: prod.document_path,
      })
    }
  }
  None
}

///|
fn encode_conn_target_key(t : @app.ConnectionDraftTarget) -> String {
  match t {
    Resolved(bundle_label~, document_path~) =>
      "res|\{bundle_label}|\{document_path}"
    RawPath(raw~) => "raw|\{raw}"
  }
}

///|
fn decode_conn_target_key(val : String) -> @app.ConnectionDraftTarget {
  if val.has_prefix("res|") {
    let rest = val[4:].to_owned()
    let parts = rest.split("|").map(s => s.to_owned()).collect()
    if parts.length() >= 2 {
      return Resolved(bundle_label=parts[0], document_path=parts[1])
    }
  }
  if val.has_prefix("raw|") {
    return RawPath(raw=val[4:].to_owned())
  }
  RawPath(raw=val)
}

///|
/// Renders the in-place authoring studio (`CreateDraft` or `EditDraft`).
fn studio_view(
  model : @state.Model,
  report : @app.ProductsReport,
  draft : @state.ProductStudioDraft,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let pa = model.products_authoring
  let issues = draft.validation_issues()
  let busy = !(pa.pending_mutation is NoPendingMutation)
  let heading = if draft.is_create {
    "New \{resource_kind_label(draft.kind)}"
  } else {
    "Edit \{draft.title}"
  }

  let studio_header = @html.div(class="mc-prod-studio-head", [
    @html.div(style=["display:flex;flex-direction:column;gap:0.2rem"], [
      @html.span(
        class="mc-kicker",
        if draft.is_create {
          "Create Resource"
        } else {
          "Authoring Studio"
        },
      ),
      @html.h1(
        id=@state.main_title_id,
        style=["margin:0;font-size:1.25rem;font-weight:700"],
        heading,
      ),
    ]),
    @html.div(
      style=["display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap"],
      [
        @html.div(
          class="mc-prod-seg",
          attrs=@html.Attrs::build().role("tablist").aria_label("Studio mode"),
          [
            @html.button(
              id="mc-studio-tab-form",
              type_="button",
              class=if pa.studio_tab is Form {
                "mc-prod-seg-btn mc-prod-seg-btn-active"
              } else {
                "mc-prod-seg-btn"
              },
              attrs=@html.Attrs::build()
                .role("tab")
                .aria_selected(
                  if pa.studio_tab is Form {
                    "true"
                  } else {
                    "false"
                  },
                ),
              on_click=emit(ProductsAction(SelectStudioTab(Form))),
              "Form",
            ),
            @html.button(
              id="mc-studio-tab-markdown",
              type_="button",
              class=if pa.studio_tab is OkfMarkdown {
                "mc-prod-seg-btn mc-prod-seg-btn-active"
              } else {
                "mc-prod-seg-btn"
              },
              attrs=@html.Attrs::build()
                .role("tab")
                .aria_selected(
                  if pa.studio_tab is OkfMarkdown {
                    "true"
                  } else {
                    "false"
                  },
                ),
              on_click=emit(ProductsAction(SelectStudioTab(OkfMarkdown))),
              [
                @assets.decorative_icon(Code, size=Sm),
                @html.text("OKF Markdown"),
              ],
            ),
          ],
        ),
        assist_form_header_button(model, emit),
        @html.button(
          type_="button",
          class="mc-prod-btn",
          disabled=busy,
          on_click=emit(ProductsAction(CancelDraft)),
          "Cancel",
        ),
      ],
    ),
  ])

  let body : @html.Html = match pa.studio_tab {
    Form => studio_form_body(model, report, draft, emit)
    OkfMarkdown => studio_markdown_preview_body(model, pa.preview_load, emit)
  }

  let footer_status : @html.Html = if !issues.is_empty() {
    @html.div(
      style=[
        "display:flex;flex-direction:column;gap:0.2rem;font-size:0.75rem;color:var(--mc-bad-fg)",
      ],
      issues.iter().map(i => @html.span("• \{i.message}")).collect(),
    )
  } else {
    match pa.preview_load {
      PreviewReady(_, Available(findings~, ..)) if !findings.is_empty() =>
        @html.span(
          class="mc-pill-warn",
          "\{findings.length()} ProductProfile finding(s) in preview",
        )
      _ =>
        @html.span(
          class="mc-pill-good",
          if draft.is_create && draft.bootstrap_bundle {
            "Ready to scaffold bundle and save"
          } else {
            "Ready to save"
          },
        )
    }
  }

  let save_label = if busy {
    "Saving…"
  } else if draft.is_create {
    "Create \{resource_kind_label(draft.kind)}"
  } else {
    "Save changes"
  }

  let footer = @html.div(class="mc-prod-studio-footer", [
    footer_status,
    @html.div(style=["display:flex;align-items:center;gap:0.5rem"], [
      @html.button(
        type_="button",
        class="mc-prod-btn",
        disabled=busy,
        on_click=emit(ProductsAction(CancelDraft)),
        "Cancel",
      ),
      @html.button(
        id="mc-studio-save",
        type_="button",
        class="mc-prod-btn mc-prod-btn-primary",
        disabled=busy || !draft.can_save(),
        on_click=emit(ProductsAction(SaveDraft)),
        save_label,
      ),
    ]),
  ])

  @html.div(
    style=[
      "padding:1.25rem 1.5rem;width:100%;box-sizing:border-box;display:flex;justify-content:flex-start",
    ],
    [
      @html.div(class="mc-prod-studio", [
        studio_header,
        products_feedback_banners(model, emit),
        if pa.studio_tab is Form {
          assist_form_panel(model, draft, emit)
        } else {
          @html.nothing
        },
        body,
        footer,
      ]),
    ],
  )
}

///|
fn studio_form_body(
  model : @state.Model,
  report : @app.ProductsReport,
  draft : @state.ProductStudioDraft,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  // Section 1: Identity & Placement
  let kind_control : @html.Html = if draft.is_create {
    @html.div(class="mc-prod-field", [
      @html.label(class="mc-prod-label", "Resource kind"),
      @html.select(
        id="mc-studio-kind",
        class="mc-prod-select",
        on_change=v => {
          let next_kind : @app.ProductResourceKind = match v {
            "Suite" => Suite
            "Component" => Component
            _ => Product
          }
          emit(ProductsAction(SetDraftKind(next_kind)))
        },
        [
          @html.option(
            value="Product",
            selected=draft.kind is Product,
            "Product",
          ),
          @html.option(
            value="Suite",
            selected=draft.kind is Suite,
            "Product Suite",
          ),
          @html.option(
            value="Component",
            selected=draft.kind is Component,
            "Component",
          ),
        ],
      ),
    ])
  } else {
    @html.div(class="mc-prod-field", [
      @html.span(class="mc-prod-label", "Resource kind"),
      @html.div(style=["display:flex;align-items:center;gap:0.4rem"], [
        type_pills(
          @state.declared_type_in_report(
            report,
            draft.bundle_dir,
            draft.document_path,
          ),
          resource_kind_label(draft.kind),
        ),
      ]),
    ])
  }

  let has_root_kb = report.writable_bundles
    .iter()
    .any(b => b == @app.canonical_workspace_bundle_dir)
  let has_docs_kb = report.writable_bundles
    .iter()
    .any(b => b == @app.canonical_docs_bundle_dir)
  let bundle_dir_field : @html.Html = if draft.is_create {
    let fallback = match draft.kind {
      Product => "product"
      Suite => "suite"
      Component => "component"
    }
    let slug = @state.slugify_product_name(draft.title, fallback~)
    let groups : Array[@html.Html] = []

    // 1. Existing writable bundles (scalable native `<optgroup>` — handles any count cleanly).
    let extra_existing : Array[String] = report.writable_bundles
      .iter()
      .filter(b => {
        b != @app.canonical_workspace_bundle_dir &&
        b != @app.canonical_docs_bundle_dir
      })
      .collect()
    if !extra_existing.is_empty() {
      let existing_opts : Array[@html.Html] = extra_existing
        .iter()
        .map(b => {
          let is_sel = draft.bundle_choice == ExistingBundle(b)
          @html.option(value="existing:\{b}", selected=is_sel, b)
        })
        .collect()
      groups.push(@html.optgroup(label="Existing bundles", existing_opts))
    }

    // 2. Canonical locations (`kb`, `kb/<slug>` unless `kb` already exists, `docs/kb`).
    let canonical_opts : Array[@html.Html] = []
    for preset in @app.CanonicalBundlePreset::all() {
      // `okf-scan` stops at `kb/index.md`, so hide nested `kb/<slug>` when `kb` already exists.
      if has_root_kb && preset is PerResourceKb {
        continue
      }
      let opt_val = match preset {
        WorkspaceKb => "preset:kb"
        PerResourceKb => "preset:kb-slug"
        DocsKb => "preset:docs-kb"
      }
      let opt_label = match preset {
        WorkspaceKb =>
          if has_root_kb {
            "kb — Workspace bundle (existing)"
          } else {
            "kb — Workspace bundle (default)"
          }
        PerResourceKb => "kb/\{slug} — Per-product bundle"
        DocsKb =>
          if has_docs_kb {
            "docs/kb — Under docs/ (existing)"
          } else {
            "docs/kb — Under docs/"
          }
      }
      canonical_opts.push(
        @html.option(
          value=opt_val,
          selected=draft.bundle_choice == Preset(preset),
          opt_label,
        ),
      )
    }
    groups.push(@html.optgroup(label="Canonical locations", canonical_opts))

    // 3. Custom path escape hatch.
    groups.push(
      @html.optgroup(label="Custom", [
        @html.option(
          value="custom",
          selected=draft.bundle_choice is CustomBundlePath,
          "Custom path…",
        ),
      ]),
    )

    let trimmed_dir = draft.bundle_dir.trim().to_owned()
    let placement_hint = if trimmed_dir == @app.canonical_workspace_bundle_dir {
      if draft.bootstrap_bundle {
        "Scaffolds kb/index.md (OKF 0.3) and stores resources under /products/<slug>/product.md."
      } else {
        "Adds to workspace bundle kb under /products/<slug>/product.md."
      }
    } else if trimmed_dir == @app.canonical_docs_bundle_dir {
      if draft.bootstrap_bundle {
        "Scaffolds docs/kb/index.md (OKF 0.3)."
      } else {
        "Adds to workspace bundle docs/kb."
      }
    } else if draft.bundle_choice is Preset(PerResourceKb) {
      "Scaffolds dedicated bundle \{trimmed_dir}/index.md with \{draft.document_path} at its root."
    } else if draft.bootstrap_bundle {
      "Scaffolds a new OKF bundle at \{trimmed_dir}/index.md."
    } else {
      "Adds to existing OKF bundle \{trimmed_dir}."
    }

    let field_children : Array[@html.Html] = [
      @html.label(class="mc-prod-label", "Bundle directory"),
      @html.select(
        id="mc-studio-bundle-select",
        class="mc-prod-select mc-prod-mono",
        attrs=@html.Attrs::build().aria_label("Bundle directory"),
        on_change=@cmd.Emit(raw => {
          if raw == "preset:kb" {
            emit(ProductsAction(SelectDraftBundlePreset(WorkspaceKb)))
          } else if raw == "preset:kb-slug" {
            emit(ProductsAction(SelectDraftBundlePreset(PerResourceKb)))
          } else if raw == "preset:docs-kb" {
            emit(ProductsAction(SelectDraftBundlePreset(DocsKb)))
          } else if raw == "custom" {
            emit(ProductsAction(OpenCustomBundlePath))
          } else if raw.has_prefix("existing:") {
            emit(ProductsAction(SelectDraftExistingBundle(raw[9:].to_owned())))
          } else {
            @cmd.none
          }
        }),
        groups,
      ),
    ]
    if draft.bundle_choice is CustomBundlePath {
      field_children.push(
        @html.input(
          id="mc-studio-bundle-dir",
          class="mc-prod-input mc-prod-mono",
          style=["margin-top:0.3rem"],
          value=draft.bundle_dir,
          placeholder="e.g. kb or packages/billing/kb",
          on_input=v => emit(ProductsAction(SetDraftBundleDir(v))),
        ),
      )
    }
    field_children.push(
      @html.span(
        class="mc-prod-hint",
        style=["margin-top:0.2rem"],
        placement_hint,
      ),
    )
    @html.div(class="mc-prod-field", field_children)
  } else {
    @html.div(class="mc-prod-field", [
      @html.label(class="mc-prod-label", "Bundle directory"),
      @html.input(
        id="mc-studio-bundle-dir",
        class="mc-prod-input mc-prod-mono",
        value=draft.bundle_dir,
        attrs=@html.Attrs::build().disabled(true),
        placeholder="kb",
      ),
    ])
  }

  let placement_fields : Array[@html.Html] = [
    kind_control,
    @html.div(class="mc-prod-field", [
      @html.label(class="mc-prod-label", "Title *"),
      @html.input(
        id="mc-studio-title",
        class="mc-prod-input",
        value=draft.title,
        placeholder="e.g. Billing Platform",
        on_input=v => emit(ProductsAction(SetDraftTitle(v))),
      ),
      inline_field_suggestion_card(model, draft, Title, emit),
    ]),
    @html.div(class="mc-prod-field mc-prod-field-full", [
      @html.label(class="mc-prod-label", "Summary"),
      @html.input(
        id="mc-studio-description",
        class="mc-prod-input",
        value=draft.description,
        placeholder="One-line description of scope and purpose",
        on_input=v => emit(ProductsAction(SetDraftDescription(v))),
      ),
      inline_field_suggestion_card(model, draft, Description, emit),
    ]),
    @html.div(class="mc-prod-field", [
      @html.label(class="mc-prod-label", "Owner"),
      @html.input(
        id="mc-studio-owner",
        class="mc-prod-input",
        value=draft.owner,
        placeholder="e.g. platform-team",
        on_input=v => emit(ProductsAction(SetDraftOwner(v))),
      ),
      inline_field_suggestion_card(model, draft, Owner, emit),
    ]),
    bundle_dir_field,
    @html.div(class="mc-prod-field", [
      @html.label(class="mc-prod-label", "Document path (.md)"),
      @html.input(
        id="mc-studio-doc-path",
        class="mc-prod-input mc-prod-mono",
        value=draft.document_path,
        attrs=@html.Attrs::build().disabled(!draft.is_create),
        placeholder="/products/my-product/product.md",
        on_input=v => emit(ProductsAction(SetDraftDocumentPath(v))),
      ),
    ]),
  ]

  if draft.is_create {
    placement_fields.push(
      @html.div(class="mc-prod-field", [
        @html.label(
          style=[
            "display:inline-flex;align-items:center;gap:0.4rem;font-size:0.8rem;margin-top:1.25rem;cursor:pointer",
          ],
          [
            @html.input(input_type=Checkbox, checked=draft.bootstrap_bundle, on_change=_ => {
              emit(
                ProductsAction(SetDraftBootstrapBundle(!draft.bootstrap_bundle)),
              )
            }),
            @html.text("Scaffold OKF index.md if bundle does not exist yet"),
          ],
        ),
      ]),
    )
  }

  // Contextual hierarchy field based on resource kind.
  match draft.kind {
    Product => {
      let suites = report.products.iter().filter(p => p.kind is Suite).collect()
      let current_key = draft.suite_ref
        .map(encode_product_ref_key)
        .unwrap_or("")
      let opts : Array[@html.Html] = [
        @html.option(
          value="",
          selected=current_key.is_empty(),
          "None (top-level product)",
        ),
      ]
      for s in suites {
        let k = "\{s.bundle_label}|\{s.document_path}"
        opts.push(
          @html.option(
            value=k,
            selected=current_key == k,
            "\{s.title} (\{s.bundle_label})",
          ),
        )
      }
      placement_fields.push(
        @html.div(class="mc-prod-field", [
          @html.label(class="mc-prod-label", "Parent product suite"),
          @html.select(
            id="mc-studio-parent-suite",
            class="mc-prod-select",
            on_change=v => {
              emit(
                ProductsAction(
                  SetDraftSuite(find_product_ref_by_key(report, v)),
                ),
              )
            },
            opts,
          ),
        ]),
      )
    }
    Component => {
      let current_key = draft.parent_product_ref
        .map(encode_product_ref_key)
        .unwrap_or("")
      let opts : Array[@html.Html] = [
        @html.option(
          value="",
          selected=current_key.is_empty(),
          "Standalone (no parent product)",
        ),
      ]
      for p in report.products {
        if p.kind is Product {
          let k = "\{p.bundle_label}|\{p.document_path}"
          opts.push(
            @html.option(
              value=k,
              selected=current_key == k,
              "\{p.title} (\{p.bundle_label})",
            ),
          )
        }
      }
      placement_fields.push(
        @html.div(class="mc-prod-field", [
          @html.label(class="mc-prod-label", "Parent product"),
          @html.select(
            id="mc-studio-parent-product",
            class="mc-prod-select",
            on_change=v => {
              emit(
                ProductsAction(
                  SetDraftParentProduct(find_product_ref_by_key(report, v)),
                ),
              )
            },
            opts,
          ),
        ]),
      )
      placement_fields.push(
        @html.div(class="mc-prod-field", [
          @html.label(class="mc-prod-label", "Component kind"),
          @html.input(
            id="mc-studio-component-kind",
            class="mc-prod-input",
            value=draft.component_kind,
            placeholder="service, library, cli, ui, worker…",
            on_input=v => emit(ProductsAction(SetDraftComponentKind(v))),
          ),
          inline_field_suggestion_card(model, draft, ComponentKind, emit),
        ]),
      )
    }
    Suite => ()
  }

  let identity_section = @html.section(class="mc-prod-form-section", [
    @html.span(class="mc-kicker", "Identity & Placement"),
    @html.div(class="mc-prod-form-grid", placement_fields),
  ])

  // Optional Section: Member products for Suite
  let members_section : @html.Html = if draft.kind is Suite {
    let candidates = report.products
      .iter()
      .filter(p => p.kind is Product)
      .collect()
    let checkboxes : Array[@html.Html] = if candidates.is_empty() {
      [
        @html.span(
          class="mc-prod-hint",
          "No active products exist yet. You can add member products after creating them.",
        ),
      ]
    } else {
      candidates
      .iter()
      .map(p => {
        let pref : @app.ProductRef = {
          title: p.title,
          bundle_label: p.bundle_label,
          document_path: p.document_path,
        }
        let checked = draft.member_products
          .iter()
          .any(m => {
            m.bundle_label == p.bundle_label &&
            m.document_path == p.document_path
          })
        @html.label(
          style=[
            "display:inline-flex;align-items:center;gap:0.4rem;padding:0.35rem 0.6rem;border:1px solid var(--rui-border);border-radius:var(--rui-radius-sm);font-size:0.8rem;cursor:pointer",
          ],
          [
            @html.input(input_type=Checkbox, checked~, on_change=_ => {
              emit(ProductsAction(ToggleDraftMemberProduct(pref)))
            }),
            @html.text("\{p.title} (\{p.bundle_label})"),
          ],
        )
      })
      .collect()
    }
    @html.section(class="mc-prod-form-section", [
      @html.span(class="mc-kicker", "Member Products"),
      @html.div(style=["display:flex;gap:0.45rem;flex-wrap:wrap"], checkboxes),
    ])
  } else {
    @html.nothing
  }

  // Section 2: Lifecycle & Versioning
  let lifecycle_section = @html.section(class="mc-prod-form-section", [
    @html.span(class="mc-kicker", "Lifecycle & Versioning"),
    @html.div(class="mc-prod-form-grid", [
      @html.div(class="mc-prod-field", [
        @html.label(class="mc-prod-label", "Version"),
        @html.input(
          id="mc-studio-version",
          class="mc-prod-input mc-prod-mono",
          value=draft.version,
          placeholder="e.g. 2.1.0 or 2026.12",
          on_input=v => emit(ProductsAction(SetDraftVersion(v))),
        ),
        inline_field_suggestion_card(model, draft, Version, emit),
      ]),
      @html.div(class="mc-prod-field", [
        @html.label(class="mc-prod-label", "Versioning strategy"),
        @html.select(
          id="mc-studio-versioning-strategy",
          class="mc-prod-select",
          on_change=v => emit(ProductsAction(SetDraftVersioningStrategy(v))),
          [
            @html.option(
              value="",
              selected=draft.versioning_strategy_text.is_empty(),
              "Unset",
            ),
            @html.option(
              value="semver",
              selected=draft.versioning_strategy_text == "semver",
              "SemVer (MAJOR.MINOR.PATCH)",
            ),
            @html.option(
              value="calver",
              selected=draft.versioning_strategy_text == "calver",
              "CalVer (YYYY.MM)",
            ),
            @html.option(
              value="date",
              selected=draft.versioning_strategy_text == "date",
              "Date-based (YYYY-MM-DD)",
            ),
            if !draft.versioning_strategy_text.is_empty() &&
              draft.versioning_strategy_text != "semver" &&
              draft.versioning_strategy_text != "calver" &&
              draft.versioning_strategy_text != "date" {
              @html.option(
                value=draft.versioning_strategy_text,
                selected=true,
                "Custom: \{draft.versioning_strategy_text}",
              )
            } else {
              @html.nothing
            },
          ],
        ),
        inline_field_suggestion_card(model, draft, VersioningStrategy, emit),
      ]),
      @html.div(class="mc-prod-field", [
        @html.label(class="mc-prod-label", "Lifecycle"),
        @html.select(
          id="mc-studio-lifecycle",
          class="mc-prod-select",
          on_change=v => emit(ProductsAction(SetDraftLifecycle(v))),
          [
            @html.option(
              value="",
              selected=draft.lifecycle_text.is_empty(),
              "Unset",
            ),
            @html.option(
              value="experimental",
              selected=draft.lifecycle_text == "experimental",
              "Experimental",
            ),
            @html.option(
              value="active",
              selected=draft.lifecycle_text == "active",
              "Active",
            ),
            @html.option(
              value="deprecated",
              selected=draft.lifecycle_text == "deprecated",
              "Deprecated",
            ),
            if !draft.lifecycle_text.is_empty() &&
              draft.lifecycle_text != "experimental" &&
              draft.lifecycle_text != "active" &&
              draft.lifecycle_text != "deprecated" {
              @html.option(
                value=draft.lifecycle_text,
                selected=true,
                "Custom: \{draft.lifecycle_text}",
              )
            } else {
              @html.nothing
            },
          ],
        ),
        inline_field_suggestion_card(model, draft, Lifecycle, emit),
      ]),
      if !(draft.kind is Component) {
        @html.div(class="mc-prod-field", [
          @html.label(class="mc-prod-label", "Tags (comma-separated)"),
          @html.input(
            class="mc-prod-input",
            value=draft.tags_text,
            placeholder="payments, core, billing",
            on_input=v => emit(ProductsAction(SetDraftTagsText(v))),
          ),
          inline_field_suggestion_card(model, draft, Tags, emit),
        ])
      } else {
        @html.nothing
      },
      @html.div(class="mc-prod-field mc-prod-field-full", [
        @html.label(
          class="mc-prod-label",
          "Repositories (one URL or path per line)",
        ),
        @html.textarea(
          class="mc-prod-textarea mc-prod-mono",
          value=draft.repositories_text,
          placeholder="https://github.com/org/repo",
          on_input=v => emit(ProductsAction(SetDraftRepositoriesText(v))),
          draft.repositories_text,
        ),
        inline_field_suggestion_card(model, draft, Repositories, emit),
      ]),
    ]),
  ])

  // Section 3: Charter
  let charter_fields : @html.Html = match draft.charter_mode {
    NoCharter =>
      @html.span(
        class="mc-prod-hint",
        "No charter section will be written. ProductProfile recommends adding a charter.",
      )
    Inline =>
      @html.div(class="mc-prod-form-grid", [
        @html.div(class="mc-prod-field mc-prod-field-full", [
          @html.label(class="mc-prod-label", "Charter overview (preamble)"),
          @html.textarea(
            id="mc-studio-charter-preamble",
            class="mc-prod-textarea",
            value=draft.charter_preamble,
            placeholder="High-level charter statement shown under ## Charter",
            on_input=v => emit(ProductsAction(SetDraftCharterPreamble(v))),
            draft.charter_preamble,
          ),
          inline_field_suggestion_card(model, draft, CharterPreamble, emit),
        ]),
        @html.div(class="mc-prod-field mc-prod-field-full", [
          @html.label(class="mc-prod-label", "### Why it exists"),
          @html.textarea(
            id="mc-studio-charter-why",
            class="mc-prod-textarea",
            value=draft.charter_why,
            placeholder="The problem this resource exists to solve",
            on_input=v => emit(ProductsAction(SetDraftCharterWhy(v))),
            draft.charter_why,
          ),
          inline_field_suggestion_card(model, draft, CharterWhy, emit),
        ]),
        @html.div(class="mc-prod-field", [
          @html.label(class="mc-prod-label", "### Who it serves"),
          @html.textarea(
            id="mc-studio-charter-who",
            class="mc-prod-textarea",
            value=draft.charter_who,
            placeholder="Primary customers, operators, or teams",
            on_input=v => emit(ProductsAction(SetDraftCharterWho(v))),
            draft.charter_who,
          ),
          inline_field_suggestion_card(model, draft, CharterWho, emit),
        ]),
        @html.div(class="mc-prod-field", [
          @html.label(class="mc-prod-label", "### What it does not do"),
          @html.textarea(
            id="mc-studio-charter-not",
            class="mc-prod-textarea",
            value=draft.charter_not,
            placeholder="Explicit non-goals and boundaries",
            on_input=v => emit(ProductsAction(SetDraftCharterNot(v))),
            draft.charter_not,
          ),
          inline_field_suggestion_card(model, draft, CharterNot, emit),
        ]),
      ])
    Linked =>
      @html.div(class="mc-prod-form-grid", [
        @html.div(class="mc-prod-field", [
          @html.label(class="mc-prod-label", "Linked type: Charter path"),
          @html.input(
            id="mc-studio-charter-path",
            class="mc-prod-input mc-prod-mono",
            value=draft.charter_path,
            placeholder="/charter.md",
            on_input=v => emit(ProductsAction(SetDraftCharterPath(v))),
          ),
        ]),
        @html.div(class="mc-prod-field", [
          @html.label(
            style=[
              "display:inline-flex;align-items:center;gap:0.4rem;font-size:0.8rem;margin-top:1.25rem;cursor:pointer",
            ],
            [
              @html.input(
                input_type=Checkbox,
                checked=draft.charter_create_if_missing,
                on_change=_ => {
                  emit(
                    ProductsAction(
                      SetDraftCharterCreateIfMissing(
                        !draft.charter_create_if_missing,
                      ),
                    ),
                  )
                },
              ),
              @html.text("Scaffold charter document if missing"),
            ],
          ),
        ]),
      ])
  }

  let charter_section = @html.section(class="mc-prod-form-section", [
    @html.div(
      style=[
        "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
      ],
      [
        @html.span(class="mc-kicker", "Charter"),
        @html.div(class="mc-prod-seg", [
          @html.button(
            type_="button",
            class=if draft.charter_mode is Inline {
              "mc-prod-seg-btn mc-prod-seg-btn-active"
            } else {
              "mc-prod-seg-btn"
            },
            on_click=emit(ProductsAction(SetDraftCharterMode(Inline))),
            "Inline ## Charter",
          ),
          @html.button(
            type_="button",
            class=if draft.charter_mode is Linked {
              "mc-prod-seg-btn mc-prod-seg-btn-active"
            } else {
              "mc-prod-seg-btn"
            },
            on_click=emit(ProductsAction(SetDraftCharterMode(Linked))),
            "Linked document",
          ),
          @html.button(
            type_="button",
            class=if draft.charter_mode is NoCharter {
              "mc-prod-seg-btn mc-prod-seg-btn-active"
            } else {
              "mc-prod-seg-btn"
            },
            on_click=emit(ProductsAction(SetDraftCharterMode(NoCharter))),
            "None",
          ),
        ]),
      ],
    ),
    charter_fields,
  ])

  // Section 4: Requirements Documents
  let req_rows : Array[@html.Html] = []
  for idx, row in draft.requirements {
    if row.is_scaffold {
      req_rows.push(
        @html.div(class="mc-prod-req-item", [
          @html.input(
            class="mc-prod-input mc-prod-mono",
            value=row.path,
            placeholder="/requirements/v1.md",
            on_input=v => {
              emit(
                ProductsAction(UpdateDraftRequirement(idx, { ..row, path: v, })),
              )
            },
          ),
          @html.input(
            class="mc-prod-input",
            value=row.title,
            placeholder="Requirements title",
            on_input=v => {
              emit(
                ProductsAction(
                  UpdateDraftRequirement(idx, { ..row, title: v, }),
                ),
              )
            },
          ),
          @html.input(
            class="mc-prod-input mc-prod-mono",
            value=row.version,
            placeholder="Version",
            on_input=v => {
              emit(
                ProductsAction(
                  UpdateDraftRequirement(idx, { ..row, version: v, }),
                ),
              )
            },
          ),
          @html.select(
            class="mc-prod-select",
            on_change=v => {
              emit(
                ProductsAction(
                  UpdateDraftRequirement(idx, { ..row, status: v, }),
                ),
              )
            },
            [
              @html.option(
                value="draft",
                selected=row.status == "draft",
                "draft",
              ),
              @html.option(
                value="stable",
                selected=row.status == "stable",
                "stable",
              ),
              @html.option(
                value="deprecated",
                selected=row.status == "deprecated",
                "deprecated",
              ),
            ],
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            on_click=emit(ProductsAction(RemoveDraftRequirement(idx))),
            "Remove",
          ),
        ]),
      )
    } else {
      let cross_bundle_badge : @html.Html = match row.bundle_label {
        Some(b) if b != draft.bundle_dir =>
          @html.span(class="mc-pill mc-prod-mono", b)
        _ => @html.nothing
      }
      req_rows.push(
        @html.div(class="mc-prod-row-item", [
          cross_bundle_badge,
          @html.input(
            class="mc-prod-input mc-prod-mono",
            value=row.path,
            placeholder="/requirements/v1.md",
            on_input=v => {
              let next_bundle = if v.trim().to_owned().has_prefix("..") {
                None
              } else {
                row.bundle_label
              }
              emit(
                ProductsAction(
                  UpdateDraftRequirement(idx, {
                    ..row,
                    bundle_label: next_bundle,
                    path: v,
                  }),
                ),
              )
            },
          ),
          @html.span(
            class="mc-prod-hint",
            if row.title.is_empty() {
              "Linked existing requirements document"
            } else {
              "Linked: \{row.title}"
            },
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            on_click=emit(ProductsAction(RemoveDraftRequirement(idx))),
            "Remove",
          ),
        ]),
      )
    }
  }
  let requirements_section = @html.section(class="mc-prod-form-section", [
    @html.div(
      style=[
        "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
      ],
      [
        @html.span(class="mc-kicker", "Requirements Documents"),
        @html.div(style=["display:flex;gap:0.4rem"], [
          @html.button(
            type_="button",
            class="mc-prod-btn",
            on_click=emit(
              ProductsAction(AddDraftRequirement(is_scaffold=false)),
            ),
            "+ Link existing",
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            on_click=emit(ProductsAction(AddDraftRequirement(is_scaffold=true))),
            "+ Scaffold new",
          ),
        ]),
      ],
    ),
    if req_rows.is_empty() {
      @html.span(
        class="mc-prod-hint",
        "Link existing type: Requirements documents or scaffold new ones.",
      )
    } else {
      @html.div(class="mc-prod-row-list", req_rows)
    },
  ])

  // Section 5: Connections
  let target_options : Array[(String, String)] = []
  for p in report.products {
    target_options.push(
      (
        "res|\{p.bundle_label}|\{p.document_path}",
        "\{p.title} (\{p.bundle_label})",
      ),
    )
    for c in p.components {
      target_options.push(
        (
          "res|\{c.bundle_label}|\{c.document_path}",
          "\{p.title} / \{c.title} (\{c.bundle_label})",
        ),
      )
    }
  }
  for c in report.standalone_components {
    target_options.push(
      (
        "res|\{c.bundle_label}|\{c.document_path}",
        "\{c.title} (\{c.bundle_label})",
      ),
    )
  }

  let conn_rows : Array[@html.Html] = []
  for idx, row in draft.connections {
    if row.from_depends_on {
      let label = match row.target {
        Resolved(bundle_label~, document_path~) =>
          "\{bundle_label}:\{document_path}"
        RawPath(raw~) => raw
      }
      conn_rows.push(
        @html.div(
          style=[
            "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;padding:0.35rem 0.55rem;border:1px dashed var(--rui-border);border-radius:var(--rui-radius-sm);font-size:0.75rem;color:var(--rui-muted-foreground)",
          ],
          [
            @html.span(class="mc-prod-mono", "depends_on → \{label}"),
            @html.span("Preserved from depends_on"),
          ],
        ),
      )
    } else {
      let cur_key = encode_conn_target_key(row.target)
      let known = target_options.iter().any(opt => opt.0 == cur_key)
      let opts : Array[@html.Html] = [
        @html.option(
          value="raw|",
          selected=cur_key == "raw|",
          "Select target…",
        ),
      ]
      if !known && cur_key != "raw|" {
        let raw_label = match row.target {
          RawPath(raw~) => "Raw path: \{raw}"
          Resolved(bundle_label~, document_path~) =>
            "\{bundle_label}:\{document_path}"
        }
        opts.push(@html.option(value=cur_key, selected=true, raw_label))
      }
      for opt in target_options {
        opts.push(@html.option(value=opt.0, selected=cur_key == opt.0, opt.1))
      }
      conn_rows.push(
        @html.div(class="mc-prod-conn-item", [
          @html.select(
            class="mc-prod-select",
            on_change=v => {
              emit(
                ProductsAction(
                  UpdateDraftConnection(idx, {
                    ..row,
                    target: decode_conn_target_key(v),
                  }),
                ),
              )
            },
            opts,
          ),
          @html.input(
            class="mc-prod-input",
            value=row.relation,
            placeholder="relation (calls)",
            on_input=v => {
              emit(
                ProductsAction(
                  UpdateDraftConnection(idx, { ..row, relation: v, }),
                ),
              )
            },
          ),
          @html.input(
            class="mc-prod-input",
            value=row.protocol,
            placeholder="protocol (gRPC)",
            on_input=v => {
              emit(
                ProductsAction(
                  UpdateDraftConnection(idx, { ..row, protocol: v, }),
                ),
              )
            },
          ),
          @html.input(
            class="mc-prod-input",
            value=row.description,
            placeholder="description",
            on_input=v => {
              emit(
                ProductsAction(
                  UpdateDraftConnection(idx, { ..row, description: v, }),
                ),
              )
            },
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            on_click=emit(ProductsAction(RemoveDraftConnection(idx))),
            "Remove",
          ),
        ]),
      )
    }
  }
  let connections_section = @html.section(class="mc-prod-form-section", [
    @html.div(
      style=[
        "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
      ],
      [
        @html.span(class="mc-kicker", "Outgoing Connections"),
        @html.button(
          type_="button",
          class="mc-prod-btn",
          on_click=emit(ProductsAction(AddDraftConnection)),
          "+ Add connection",
        ),
      ],
    ),
    if conn_rows.is_empty() {
      @html.span(
        class="mc-prod-hint",
        "Declare outgoing relationships to other products or components.",
      )
    } else {
      @html.div(class="mc-prod-row-list", conn_rows)
    },
  ])

  // Section 6: Custom Attributes (x-*)
  let attr_rows : Array[@html.Html] = []
  for idx, row in draft.attributes {
    if row.is_scalar {
      let trimmed_key = row.key.trim().to_owned()
      attr_rows.push(
        @html.div(style=["display:flex;flex-direction:column;gap:0.35rem"], [
          @html.div(class="mc-prod-row-item", [
            @html.input(
              class="mc-prod-input mc-prod-mono",
              value=row.key,
              placeholder="x-tier",
              on_input=v => {
                emit(ProductsAction(UpdateDraftAttributeKey(idx, v)))
              },
            ),
            @html.input(
              class="mc-prod-input",
              value=row.value,
              placeholder="value",
              on_input=v => {
                emit(ProductsAction(UpdateDraftAttributeValue(idx, v)))
              },
            ),
            @html.button(
              type_="button",
              class="mc-prod-btn",
              on_click=emit(ProductsAction(RemoveDraftAttribute(idx))),
              "Remove",
            ),
          ]),
          if !trimmed_key.is_empty() {
            inline_field_suggestion_card(
              model,
              draft,
              CustomAttribute(key=trimmed_key),
              emit,
            )
          } else {
            @html.nothing
          },
        ]),
      )
    } else {
      attr_rows.push(
        @html.div(class="mc-prod-row-item", [
          @html.span(class="mc-prod-mono", row.key),
          @html.span(
            class="mc-prod-hint mc-prod-mono",
            "\{row.value} (structured YAML preserved)",
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            on_click=emit(ProductsAction(RemoveDraftAttribute(idx))),
            "Remove",
          ),
        ]),
      )
    }
  }
  let attributes_section = @html.section(class="mc-prod-form-section", [
    @html.div(
      style=[
        "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
      ],
      [
        @html.span(class="mc-kicker", "Custom Attributes (x-*)"),
        @html.button(
          id="mc-studio-add-attr",
          type_="button",
          class="mc-prod-btn",
          on_click=emit(ProductsAction(AddDraftAttribute)),
          "+ Add attribute",
        ),
      ],
    ),
    if attr_rows.is_empty() {
      @html.span(
        class="mc-prod-hint",
        "Add open frontmatter attributes (e.g. x-license-tier, x-cost-center). Reserved OKF keys are blocked.",
      )
    } else {
      @html.div(class="mc-prod-row-list", attr_rows)
    },
  ])

  @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
    identity_section, members_section, lifecycle_section, charter_section, requirements_section,
    connections_section, attributes_section,
  ])
}

///|
fn studio_markdown_preview_body(
  model : @state.Model,
  preview : @state.ProductPreviewLoad,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  match preview {
    PreviewIdle | PreviewLoading(_) =>
      @html.section(class="mc-prod-form-section", [
        @html.span(class="mc-kicker", "OKF Markdown Preview"),
        @html.p(
          class="mc-prod-hint",
          "Generating lossless OKF Markdown and running ProductProfile validation…",
        ),
      ])
    PreviewFailed(_, reason) =>
      @html.section(class="mc-prod-form-section", [
        @html.div(class="mc-prod-banner-err", [
          @html.span("Could not preview OKF Markdown: \{reason}"),
        ]),
        @html.div([
          @html.button(
            type_="button",
            class="mc-prod-btn",
            on_click=emit(ProductsAction(RefreshPreview)),
            "Retry preview",
          ),
        ]),
      ])
    PreviewReady(_, Unavailable(reason)) =>
      @html.section(class="mc-prod-form-section", [
        @html.div(class="mc-prod-banner-err", [
          @html.span("Preview unavailable: \{reason}"),
        ]),
      ])
    PreviewReady(
      _,
      Available(
        markdown~,
        target_bundle~,
        target_path~,
        findings~,
        additional_files~,
      ),
    ) =>
      @html.div(style=["display:flex;flex-direction:column;gap:0.875rem"], [
        @html.section(class="mc-prod-form-section", [
          @html.div(
            style=[
              "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
            ],
            [
              @html.span(
                class="mc-prod-mono",
                "\{target_bundle}:\{target_path}",
              ),
              @html.button(
                type_="button",
                class="mc-prod-btn",
                on_click=emit(ProductsAction(RefreshPreview)),
                "Refresh preview",
              ),
            ],
          ),
          if !additional_files.is_empty() {
            @html.span(
              class="mc-prod-hint",
              "Also writes: \{additional_files.iter().collect().join(", ")}",
            )
          } else {
            @html.nothing
          },
          @ui.code_viewer(
            markdown,
            lang=Markdown,
            label="OKF Markdown",
            copy_id="mc-studio-preview-markdown",
            word_wrap=model.word_wrap,
            on_toggle_wrap=emit(WordWrapToggled),
            on_copy=(id, text) => emit(CopyCodeRequested(id, text)),
          ),
        ]),
        if findings.is_empty() {
          @html.section(class="mc-prod-form-section", [
            @html.span(
              class="mc-pill-good",
              "ProductProfile validation passed (0 findings)",
            ),
          ])
        } else {
          findings_card(findings.iter().collect())
        },
      ])
  }
}

///|
/// Renders the read-only list of Git-archived suites, products, and components.
fn archive_list_view(
  model : @state.Model,
  report : @app.ProductsReport,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let all_archived : Array[@app.ArchivedProductResource] = []
  for a in report.archived_products {
    all_archived.push(a)
  }
  for a in report.archived_components {
    all_archived.push(a)
  }
  let busy = !(model.products_authoring.pending_mutation is NoPendingMutation)
  let body : @html.Html = if all_archived.is_empty() {
    @html.div(
      class="mc-surface-card",
      style=[
        "padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:0.4rem",
      ],
      [
        @html.strong("No archived resources"),
        @html.p(
          style=[
            "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
          ],
          "Archived products, suites, and components remain committed in Git with archived: true so review comments and historical references stay intact.",
        ),
      ],
    )
  } else {
    let cards = all_archived
      .iter()
      .map(item => {
        let writable = !(item.access is ReadOnly)
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap",
          ],
          [
            @html.div(
              style=[
                "display:flex;flex-direction:column;gap:0.3rem;min-width:0",
              ],
              [
                @html.div(
                  style=[
                    "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                  ],
                  [
                    type_pills(
                      item.declared_type,
                      resource_kind_label(item.kind),
                    ),
                    @html.span(class="mc-chip-tag", "Archived"),
                    match item.archived_at {
                      Some(d) => @html.span(class="mc-chip-tag", d)
                      None => @html.nothing
                    },
                  ],
                ),
                @html.strong(style=["font-size:0.95rem"], item.title),
                match item.archived_note {
                  Some(note) =>
                    @html.p(
                      style=[
                        "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
                      ],
                      note,
                    )
                  None => @html.nothing
                },
                @html.span(
                  class="mc-prod-mono",
                  style=["color:var(--rui-muted-foreground)"],
                  "\{item.bundle_label}:\{item.document_path}",
                ),
              ],
            ),
            @html.div(
              style=[
                "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
              ],
              [
                @html.button(
                  type_="button",
                  class="mc-prod-btn",
                  on_click=emit(
                    ProductsSelectionChosen(
                      ArchivedDetail(item.bundle_label, item.document_path),
                    ),
                  ),
                  "Inspect",
                ),
                @html.button(
                  type_="button",
                  class="mc-prod-btn mc-prod-btn-primary",
                  disabled=busy || !writable,
                  on_click=emit(
                    ProductsAction(
                      RequestRestoreArchive(
                        bundle_label=item.bundle_label,
                        document_path=item.document_path,
                        expected_fingerprint=item.document_fingerprint,
                      ),
                    ),
                  ),
                  "Restore to active",
                ),
                @html.button(
                  type_="button",
                  class="mc-prod-btn mc-prod-btn-danger",
                  disabled=busy || !writable,
                  on_click=emit(
                    ProductsAction(
                      RequestBin(
                        bundle_label=item.bundle_label,
                        document_path=item.document_path,
                        title=item.title,
                        expected_fingerprint=item.document_fingerprint,
                      ),
                    ),
                  ),
                  "Move to bin",
                ),
              ],
            ),
          ],
        )
      })
      .collect()
    @html.div(style=["display:flex;flex-direction:column;gap:0.65rem"], cards)
  }

  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;padding:1.25rem 1.5rem;max-width:72rem;width:100%;box-sizing:border-box",
    ],
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.div(style=["display:flex;flex-direction:column;gap:0.2rem"], [
            @html.span(class="mc-kicker", "Git-Committed Archive"),
            @html.h1(
              id=@state.main_title_id,
              style=["margin:0;font-size:1.35rem;font-weight:700"],
              "Archive (\{all_archived.length()})",
            ),
          ]),
          @html.div(style=["display:flex;align-items:center;gap:0.5rem"], [
            new_resource_menu(model, emit),
            @rui.button(
              id="mc-products-refresh",
              variant=Outline,
              size=Sm,
              on_click=emit(ProductsRefreshRequested),
              "Refresh",
            ),
          ]),
        ],
      ),
      products_feedback_banners(model, emit),
      body,
    ],
  )
}

///|
/// Renders the read-only detail view for one archived product, suite, or component.
fn archived_detail_view(
  model : @state.Model,
  item : @app.ArchivedProductResource,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let busy = !(model.products_authoring.pending_mutation is NoPendingMutation)
  let writable = !(item.access is ReadOnly)
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;padding:1.25rem 1.5rem;max-width:72rem;width:100%;box-sizing:border-box",
    ],
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.div(style=["display:flex;flex-direction:column;gap:0.35rem"], [
            @html.div(
              style=[
                "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
              ],
              [
                type_pills(item.declared_type, resource_kind_label(item.kind)),
                @html.span(class="mc-chip-tag", "Archived · Read-only"),
                match item.archived_at {
                  Some(d) => @html.span(class="mc-chip-tag", "Archived \{d}")
                  None => @html.nothing
                },
                version_pill(item.version, item.versioning_strategy),
                lifecycle_pill(item.lifecycle),
              ],
            ),
            @html.h1(
              id=@state.main_title_id,
              style=["margin:0;font-size:1.35rem;font-weight:700"],
              item.title,
            ),
            if !item.description.is_empty() {
              @html.p(
                style=[
                  "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
                ],
                item.description,
              )
            } else {
              @html.nothing
            },
            match item.archived_note {
              Some(note) =>
                @html.p(
                  style=[
                    "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
                  ],
                  "Archive note: \{note}",
                )
              None => @html.nothing
            },
            @html.span(
              class="mc-prod-mono",
              style=["color:var(--rui-muted-foreground)"],
              "\{item.bundle_label}:\{item.document_path}",
            ),
            attributes_strip(item.attributes),
          ]),
          @html.div(
            style=["display:flex;align-items:center;gap:0.45rem;flex-wrap:wrap"],
            [
              @html.button(
                type_="button",
                class="mc-prod-btn",
                on_click=emit(ProductsSelectionChosen(ArchiveList)),
                "Back to Archive",
              ),
              @html.button(
                type_="button",
                class="mc-prod-btn mc-prod-btn-primary",
                disabled=busy || !writable,
                on_click=emit(
                  ProductsAction(
                    RequestRestoreArchive(
                      bundle_label=item.bundle_label,
                      document_path=item.document_path,
                      expected_fingerprint=item.document_fingerprint,
                    ),
                  ),
                ),
                "Restore to active",
              ),
              @html.button(
                type_="button",
                class="mc-prod-btn mc-prod-btn-danger",
                disabled=busy || !writable,
                on_click=emit(
                  ProductsAction(
                    RequestBin(
                      bundle_label=item.bundle_label,
                      document_path=item.document_path,
                      title=item.title,
                      expected_fingerprint=item.document_fingerprint,
                    ),
                  ),
                ),
                "Move to bin",
              ),
            ],
          ),
        ],
      ),
      products_feedback_banners(model, emit),
      charter_card(item.charter, item.bundle_label, emit, on_write_charter=None),
      requirements_card(item.requirements, emit),
    ],
  )
}

///|
/// Renders the local gitignored Recycle Bin view with Restore, two-step inline
/// `Delete permanently`, and two-step `Empty bin` confirmations.
fn recycle_bin_view(
  model : @state.Model,
  report : @app.ProductsReport,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let pa = model.products_authoring
  let items = report.trashed_items
  let busy = !(pa.pending_mutation is NoPendingMutation)

  let empty_bin_control : @html.Html = if items.is_empty() {
    @html.nothing
  } else {
    match pa.purge_confirm {
      ConfirmEmptyAll =>
        @html.div(style=["display:inline-flex;align-items:center;gap:0.4rem"], [
          @html.button(
            id="mc-trash-confirm-empty",
            type_="button",
            class="mc-prod-btn mc-prod-btn-danger",
            disabled=busy,
            on_click=emit(ProductsAction(ConfirmEmptyBin)),
            "Confirm empty (\{items.length()})",
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            disabled=busy,
            on_click=emit(ProductsAction(CancelPurgeConfirm)),
            "Cancel",
          ),
        ])
      _ =>
        @html.button(
          id="mc-trash-empty-btn",
          type_="button",
          class="mc-prod-btn mc-prod-btn-danger",
          disabled=busy,
          on_click=emit(ProductsAction(PromptEmptyBin)),
          "Empty bin",
        )
    }
  }

  let body : @html.Html = if items.is_empty() {
    @html.div(
      class="mc-surface-card",
      style=[
        "padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:0.4rem",
      ],
      [
        @html.strong("Recycle bin is empty"),
        @html.p(
          style=[
            "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
          ],
          "Soft-deleted products, suites, and components are staged locally in the gitignored .mission-control/trash/ folder until restored or permanently deleted.",
        ),
      ],
    )
  } else {
    let cards = items
      .iter()
      .map(entry => {
        let confirming = pa.purge_confirm == ConfirmSingle(entry.id)
        let file_paths = entry.files
          .iter()
          .map(f => f.original_path)
          .collect()
          .join(", ")
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap",
          ],
          [
            @html.div(
              style=[
                "display:flex;flex-direction:column;gap:0.3rem;min-width:0",
              ],
              [
                @html.div(
                  style=[
                    "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
                  ],
                  [
                    @html.span(
                      class="mc-pill-brand",
                      resource_kind_label(entry.kind),
                    ),
                    if entry.was_archived {
                      @html.span(class="mc-chip-tag", "Was archived")
                    } else {
                      @html.nothing
                    },
                    @html.span(
                      class="mc-chip-tag",
                      "\{entry.files.length()} file(s)",
                    ),
                    @html.span(class="mc-prod-hint", entry.trashed_at),
                  ],
                ),
                @html.strong(style=["font-size:0.95rem"], entry.title),
                @html.span(
                  class="mc-prod-mono",
                  style=["color:var(--rui-muted-foreground)"],
                  file_paths,
                ),
              ],
            ),
            @html.div(
              style=[
                "display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap",
              ],
              [
                @html.button(
                  type_="button",
                  class="mc-prod-btn mc-prod-btn-primary",
                  disabled=busy,
                  on_click=emit(
                    ProductsAction(RequestRestoreTrash(entry_id=entry.id)),
                  ),
                  "Restore",
                ),
                if confirming {
                  @html.div(
                    style=["display:inline-flex;align-items:center;gap:0.35rem"],
                    [
                      @html.button(
                        id="mc-trash-confirm-delete-\{entry.id}",
                        type_="button",
                        class="mc-prod-btn mc-prod-btn-danger",
                        disabled=busy,
                        on_click=emit(
                          ProductsAction(ConfirmPurgeSingle(entry_id=entry.id)),
                        ),
                        "Delete file",
                      ),
                      @html.button(
                        type_="button",
                        class="mc-prod-btn",
                        disabled=busy,
                        on_click=emit(ProductsAction(CancelPurgeConfirm)),
                        "Cancel",
                      ),
                    ],
                  )
                } else {
                  @html.button(
                    type_="button",
                    class="mc-prod-btn mc-prod-btn-danger",
                    disabled=busy,
                    on_click=emit(
                      ProductsAction(PromptPurgeSingle(entry_id=entry.id)),
                    ),
                    "Delete permanently",
                  )
                },
              ],
            ),
          ],
        )
      })
      .collect()
    @html.div(style=["display:flex;flex-direction:column;gap:0.65rem"], cards)
  }

  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;padding:1.25rem 1.5rem;max-width:72rem;width:100%;box-sizing:border-box",
    ],
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.div(style=["display:flex;flex-direction:column;gap:0.2rem"], [
            @html.span(
              class="mc-kicker",
              "Local Staging · .mission-control/trash/",
            ),
            @html.h1(
              id=@state.main_title_id,
              style=["margin:0;font-size:1.35rem;font-weight:700"],
              "Recycle bin (\{items.length()})",
            ),
          ]),
          @html.div(style=["display:flex;align-items:center;gap:0.5rem"], [
            empty_bin_control,
            @rui.button(
              id="mc-products-refresh",
              variant=Outline,
              size=Sm,
              on_click=emit(ProductsRefreshRequested),
              "Refresh",
            ),
          ]),
        ],
      ),
      products_feedback_banners(model, emit),
      body,
    ],
  )
}
