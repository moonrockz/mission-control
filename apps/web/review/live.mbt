///|
fn review_enlist_button(
  model : Model,
  path : String,
  title : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  match model.active_agent_workspace_id() {
    Some(ws_id) => {
      let trigger_id = "mc-enlist-review-doc"
      let act = @state.Action::EnlistDocument(
        workspace_id=ws_id,
        path~,
        label=title,
        trigger_id=Some(trigger_id),
      )
      let ok = act.enabled(model)
      @rui.button(
        id=trigger_id,
        variant=Outline,
        size=Sm,
        title="Enlist agent on \{path}",
        attrs=@ui.enabled_attrs(ok).data_set("enlist-review-doc", path),
        on_click=if ok { emit(ActionChosen(act)) } else { @cmd.none },
        [@assets.decorative_icon(Terminal, size=Xs), @html.span("Enlist agent")],
      )
    }
    None => @html.nothing
  }
}

///|
/// Strips `openspec/changes/<slug>/specs/` or `openspec/specs/` and `/spec.md`
/// to show a concise specification domain label such as `cli/launch`.
fn short_spec_domain(path : String) -> String {
  let trimmed = match path.strip_prefix("openspec/specs/") {
    Some(rest) => rest.to_owned()
    None =>
      match path.split_once("/specs/") {
        Some((_, rest)) => rest.to_owned()
        None => path
      }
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
/// Strips inline markdown ticks and leading heading markers from compact snippet
/// previews so Reading Packet subtitles read cleanly.
fn clean_packet_snippet(raw : String) -> String {
  raw
  .trim()
  .to_owned()
  .replace_all(old="`", new="")
  .replace_all(old="**", new="")
}

///|
/// Visual category metadata for a Reading Packet document row.
priv struct PacketRoleStyle {
  css_mod : String
  chip_label : String
  task_percent : Int32?
  tasks_complete : Bool
}

///|
fn packet_role_style(doc : @app.WirePacketDocument) -> PacketRoleStyle {
  match doc.role {
    Proposal =>
      {
        css_mod: "role-proposal",
        chip_label: "Intent",
        task_percent: None,
        tasks_complete: false,
      }
    Design =>
      {
        css_mod: "role-design",
        chip_label: "Arch",
        task_percent: None,
        tasks_complete: false,
      }
    RequirementsSpecification(Proposed) => {
      let reqs = doc.requirements.length()
      let chip_label = if reqs > 0 { "Spec · \{reqs}" } else { "Spec" }
      {
        css_mod: "role-spec",
        chip_label,
        task_percent: None,
        tasks_complete: false,
      }
    }
    RequirementsSpecification(Current) => {
      let reqs = doc.requirements.length()
      let chip_label = if reqs > 0 { "\{reqs} req" } else { "Spec" }
      {
        css_mod: "role-spec",
        chip_label,
        task_percent: None,
        tasks_complete: false,
      }
    }
    Tasks => {
      let total = doc.tasks.length()
      if total > 0 {
        let done = doc.tasks.iter().filter(t => t.completed).count()
        let pct = done * 100 / total
        let complete = done == total
        {
          css_mod: if complete {
            "role-tasks-done"
          } else {
            "role-tasks"
          },
          chip_label: "\{done}/\{total}",
          task_percent: Some(pct),
          tasks_complete: complete,
        }
      } else {
        {
          css_mod: "role-tasks",
          chip_label: "Checklist",
          task_percent: None,
          tasks_complete: false,
        }
      }
    }
    Custom(_) =>
      {
        css_mod: "role-custom",
        chip_label: "Doc",
        task_percent: None,
        tasks_complete: false,
      }
  }
}

///|
/// The chip with the baseline of a requirements specification, `Proposed` or
/// `Current`, and nothing for each other role.
fn baseline_chip(role : @app.WireArtifactRole) -> @html.Html {
  match role.baseline() {
    Some(baseline) => @html.span(class="mc-pill-muted", baseline.label())
    None => @html.nothing
  }
}

///|
/// The details row with the baseline of a requirements specification, and
/// nothing for each other role.
fn baseline_detail_row(role : @app.WireArtifactRole) -> @html.Html {
  match role.baseline() {
    Some(baseline) =>
      @html.div([@html.strong("Baseline: "), @html.span(baseline.label())])
    None => @html.nothing
  }
}

///|
/// Computes a distinct primary label and non-redundant context subtitle for a
/// reading packet document row.
fn packet_doc_presentation(
  doc : @app.WirePacketDocument,
  item_title : String,
) -> (String, String) {
  let line_count = doc.source_lines.length()
  let trimmed_summary = clean_packet_snippet(doc.summary)
  match doc.role {
    Proposal => {
      let label = if doc.title == item_title ||
        doc.title.to_lower() == "proposal" {
        "Proposal"
      } else {
        doc.title
      }
      let meta = if !trimmed_summary.is_empty() {
        trimmed_summary
      } else {
        "proposal.md · \{line_count} lines"
      }
      (label, meta)
    }
    Design => {
      let default_design = "Design: \{item_title}"
      let label = if doc.title == default_design ||
        doc.title.to_lower() == "design" {
        "Design"
      } else {
        doc.title
      }
      let meta = if !trimmed_summary.is_empty() {
        trimmed_summary
      } else {
        "design.md · \{line_count} lines"
      }
      (label, meta)
    }
    RequirementsSpecification(Proposed) => {
      let domain = short_spec_domain(doc.path)
      let req_count = doc.requirements.length()
      let meta = if req_count > 0 {
        "\{req_count} req · \{domain}"
      } else {
        "\{doc.role.label()} · \{domain}"
      }
      (doc.title, meta)
    }
    Tasks => {
      let total = doc.tasks.length()
      let meta = if total > 0 {
        let done = doc.tasks.iter().filter(t => t.completed).count()
        "\{done}/\{total} tasks done"
      } else {
        "tasks.md · \{line_count} lines"
      }
      ("Tasks", meta)
    }
    RequirementsSpecification(Current) | Custom(_) => {
      let domain = short_spec_domain(doc.path)
      let req_count = doc.requirements.length()
      let meta = if req_count > 0 {
        "\{req_count} req · \{domain}"
      } else {
        domain
      }
      (doc.title, meta)
    }
  }
}

///|
/// Formats a compact stage + task/doc context string for a live intent item.
fn live_change_context_line(item : @app.WireIntentItem) -> String {
  let stage = live_stage_of(item.stage).label()
  let docs = item.packet.documents.length()
  let doc_word = if docs == 1 { "1 doc" } else { "\{docs} docs" }
  if item.task_progress.total > 0 {
    "\{stage} · \{item.task_progress.completed}/\{item.task_progress.total} tasks · \{doc_word}"
  } else {
    "\{stage} · \{doc_word}"
  }
}

///|
/// Renders the Review reader for the current requirements specifications
/// (`openspec/specs/` documents) when a live workspace has no active changes.
fn live_current_specs_review(
  model : Model,
  intent : @app.WorkspaceIntent,
  read_mode : ReadMode,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> PerspectiveView {
  let docs = intent.specs
  if docs.is_empty() {
    return PerspectiveView::of_canvas(
      live_intent_status_view(
        "No OpenSpec changes or specifications found", "Add an active change under openspec/changes/<slug>/ or a specification under openspec/specs/<domain>/spec.md to inspect it in Review.",
      ),
    )
  }
  let doc_idx = if model.selected_live_doc >= 0 &&
    model.selected_live_doc < docs.length() {
    model.selected_live_doc
  } else {
    0
  }
  guard docs.get(doc_idx) is Some(doc) else {
    return PerspectiveView::of_canvas(@html.nothing)
  }
  let q = model.review_change_query.trim().to_owned().to_lower()
  let reader_entries : Array[@reader.Entry] = []
  let outline_rows : Array[@html.Html] = []
  for idx = 0; idx < docs.length(); idx = idx + 1 {
    let d = docs[idx]
    let domain = short_spec_domain(d.path)
    let matches_query = q.is_empty() ||
      d.title.to_lower().contains(q) ||
      domain.to_lower().contains(q)
    if !matches_query {
      continue
    }
    let active = idx == doc_idx
    if model.focus_mode is Reading(_) {
      reader_entries.push(
        @reader.Entry(d.title, active, emit(LiveDocSelected(idx))),
      )
      continue
    }
    let role_style = packet_role_style(d)
    let item_cls = if active {
      "mc-out-item mc-packet-item active \{role_style.css_mod}"
    } else {
      "mc-out-item mc-packet-item \{role_style.css_mod}"
    }
    let base_attrs = @html.Attrs::build()
      .data_set("hover-kind", "current_spec")
      .data_set("project-id", "\{idx}")
    let row_attrs = if active {
      base_attrs.aria_current("true")
    } else {
      base_attrs
    }
    outline_rows.push(
      @html.button(
        type_="button",
        class=item_cls,
        attrs=row_attrs,
        on_click=emit(LiveDocSelected(idx)),
        [
          @html.span(class="mc-out-num \{role_style.css_mod}", "\{idx + 1}"),
          @html.span(class="mc-out-body", [
            @html.span(class="mc-out-top", [
              @html.span(class="mc-cut mc-out-title", d.title),
              @html.span(
                class="mc-doc-role-chip \{role_style.css_mod}",
                role_style.chip_label,
              ),
            ]),
            @html.span(class="mc-cut mc-out-meta-mono", domain),
          ]),
        ],
      ),
    )
  }
  let spec_doc_key = sanitize_svg_id_prefix(doc.path)
  let speech_doc_key = "review-spec:\{doc.path}"
  let reading = model.document_reading(
    doc_key=speech_doc_key,
    doc_title=doc.title,
    lines=doc.source_lines,
    has_frontmatter=true,
  )
  if model.focus_mode is Reading(_) {
    return focused_review(
      model, doc, reading, reader_entries, emit, diagram_host,
    )
  }
  let doc_estimate = reading.estimate()
  let reading_controls = review_reading_controls(reading, model, emit)
  let doc_narration = review_section_narration(reading, model, emit)
  let doc_body : @html.Html = match read_mode {
    Source =>
      source_view(
        doc.source_lines.iter().join("\n"),
        lang=Markdown,
        label="Line-numbered document source",
        copy_id="mc-copy-live-spec-source",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        model,
        emit,
        fill=true,
      )
    Preview =>
      review_md_preview(
        reading,
        doc.source_lines,
        "mc-live-spec-prev-\{spec_doc_key}",
        narration=doc_narration,
        model,
        emit,
        diagram_host,
      )
    Structured =>
      review_structured_doc(
        reading,
        doc.source_lines,
        "mc-live-spec-struct-\{spec_doc_key}",
        narration=doc_narration,
        model,
        emit,
        diagram_host,
      )
  }
  // Navigation dock panel for the live current specifications.
  let navigation : DockPanel = {
    id: "specs",
    icon: List,
    label: "Specs",
    title: "Current specifications",
    count: "\{docs.length()}",
    content: [
      @html.div(class="mc-pane-header", [
        @ui.nav_back_link(
          "All reviews",
          on_click=emit(ReviewSurfaceChosen(ReviewLanding)),
        ),
        if !intent.items.is_empty() {
          let return_id = model
            .selected_live_intent_item(intent)
            .map(i => i.id)
            .unwrap_or(intent.items[0].id)
          @html.button(
            type_="button",
            class="mc-change-opt",
            style=["margin-top:0.25rem"],
            on_click=emit(LiveIntentSelected(return_id)),
            "← Active Changes (\{intent.items.length()})",
          )
        } else {
          @html.nothing
        },
        if docs.length() >= 6 {
          @html.input(
            class="mc-review-filter",
            value=model.review_change_query,
            placeholder="Filter \{docs.length()} specs…",
            attrs=@html.Attrs::build()
              .aria_label("Filter current specifications")
              .spellcheck(false),
            on_input=@cmd.Emit(text => emit(ReviewChangeQueryTyped(text))),
          )
        } else {
          @html.nothing
        },
      ]),
      @html.div(
        class="mc-review-packet-body",
        attrs=@html.Attrs::build().data_set("mc-sidebar-hover", "true"),
        if outline_rows.is_empty() {
          [
            @html.span(
              style=[
                "font-size:0.75rem;color:var(--rui-muted-foreground);padding:0.5rem 0.25rem",
              ],
              "No specifications match \"\{model.review_change_query}\".",
            ),
          ]
        } else {
          outline_rows
        },
      ),
    ],
  }
  let inspector : DockPanel = {
    id: "metadata",
    icon: Layers,
    label: "Metadata",
    title: "Specification Metadata",
    count: "",
    content: [
      @html.div(class="mc-companion-body", [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.75rem;display:flex;flex-direction:column;gap:0.45rem;font-size:0.75rem",
          ],
          [
            @html.div([@html.strong("Role: "), @html.span(doc.role.label())]),
            baseline_detail_row(doc.role),
            @html.div([
              @html.strong("Path: "),
              @html.span(style=["font-family:var(--mc-mono)"], doc.path),
            ]),
            @html.div([
              @html.strong("Requirements: "),
              @html.span("\{doc.requirements.length()}"),
            ]),
            @html.div([
              @html.strong("Scenarios: "),
              @html.span("\{count_spec_scenarios(doc.requirements)}"),
            ]),
            @html.div([
              @html.strong("Lines: "),
              @html.span("\{doc.source_lines.length()}"),
            ]),
            @html.div([
              @html.strong("Reading time: "),
              @html.span(
                title=doc_estimate.detail_tooltip(),
                doc_estimate.duration().document_label(),
              ),
            ]),
          ],
        ),
        match model.structured_view_state() {
          Paired(pair) => render_ears_pattern_breakdown_from_view(pair.view)
          _ => @html.nothing
        },
      ]),
    ],
  }
  let canvas = @html.div(
    class=if read_mode is Source {
      "mc-review-canvas code-mode"
    } else {
      "mc-review-canvas"
    },
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
        ],
        [
          @html.div(
            class="mc-document-meta",
            style=["display:flex;align-items:center;gap:0.375rem"],
            [
              @html.button(
                type_="button",
                class="mc-kb-crumb-btn",
                on_click=emit(ReviewSurfaceChosen(ReviewLanding)),
                "Review",
              ),
              @html.span(
                style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
                "/",
              ),
              @html.span(
                class="mc-doc-role-chip \{packet_role_style(doc).css_mod}",
                doc.role.label(),
              ),
              baseline_chip(doc.role),
              @html.span(class="mc-pill-good", "Live OpenSpec"),
            ],
          ),
          @html.div(style=["display:flex;align-items:center;gap:0.375rem"], [
            @html.span(
              class="mc-document-meta",
              style=[
                "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground)",
              ],
              doc.path,
            ),
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(ReviewSurfaceChosen(ReviewDecision)),
              [
                @assets.decorative_icon(Shield, size=Xs),
                @html.span("Decision & DRY"),
              ],
            ),
            review_enlist_button(model, doc.path, doc.title, emit),
          ]),
        ],
      ),
      @html.h2(
        style=[
          "margin:0;font-size:1.35rem;font-weight:700;letter-spacing:-0.02em",
        ],
        doc.title,
      ),
      reading_controls,
      doc_body,
    ],
  )
  {
    navigation: Some(navigation),
    canvas,
    inspector: with_comments_panel(model, emit, inspector),
  }
}

///|
/// Live Review perspective displaying the selected live OpenSpec reading packet,
/// or browsing live current specifications when there are no active changes. The reader
/// gives its outline as a panel for the secondary sidebar of the shell.
pub fn live_view(
  model : Model,
  intent : @app.WorkspaceIntent,
  read_mode : ReadMode,
  emit : @cmd.Emit[Msg],
  diagram_host~ : @diagrams.DiagramHost = @diagrams.DiagramHost::noop(),
) -> PerspectiveView {
  if model.review_surface is ReviewLanding {
    return PerspectiveView::of_canvas(
      live_review_landing_view(model, intent, emit),
    )
  }
  if model.resolves_current_specs_review(intent) {
    return live_current_specs_review(
      model, intent, read_mode, emit, diagram_host,
    )
  }
  guard model.selected_live_intent_item(intent) is Some(active_item) else {
    return live_current_specs_review(
      model, intent, read_mode, emit, diagram_host,
    )
  }
  let docs = active_item.packet.documents
  let doc_idx = if model.selected_live_doc >= 0 &&
    model.selected_live_doc < docs.length() {
    model.selected_live_doc
  } else {
    0
  }
  guard docs.get(doc_idx) is Some(doc) else {
    return PerspectiveView::of_canvas(@html.nothing)
  }

  let live_sdlc = model.active_live_sdlc()
  let item_eval = live_eval_for(live_sdlc, active_item.id)
  let total_changes = intent.items.length()
  let mut active_change_idx = 0
  for i = 0; i < total_changes; i = i + 1 {
    if intent.items[i].id == active_item.id {
      active_change_idx = i
      break
    }
  }
  let change_step_controls = if total_changes > 1 {
    let prev_idx = if active_change_idx == 0 {
      total_changes - 1
    } else {
      active_change_idx - 1
    }
    let next_idx = (active_change_idx + 1) % total_changes
    @html.fragment([
      @html.button(
        type_="button",
        class="mc-pane-toggle-btn",
        title="Previous active change",
        attrs=@html.Attrs::build().aria_label("Previous active change"),
        on_click=emit(LiveIntentSelected(intent.items[prev_idx].id)),
        @assets.decorative_icon(ChevronLeft),
      ),
      @html.button(
        type_="button",
        class="mc-pane-toggle-btn",
        title="Next active change",
        attrs=@html.Attrs::build().aria_label("Next active change"),
        on_click=emit(LiveIntentSelected(intent.items[next_idx].id)),
        @assets.decorative_icon(ChevronRight),
      ),
    ])
  } else {
    @html.nothing
  }
  let active_grade_badge = match item_eval {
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
  let trigger_content = [
    @html.div(
      style=[
        "display:flex;align-items:center;justify-content:space-between;gap:0.375rem;width:100%",
      ],
      [
        @html.span(
          class="mc-cut",
          style=["font-size:0.8125rem;font-weight:650"],
          active_item.title,
        ),
        @html.span(
          style=["display:inline-flex;align-items:center;gap:0.25rem;flex:none"],
          [
            active_grade_badge,
            if total_changes > 1 {
              @assets.decorative_icon(
                if model.review_change_picker_open {
                  ChevronUp
                } else {
                  ChevronDown
                },
              )
            } else {
              @html.nothing
            },
          ],
        ),
      ],
    ),
    @html.span(
      class="mc-cut",
      style=[
        "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);width:100%",
      ],
      active_item.slug,
    ),
    @html.span(
      class="mc-cut",
      style=["font-size:0.6875rem;color:var(--rui-muted-foreground);width:100%"],
      live_change_context_line(active_item),
    ),
  ]
  let change_selector = if total_changes > 1 {
    @html.button(
      type_="button",
      class="mc-change-trigger",
      title="Switch active change (\{active_item.slug})",
      attrs=@html.Attrs::build()
        .aria_expanded(model.review_change_picker_open.to_string())
        .aria_label(
          "Switch active change: \{active_item.title} (\{active_change_idx + 1} of \{total_changes})",
        ),
      on_click=emit(ReviewChangePickerToggled),
      trigger_content,
    )
  } else {
    @html.div(class="mc-change-trigger", trigger_content)
  }
  let change_picker_drawer = if total_changes > 1 &&
    model.review_change_picker_open {
    let q = model.review_change_query.trim().to_owned().to_lower()
    let options : Array[@html.Html] = []
    for item in intent.items {
      let stage_label = live_stage_of(item.stage).label()
      let matches_q = q.is_empty() ||
        item.title.to_lower().contains(q) ||
        item.slug.to_lower().contains(q) ||
        stage_label.to_lower().contains(q)
      if !matches_q {
        continue
      }
      let is_cur = item.id == active_item.id
      let opt_grade = match live_eval_for(live_sdlc, item.id) {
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
      options.push(
        @html.button(
          type_="button",
          class=if is_cur { "mc-change-opt active" } else { "mc-change-opt" },
          title="\{item.title} (\{item.slug})",
          attrs=if is_cur {
            @html.Attrs::build().aria_current("true")
          } else {
            @html.Attrs::build()
          },
          on_click=emit(LiveIntentSelected(item.id)),
          [
            @html.div(
              style=[
                "display:flex;align-items:center;justify-content:space-between;gap:0.375rem;width:100%",
              ],
              [
                @html.span(
                  class="mc-cut",
                  style=["font-size:0.75rem;font-weight:600"],
                  item.title,
                ),
                opt_grade,
              ],
            ),
            @html.span(
              class="mc-cut",
              style=[
                "font-family:var(--mc-mono);font-size:0.625rem;color:var(--rui-muted-foreground);width:100%",
              ],
              "\{item.slug} · \{live_change_context_line(item)}",
            ),
          ],
        ),
      )
    }
    @html.div(
      class="mc-change-picker",
      attrs=@html.Attrs::build()
        .role("region")
        .aria_label("Active changes list"),
      [
        if total_changes >= 4 {
          @html.input(
            class="mc-review-filter",
            value=model.review_change_query,
            placeholder="Filter \{total_changes} changes…",
            attrs=@html.Attrs::build()
              .aria_label("Filter active changes")
              .spellcheck(false),
            on_input=@cmd.Emit(text => emit(ReviewChangeQueryTyped(text))),
          )
        } else {
          @html.nothing
        },
        @html.div(
          class="mc-change-list",
          if options.is_empty() {
            [
              @html.span(
                style=[
                  "font-size:0.75rem;color:var(--rui-muted-foreground);padding:0.375rem",
                ],
                "No changes match \"\{model.review_change_query}\".",
              ),
            ]
          } else {
            options
          },
        ),
      ],
    )
  } else {
    @html.nothing
  }

  let reader_entries : Array[@reader.Entry] = []
  let outline_rows : Array[@html.Html] = []
  for idx = 0; idx < docs.length(); idx = idx + 1 {
    let d = docs[idx]
    let active = idx == doc_idx
    if model.focus_mode is Reading(_) {
      if d.path.has_suffix("/design.html") {
        continue
      }
      reader_entries.push(
        @reader.Entry(d.title, active, emit(LiveDocSelected(idx))),
      )
      continue
    }
    let (doc_label, doc_meta) = packet_doc_presentation(d, active_item.title)
    let role_style = packet_role_style(d)
    let item_cls = if active {
      "mc-out-item mc-packet-item active \{role_style.css_mod}"
    } else {
      "mc-out-item mc-packet-item \{role_style.css_mod}"
    }
    let progress_bar : @html.Html = match role_style.task_percent {
      Some(pct) =>
        @html.span(
          class="mc-out-progress-track",
          attrs=@html.Attrs::build().aria_hidden("true"),
          [
            @html.span(
              class=if role_style.tasks_complete {
                "mc-out-progress-fill done"
              } else {
                "mc-out-progress-fill"
              },
              style=["width:\{pct}%"],
              @html.nothing,
            ),
          ],
        )
      None => @html.nothing
    }
    let meta_cls = match d.role {
      RequirementsSpecification(_) => "mc-cut mc-out-meta-mono"
      _ => "mc-cut mc-out-meta"
    }
    let base_attrs = @html.Attrs::build()
      .data_set("hover-kind", "packet_doc")
      .data_set("project-id", "\{idx}")
    let row_attrs = if active {
      base_attrs.aria_current("true")
    } else {
      base_attrs
    }
    outline_rows.push(
      @html.button(
        type_="button",
        class=item_cls,
        attrs=row_attrs,
        on_click=emit(LiveDocSelected(idx)),
        [
          @html.span(class="mc-out-num \{role_style.css_mod}", "\{d.step}"),
          @html.span(class="mc-out-body", [
            @html.span(class="mc-out-top", [
              @html.span(class="mc-cut mc-out-title", doc_label),
              @html.span(
                class="mc-doc-role-chip \{role_style.css_mod}",
                role_style.chip_label,
              ),
            ]),
            @html.span(class=meta_cls, doc_meta),
            progress_bar,
          ]),
        ],
      ),
    )
  }

  let review_doc_key = sanitize_svg_id_prefix(doc.path)
  let speech_doc_key = "review-change:\{active_item.id}:\{doc.path}"
  let html_design = doc.path.has_suffix("/design.html")
  let reading = model.document_reading(
    doc_key=speech_doc_key,
    doc_title=doc.title,
    lines=doc.source_lines,
    has_frontmatter=true,
  )
  if model.focus_mode is Reading(_) {
    return focused_review(
      model, doc, reading, reader_entries, emit, diagram_host,
    )
  }
  let doc_estimate = reading.estimate()
  let reading_controls = review_reading_controls(reading, model, emit)
  let doc_narration = review_section_narration(reading, model, emit)
  let doc_body : @html.Html = match read_mode {
    Source =>
      source_view(
        doc.source_lines.iter().join("\n"),
        lang=if html_design { Html } else { Markdown },
        label="Line-numbered document source",
        copy_id="mc-copy-live-review-source",
        word_wrap=model.word_wrap,
        on_toggle_wrap=emit(WordWrapToggled),
        model,
        emit,
        fill=true,
      )
    Preview | Structured if html_design => review_example(model, doc, emit)
    Preview =>
      review_md_preview(
        reading,
        doc.source_lines,
        "mc-live-review-prev-\{review_doc_key}",
        narration=doc_narration,
        model,
        emit,
        diagram_host,
      )
    Structured =>
      if !doc.tasks.is_empty() {
        render_structured_task_sheet(
          reading,
          doc.tasks,
          active_item.task_progress,
          copy_prefix="mc-live-review-tasks-\{review_doc_key}",
          narration=doc_narration,
          model,
          emit,
        )
      } else {
        review_structured_doc(
          reading,
          doc.source_lines,
          "mc-live-review-struct-\{review_doc_key}",
          narration=doc_narration,
          model,
          emit,
          diagram_host,
        )
      }
  }

  let (status_text, status_color) = live_status_label(active_item.status)
  let header_title = if total_changes > 1 {
    "Change \{active_change_idx + 1} of \{total_changes}"
  } else {
    "Active Change"
  }
  let doc_count_label = if docs.length() == 1 {
    "1 doc"
  } else {
    "\{docs.length()} docs"
  }
  // Navigation dock panel for the active change reading packet.
  let navigation : DockPanel = {
    id: "packet",
    icon: FileText,
    label: "Packet",
    title: "Reading Packet",
    count: doc_count_label,
    content: [
      @html.div(class="mc-pane-header", [
        @html.div(class="mc-pane-head-row", [
          @html.span(class="mc-pane-title", header_title),
          @html.div(style=["display:flex;align-items:center;gap:0.125rem"], [
            change_step_controls,
          ]),
        ]),
        @ui.nav_back_link(
          "All reviews",
          on_click=emit(ReviewSurfaceChosen(ReviewLanding)),
        ),
        change_selector,
        change_picker_drawer,
      ]),
      @html.div(
        class="mc-review-packet-body",
        attrs=@html.Attrs::build().data_set("mc-sidebar-hover", "true"),
        [
          @html.div(
            style=["display:flex;flex-direction:column;gap:0.25rem"],
            outline_rows,
          ),
        ],
      ),
    ],
  }
  let rego_gate_card = match item_eval {
    Some(ev) =>
      @html.div(
        class="mc-surface-card",
        style=[
          "padding:0.75rem;display:flex;flex-direction:column;gap:0.4rem;font-size:0.75rem",
        ],
        [
          @html.div(
            style=[
              "display:flex;justify-content:space-between;align-items:center",
            ],
            [
              @html.span(class="mc-kicker", "Scorecard & Rego Gates"),
              match ev.outcome {
                Scored(score~, grade~) =>
                  @html.span(
                    class=live_grade_class(grade.to_string()),
                    "\{grade} · \{@state.format_shown_score(score)}",
                  )
                Unscored => @html.span(class="mc-pill-muted", "No score")
              },
            ],
          ),
          @html.fragment(
            ev.gates
            .iter()
            .map(g => {
              @html.div(
                style=[
                  "display:flex;justify-content:space-between;align-items:center;gap:0.35rem",
                ],
                [
                  @html.span(g.name),
                  @html.span(
                    class=if g.passed { "mc-pill-good" } else { "mc-pill-warn" },
                    if g.passed {
                      "Pass"
                    } else {
                      "Open"
                    },
                  ),
                ],
              )
            })
            .to_array(),
          ),
        ],
      )
    None => @html.nothing
  }
  let inspector : DockPanel = {
    id: "metadata",
    icon: Layers,
    label: "Metadata",
    title: "Live OpenSpec Metadata",
    count: "",
    content: [
      @html.div(class="mc-companion-body", [
        @html.div(
          class="mc-surface-card",
          style=[
            "padding:0.75rem;display:flex;flex-direction:column;gap:0.45rem;font-size:0.75rem",
          ],
          [
            @html.div([
              @html.strong("Stage: "),
              @html.span(live_stage_of(active_item.stage).label()),
            ]),
            @html.div([
              @html.strong("Status: "),
              @html.span(style=["color:\{status_color}"], status_text),
            ]),
            @html.div([
              @html.strong("Origin: "),
              @html.span(
                style=["font-family:var(--mc-mono)"],
                active_item.origin_path,
              ),
            ]),
            @html.div([
              @html.strong("Tasks: "),
              @html.span(
                "\{active_item.task_progress.completed}/\{active_item.task_progress.total}",
              ),
            ]),
            @html.div([@html.strong("Role: "), @html.span(doc.role.label())]),
            baseline_detail_row(doc.role),
            @html.div([
              @html.strong("Current specifications: "),
              @html.span("\{intent.specs.length()}"),
            ]),
            @html.div([
              @html.strong("Reading time: "),
              @html.span(
                title=doc_estimate.detail_tooltip(),
                doc_estimate.duration().document_label(),
              ),
            ]),
          ],
        ),
        rego_gate_card,
        match model.structured_view_state() {
          Paired(pair) => render_ears_pattern_breakdown_from_view(pair.view)
          _ => @html.nothing
        },
        if !intent.diagnostics.is_empty() {
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.75rem;display:flex;flex-direction:column;gap:0.35rem;font-size:0.75rem",
            ],
            [
              @html.span(class="mc-kicker", "Diagnostics"),
              @html.fragment(
                intent.diagnostics
                .iter()
                .map(diag => {
                  @html.div(
                    style=["color:var(--mc-wait-fg)"],
                    "• \{diag.message}",
                  )
                })
                .to_array(),
              ),
            ],
          )
        } else {
          @html.nothing
        },
      ]),
    ],
  }
  let canvas = @html.div(
    class=if read_mode is Source {
      "mc-review-canvas code-mode"
    } else {
      "mc-review-canvas"
    },
    [
      @html.div(
        style=[
          "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
        ],
        [
          @html.div(
            class="mc-document-meta",
            style=["display:flex;align-items:center;gap:0.375rem"],
            [
              @html.button(
                type_="button",
                class="mc-kb-crumb-btn",
                on_click=emit(ReviewSurfaceChosen(ReviewLanding)),
                "Review",
              ),
              @html.span(
                style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
                "/",
              ),
              @html.span(
                class="mc-doc-role-chip \{packet_role_style(doc).css_mod}",
                doc.role.label(),
              ),
              baseline_chip(doc.role),
              @html.span(class="mc-pill-good", "Live OpenSpec"),
            ],
          ),
          @html.div(style=["display:flex;align-items:center;gap:0.375rem"], [
            @html.span(
              class="mc-document-meta",
              style=[
                "font-family:var(--mc-mono);font-size:0.7rem;color:var(--rui-muted-foreground)",
              ],
              doc.path,
            ),
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(ReviewSurfaceChosen(ReviewDecision)),
              [
                @assets.decorative_icon(Shield, size=Xs),
                @html.span("Decision & DRY"),
              ],
            ),
            review_enlist_button(model, doc.path, doc.title, emit),
          ]),
        ],
      ),
      @html.h2(
        style=[
          "margin:0;font-size:1.35rem;font-weight:700;letter-spacing:-0.02em",
        ],
        doc.title,
      ),
      review_file_notice(model, emit),
      if html_design {
        if model.review_files.attachment is None {
          doc_body
        } else {
          @html.nothing
        }
      } else {
        @html.div(
          id="mc-review-origin",
          style=if model.review_files.attachment is Some(_) {
            ["display:none"]
          } else {
            ["display:contents"]
          },
          [reading_controls, doc_body],
        )
      },
      if html_design && model.review_files.attachment is None {
        @html.nothing
      } else {
        review_example(model, doc, emit)
      },
    ],
  )
  {
    navigation: Some(navigation),
    canvas,
    inspector: with_comments_panel(model, emit, inspector),
  }
}

///|
/// Keep the invoking link mounted for the same return path as Preview.
fn focused_review(
  model : Model,
  doc : @app.WirePacketDocument,
  reading : @ui.DocumentReading,
  reader_entries : Array[@reader.Entry],
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> PerspectiveView {
  let attached = model.review_files.attachment is Some(_)
  PerspectiveView::of_canvas(
    @html.div(style=["display:contents"], [
      @html.div(
        id="mc-review-origin",
        style=if attached { ["display:none"] } else { ["display:contents"] },
        @reader.view(
          model,
          reading,
          reader_entries,
          emit,
          diagram_host~,
          on_link=href => review_link(model, href, emit),
          image_source=href => review_image(model, href),
        ),
      ),
      if attached {
        @html.div(class="mc-review-canvas", review_example(model, doc, emit))
      } else {
        @html.nothing
      },
    ]),
  )
}
