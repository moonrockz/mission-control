// Live three-pane Knowledge Base browser backed by `list_workspace_knowledge`.

///|
/// Returns the bundle-relative folder path (without leading/trailing `/`) of a
/// normalized bundle path such as `"/metrics/revenue.md"` -> `"metrics"`.
fn kb_doc_folder(bundle_path : String) -> String {
  let trimmed = match bundle_path.strip_prefix("/") {
    Some(rest) => rest.to_owned()
    None => bundle_path
  }
  match trimmed.rev_find("/") {
    Some(pos) if pos > 0 => trimmed[:pos].to_owned()
    _ => ""
  }
}

///|
/// Returns the filename segment of a normalized bundle path.
fn kb_doc_filename(bundle_path : String) -> String {
  match bundle_path.rev_find("/") {
    Some(pos) => bundle_path[pos + 1:].to_owned()
    None => bundle_path
  }
}

///|
/// Resolves a Markdown link destination `href` inside `doc` to a target
/// `WireKnowledgeDocument.id` in `kb`.
fn resolve_kb_inline_link(
  doc : @app.WireKnowledgeDocument,
  kb : @app.WorkspaceKnowledge,
  href : String,
) -> String? {
  let clean_href = match href.find("#") {
    Some(pos) => href[:pos].to_owned()
    None => href
  }
  if clean_href.is_empty() {
    return None
  }
  // 1. Check server-resolved outgoing links first (exact or fragment-stripped).
  for link in doc.outgoing_links {
    if link.target_doc_id is Some(target_id) {
      let link_base = match link.destination.find("#") {
        Some(pos) => link.destination[:pos].to_owned()
        None => link.destination
      }
      if link.destination == href || link_base == clean_href {
        return Some(target_id)
      }
    }
  }
  // 2. Fallback: normalize relative/bundle-rooted path within the same bundle.
  let target_path = normalize_relative_bundle_path(doc.bundle_path, clean_href)
  kb.documents
  .iter()
  .find_first(d => d.bundle_id == doc.bundle_id && d.bundle_path == target_path)
  .map(d => d.id)
}

///|
fn normalize_relative_bundle_path(
  current_path : String,
  href : String,
) -> String {
  let stack : Array[String] = []
  if !href.has_prefix("/") {
    let dir = kb_doc_folder(current_path)
    if !dir.is_empty() {
      for seg in dir.split("/") {
        let s = seg.to_owned()
        if !s.is_empty() {
          stack.push(s)
        }
      }
    }
  }
  for part in href.split("/") {
    let seg = part.to_owned()
    if seg.is_empty() || seg == "." {
      continue
    }
    if seg == ".." {
      if !stack.is_empty() {
        ignore(stack.pop())
      }
    } else {
      stack.push(seg)
    }
  }
  "/" + stack.join("/")
}

///|
fn kb_bundle_kind_label(kind : @app.BundleKind) -> String {
  match kind {
    Okf(version~) => "OKF \{version}"
    Folder => "Folder"
  }
}

///|
fn kb_doc_badge_label(doc : @app.WireKnowledgeDocument) -> String? {
  match doc.concept_type {
    Some(ct) if !ct.trim().is_empty() => Some(ct)
    _ =>
      match doc.kind {
        RootIndex => Some("Index")
        SubIndex => Some("Index")
        Log => Some("Log")
        Concept => Some("Concept")
        Document => None
      }
  }
}

///|
fn kb_status_pill_class(status : String) -> String {
  match lower_case(status) {
    "stable" | "active" | "verified" | "current" => "mc-pill-good"
    "deprecated" | "stale" | "draft" => "mc-pill-warn"
    _ => "mc-pill-brand"
  }
}

///|
fn kb_doc_row(
  doc : @app.WireKnowledgeDocument,
  active : Bool,
  indent~ : Bool = false,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let badge = kb_doc_badge_label(doc)
  let filename = kb_doc_filename(doc.bundle_path)
  let show_filename = lower_case(filename) != lower_case(doc.title) &&
    lower_case(filename) != "\{lower_case(doc.title)}.md" &&
    filename != "index.md"
  @html.button(
    class=if active { "mc-out-item active" } else { "mc-out-item" },
    style=if indent { ["padding-left:1.35rem"] } else { [] },
    attrs=if active {
      @html.Attrs::build().aria_current("true")
    } else {
      @html.Attrs::build()
    },
    on_click=emit(LiveKbDocSelected(doc.id)),
    [
      @html.span(
        style=[
          "display:flex;flex-direction:column;gap:0.125rem;min-width:0;flex:1;text-align:left",
        ],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center;gap:0.375rem",
            ],
            [
              @html.span(
                class="mc-cut",
                style=["font-size:0.75rem;font-weight:550"],
                doc.title,
              ),
              match badge {
                Some(label) =>
                  @html.span(
                    class="mc-chip-tag",
                    style=["flex-shrink:0"],
                    label,
                  )
                None => @html.nothing
              },
            ],
          ),
          if show_filename {
            @html.span(
              class="mc-cut",
              style=[
                "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
              ],
              filename,
            )
          } else {
            @html.nothing
          },
        ],
      ),
    ],
  )
}

///|
fn kb_folder_tree_nodes(
  model : Model,
  bundle_id : @app.SourceId,
  docs : Array[@app.WireKnowledgeDocument],
  active_doc_id : String?,
  force_expand : Bool,
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  let root_docs : Array[@app.WireKnowledgeDocument] = []
  let folder_order : Array[String] = []
  let by_folder : Map[String, Array[@app.WireKnowledgeDocument]] = Map([])
  for d in docs {
    let folder = kb_doc_folder(d.bundle_path)
    if folder.is_empty() {
      root_docs.push(d)
    } else {
      match by_folder.get(folder) {
        Some(list) => list.push(d)
        None => {
          folder_order.push(folder)
          by_folder[folder] = [d]
        }
      }
    }
  }
  let nodes : Array[@html.Html] = []
  for d in root_docs {
    let active = active_doc_id == Some(d.id)
    nodes.push(kb_doc_row(d, active, emit))
  }
  for folder in folder_order {
    let folder_docs = by_folder.get(folder).unwrap_or([])
    let group_key = "folder:\{bundle_id.to_string()}:\{folder}"
    let expanded = force_expand || !model.is_kb_group_collapsed(group_key)
    nodes.push(
      @html.button(
        class="mc-kb-folder-btn",
        attrs=@html.Attrs::build().aria_expanded(expanded.to_string()),
        on_click=emit(LiveKbGroupToggled(group_key)),
        [
          @html.span(
            style=[
              "display:inline-flex;align-items:center;gap:0.3rem;min-width:0",
            ],
            [
              @assets.decorative_icon(
                if expanded {
                  ChevronDown
                } else {
                  ChevronRight
                },
                size=Xs,
              ),
              @assets.decorative_icon(Folder, size=Xs),
              @html.span(class="mc-cut", folder),
            ],
          ),
          @html.span(
            style=[
              "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground);flex-shrink:0",
            ],
            folder_docs.length().to_string(),
          ),
        ],
      ),
    )
    if expanded {
      for d in folder_docs {
        let active = active_doc_id == Some(d.id)
        nodes.push(kb_doc_row(d, active, indent=true, emit))
      }
    }
  }
  nodes
}

///|
fn kb_breadcrumb_bar(
  doc : @app.WireKnowledgeDocument,
  bundle : @app.WireKnowledgeBundle?,
  kb : @app.WorkspaceKnowledge,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let bundle_title = bundle
    .map(b => b.title)
    .unwrap_or(doc.bundle_name.to_string())
  let root_doc = kb.documents
    .iter()
    .find_first(d => {
      d.bundle_id == doc.bundle_id && d.bundle_path == "/index.md"
    })
  let items : Array[@html.Html] = [
    @html.button(
      type_="button",
      class="mc-kb-crumb-btn",
      on_click=emit(KbSurfaceChosen(KbLanding)),
      "Knowledge Base",
    ),
    @html.span(
      style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
      "/",
    ),
    @html.button(
      type_="button",
      class="mc-kb-crumb-btn",
      on_click=match root_doc {
        Some(r) => emit(LiveKbDocSelected(r.id))
        None => emit(LiveKbBundleSelected(Some(doc.bundle_id)))
      },
      bundle_title,
    ),
  ]
  let folder = kb_doc_folder(doc.bundle_path)
  if !folder.is_empty() {
    let mut accum = ""
    for seg in folder.split("/") {
      let part = seg.to_owned()
      accum = if accum.is_empty() { part } else { "\{accum}/\{part}" }
      let index_path = "/\{accum}/index.md"
      let folder_index = kb.documents
        .iter()
        .find_first(d => {
          d.bundle_id == doc.bundle_id && d.bundle_path == index_path
        })
      items.push(
        @html.span(
          style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
          "/",
        ),
      )
      match folder_index {
        Some(idx_doc) =>
          items.push(
            @html.button(
              class="mc-kb-crumb-btn",
              on_click=emit(LiveKbDocSelected(idx_doc.id)),
              part,
            ),
          )
        None =>
          items.push(
            @html.span(
              style=[
                "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
              ],
              part,
            ),
          )
      }
    }
  }
  items.push(
    @html.span(
      style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
      "/",
    ),
  )
  items.push(
    @html.span(
      style=[
        "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-foreground);font-weight:500",
      ],
      kb_doc_filename(doc.bundle_path),
    ),
  )
  @html.nav(
    attrs=@html.Attrs::build().aria_label("Document location"),
    style=["display:flex;align-items:center;gap:0.3rem;flex-wrap:wrap"],
    items,
  )
}

///|
/// Returns top-level sections (`(section_name, doc_count, target_doc_id)`) for
/// one bundle so landing-page bundle cards offer direct jumps into key folders.
fn kb_bundle_sections(
  bundle_id : @app.SourceId,
  docs : ReadOnlyArray[@app.WireKnowledgeDocument],
) -> Array[(String, Int32, String)] {
  let order : Array[String] = []
  let counts : Map[String, Int32] = Map([])
  let targets : Map[String, String] = Map([])
  for d in docs {
    if d.bundle_id != bundle_id {
      continue
    }
    let folder = kb_doc_folder(d.bundle_path)
    if folder.is_empty() {
      continue
    }
    let top = match folder.find("/") {
      Some(pos) => folder[:pos].to_owned()
      None => folder
    }
    match counts.get(top) {
      Some(c) => counts[top] = c + 1
      None => {
        order.push(top)
        counts[top] = 1
        targets[top] = d.id
      }
    }
    if d.bundle_path == "/\{top}/index.md" {
      targets[top] = d.id
    }
  }
  let out : Array[(String, Int32, String)] = []
  for name in order {
    match (counts.get(name), targets.get(name)) {
      (Some(c), Some(id)) => out.push((name, c, id))
      _ => ()
    }
  }
  out
}

///|
/// Collects distinct non-empty concept types across the workspace knowledge base
/// with their document counts, in deterministic order.
fn kb_concept_type_counts(
  docs : ReadOnlyArray[@app.WireKnowledgeDocument],
) -> Array[(String, Int32)] {
  let order : Array[String] = []
  let counts : Map[String, Int32] = Map([])
  for d in docs {
    if d.concept_type is Some(ct) {
      let trimmed = ct.trim().to_owned()
      if !trimmed.is_empty() {
        match counts.get(trimmed) {
          Some(c) => counts[trimmed] = c + 1
          None => {
            order.push(trimmed)
            counts[trimmed] = 1
          }
        }
      }
    }
  }
  order.sort_by((a, b) => a.lexical_compare(b))
  let out : Array[(String, Int32)] = []
  for ct in order {
    if counts.get(ct) is Some(c) {
      out.push((ct, c))
    }
  }
  out
}

///|
fn live_kb_entry_matches_type(
  doc : @app.WireKnowledgeDocument,
  type_filter : String?,
) -> Bool {
  match type_filter {
    None => true
    Some(wanted) =>
      doc.concept_type
      .map(ct => lower_case(ct.trim().to_owned()) == lower_case(wanted))
      .unwrap_or(false)
  }
}

///|
/// Dedicated Knowledge Base landing page for browsing bundles, jumping into
/// sections, and filtering/selecting entries before entering the reader.
fn live_kb_landing_view(
  model : Model,
  kb : @app.WorkspaceKnowledge,
  mount_alerts : Array[@html.Html],
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let needle = lower_case(model.kb_query.trim().to_owned())
  let type_counts = kb_concept_type_counts(kb.documents)

  let matching_docs : Array[@app.WireKnowledgeDocument] = kb.documents
    .iter()
    .filter(d => {
      live_kb_doc_matches(d, model.selected_live_kb_bundle, model.kb_query) &&
      live_kb_entry_matches_type(d, model.selected_live_kb_type)
    })
    .collect()

  let available_bundles : Array[@app.WireKnowledgeBundle] = []
  let unavailable_bundle_cards : Array[@html.Html] = []
  for b in kb.bundles {
    if b.source.status is Available {
      let bundle_matches_query = needle.is_empty() ||
        lower_case(b.title).contains(needle) ||
        lower_case(b.description).contains(needle) ||
        lower_case(b.source.name.to_string()).contains(needle) ||
        lower_case(b.source.path).contains(needle) ||
        kb.documents
        .iter()
        .any(d => {
          d.bundle_id == b.source.id &&
          live_kb_doc_matches(d, None, model.kb_query) &&
          live_kb_entry_matches_type(d, model.selected_live_kb_type)
        })
      let bundle_matches_type = match model.selected_live_kb_type {
        None => true
        Some(_) =>
          kb.documents
          .iter()
          .any(d => {
            d.bundle_id == b.source.id &&
            live_kb_entry_matches_type(d, model.selected_live_kb_type)
          })
      }
      if bundle_matches_query && bundle_matches_type {
        available_bundles.push(b)
      }
    } else {
      unavailable_bundle_cards.push(@ui.bundle_row(b.source, card=true))
    }
  }

  let resume_doc : @app.WireKnowledgeDocument? = match
    model.selected_live_kb_doc {
    Some(id) => kb.documents.iter().find_first(d => d.id == id)
    None => None
  }

  let has_active_filter = !needle.is_empty() ||
    model.selected_live_kb_bundle is Some(_) ||
    model.selected_live_kb_type is Some(_)

  let type_chips : Array[@html.Html] = []
  if !type_counts.is_empty() {
    type_chips.push(
      @html.button(
        type_="button",
        class=if model.selected_live_kb_type is None {
          "mc-chip-btn active"
        } else {
          "mc-chip-btn"
        },
        attrs=@html.Attrs::build().aria_pressed(
          (model.selected_live_kb_type is None).to_string(),
        ),
        on_click=emit(LiveKbTypeSelected(None)),
        "All types",
      ),
    )
    for pair in type_counts {
      let (ct, count) = pair
      let active = model.selected_live_kb_type == Some(ct)
      type_chips.push(
        @html.button(
          type_="button",
          class=if active { "mc-chip-btn active" } else { "mc-chip-btn" },
          attrs=@html.Attrs::build().aria_pressed(active.to_string()),
          on_click=emit(LiveKbTypeSelected(Some(ct))),
          "\{ct} (\{count})",
        ),
      )
    }
  }

  let bundle_cards : Array[@html.Html] = available_bundles
    .iter()
    .map(b => {
      let sections = kb_bundle_sections(b.source.id, kb.documents)
      let access_label = match b.source.access {
        ReadWrite => "Read-Write"
        ReadOnly => "Read-Only"
      }
      let strategies = b.source.found_by
        .iter()
        .map(s => @html.span(class="mc-chip-tag", s.to_string()))
        .to_array()
      let is_scoped = model.selected_live_kb_bundle == Some(b.source.id)
      @html.div(class="mc-kb-bundle-card", [
        @html.button(
          type_="button",
          class="mc-kb-bundle-open",
          on_click=emit(LiveKbBundleOpened(b.source.id)),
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
                    @assets.decorative_icon(BookOpen, size=Sm),
                    @html.span(
                      class="mc-cut",
                      style=["font-size:0.9375rem;font-weight:650"],
                      b.title,
                    ),
                  ],
                ),
                @html.span(
                  class="mc-pill-brand",
                  style=["flex-shrink:0"],
                  kb_bundle_kind_label(b.source.kind),
                ),
              ],
            ),
            if !b.description.is_empty() {
              @html.p(class="mc-kb-bundle-desc", b.description)
            } else {
              @html.span(
                class="mc-cut",
                style=[
                  "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                ],
                b.source.location.key(),
              )
            },
          ],
        ),
        if !sections.is_empty() {
          @html.div(
            style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
            sections
            .iter()
            .map(sec => {
              let (sec_name, sec_count, target_id) = sec
              @html.button(
                type_="button",
                class="mc-chip-btn",
                title="Open \{sec_name} in \{b.title}",
                on_click=emit(LiveKbDocSelected(target_id)),
                "\{sec_name} (\{sec_count})",
              )
            })
            .to_array(),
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
                  if b.document_count == 1 {
                    "1 document"
                  } else {
                    "\{b.document_count} documents"
                  },
                ),
                @html.span(class="mc-chip-tag", access_label),
                @html.fragment(strategies),
              ],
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
                    LiveKbBundleSelected(
                      if is_scoped {
                        None
                      } else {
                        Some(b.source.id)
                      },
                    ),
                  ),
                  if is_scoped {
                    "Filtered"
                  } else {
                    "Filter entries"
                  },
                ),
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  on_click=emit(LiveKbBundleOpened(b.source.id)),
                  "Browse",
                ),
              ],
            ),
          ],
        ),
      ])
    })
    .to_array()

  let entry_bundle_chips : Array[@html.Html] = [
    @html.button(
      type_="button",
      class=if model.selected_live_kb_bundle is None {
        "mc-chip-btn active"
      } else {
        "mc-chip-btn"
      },
      attrs=@html.Attrs::build().aria_pressed(
        (model.selected_live_kb_bundle is None).to_string(),
      ),
      on_click=emit(LiveKbBundleSelected(None)),
      "All bundles",
    ),
  ]
  for b in kb.bundles {
    if b.source.status is Available && b.document_count > 0 {
      let active = model.selected_live_kb_bundle == Some(b.source.id)
      entry_bundle_chips.push(
        @html.button(
          type_="button",
          class=if active { "mc-chip-btn active" } else { "mc-chip-btn" },
          attrs=@html.Attrs::build().aria_pressed(active.to_string()),
          on_click=emit(LiveKbBundleSelected(Some(b.source.id))),
          b.title,
        ),
      )
    }
  }

  let entry_rows : Array[@html.Html] = matching_docs
    .iter()
    .map(doc => {
      let bundle_title = kb.bundles
        .iter()
        .find_first(b => b.source.id == doc.bundle_id)
        .map(b => b.title)
        .unwrap_or(doc.bundle_name.to_string())
      @html.button(
        type_="button",
        class="mc-kb-entry-row",
        on_click=emit(LiveKbDocSelected(doc.id)),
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
                    doc.title,
                  ),
                  match kb_doc_badge_label(doc) {
                    Some(lbl) => @html.span(class="mc-pill-brand", lbl)
                    None => @html.nothing
                  },
                  match doc.status {
                    Some(st) => @html.span(class=kb_status_pill_class(st), st)
                    None => @html.nothing
                  },
                  match doc.trust_tier {
                    HumanReviewed =>
                      @html.span(class="mc-pill-good", "Human-Reviewed")
                    MachineConfirmed =>
                      @html.span(class="mc-pill-brand", "Machine-Confirmed")
                    Unverified => @html.nothing
                  },
                ],
              ),
              @html.span(class="mc-chip-tag", bundle_title),
            ],
          ),
          if !doc.summary.is_empty() {
            @html.span(
              class="mc-cut",
              style=["font-size:0.775rem;color:var(--rui-muted-foreground)"],
              doc.summary,
            )
          } else {
            @html.nothing
          },
          @html.div(
            style=["display:flex;align-items:center;gap:0.4rem;flex-wrap:wrap"],
            [
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground)",
                ],
                doc.bundle_path,
              ),
              @html.fragment(
                doc.tags
                .iter()
                .map(t => @html.span(class="mc-chip-tag", "#\{t}"))
                .to_array(),
              ),
            ],
          ),
        ],
      )
    })
    .to_array()

  @html.div(
    class="mc-kb-landing",
    @html.div(class="mc-kb-landing-inner", [
      intrinsic_guide(),
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap",
        ],
        [
          @html.div(style=["display:flex;flex-direction:column;gap:0.2rem"], [
            @html.h2(
              style=["margin:0;font-size:1.25rem;font-weight:700"],
              "Knowledge Base",
            ),
            @html.p(
              style=[
                "margin:0;font-size:0.8125rem;color:var(--rui-muted-foreground)",
              ],
              "\{kb.bundles.length()} bundles, \{kb.documents.length()} documents. Pick a bundle or jump directly into any entry.",
            ),
          ]),
          @html.div(
            style=[
              "display:inline-flex;align-items:center;gap:0.5rem;flex-wrap:wrap",
            ],
            [
              match resume_doc {
                Some(doc) =>
                  @rui.button(
                    variant=Outline,
                    size=Sm,
                    on_click=emit(KbSurfaceChosen(KbReader)),
                    "Resume: \{doc.title}",
                  )
                None => @html.nothing
              },
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(ActionChosen(OpenSettings)),
                "Configure Mounts in Settings",
              ),
            ],
          ),
        ],
      ),
      @html.div(style=["display:flex;flex-direction:column;gap:0.625rem"], [
        @html.div(
          style=["display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap"],
          [
            @html.div(
              style=["flex:1;min-width:16rem"],
              @rui.input(
                value=model.kb_query,
                placeholder="Search bundles, documents, paths, or tags…",
                attrs=@html.Attrs::build().aria_label(
                  "Search knowledge base bundles and entries",
                ),
                on_input=@cmd.Emit(text => emit(KbQueryChanged(text))),
              ),
            ),
            if has_active_filter {
              @rui.button(
                variant=Ghost,
                size=Sm,
                on_click=@cmd.batch([
                  emit(KbQueryChanged("")),
                  emit(LiveKbBundleSelected(None)),
                  emit(LiveKbTypeSelected(None)),
                ]),
                "Clear filters",
              )
            } else {
              @html.nothing
            },
          ],
        ),
        if !type_chips.is_empty() {
          @html.div(
            style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
            attrs=@html.Attrs::build()
              .role("group")
              .aria_label("Filter entries by concept type"),
            type_chips,
          )
        } else {
          @html.nothing
        },
      ]),
      @html.section(style=["display:flex;flex-direction:column;gap:0.625rem"], [
        @ui.landing_section_header(
          "Knowledge Bundles (\{bundle_cards.length()})",
          expanded=!model.is_landing_section_collapsed(KbBundles),
          on_toggle=emit(LandingSectionToggled(KbBundles)),
        ),
        if model.is_landing_section_collapsed(KbBundles) {
          @html.nothing
        } else if bundle_cards.is_empty() {
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.875rem 1rem;font-size:0.8125rem;color:var(--rui-muted-foreground)",
            ],
            "No bundles match the active filter.",
          )
        } else {
          @html.div(class="mc-kb-bundle-grid", bundle_cards)
        },
      ]),
      @html.section(style=["display:flex;flex-direction:column;gap:0.625rem"], [
        @ui.landing_section_header(
          "Entries (\{matching_docs.length()})",
          expanded=!model.is_landing_section_collapsed(KbEntries),
          on_toggle=emit(LandingSectionToggled(KbEntries)),
          trailing=if model.is_landing_section_collapsed(KbEntries) {
            @html.nothing
          } else {
            @html.div(
              style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
              attrs=@html.Attrs::build()
                .role("group")
                .aria_label("Filter landing entries by bundle"),
              entry_bundle_chips,
            )
          },
        ),
        if model.is_landing_section_collapsed(KbEntries) {
          @html.nothing
        } else if entry_rows.is_empty() {
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.875rem 1rem;font-size:0.8125rem;color:var(--rui-muted-foreground)",
            ],
            "No Knowledge Base entries match the active filter.",
          )
        } else {
          @html.div(class="mc-kb-entry-list", entry_rows)
        },
      ]),
      if !unavailable_bundle_cards.is_empty() || !mount_alerts.is_empty() {
        @html.section(
          style=["display:flex;flex-direction:column;gap:0.625rem"],
          [
            @ui.landing_section_header(
              "Unavailable Sources",
              expanded=!model.is_landing_section_collapsed(KbUnavailable),
              on_toggle=emit(LandingSectionToggled(KbUnavailable)),
            ),
            if model.is_landing_section_collapsed(KbUnavailable) {
              @html.nothing
            } else {
              @html.div(class="mc-kb-bundle-grid", [
                @html.fragment(unavailable_bundle_cards),
                @html.fragment(mount_alerts),
              ])
            },
          ],
        )
      } else {
        @html.nothing
      },
    ]),
  )
}

///|
/// The intrinsic article is available even without a workspace bundle.
fn intrinsic_guide() -> @html.Html {
  @html.details(
    class="mc-surface-card",
    style=["padding:1rem;line-height:1.5"],
    [
      @html.summary("Mission Control · Perspective and persona"),
      @html.p(@app.perspective_guide),
      @html.h3("Account and Individual"),
      @html.p(@app.account_guide),
      @html.h3("Project and Product association"),
      @html.p(
        "A Project is a registered repository or folder. In Setup, link a Product, a Product Suite or a Component. A Component leads to its owner. A Suite leads to its current members. Each active Product counts once, even if several paths lead to it. Open Linked Data to see the paths. A link assigns no ownership.",
      ),
      @html.h3("Continuous improvement"),
      @html.p(
        "Choose Add feedback where you notice a problem. Check the context, choose what needs to change and include only evidence you can share. Save to return to your work.",
      ),
      @html.p(
        "In Processes → Improvements, collect observations in a feedback wave. Propose an outcome and review the evidence. A person accepts a specific learning revision. Link it to an intent for product work, or use Evidence and trials to test a workflow change.",
      ),
      @html.p(
        "Review the destination, attachments and return steps before authorizing a handoff. A manual handoff still needs someone to send it. Record the receipt and delivered build. Find your checks on Home → Today. Revisit the original task and record the result for each outcome. Still an issue keeps your evidence for another check.",
      ),
    ],
  )
}

///|
fn live_kb_ready_workbench(
  model : Model,
  kb : @app.WorkspaceKnowledge,
  ws_sources : @app.WorkspaceSources?,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> PerspectiveView {
  let mount_alerts : Array[@html.Html] = []
  if ws_sources is Some(sources) {
    for src in sources.sources {
      if kb_mount_card(src) is Some(card) {
        mount_alerts.push(card)
      }
    }
  }

  // Empty workspace with no bundles and no documents: preserve mount diagnostics & guided empty state.
  if kb.bundles.is_empty() && kb.documents.is_empty() {
    return PerspectiveView::of_canvas(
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
                "Workspace Knowledge Base Sources (\{mount_alerts.length()})",
              ),
              @rui.button(
                variant=Outline,
                size=Sm,
                on_click=emit(ActionChosen(OpenSettings)),
                "Configure Mounts in Settings",
              ),
            ],
          ),
          intrinsic_guide(),
          if mount_alerts.is_empty() {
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
              mount_alerts,
            )
          },
        ],
      ),
    )
  }

  if model.kb_surface is KbLanding {
    return PerspectiveView::of_canvas(
      live_kb_landing_view(model, kb, mount_alerts, emit),
    )
  }

  let filtered : Array[@app.WireKnowledgeDocument] = kb.documents
    .iter()
    .filter(d => {
      live_kb_doc_matches(d, model.selected_live_kb_bundle, model.kb_query)
    })
    .collect()

  let active_doc : @app.WireKnowledgeDocument? = model.open_kb_document(kb)
  let active_doc_id = active_doc.map(d => d.id)

  let active_bundle : @app.WireKnowledgeBundle? = match active_doc {
    Some(doc) => kb.bundles.iter().find_first(b => b.source.id == doc.bundle_id)
    None =>
      match model.selected_live_kb_bundle {
        Some(bid) => kb.bundles.iter().find_first(b => b.source.id == bid)
        None => kb.bundles.get(0)
      }
  }

  let bundle_chips : Array[@html.Html] = [
    @html.button(
      class=if model.selected_live_kb_bundle is None {
        "mc-chip-btn active"
      } else {
        "mc-chip-btn"
      },
      attrs=@html.Attrs::build().aria_pressed(
        (model.selected_live_kb_bundle is None).to_string(),
      ),
      on_click=emit(LiveKbBundleSelected(None)),
      "All (\{kb.documents.length()})",
    ),
  ]
  for b in kb.bundles {
    let active = model.selected_live_kb_bundle == Some(b.source.id)
    bundle_chips.push(
      @html.button(
        class=if active { "mc-chip-btn active" } else { "mc-chip-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(LiveKbBundleSelected(Some(b.source.id))),
        "\{b.title} (\{b.document_count})",
      ),
    )
  }

  let force_expand = !model.kb_query.trim().is_empty()
  let show_bundle_headers = model.selected_live_kb_bundle is None &&
    kb.bundles.length() > 1
  let sidebar_nodes : Array[@html.Html] = []

  if filtered.is_empty() {
    sidebar_nodes.push(
      @html.p(
        style=[
          "margin:0;padding:0.75rem;font-size:0.75rem;color:var(--rui-muted-foreground)",
        ],
        if kb.documents.is_empty() {
          "No Markdown documents found in the discovered bundles."
        } else {
          "No Knowledge Base documents match the active filter."
        },
      ),
    )
  } else {
    for b in kb.bundles {
      let b_docs = filtered
        .iter()
        .filter(d => d.bundle_id == b.source.id)
        .collect()
      if b_docs.is_empty() {
        continue
      }
      if show_bundle_headers {
        let group_key = "bundle:\{b.source.id.to_string()}"
        let expanded = force_expand || !model.is_kb_group_collapsed(group_key)
        sidebar_nodes.push(
          @html.button(
            class="mc-kb-group-btn",
            attrs=@html.Attrs::build().aria_expanded(expanded.to_string()),
            on_click=emit(LiveKbGroupToggled(group_key)),
            [
              @html.span(
                style=[
                  "display:inline-flex;align-items:center;gap:0.3rem;min-width:0",
                ],
                [
                  @assets.decorative_icon(
                    if expanded {
                      ChevronDown
                    } else {
                      ChevronRight
                    },
                    size=Xs,
                  ),
                  @assets.decorative_icon(BookOpen, size=Xs),
                  @html.span(class="mc-cut", b.title),
                ],
              ),
              @html.span(
                style=[
                  "display:inline-flex;align-items:center;gap:0.25rem;flex-shrink:0",
                ],
                [
                  @html.span(
                    class="mc-chip-tag",
                    kb_bundle_kind_label(b.source.kind),
                  ),
                  @html.span(
                    style=[
                      "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
                    ],
                    b_docs.length().to_string(),
                  ),
                ],
              ),
            ],
          ),
        )
        if expanded {
          let tree = kb_folder_tree_nodes(
            model,
            b.source.id,
            b_docs,
            active_doc_id,
            force_expand,
            emit,
          )
          sidebar_nodes.push(
            @html.div(
              style=[
                "display:flex;flex-direction:column;gap:0.125rem;padding-left:0.5rem;margin-bottom:0.35rem",
              ],
              tree,
            ),
          )
        }
      } else {
        for
          node in kb_folder_tree_nodes(
            model,
            b.source.id,
            b_docs,
            active_doc_id,
            force_expand,
            emit,
          ) {
          sidebar_nodes.push(node)
        }
      }
    }
  }

  // Unavailable bundles and mounts surfaced cleanly at bottom of sidebar.
  let unavailable_bundle_cards : Array[@html.Html] = []
  for b in kb.bundles {
    if !(b.source.status is Available) {
      unavailable_bundle_cards.push(@ui.bundle_row(b.source, card=true))
    }
  }
  if !unavailable_bundle_cards.is_empty() || !mount_alerts.is_empty() {
    sidebar_nodes.push(
      @html.div(
        style=[
          "margin-top:0.5rem;padding-top:0.5rem;border-top:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @html.span(class="mc-kicker", "Unavailable Sources"),
          @html.fragment(unavailable_bundle_cards),
          @html.fragment(mount_alerts),
        ],
      ),
    )
  }

  let read_toggle = @html.div(
    class="mc-seg",
    attrs=@html.Attrs::build()
      .role("group")
      .aria_label("Knowledge base reading mode"),
    ([KbStructured, KbPreview, KbSource] : Array[KbReadMode])
    .iter()
    .map(mode => {
      let active = model.kb_read_mode == mode
      @html.button(
        class=if active { "mc-seg-btn active" } else { "mc-seg-btn" },
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(KbReadModeChosen(mode)),
        mode.label(),
      )
    })
    .to_array(),
  )

  let rail_expand_bar = @html.nothing
  let active_kb_reading = active_doc.map(doc => {
    model.document_reading(
      doc_key="kb:\{doc.id}",
      doc_title=doc.title,
      lines=doc.body_lines,
      has_frontmatter=false,
    )
  })

  let main_canvas : @html.Html = match active_doc {
    None =>
      @html.div(
        class="mc-review-canvas",
        @html.div(
          style=[
            "max-width:44rem;margin:0 auto;display:flex;flex-direction:column;gap:0.875rem",
          ],
          [
            rail_expand_bar,
            @html.div(
              class="mc-surface-card",
              style=[
                "padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:0.5rem",
              ],
              [
                @html.h2(
                  style=["margin:0;font-size:1rem;font-weight:650"],
                  "No document selected",
                ),
                @html.p(
                  style=[
                    "margin:0;font-size:0.8125rem;line-height:1.5;color:var(--rui-muted-foreground)",
                  ],
                  "Select a bundle or clear the search filter to read Knowledge Base documents.",
                ),
              ],
            ),
          ],
        ),
      )
    Some(doc) => {
      // Find sequential prev/next neighbors in the filtered list.
      let mut doc_idx = -1
      for i, item in filtered {
        if item.id == doc.id {
          doc_idx = i
          break
        }
      }
      let prev_doc = if doc_idx > 0 { filtered.get(doc_idx - 1) } else { None }
      let next_doc = if doc_idx >= 0 && doc_idx + 1 < filtered.length() {
        filtered.get(doc_idx + 1)
      } else {
        None
      }

      let on_link = href => {
        resolve_kb_inline_link(doc, kb, href).map(target_id => {
          emit(LiveKbDocSelected(target_id))
        })
      }
      let kb_doc_key = "kb:\{doc.id}"
      let kb_reading = match active_kb_reading {
        Some(r) => r
        None =>
          model.document_reading(
            doc_key=kb_doc_key,
            doc_title=doc.title,
            lines=doc.body_lines,
            has_frontmatter=false,
          )
      }
      if model.focus_mode is Reading(_) {
        let entries = filtered
          .iter()
          .map(d => {
            @reader.Entry(
              d.title,
              d.id == doc.id,
              emit(LiveKbDocSelected(d.id)),
            )
          })
          .to_array()
        return PerspectiveView::of_canvas(
          @reader.view(
            model,
            kb_reading,
            entries,
            emit,
            diagram_host~,
            on_link~,
          ),
        )
      }
      let kb_estimate = kb_reading.estimate()
      let kb_script = kb_reading.script()
      let kb_narration : @ui.SectionNarration = if !model.voice_narration.is_enabled() ||
        !model.narration.can_speak() ||
        kb_script.is_empty() {
        Hidden
      } else {
        Ready(
          active_section=model.active_narration_section(kb_script.doc_key()),
          speakable_sections=kb_script.speakable_sections(),
          on_read_section=sec_idx => {
            emit(NarrationStartRequested(kb_script, FromSection(sec_idx)))
          },
        )
      }
      let kb_reading_controls = @ui.reading_controls_bar(
        kb_estimate,
        show_section_times=model.section_reading_time,
        on_toggle_section_times=emit(
          ActionChosen(
            ToggleSectionReadingTime(model.section_reading_time.other()),
          ),
        ),
        voice_narration=model.voice_narration,
        speech_availability=model.narration.availability,
        narration_status=model.narration_view_status(kb_script.doc_key()),
        narration_error=model.narration.last_error,
        rate=model.speech_rate,
        has_speakable_content=!kb_script.is_empty(),
        on_start=emit(NarrationStartRequested(kb_script, FromDocument)),
        on_pause=emit(NarrationPauseRequested),
        on_resume=emit(NarrationResumeRequested),
        on_stop=emit(NarrationStopRequested),
        on_prev_section=emit(NarrationStepSection(Previous)),
        on_next_section=emit(NarrationStepSection(Next)),
        on_cycle_rate=emit(SpeechRateChosen(model.speech_rate.next())),
      )
      let doc_body : @html.Html = match model.kb_read_mode {
        KbStructured => {
          let kb_card_comments = @ui.card_comments(
            model.card_composer(),
            enabled=model.open_document_has_comments(),
            action => emit(CommentActionTaken(action)),
          )
          let fallback_structured = () => {
            @ui.render_md_structured_sections(
              kb_reading.sections(),
              "kb-doc-\{doc.id}",
              word_wrap=model.word_wrap,
              on_toggle_wrap=emit(WordWrapToggled),
              on_copy=(src, btn_id) => emit(CopyCodeRequested(src, btn_id)),
              appearance=model.appearance,
              diagram_zoom=id => model.diagram_zoom(id),
              on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
              on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
              diagram_host~,
              on_link~,
              marks?=kb_prose_marks(model, emit, doc),
              card_comments?=kb_card_comments,
              show_section_times=model.section_reading_time,
              narration=kb_narration,
              section_estimates=kb_estimate.sections(),
            )
          }
          match model.structured_view_state() {
            Paired(pair) => {
              let sections = @ui.align_md_sections_to_reading(
                @ui.section_cards_from_view(pair.text, pair.view),
                kb_reading,
              )
              let rendered_lines = ReadOnlyArray::from_array(pair.text.lines())
              let nodes : Array[@html.Html] = []
              if pair.input_notice() is Some(notice) {
                nodes.push(@ui.render_view_notice(notice.message()))
              }
              if sections.is_empty() {
                nodes.push(
                  @html.p(
                    style=[
                      "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
                    ],
                    "This document has no readable content.",
                  ),
                )
              } else {
                let cards = @ui.render_md_section_cards(
                  sections,
                  "kb-doc-\{doc.id}",
                  word_wrap=model.word_wrap,
                  on_toggle_wrap=emit(WordWrapToggled),
                  on_copy=(src, btn_id) => emit(CopyCodeRequested(src, btn_id)),
                  appearance=model.appearance,
                  diagram_zoom=id => model.diagram_zoom(id),
                  on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
                  on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
                  diagram_host~,
                  on_link~,
                  marks?=kb_pair_prose_marks(model, emit, rendered_lines),
                  card_comments?=kb_card_comments,
                  show_section_times=model.section_reading_time,
                  narration=kb_narration,
                  section_estimates=kb_estimate.sections(),
                )
                for c in cards {
                  nodes.push(c)
                }
              }
              @html.div(
                style=["display:flex;flex-direction:column;gap:0.875rem"],
                nodes,
              )
            }
            FallbackWithNotice(notice) =>
              @html.div(
                style=["display:flex;flex-direction:column;gap:0.875rem"],
                [
                  @ui.render_view_notice(notice.message()),
                  fallback_structured(),
                ],
              )
            FallbackOnly => fallback_structured()
          }
        }
        KbPreview =>
          if doc.body_lines.is_empty() {
            @html.p(
              style=[
                "margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)",
              ],
              "This document has no body content.",
            )
          } else {
            @ui.render_md_preview_reading(
              kb_reading,
              "kb-doc-\{doc.id}",
              word_wrap=model.word_wrap,
              on_toggle_wrap=emit(WordWrapToggled),
              on_copy=(src, btn_id) => emit(CopyCodeRequested(src, btn_id)),
              appearance=model.appearance,
              diagram_zoom=id => model.diagram_zoom(id),
              on_diagram_zoom=(id, z) => emit(DiagramZoomChanged(id, z)),
              on_diagram_overlay=ov => emit(DiagramOverlayOpened(ov)),
              diagram_host~,
              on_link~,
              marks?=kb_prose_marks(model, emit, doc),
              show_section_times=model.section_reading_time,
              narration=kb_narration,
            )
          }
        KbSource =>
          source_view(
            doc.source_lines.iter().join("\n"),
            lang=Markdown,
            label="Line-numbered knowledge base source",
            copy_id="mc-copy-live-kb-source",
            word_wrap=model.word_wrap,
            on_toggle_wrap=emit(WordWrapToggled),
            model,
            emit,
            fill=true,
          )
      }

      let header_badges : Array[@html.Html] = []
      if kb_doc_badge_label(doc) is Some(lbl) {
        header_badges.push(@html.span(class="mc-pill-brand", lbl))
      }
      if doc.status is Some(st) {
        header_badges.push(@html.span(class=kb_status_pill_class(st), st))
      }
      match doc.trust_tier {
        HumanReviewed =>
          header_badges.push(@html.span(class="mc-pill-good", "Human-Reviewed"))
        MachineConfirmed =>
          header_badges.push(
            @html.span(class="mc-pill-brand", "Machine-Confirmed"),
          )
        Unverified => ()
      }

      let pager = if prev_doc is Some(_) || next_doc is Some(_) {
        @html.nav(
          attrs=@html.Attrs::build().aria_label("Adjacent documents"),
          style=[
            "display:flex;justify-content:space-between;align-items:center;gap:0.75rem;padding-top:1rem;margin-top:0.5rem;border-top:1px solid var(--rui-border);flex-wrap:wrap",
          ],
          [
            match prev_doc {
              Some(p) =>
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  on_click=emit(LiveKbDocSelected(p.id)),
                  [
                    @assets.decorative_icon(ChevronLeft, size=Xs),
                    @html.span(p.title),
                  ],
                )
              None => @html.span("")
            },
            match next_doc {
              Some(n) =>
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  on_click=emit(LiveKbDocSelected(n.id)),
                  [
                    @html.span(n.title),
                    @assets.decorative_icon(ChevronRight, size=Xs),
                  ],
                )
              None => @html.span("")
            },
          ],
        )
      } else {
        @html.nothing
      }

      @html.div(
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
              "max-width:46rem;margin:0 auto;display:flex;flex-direction:column;gap:1rem",
            ]
          },
          [
            rail_expand_bar,
            @html.div(
              style=[
                "display:flex;justify-content:space-between;align-items:flex-start;gap:0.75rem;flex-wrap:wrap;padding-bottom:0.75rem;border-bottom:1px solid var(--rui-border)",
              ],
              [
                @html.div(
                  style=[
                    "display:flex;flex-direction:column;gap:0.35rem;min-width:0;flex:1",
                  ],
                  [
                    if model.focus_mode is Work(Zen) {
                      @html.nothing
                    } else {
                      kb_breadcrumb_bar(doc, active_bundle, kb, emit)
                    },
                    @html.div(
                      style=[
                        "display:flex;align-items:center;gap:0.375rem;flex-wrap:wrap",
                      ],
                      [
                        @html.h2(
                          style=["margin:0;font-size:1.25rem;font-weight:700"],
                          doc.title,
                        ),
                        if model.focus_mode is Work(Zen) {
                          @html.nothing
                        } else {
                          @html.fragment(header_badges)
                        },
                      ],
                    ),
                    if !doc.summary.is_empty() {
                      @html.p(
                        style=[
                          "margin:0;font-size:0.84rem;line-height:1.5;color:var(--rui-muted-foreground)",
                        ],
                        doc.summary,
                      )
                    } else {
                      @html.nothing
                    },
                    if !doc.tags.is_empty() && !(model.focus_mode is Work(Zen)) {
                      @html.div(
                        style=[
                          "display:flex;align-items:center;gap:0.25rem;flex-wrap:wrap;margin-top:0.125rem",
                        ],
                        doc.tags
                        .iter()
                        .map(tag => {
                          @html.button(
                            class="mc-chip-btn",
                            title="Filter documents tagged \{tag}",
                            on_click=emit(KbQueryChanged(tag)),
                            "#\{tag}",
                          )
                        })
                        .to_array(),
                      )
                    } else {
                      @html.nothing
                    },
                  ],
                ),
                @html.div(
                  style=[
                    "display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap",
                  ],
                  [
                    match
                      (
                        model.active_agent_workspace_id(),
                        @state.kb_document_writable_path(kb, doc),
                      ) {
                      (Some(ws_id), Some(rel_path)) => {
                        let trigger_id = "mc-enlist-kb-doc"
                        let act = @state.Action::EnlistDocument(
                          workspace_id=ws_id,
                          path=rel_path,
                          label=doc.title,
                          trigger_id=Some(trigger_id),
                        )
                        let ok = act.enabled(model)
                        @rui.button(
                          id=trigger_id,
                          variant=Outline,
                          size=Sm,
                          title="Enlist agent on \{rel_path}",
                          attrs=@ui.enabled_attrs(ok).data_set(
                            "enlist-kb-doc", rel_path,
                          ),
                          on_click=if ok {
                            emit(ActionChosen(act))
                          } else {
                            @cmd.none
                          },
                          [
                            @assets.decorative_icon(Terminal, size=Xs),
                            @html.span("Enlist agent"),
                          ],
                        )
                      }
                      _ => {
                        let (reason_code, reason_title) = @state.kb_document_write_block_reason(
                          kb, doc,
                        ).unwrap_or(
                          (
                            "readonly", "Read-only documents cannot be authored directly; start a General session to inspect",
                          ),
                        )
                        @rui.button(
                          variant=Outline,
                          size=Sm,
                          title=reason_title,
                          attrs=@ui.enabled_attrs(false).data_set(
                            "enlist-kb-disabled", reason_code,
                          ),
                          on_click=@cmd.none,
                          [
                            @assets.decorative_icon(Terminal, size=Xs),
                            @html.span("Enlist agent"),
                          ],
                        )
                      }
                    },
                    read_toggle,
                  ],
                ),
              ],
            ),
            kb_reading_controls,
            doc_body,
            if model.kb_read_mode is (KbStructured | KbPreview) {
              pager
            } else {
              @html.nothing
            },
          ],
        ),
      )
    }
  }

  let companion_body : Array[@html.Html] = []
  match active_doc {
    Some(doc) => {
      // Outgoing links
      companion_body.push(
        @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
          @html.span(
            class="mc-kicker",
            "Outgoing Links (\{doc.outgoing_links.length()})",
          ),
          if doc.outgoing_links.is_empty() {
            @html.span(
              style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
              "None",
            )
          } else {
            @html.fragment(
              doc.outgoing_links
              .iter()
              .map(link => {
                match link.target_doc_id {
                  Some(target_id) =>
                    @html.button(
                      class="mc-out-item",
                      on_click=emit(LiveKbDocSelected(target_id)),
                      [
                        @html.span(
                          style=[
                            "display:flex;flex-direction:column;gap:0.125rem;min-width:0;flex:1;text-align:left",
                          ],
                          [
                            @html.span(
                              class="mc-cut",
                              style=["font-size:0.75rem;font-weight:500"],
                              link.target_title.unwrap_or(link.label),
                            ),
                            @html.span(
                              class="mc-cut",
                              style=[
                                "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
                              ],
                              link.destination,
                            ),
                          ],
                        ),
                      ],
                    )
                  None =>
                    @html.div(
                      class="mc-surface-card",
                      style=[
                        "padding:0.4rem 0.55rem;display:flex;justify-content:space-between;align-items:center;gap:0.375rem",
                      ],
                      [
                        @html.span(
                          class="mc-cut",
                          style=[
                            "font-family:var(--mc-mono);font-size:0.6875rem",
                          ],
                          link.destination,
                        ),
                        @html.span(class="mc-pill-warn", "Broken"),
                      ],
                    )
                }
              })
              .to_array(),
            )
          },
        ]),
      )

      // Incoming backlinks
      companion_body.push(
        @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
          @html.span(
            class="mc-kicker",
            "Incoming Backlinks (\{doc.incoming_links.length()})",
          ),
          if doc.incoming_links.is_empty() {
            @html.span(
              style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
              "None",
            )
          } else {
            @html.fragment(
              doc.incoming_links
              .iter()
              .map(bl => {
                @html.button(
                  class="mc-out-item",
                  on_click=emit(LiveKbDocSelected(bl.source_doc_id)),
                  [
                    @html.span(
                      style=[
                        "display:flex;flex-direction:column;gap:0.125rem;min-width:0;flex:1;text-align:left",
                      ],
                      [
                        @html.span(
                          class="mc-cut",
                          style=["font-size:0.75rem;font-weight:500"],
                          bl.source_title,
                        ),
                        @html.span(
                          class="mc-cut",
                          style=[
                            "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground)",
                          ],
                          bl.source_path,
                        ),
                      ],
                    ),
                  ],
                )
              })
              .to_array(),
            )
          },
        ]),
      )

      // Document reading summary & outline (reading time stays visible even without headings)
      if active_kb_reading is Some(kb_reading) {
        let kb_estimate = kb_reading.estimate()
        if doc.headings.is_empty() {
          companion_body.push(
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
                  title=kb_estimate.detail_tooltip(),
                  kb_estimate.duration().document_label(),
                ),
              ],
            ),
          )
        } else {
          let body_line = @ui.closed_header_body_line(doc.source_lines)
          let sec_by_line : Map[Int32, @ui.SectionEstimate] = Map([])
          if model.section_reading_time.is_shown() {
            for sec in kb_estimate.sections() {
              if sec.title_line() is Some(line) {
                sec_by_line[line] = sec
              }
            }
          }
          let outline_rows : Array[@html.Html] = []
          for h in doc.headings {
            let pad_rem = if h.level <= 1 {
              "0"
            } else if h.level == 2 {
              "0.5rem"
            } else {
              "1rem"
            }
            let time_chip : @html.Html = if h.level == 2 &&
              model.section_reading_time.is_shown() {
              match sec_by_line.get(h.line - body_line) {
                Some(sec) => {
                  let lbl = sec.duration().section_label()
                  if lbl.is_empty() {
                    @html.nothing
                  } else {
                    @html.span(
                      class="mc-outline-time-chip",
                      style=[
                        "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground);flex-shrink:0",
                      ],
                      lbl,
                    )
                  }
                }
                None => @html.nothing
              }
            } else {
              @html.nothing
            }
            outline_rows.push(
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.375rem;padding-left:\{pad_rem}",
                ],
                [
                  @html.span(
                    class="mc-cut",
                    style=[
                      "font-size:0.725rem;color:var(--rui-muted-foreground)",
                    ],
                    h.text,
                  ),
                  time_chip,
                ],
              ),
            )
          }
          companion_body.push(
            @html.div(style=["display:flex;flex-direction:column;gap:0.3rem"], [
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.4rem",
                ],
                [
                  @html.span(class="mc-kicker", "Outline"),
                  @html.span(
                    style=[
                      "font-family:var(--mc-mono);font-size:0.65rem;color:var(--rui-muted-foreground)",
                    ],
                    title=kb_estimate.detail_tooltip(),
                    kb_estimate.duration().document_label(),
                  ),
                ],
              ),
              @html.div(
                style=["display:flex;flex-direction:column;gap:0.2rem"],
                outline_rows,
              ),
            ]),
          )
        }
      }

      if doc.stale_after is Some(stale) {
        companion_body.push(
          @html.div(style=["display:flex;flex-direction:column;gap:0.25rem"], [
            @html.span(class="mc-kicker", "Freshness"),
            @html.span(
              style=[
                "font-family:var(--mc-mono);font-size:0.7125rem;color:var(--rui-muted-foreground)",
              ],
              "Stale after \{stale}",
            ),
          ]),
        )
      }
    }
    None => ()
  }

  // Active bundle provenance card
  if active_bundle is Some(b) {
    let strategy_tags = b.source.found_by
      .iter()
      .map(s => @html.span(class="mc-chip-tag", s.to_string()))
      .to_array()
    let access_label = match b.source.access {
      ReadWrite => "Read-Write"
      ReadOnly => "Read-Only"
    }
    companion_body.push(
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:0.75rem;display:flex;flex-direction:column;gap:0.4rem;margin-top:0.25rem",
        ],
        [
          @html.span(class="mc-kicker", "Bundle Source"),
          @html.strong(style=["font-size:0.8rem"], b.title),
          @html.div(
            style=["display:flex;align-items:center;gap:0.25rem;flex-wrap:wrap"],
            [
              @html.span(
                class="mc-pill-brand",
                kb_bundle_kind_label(b.source.kind),
              ),
              @html.span(class="mc-chip-tag", access_label),
              @html.fragment(strategy_tags),
            ],
          ),
          @html.span(
            style=[
              "font-family:var(--mc-mono);font-size:0.65rem;color:var(--rui-muted-foreground);word-break:break-all",
            ],
            b.source.path,
          ),
        ],
      ),
    )
  }

  if !kb.problems.is_empty() {
    companion_body.push(
      @html.div(
        class="mc-surface-card",
        style=["padding:0.75rem;display:flex;flex-direction:column;gap:0.35rem"],
        [
          @html.span(
            class="mc-kicker",
            "Reader Notices (\{kb.problems.length()})",
          ),
          @html.fragment(
            kb.problems
            .iter()
            .map(p => {
              @html.p(
                style=[
                  "margin:0;font-size:0.725rem;color:var(--mc-warn-fg);overflow-wrap:anywhere",
                ],
                p,
              )
            })
            .to_array(),
          ),
        ],
      ),
    )
  }

  companion_body.push(
    @rui.button(
      variant=Outline,
      size=Sm,
      on_click=emit(ActionChosen(OpenSettings)),
      "Configure Mounts in Settings",
    ),
  )

  // Navigation dock panel for the live Knowledge Base.
  let navigation : DockPanel = {
    id: "docs",
    icon: BookOpen,
    label: "Docs",
    title: "Knowledge Base",
    count: "\{filtered.length()}/\{kb.documents.length()}",
    content: [
      @html.div(class="mc-pane-header", [
        @ui.nav_back_link(
          "All bundles & entries",
          on_click=emit(KbSurfaceChosen(KbLanding)),
        ),
        @html.div(
          style=["display:flex;flex-wrap:wrap;gap:0.25rem"],
          attrs=@html.Attrs::build()
            .role("group")
            .aria_label("Knowledge base bundle filter"),
          bundle_chips,
        ),
        @rui.input(
          value=model.kb_query,
          placeholder="Search documents, paths, tags…",
          attrs=@html.Attrs::build().aria_label("Search knowledge base"),
          on_input=@cmd.Emit(text => emit(KbQueryChanged(text))),
        ),
      ]),
      @html.div(
        style=[
          "flex:1;overflow:auto;padding:0.5rem;display:flex;flex-direction:column;gap:0.2rem",
        ],
        sidebar_nodes,
      ),
    ],
  }
  let inspector : DockPanel = {
    id: "links",
    icon: Link,
    label: "Links",
    title: "Link Neighborhood",
    count: "",
    content: [@html.div(class="mc-companion-body", companion_body)],
  }
  {
    navigation: Some(navigation),
    canvas: main_canvas,
    inspector: with_comments_panel(model, emit, inspector),
  }
}
