// Pure Rabbita view helpers for Wave 5 Products capabilities, shared component
// references, declared source paths, focused-work return banner, and Policy &
// Applicability explanation cards (zero `extern "js"`).

///|
fn focus_return_banner(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  match model.return_to_today_work {
    None => @html.nothing
    Some(work_id) =>
      @html.div(class="mc-focus-return-bar", [
        @rui.button(
          variant=Outline,
          size=Sm,
          on_click=emit(ReturnToFocusedTodayWork),
          "< Back · \{work_id} in focus",
        ),
      ])
  }
}

///|
fn products_mode_bar(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let all_modes = @state.ProductsMode::all()
  let count = all_modes.length()
  let tabs : Array[@html.Html] = []
  for idx, mode in all_modes {
    let active = model.products_mode == mode
    tabs.push(
      @html.button(
        id=mode.tab_id(),
        type_="button",
        class=if active {
          "mc-prod-mode-tab mc-prod-mode-tab-active"
        } else {
          "mc-prod-mode-tab"
        },
        attrs=@html.Attrs::build()
          .role("tab")
          .aria_selected(active.to_string())
          .tabindex(if active { 0 } else { -1 })
          .on_keydown(event => {
            if event.is_composing() ||
              event.ctrl_key() ||
              event.alt_key() ||
              event.meta_key() {
              return @cmd.none
            }
            let target_opt : @state.ProductsMode? = match event.key() {
              "ArrowRight" => Some(all_modes[(idx + 1) % count])
              "ArrowLeft" => Some(all_modes[(idx + count - 1) % count])
              "Home" => Some(all_modes[0])
              "End" => Some(all_modes[count - 1])
              _ => None
            }
            match target_opt {
              Some(target) => {
                event.prevent_default()
                emit(ProductsModeTabMoved(target))
              }
              None => @cmd.none
            }
          }),
        on_click=emit(ActionChosen(SetProductsMode(mode))),
        mode.label(),
      ),
    )
  }
  @html.div(
    class="mc-prod-mode-tabs",
    attrs=@html.Attrs::build().role("tablist").aria_label("Products views"),
    tabs,
  )
}

///|
fn source_paths_strip(paths : ReadOnlyArray[String]) -> @html.Html {
  if paths.is_empty() {
    return @html.nothing
  }
  let chips = paths
    .iter()
    .map(p => {
      @html.span(
        class="mc-chip-tag",
        style=["font-family:var(--mc-mono);font-size:0.7rem"],
        p,
      )
    })
    .collect()
  @html.div(
    style=[
      "display:flex;align-items:center;gap:0.375rem;flex-wrap:wrap;padding-top:0.25rem",
    ],
    [@html.span(class="mc-kicker", "Declared sources"), @html.fragment(chips)],
  )
}

///|
fn availability_pill(availability : @app.CapabilityAvailability?) -> @html.Html {
  match availability {
    None => @html.nothing
    Some(Available) => @html.span(class="mc-pill-good", "available")
    Some(Proposed) => @html.span(class="mc-pill-brand", "proposed")
    Some(Custom(other)) => @html.span(class="mc-chip-tag", other)
  }
}

///|
fn policy_applicability_card(
  policy : @app.PolicyApplicabilitySummary?,
  title~ : String = "Policy & Applicability",
) -> @html.Html {
  guard policy is Some(p) else { return @html.nothing }
  let tier_badges : Array[@html.Html] = [
    @html.span(
      class="mc-pill-good",
      "Active: \{p.effective_minimum.title()} (Tier \{p.effective_minimum.rank()})",
    ),
  ]
  if p.proposed_minimum is Some(pm) {
    tier_badges.push(
      @html.span(
        class="mc-pill-brand mc-policy-badge-proposed",
        "Proposed: \{pm.title()} (Tier \{pm.rank()})",
      ),
    )
  }
  if p.unknown_classification {
    tier_badges.push(
      @html.span(
        class="mc-pill-warn",
        "Unknown classification — review pending",
      ),
    )
  }

  let classification_row : @html.Html = match p.classification {
    Classified(scheme~, category~, status~, reason~, provenance~) => {
      let status_label = match status {
        Active => "Active"
        Proposed => "Proposed"
      }
      let prov_label = match provenance {
        Declared => "Declared"
        Discovered => "Discovered"
      }
      let reason_suffix = match reason {
        Some(r) if !r.is_empty() => " — \{r}"
        _ => ""
      }
      @html.div(class="mc-policy-row", [
        @html.span(class="mc-kicker", "Classification"),
        @html.span(
          class="mc-policy-value",
          "\{category} (\{scheme} · \{status_label} · \{prov_label})\{reason_suffix}",
        ),
      ])
    }
    MissingRequired(scheme~, reason~) =>
      @html.div(class="mc-policy-row", [
        @html.span(class="mc-kicker", "Classification"),
        @html.span(class="mc-warning", "Unknown (\{scheme}): \{reason}"),
      ])
    NotRequired =>
      @html.div(class="mc-policy-row", [
        @html.span(class="mc-kicker", "Classification"),
        @html.span(class="mc-policy-muted", "Not required by active rules"),
      ])
  }

  let obligations_section : @html.Html = if p.obligations.is_empty() &&
    p.proposed_obligations.is_empty() {
    @html.nothing
  } else {
    let chips : Array[@html.Html] = []
    for ob in p.obligations {
      chips.push(@html.span(class="mc-chip-tag", ob.label()))
    }
    for ob in p.proposed_obligations {
      chips.push(
        @html.span(
          class="mc-chip-tag mc-policy-badge-proposed",
          "Proposed: \{ob.label()}",
        ),
      )
    }
    @html.div(class="mc-policy-row", [
      @html.span(class="mc-kicker", "Mandatory obligations"),
      @html.div(
        style=["display:flex;align-items:center;gap:0.35rem;flex-wrap:wrap"],
        chips,
      ),
    ])
  }

  let rules_section : @html.Html = if p.matched_rules.is_empty() {
    @html.nothing
  } else {
    let rows = p.matched_rules
      .iter()
      .map(rule => {
        let status_badge = match rule.status {
          Active => @html.span(class="mc-pill-good", "Active")
          Proposed => @html.span(class="mc-pill-brand", "Proposed")
        }
        @html.li(class="mc-policy-rule-item", [
          @html.div(
            style=["display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap"],
            [
              status_badge,
              @html.strong(rule.authority),
              @html.span(
                class="mc-chip-tag",
                "\{rule.minimum.title()} (Tier \{rule.minimum.rank()})",
              ),
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground)",
                ],
                rule.scheme,
              ),
            ],
          ),
          match rule.rationale {
            Some(r) if !r.is_empty() =>
              @html.p(
                style=[
                  "margin:0.2rem 0 0;font-size:0.78rem;color:var(--rui-muted-foreground)",
                ],
                r,
              )
            _ => @html.nothing
          },
        ])
      })
      .collect()
    @html.div(class="mc-policy-row", [
      @html.span(class="mc-kicker", "Contributing authorities"),
      @html.ul(class="mc-policy-rule-list", rows),
    ])
  }

  let conflicts_section : @html.Html = if p.conflicts.is_empty() {
    @html.nothing
  } else {
    let rows = p.conflicts
      .iter()
      .map(conflict => {
        let text = match conflict {
          WeakeningAttempted(
            higher_authority~,
            higher_minimum~,
            lower_authority~,
            lower_minimum~,
            ..
          ) =>
            "Weakening prevented: \{lower_authority} requested \{lower_minimum.title()}, but \{higher_authority} enforces \{higher_minimum.title()}."
          ObligationContradiction(
            condition~,
            require_authority~,
            prohibit_authority~,
          ) =>
            "Obligation contradiction on `\{condition}`: \{require_authority} requires it while \{prohibit_authority} prohibits it."
          CategoryContradiction(
            scheme~,
            first_category~,
            first_authority~,
            second_category~,
            second_authority~,
          ) =>
            "Classification contradiction in `\{scheme}`: \{first_authority} assigns `\{first_category}` while \{second_authority} assigns `\{second_category}`."
        }
        @html.li(class="mc-policy-conflict", text)
      })
      .collect()
    @html.div(class="mc-policy-row", [
      @html.span(class="mc-kicker", "Policy conflicts"),
      @html.ul(class="mc-policy-rule-list", rows),
    ])
  }

  @html.section(
    class="mc-surface-card mc-policy-card",
    attrs=@html.Attrs::build().aria_label(title),
    [
      @html.div(
        style=[
          "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;flex-wrap:wrap",
        ],
        [
          @html.span(class="mc-kicker", title),
          @html.div(
            style=["display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap"],
            tier_badges,
          ),
        ],
      ),
      classification_row,
      obligations_section,
      rules_section,
      conflicts_section,
    ],
  )
}

///|
/// Resolves a component `ProductRef` to the `ProductsSelection` that displays
/// it in Catalog (its owning Suite/Product, or StandaloneComponent).
fn selection_for_component_ref(
  report : @app.ProductsReport,
  comp_ref : @app.ProductRef,
) -> @state.ProductsSelection {
  for prod in report.products {
    if prod.bundle_label == comp_ref.bundle_label &&
      prod.document_path == comp_ref.document_path {
      return SelectedProduct(prod.bundle_label, prod.document_path)
    }
    for comp in prod.components {
      if comp.bundle_label == comp_ref.bundle_label &&
        comp.document_path == comp_ref.document_path {
        return SelectedProduct(prod.bundle_label, prod.document_path)
      }
    }
  }
  for comp in report.standalone_components {
    if comp.bundle_label == comp_ref.bundle_label &&
      comp.document_path == comp_ref.document_path {
      return SelectedStandaloneComponent(comp.bundle_label, comp.document_path)
    }
  }
  LandscapeGraph
}

///|
fn shared_components_card(
  report : @app.ProductsReport,
  shared : ReadOnlyArray[@app.ProductRef],
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  if shared.is_empty() {
    return @html.nothing
  }
  let items = shared
    .iter()
    .map(cref => {
      let target = selection_for_component_ref(report, cref)
      @html.button(
        type_="button",
        class="mc-chip-btn",
        on_click=emit(ProductsSelectionChosen(target)),
        "\{cref.title} (shared)",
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
        "Shared components (\{shared.length()}) · suite-owned references",
      ),
      @html.div(style=["display:flex;gap:0.4rem;flex-wrap:wrap"], items),
    ],
  )
}

///|
fn contributing_capabilities_card(
  report : @app.ProductsReport,
  owned_or_shared_keys : Map[String, Bool],
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let matching = report.capabilities
    .iter()
    .filter(cap => {
      cap.components
      .iter()
      .any(c => {
        owned_or_shared_keys.contains(
          resource_key(c.bundle_label, c.document_path),
        )
      })
    })
    .collect()
  if matching.is_empty() {
    return @html.nothing
  }
  let chips = matching
    .iter()
    .map(cap => {
      @html.button(
        type_="button",
        class="mc-chip-btn",
        on_click=emit(
          ProductsSelectionChosen(
            SelectedCapability(cap.bundle_label, cap.document_path),
          ),
        ),
        cap.title,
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
        "Contributing capabilities (\{matching.length()})",
      ),
      @html.div(style=["display:flex;gap:0.4rem;flex-wrap:wrap"], chips),
    ],
  )
}

///|
fn capability_detail_view(
  model : @state.Model,
  report : @app.ProductsReport,
  cap : @app.DeclaredCapability,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let component_buttons = cap.components
    .iter()
    .map(cref => {
      let target = selection_for_component_ref(report, cref)
      @html.button(
        type_="button",
        class="mc-chip-btn",
        on_click=emit(ProductsSelectionChosen(target)),
        cref.title,
      )
    })
    .collect()

  let doc_buttons = cap.linked_documents
    .iter()
    .map(dref => {
      @html.button(
        type_="button",
        class="mc-chip-btn",
        on_click=emit(
          ProductsOpenLinkedDocument(
            Some(dref.bundle_label),
            dref.document_path,
          ),
        ),
        "Open \{dref.title}",
      )
    })
    .collect()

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
                  @html.span(class="mc-pill-brand", "Capability"),
                  availability_pill(cap.availability),
                  @html.span(class="mc-chip-tag", "Read-only"),
                  if cap.problem_count > 0 {
                    @html.span(
                      class="mc-pill-warn",
                      "\{cap.problem_count} problems",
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
                cap.title,
              ),
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.75rem;color:var(--rui-muted-foreground)",
                ],
                "\{cap.bundle_label}:\{cap.document_path}",
              ),
              source_paths_strip(cap.source_paths),
              attributes_strip(cap.attributes),
            ],
          ),
          @html.div(
            style=["display:flex;align-items:center;gap:0.45rem;flex-wrap:wrap"],
            [
              products_mode_bar(model, emit),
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
      if !cap.description.is_empty() {
        @html.section(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.35rem",
          ],
          [
            @html.span(class="mc-kicker", "Outcome"),
            @html.p(
              style=["margin:0;font-size:0.875rem;line-height:1.55"],
              cap.description,
            ),
          ],
        )
      } else {
        @html.nothing
      },
      @html.section(
        class="mc-surface-card",
        style=[
          "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @html.span(
            class="mc-kicker",
            "Contributing components (\{cap.components.length()})",
          ),
          if component_buttons.is_empty() {
            @html.p(
              style=[
                "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
              ],
              "No components linked yet.",
            )
          } else {
            @html.div(
              style=["display:flex;gap:0.4rem;flex-wrap:wrap"],
              component_buttons,
            )
          },
        ],
      ),
      if !doc_buttons.is_empty() {
        @html.section(
          class="mc-surface-card",
          style=[
            "padding:0.875rem 1rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.span(
              class="mc-kicker",
              "Linked documents (\{doc_buttons.length()})",
            ),
            @html.div(
              style=["display:flex;gap:0.4rem;flex-wrap:wrap"],
              doc_buttons,
            ),
          ],
        )
      } else {
        @html.nothing
      },
      policy_applicability_card(cap.policy),
    ],
  )
}

///|
fn capabilities_overview_view(
  model : @state.Model,
  report : @app.ProductsReport,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let cards = report.capabilities
    .iter()
    .map(cap => {
      @html.button(
        type_="button",
        class="mc-surface-card mc-cap-overview-card",
        on_click=emit(
          ProductsSelectionChosen(
            SelectedCapability(cap.bundle_label, cap.document_path),
          ),
        ),
        [
          @html.div(
            style=[
              "display:flex;align-items:center;justify-content:space-between;gap:0.5rem;width:100%",
            ],
            [@html.strong(cap.title), availability_pill(cap.availability)],
          ),
          if !cap.description.is_empty() {
            @html.p(
              style=[
                "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground);text-align:left",
              ],
              cap.description,
            )
          } else {
            @html.nothing
          },
          @html.span(
            style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
            @ui.count_text(cap.components.length(), "component", "components"),
          ),
        ],
      )
    })
    .collect()
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:1rem;padding:1.25rem 1.5rem;max-width:72rem;width:100%;box-sizing:border-box",
    ],
    [
      focus_return_banner(model, emit),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.h1(
            id=@state.main_title_id,
            style=["margin:0;font-size:1.35rem;font-weight:700"],
            "Capabilities",
          ),
          products_mode_bar(model, emit),
        ],
      ),
      if cards.is_empty() {
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:1.25rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.p(
              style=[
                "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
              ],
              "No declared `type: Capability` documents in this workspace yet.",
            ),
          ],
        )
      } else {
        @html.div(
          style=[
            "display:grid;grid-template-columns:repeat(auto-fill,minmax(16rem,1fr));gap:0.75rem",
          ],
          cards,
        )
      },
      policy_applicability_card(
        report.baseline_policy,
        title="Workspace baseline policy",
      ),
    ],
  )
}
