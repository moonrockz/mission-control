// Dedicated Review landing page for browsing active OpenSpec change packets,
// specification domains, and current specifications before entering the reader.

///|
/// Returns the top-level specification domain folder (for example `"app"`,
/// `"cli"`, `"okf"`) from a spec path such as `"openspec/specs/app/ui/spec.md"`.
fn review_spec_top_domain(path : String) -> String {
  let domain = short_spec_domain(path)
  match domain.find("/") {
    Some(pos) if pos > 0 => domain[:pos].to_owned()
    _ => if domain.is_empty() { "specs" } else { domain }
  }
}

///|
fn review_spec_scenario_count(doc : @app.WirePacketDocument) -> Int32 {
  let mut total = 0
  for req in doc.requirements {
    total += req.scenarios.length()
  }
  total
}

///|
fn review_item_summary(item : @app.WireIntentItem) -> String {
  for doc in item.packet.documents {
    let clean = clean_packet_snippet(doc.summary)
    if !clean.is_empty() {
      return clean
    }
  }
  ""
}

///|
fn review_spec_matches(
  doc : @app.WirePacketDocument,
  domain_filter : String?,
  needle : String,
) -> Bool {
  match domain_filter {
    Some(wanted) if review_spec_top_domain(doc.path) != wanted => return false
    _ => ()
  }
  if needle.is_empty() {
    return true
  }
  lower_case(doc.title).contains(needle) ||
  lower_case(doc.path).contains(needle) ||
  lower_case(clean_packet_snippet(doc.summary)).contains(needle) ||
  lower_case(short_spec_domain(doc.path)).contains(needle)
}

///|
fn review_change_matches(item : @app.WireIntentItem, needle : String) -> Bool {
  if needle.is_empty() {
    return true
  }
  if lower_case(item.title).contains(needle) ||
    lower_case(item.slug).contains(needle) ||
    lower_case(live_stage_of(item.stage).label()).contains(needle) {
    return true
  }
  item.packet.documents
  .iter()
  .any(d => {
    lower_case(d.title).contains(needle) ||
    lower_case(d.path).contains(needle) ||
    lower_case(clean_packet_snippet(d.summary)).contains(needle)
  })
}

///|
priv struct ReviewDomainSummary {
  name : String
  spec_count : Int32
  req_count : Int32
  first_idx : Int32
  sample_specs : Array[(Int32, String)]
}

///|
fn review_domain_summaries(
  specs : ReadOnlyArray[@app.WirePacketDocument],
) -> Array[ReviewDomainSummary] {
  let order : Array[String] = []
  let spec_counts : Map[String, Int32] = Map([])
  let req_counts : Map[String, Int32] = Map([])
  let first_idxs : Map[String, Int32] = Map([])
  let samples : Map[String, Array[(Int32, String)]] = Map([])
  for idx = 0; idx < specs.length(); idx = idx + 1 {
    let spec = specs[idx]
    let dom = review_spec_top_domain(spec.path)
    let reqs = spec.requirements.length()
    let short_name = match short_spec_domain(spec.path).split_once("/") {
      Some((_, rest)) if !rest.is_empty() => rest.to_owned()
      _ => spec.title
    }
    match spec_counts.get(dom) {
      Some(c) => {
        spec_counts[dom] = c + 1
        req_counts[dom] = req_counts.get(dom).unwrap_or(0) + reqs
        if samples.get(dom) is Some(list) && list.length() < 5 {
          list.push((idx, short_name))
        }
      }
      None => {
        order.push(dom)
        spec_counts[dom] = 1
        req_counts[dom] = reqs
        first_idxs[dom] = idx
        samples[dom] = [(idx, short_name)]
      }
    }
  }
  order.sort_by((a, b) => a.lexical_compare(b))
  let out : Array[ReviewDomainSummary] = []
  for name in order {
    out.push({
      name,
      spec_count: spec_counts.get(name).unwrap_or(0),
      req_count: req_counts.get(name).unwrap_or(0),
      first_idx: first_idxs.get(name).unwrap_or(0),
      sample_specs: samples.get(name).unwrap_or([]),
    })
  }
  out
}

///|
/// Dedicated Review landing page for picking active change packets, jumping
/// directly to packet artifacts, or browsing specification domains and specs.
fn live_review_landing_view(
  model : Model,
  intent : @app.WorkspaceIntent,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  if intent.items.is_empty() && intent.specs.is_empty() {
    // The `Comments` and `Delivery checks` surfaces need no OpenSpec packet.
    return @html.div(class="mc-kb-landing", [
      @html.div(class="mc-kb-landing-inner", [
        decision_landing_entry(model, emit),
        comments_landing_entry(model, emit),
        live_intent_status_view(
          "No OpenSpec changes or specifications found", "Add an active change under openspec/changes/<slug>/ or a specification under openspec/specs/<domain>/spec.md to inspect it in Review.",
        ),
      ]),
    ])
  }

  let needle = lower_case(model.review_landing_query.trim().to_owned())
  let live_sdlc = model.active_live_sdlc()
  let domains = review_domain_summaries(intent.specs)

  let matching_changes : Array[@app.WireIntentItem] = intent.items
    .iter()
    .filter(item => review_change_matches(item, needle))
    .collect()

  let matching_specs : Array[(Int32, @app.WirePacketDocument)] = []
  for idx = 0; idx < intent.specs.length(); idx = idx + 1 {
    let spec = intent.specs[idx]
    if review_spec_matches(spec, model.review_landing_domain, needle) {
      matching_specs.push((idx, spec))
    }
  }

  let matching_domains : Array[ReviewDomainSummary] = domains
    .iter()
    .filter(dom => {
      if needle.is_empty() {
        true
      } else {
        lower_case(dom.name).contains(needle) ||
        intent.specs
        .iter()
        .any(s => {
          review_spec_top_domain(s.path) == dom.name &&
          review_spec_matches(s, None, needle)
        })
      }
    })
    .collect()

  let resume_label : String? = if model.resolves_current_specs_review(intent) {
    intent.specs.get(model.selected_live_doc).map(s => s.title)
  } else {
    model.selected_live_intent_item(intent).map(item => item.title)
  }

  let summary_text = match (intent.items.length(), intent.specs.length()) {
    (0, specs_n) =>
      "\{specs_n} current specifications across \{domains.length()} domains. Pick a domain or jump directly into any specification."
    (changes_n, 0) => {
      let change_word = if changes_n == 1 {
        "1 active change"
      } else {
        "\{changes_n} active changes"
      }
      "\{change_word}. Pick a change packet or jump directly into any artifact."
    }
    (changes_n, specs_n) => {
      let change_word = if changes_n == 1 {
        "1 active change"
      } else {
        "\{changes_n} active changes"
      }
      "\{change_word}, \{specs_n} current specifications. Pick a change packet or jump directly into any specification."
    }
  }

  let has_active_filter = !needle.is_empty() ||
    model.review_landing_domain is Some(_)

  let domain_chips : Array[@html.Html] = []
  if domains.length() > 1 {
    domain_chips.push(
      @html.button(
        type_="button",
        class=if model.review_landing_domain is None {
          "mc-chip-btn active"
        } else {
          "mc-chip-btn"
        },
        attrs=@html.Attrs::build().aria_pressed(
          (model.review_landing_domain is None).to_string(),
        ),
        on_click=emit(ReviewLandingDomainSelected(None)),
        "All domains",
      ),
    )
    for dom in domains {
      let active = model.review_landing_domain == Some(dom.name)
      domain_chips.push(
        @html.button(
          type_="button",
          class=if active { "mc-chip-btn active" } else { "mc-chip-btn" },
          attrs=@html.Attrs::build().aria_pressed(active.to_string()),
          on_click=emit(ReviewLandingDomainSelected(Some(dom.name))),
          "\{dom.name} (\{dom.spec_count})",
        ),
      )
    }
  }

  let change_cards : Array[@html.Html] = matching_changes
    .iter()
    .map(item => {
      let stage_label = live_stage_of(item.stage).label()
      let grade_badge = match live_eval_for(live_sdlc, item.id) {
        Some(ev) =>
          match ev.outcome {
            Scored(grade~, ..) =>
              @html.span(
                class=live_grade_class(grade.to_string()),
                grade.to_string(),
              )
            Unscored => @html.span(class="mc-pill-muted", "No score")
          }
        None => @html.nothing
      }
      let summary = review_item_summary(item)
      let doc_chips : Array[@html.Html] = []
      for idx = 0; idx < item.packet.documents.length(); idx = idx + 1 {
        let d = item.packet.documents[idx]
        let (doc_label, _) = packet_doc_presentation(d, item.title)
        doc_chips.push(
          @html.button(
            type_="button",
            class="mc-chip-btn",
            title="Open \{doc_label} in \{item.title}",
            on_click=emit(LivePacketOpened(item.id, idx)),
            doc_label,
          ),
        )
      }
      let doc_count = item.packet.documents.length()
      let doc_text = if doc_count == 1 {
        "1 artifact"
      } else {
        "\{doc_count} artifacts"
      }
      @html.div(class="mc-kb-bundle-card", [
        @html.button(
          type_="button",
          class="mc-kb-bundle-open",
          on_click=emit(LivePacketOpened(item.id, 0)),
          [
            @html.div(
              style=[
                "display:flex;justify-content:space-between;align-items:flex-start;gap:0.5rem;width:100%",
              ],
              [
                @html.span(
                  style=[
                    "display:inline-flex;align-items:center;gap:0.4rem;min-width:0",
                  ],
                  [
                    @assets.decorative_icon(FileText, size=Sm),
                    @html.span(
                      class="mc-cut",
                      style=["font-size:0.9375rem;font-weight:650"],
                      item.title,
                    ),
                  ],
                ),
                @html.span(
                  style=[
                    "display:inline-flex;align-items:center;gap:0.25rem;flex-shrink:0",
                  ],
                  [grade_badge, @html.span(class="mc-pill-brand", stage_label)],
                ),
              ],
            ),
            if !summary.is_empty() {
              @html.p(class="mc-kb-bundle-desc", summary)
            } else {
              @html.span(
                class="mc-cut",
                style=[
                  "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                ],
                item.slug,
              )
            },
          ],
        ),
        if !doc_chips.is_empty() {
          @html.div(
            style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
            doc_chips,
          )
        } else {
          @html.nothing
        },
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap;margin-top:auto;padding-top:0.5rem;border-top:1px solid var(--rui-border)",
          ],
          [
            @html.div(
              style=[
                "display:flex;align-items:center;gap:0.35rem;flex-wrap:wrap",
              ],
              [
                @html.span(
                  style=[
                    "font-size:0.725rem;font-weight:500;color:var(--rui-muted-foreground)",
                  ],
                  doc_text,
                ),
                if item.task_progress.total > 0 {
                  @html.span(
                    class=if item.task_progress.completed ==
                      item.task_progress.total {
                      "mc-pill-good"
                    } else {
                      "mc-chip-tag"
                    },
                    "\{item.task_progress.completed}/\{item.task_progress.total} tasks",
                  )
                } else {
                  @html.nothing
                },
              ],
            ),
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(LivePacketOpened(item.id, 0)),
              "Review packet",
            ),
          ],
        ),
      ])
    })
    .to_array()

  let domain_cards : Array[@html.Html] = matching_domains
    .iter()
    .map(dom => {
      let is_scoped = model.review_landing_domain == Some(dom.name)
      let spec_word = if dom.spec_count == 1 {
        "1 spec"
      } else {
        "\{dom.spec_count} specs"
      }
      @html.div(class="mc-kb-bundle-card", [
        @html.button(
          type_="button",
          class="mc-kb-bundle-open",
          on_click=emit(LiveSpecOpened(dom.first_idx)),
          [
            @html.div(
              style=[
                "display:flex;justify-content:space-between;align-items:flex-start;gap:0.5rem;width:100%",
              ],
              [
                @html.span(
                  style=[
                    "display:inline-flex;align-items:center;gap:0.4rem;min-width:0",
                  ],
                  [
                    @assets.decorative_icon(Layers, size=Sm),
                    @html.span(
                      class="mc-cut",
                      style=["font-size:0.9375rem;font-weight:650"],
                      dom.name,
                    ),
                  ],
                ),
                @html.span(
                  class="mc-pill-brand",
                  style=["flex-shrink:0"],
                  spec_word,
                ),
              ],
            ),
          ],
        ),
        @html.div(
          style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
          dom.sample_specs
          .iter()
          .map(entry => {
            let (s_idx, s_name) = entry
            @html.button(
              type_="button",
              class="mc-chip-btn",
              on_click=emit(LiveSpecOpened(s_idx)),
              s_name,
            )
          })
          .to_array(),
        ),
        @html.div(
          style=[
            "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap;margin-top:auto;padding-top:0.5rem;border-top:1px solid var(--rui-border)",
          ],
          [
            @html.span(
              style=[
                "font-size:0.725rem;font-weight:500;color:var(--rui-muted-foreground)",
              ],
              if dom.req_count == 1 {
                "1 requirement"
              } else {
                "\{dom.req_count} requirements"
              },
            ),
            @html.div(
              style=["display:inline-flex;align-items:center;gap:0.3rem"],
              [
                @html.button(
                  type_="button",
                  class=if is_scoped {
                    "mc-chip-btn active"
                  } else {
                    "mc-chip-btn"
                  },
                  attrs=@html.Attrs::build().aria_pressed(is_scoped.to_string()),
                  on_click=emit(
                    ReviewLandingDomainSelected(
                      if is_scoped {
                        None
                      } else {
                        Some(dom.name)
                      },
                    ),
                  ),
                  if is_scoped {
                    "Filtered"
                  } else {
                    "Filter specs"
                  },
                ),
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  on_click=emit(LiveSpecOpened(dom.first_idx)),
                  "Browse",
                ),
              ],
            ),
          ],
        ),
      ])
    })
    .to_array()

  let spec_rows : Array[@html.Html] = matching_specs
    .iter()
    .map(entry => {
      let (idx, spec) = entry
      let dom = review_spec_top_domain(spec.path)
      let req_count = spec.requirements.length()
      let sc_count = review_spec_scenario_count(spec)
      let summary = clean_packet_snippet(spec.summary)
      @html.button(
        type_="button",
        class="mc-kb-entry-row",
        on_click=emit(LiveSpecOpened(idx)),
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
            ],
            [
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.4rem;min-width:0;flex-wrap:wrap",
                ],
                [
                  @html.span(
                    style=["font-size:0.84rem;font-weight:600"],
                    spec.title,
                  ),
                  if req_count > 0 {
                    @html.span(class="mc-pill-good", "\{req_count} req")
                  } else {
                    @html.span(class="mc-pill-brand", "Spec")
                  },
                  if sc_count > 0 {
                    @html.span(class="mc-chip-tag", "\{sc_count} scenarios")
                  } else {
                    @html.nothing
                  },
                ],
              ),
              @html.span(class="mc-chip-tag", dom),
            ],
          ),
          if !summary.is_empty() {
            @html.span(
              class="mc-cut",
              style=["font-size:0.775rem;color:var(--rui-muted-foreground)"],
              summary,
            )
          } else {
            @html.nothing
          },
          @html.span(
            style=[
              "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
            ],
            spec.path,
          ),
        ],
      )
    })
    .to_array()

  @html.div(
    class="mc-kb-landing",
    @html.div(class="mc-kb-landing-inner", [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.div(style=["display:flex;flex-direction:column;gap:0.2rem"], [
            @html.h2(
              style=["margin:0;font-size:1.25rem;font-weight:700"],
              "Review",
            ),
            @html.p(
              style=[
                "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
              ],
              summary_text,
            ),
          ]),
          match resume_label {
            Some(title) =>
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(ReviewSurfaceChosen(ReviewReader)),
                "Resume: \{title}",
              )
            None => @html.nothing
          },
        ],
      ),
      @html.div(style=["display:flex;flex-direction:column;gap:0.625rem"], [
        @html.div(
          style=["display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap"],
          [
            @html.div(
              style=["flex:1;min-width:16rem"],
              @rui.input(
                value=model.review_landing_query,
                placeholder="Search active changes, packet artifacts, or specifications…",
                attrs=@html.Attrs::build().aria_label(
                  "Search review changes and specifications",
                ),
                on_input=@cmd.Emit(text => emit(ReviewLandingQueryChanged(text))),
              ),
            ),
            if has_active_filter {
              @rui.button(
                variant=Ghost,
                size=Sm,
                on_click=@cmd.batch([
                  emit(ReviewLandingQueryChanged("")),
                  emit(ReviewLandingDomainSelected(None)),
                ]),
                "Clear filters",
              )
            } else {
              @html.nothing
            },
          ],
        ),
        if !domain_chips.is_empty() {
          @html.div(
            style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
            attrs=@html.Attrs::build()
              .role("group")
              .aria_label("Filter specifications by domain"),
            domain_chips,
          )
        } else {
          @html.nothing
        },
      ]),
      if !intent.items.is_empty() {
        @html.section(
          style=["display:flex;flex-direction:column;gap:0.625rem"],
          [
            @ui.landing_section_header(
              "Active Change Packets (\{change_cards.length()})",
              expanded=!model.is_landing_section_collapsed(ReviewChanges),
              on_toggle=emit(LandingSectionToggled(ReviewChanges)),
            ),
            if model.is_landing_section_collapsed(ReviewChanges) {
              @html.nothing
            } else if change_cards.is_empty() {
              @html.div(
                class="mc-surface-card",
                style=[
                  "padding:0.875rem 1rem;font-size:0.8125rem;color:var(--rui-muted-foreground)",
                ],
                "No active changes match the active filter.",
              )
            } else {
              @html.div(class="mc-kb-bundle-grid", change_cards)
            },
          ],
        )
      } else {
        @html.nothing
      },
      @html.div(class="mc-review-tools", [
        decision_landing_entry(model, emit),
        comments_landing_entry(model, emit),
      ]),
      if domains.length() > 1 {
        @html.section(
          style=["display:flex;flex-direction:column;gap:0.625rem"],
          [
            @ui.landing_section_header(
              "Specification Domains (\{domain_cards.length()})",
              expanded=!model.is_landing_section_collapsed(ReviewDomains),
              on_toggle=emit(LandingSectionToggled(ReviewDomains)),
            ),
            if model.is_landing_section_collapsed(ReviewDomains) {
              @html.nothing
            } else if domain_cards.is_empty() {
              @html.div(
                class="mc-surface-card",
                style=[
                  "padding:0.875rem 1rem;font-size:0.8125rem;color:var(--rui-muted-foreground)",
                ],
                "No specification domains match the active filter.",
              )
            } else {
              @html.div(class="mc-kb-bundle-grid", domain_cards)
            },
          ],
        )
      } else {
        @html.nothing
      },
      if !intent.specs.is_empty() {
        @html.section(
          style=["display:flex;flex-direction:column;gap:0.625rem"],
          [
            @ui.landing_section_header(
              "Current specifications (\{spec_rows.length()})",
              expanded=!model.is_landing_section_collapsed(ReviewSpecs),
              on_toggle=emit(LandingSectionToggled(ReviewSpecs)),
              trailing=if model.is_landing_section_collapsed(ReviewSpecs) ||
                domain_chips.is_empty() {
                @html.nothing
              } else {
                @html.div(
                  style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
                  attrs=@html.Attrs::build()
                    .role("group")
                    .aria_label("Filter specification list by domain"),
                  domain_chips,
                )
              },
            ),
            if model.is_landing_section_collapsed(ReviewSpecs) {
              @html.nothing
            } else if spec_rows.is_empty() {
              @html.div(
                class="mc-surface-card",
                style=[
                  "padding:0.875rem 1rem;font-size:0.8125rem;color:var(--rui-muted-foreground)",
                ],
                "No specifications match the active filter.",
              )
            } else {
              @html.div(class="mc-kb-entry-list", spec_rows)
            },
          ],
        )
      } else {
        @html.nothing
      },
    ]),
  )
}
