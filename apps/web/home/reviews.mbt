// The `Home / My reviews` list + detail view and the Approval revision-comparison
// view (spec `app/home` & `app/review-assurance`, design REV-1 / UI-1).
// Pure Rabbita view consuming `@state.Model::home_reviews()`; zero `extern "js"`.

///|
/// Top-level Home view dispatcher rendering either `Today` or `My reviews`.
pub fn home_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  match model.home_view {
    Today => today_view(model, emit)
    MyReviews => my_reviews_view(model, emit)
  }
}

///|
fn action_badge_class(role : @app.ReviewRaciRole) -> String {
  match role {
    Consulted => "mc-review-action-pill mc-review-action-advise"
    Responsible => "mc-review-action-pill mc-review-action-review"
    Accountable => "mc-review-action-pill mc-review-action-decide"
    Informed => "mc-review-action-pill mc-review-action-notice"
  }
}

///|
fn independence_badge_class(
  status : @app.ReviewIndependenceStatusDto,
) -> String {
  match status {
    Verified => "mc-review-ind-badge mc-review-ind-verified"
    Failed => "mc-review-ind-badge mc-review-ind-failed"
    Unverified => "mc-review-ind-badge mc-review-ind-unverified"
  }
}

///|
fn requester_prompt_line(req : @app.ReviewRequestSummary) -> String {
  match req.raci_role {
    Accountable => "\{req.requester} requested your decision"
    Responsible => "\{req.requester} requested your review"
    Consulted => "\{req.requester} requested your input"
    Informed => "Informed notice"
  }
}

///|
fn assignment_details_disclosure(
  req : @app.ReviewRequestSummary,
  expanded : Bool,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let children : Array[@html.Html] = [
    @html.button(
      type_="button",
      class="mc-review-details-toggle",
      attrs=@html.Attrs::build()
        .aria_expanded(expanded.to_string())
        .data_set("review-details-toggle", req.id),
      on_click=emit(ReviewDetailsToggled),
      [
        @html.span(
          class="mc-review-details-caret",
          if expanded {
            "▾"
          } else {
            "▸"
          },
        ),
        @html.text(" Assignment details"),
      ],
    ),
  ]
  if expanded {
    let rows : Array[@html.Html] = [
      @html.div(class="mc-review-detail-kv", [
        @html.span(class="mc-review-detail-k", "Policy version"),
        @html.span(class="mc-review-detail-v", req.policy_version),
      ]),
      @html.div(class="mc-review-detail-kv", [
        @html.span(class="mc-review-detail-k", "Authority"),
        @html.span(class="mc-review-detail-v", req.authority_statement),
      ]),
      @html.div(class="mc-review-detail-kv", [
        @html.span(class="mc-review-detail-k", "Participation rule"),
        @html.span(
          class="mc-review-detail-v",
          "\{req.participation.rule_label} — \{req.participation.summary}",
        ),
      ]),
      @html.div(class="mc-review-detail-kv", [
        @html.span(class="mc-review-detail-k", "Assurance tier"),
        @html.span(
          class="mc-review-detail-v",
          req.independence.required_tier_label,
        ),
      ]),
    ]
    children.push(@html.div(class="mc-review-details-body", rows))
  }
  @html.div(class="mc-review-details", children)
}

///|
fn reviews_header(
  model : Model,
  facts : @state.HomeReviewsFacts,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let top_rows : Array[@html.Html] = []
  if facts.approval_view_open {
    top_rows.push(
      @html.button(
        type_="button",
        class="mc-review-back-btn",
        attrs=@html.Attrs::build().data_set("review-back", "all"),
        on_click=emit(ReviewComparisonClosed),
        "‹ All reviews",
      ),
    )
  }
  top_rows.push(home_sub_tabs(model, emit))
  let title_text = match (facts.approval_view_open, facts.selected_request) {
    (true, Some(entry)) => entry.request.artifact_title
    _ => "My reviews"
  }
  let subtitle_row : @html.Html = if facts.approval_view_open {
    match facts.selected_request {
      Some(entry) =>
        @html.div(class="mc-today-persona-banner", [
          @html.p(class="mc-today-question", entry.request.artifact_kind),
          @html.span(
            class="mc-today-emphasis",
            "\{entry.request.artifact_id} · \{entry.request.revision}",
          ),
        ])
      None => @html.nothing
    }
  } else {
    @html.div(class="mc-today-persona-banner", [
      @html.p(
        class="mc-today-question",
        "What changed, and what evidence supports it?",
      ),
      @html.span(
        class="mc-today-emphasis",
        "Perspective: \{facts.persona.label()}",
      ),
    ])
  }
  top_rows.push(
    @html.div(class="mc-today-head-row", [
      @html.h1(
        id=@state.main_title_id,
        class="mc-today-title",
        attrs=@html.Attrs::build().tabindex(-1),
        [
          @html.span(class="mc-today-crumb", "Home"),
          @html.span(class="mc-today-crumb-sep", " / "),
          @html.text(title_text),
        ],
      ),
      home_persona_switcher(facts.persona, emit),
    ]),
  )
  top_rows.push(subtitle_row)
  @html.header(class="mc-today-head", top_rows)
}

///|
fn reviews_banners(facts : @state.HomeReviewsFacts) -> @html.Html {
  let items : Array[@html.Html] = []
  for pair in facts.failures {
    items.push(
      @html.li(class="mc-today-note mc-today-note-bad", [
        @html.strong(pair.0.title.to_string()),
        @html.text(": reviews could not be loaded — \{pair.1}"),
      ]),
    )
  }
  for prob in facts.problems {
    items.push(
      @html.li(class="mc-today-note", [
        @html.strong(prob.0),
        @html.text(": \{prob.1}"),
      ]),
    )
  }
  if facts.actor_summary is Some(ReadOnly(reason~)) {
    items.push(
      @html.li(class="mc-today-note", [
        @html.strong("Read-only mode"),
        @html.text(": \{reason}"),
      ]),
    )
  }
  if items.is_empty() {
    @html.nothing
  } else {
    @html.ul(class="mc-today-notes", items)
  }
}

///|
fn reviews_list_panel(
  facts : @state.HomeReviewsFacts,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let selected_id = facts.selected_request.map(e => e.request.id)
  let request_cards : Array[@html.Html] = []
  for entry in facts.requests {
    let req = entry.request
    let is_selected = selected_id == Some(req.id)
    let card_class = if is_selected {
      "mc-review-card mc-review-card-selected"
    } else {
      "mc-review-card"
    }
    let meta_badges : Array[@html.Html] = [
      @html.span(
        class="mc-review-artifact-rev",
        "\{req.artifact_id} · \{req.revision}",
      ),
      @html.span(class=action_badge_class(req.raci_role), req.action_label),
    ]
    if req.participation.satisfied {
      meta_badges.push(
        @html.span(class="mc-review-satisfied-pill", "Satisfied"),
      )
    }
    request_cards.push(
      @html.button(
        id=@state.review_item_dom_id(req.id),
        type_="button",
        class=card_class,
        attrs=@html.Attrs::build()
          .aria_pressed(is_selected.to_string())
          .data_set("review-id", req.id)
          .data_set("review-role", req.raci_role.label()),
        on_click=emit(ReviewSelected(req.id, req.revision)),
        [
          @html.div(class="mc-review-card-top", meta_badges),
          @html.div(class="mc-review-card-title", req.artifact_title),
          @html.div(
            class="mc-review-card-trail",
            "\{req.workflow_trail} · \{req.raci_role.label()}",
          ),
          @html.div(class="mc-review-card-source", req.assignment_source),
        ],
      ),
    )
  }

  let sections : Array[@html.Html] = [
    @html.section(class="mc-review-section", [
      @html.h2(class="mc-today-panel-title", "Review requests"),
      if request_cards.is_empty() {
        @html.p(
          class="mc-today-muted",
          if facts.configured {
            "No review requests are assigned right now."
          } else {
            "Configure `[reviews]` with `reviews_fixture` in `mission-control.toml` to route workflow reviews here."
          },
        )
      } else {
        @html.div(class="mc-review-list", request_cards)
      },
    ]),
  ]

  // Recent section: `Informed` notices with zero action controls.
  let notice_items : Array[@html.Html] = []
  for entry in facts.recent_notices {
    let n = entry.notice
    notice_items.push(
      @html.li(
        class="mc-review-notice-row",
        attrs=@html.Attrs::build().data_set("review-notice-id", n.id),
        [
          @html.div(class="mc-review-notice-title", [
            @html.strong("\{n.artifact_id} · \{n.revision}"),
            @html.text(" · Informed — \{n.artifact_title}"),
          ]),
          @html.div(
            class="mc-review-notice-sub",
            "\{n.workflow_trail} · \{n.summary}",
          ),
        ],
      ),
    )
  }
  sections.push(
    @html.section(
      class="mc-review-section mc-review-recent",
      attrs=@html.Attrs::build().data_set("reviews-recent", "true"),
      [
        @html.h2(class="mc-today-panel-title", "Recent"),
        if notice_items.is_empty() {
          @html.p(class="mc-today-muted", "No recent informed notices.")
        } else {
          @html.ul(class="mc-review-notice-list", notice_items)
        },
      ],
    ),
  )
  @html.div(class="mc-reviews-left", sections)
}

///|
fn reviews_detail_panel(
  facts : @state.HomeReviewsFacts,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard facts.selected_request is Some(entry) else {
    return @html.aside(class="mc-review-detail-card", [
      @html.p(
        class="mc-today-muted",
        "Select a review request to inspect its assignment, evidence, and response options.",
      ),
    ])
  }
  let req = entry.request
  let children : Array[@html.Html] = [
    @html.div(class="mc-review-detail-head", [
      @html.span(class=action_badge_class(req.raci_role), req.raci_role.label()),
      @html.span(
        class="mc-review-artifact-rev",
        "\{req.artifact_id} · \{req.revision}",
      ),
    ]),
    @html.h2(class="mc-review-detail-title", req.artifact_kind),
    @html.p(class="mc-review-card-trail", req.workflow_trail),
    @html.p(class="mc-review-requester", requester_prompt_line(req)),
    @html.p(class="mc-review-card-source", req.assignment_source),
    @html.p(class="mc-review-reason", req.selection_reason),
    assignment_details_disclosure(req, facts.details_expanded, emit),
    @html.p(class="mc-review-question", req.question),
  ]
  if !req.progress_effect.is_empty() {
    children.push(
      @html.div(class="mc-review-progress-callout", req.progress_effect),
    )
  }
  children.push(
    @rui.button(
      class="mc-review-primary-cta",
      attrs=@html.Attrs::build().data_set("open-review-comparison", req.id),
      on_click=emit(ReviewComparisonOpened(req.id, req.revision)),
      "Compare revisions ›",
    ),
  )
  if req.linked_product is Some(prod) {
    let sub = req.linked_component.unwrap_or(entry.project.title.to_string())
    children.push(
      @html.button(
        type_="button",
        class="mc-review-link-card",
        on_click=emit(
          ReviewOpenLinkedProduct(
            entry.project.id,
            entry.workspace_id,
            req.linked_component.unwrap_or(prod),
            false,
          ),
        ),
        [
          @html.div(class="mc-review-link-lines", [
            @html.strong(prod),
            @html.span(class="mc-review-card-trail", sub),
          ]),
          @html.span("›"),
        ],
      ),
    )
  }
  @html.aside(class="mc-review-detail-card", children)
}

///|
fn independence_card(ind : @app.ReviewIndependenceSummary) -> @html.Html {
  let cond_rows : Array[@html.Html] = []
  for c in ind.conditions {
    let ev_part = match c.evidence_ref {
      Some(ev) => " (\{ev})"
      None => ""
    }
    cond_rows.push(
      @html.li(class="mc-review-cond-row", [
        @html.span(class=independence_badge_class(c.status), c.status.label()),
        @html.span(
          class="mc-review-cond-text",
          "\{c.condition}: \{c.detail}\{ev_part}",
        ),
      ]),
    )
  }
  let head_children : Array[@html.Html] = [
    @html.strong("Independence"),
    @html.span(class=independence_badge_class(ind.status), ind.status.label()),
  ]
  if ind.policy_enforced {
    head_children.push(
      @html.span(class="mc-review-policy-pill", "Policy floor"),
    )
  }
  @html.div(
    class="mc-review-ind-card",
    attrs=@html.Attrs::build().data_set(
      "independence-status",
      ind.status.label(),
    ),
    [
      @html.div(class="mc-review-ind-head", head_children),
      @html.p(class="mc-review-card-trail", ind.required_tier_label),
      @html.p(class="mc-review-ind-summary", ind.summary),
      if cond_rows.is_empty() {
        @html.nothing
      } else {
        @html.ul(class="mc-review-cond-list", cond_rows)
      },
    ],
  )
}

///|
fn decision_history_section(req : @app.ReviewRequestSummary) -> @html.Html {
  let rows : Array[@html.Html] = []
  for d in req.decisions {
    let rev_note = if d.is_historical {
      "Historical · Does not fulfill \{req.revision}"
    } else {
      "Active revision \{d.artifact_revision}"
    }
    let deleg = match d.delegation_id {
      Some(did) => " (delegated via \{did} for \{d.represented_principal})"
      None => ""
    }
    rows.push(
      @html.li(
        class=if d.is_historical {
          "mc-review-history-item mc-review-history-stale"
        } else {
          "mc-review-history-item"
        },
        attrs=@html.Attrs::build()
          .data_set("decision-revision", d.artifact_revision)
          .data_set("decision-historical", d.is_historical.to_string()),
        [
          @html.div(class="mc-review-history-top", [
            @html.strong(
              "\{d.actor_display_name} · \{d.response_kind.label()}",
            ),
            @html.span(class="mc-review-history-badge", rev_note),
          ]),
          @html.div(
            class="mc-review-card-trail",
            "Revision \{d.artifact_revision}\{deleg} · \{d.independence_status.label()} · source: \{d.trusted_writer_source}",
          ),
          if !d.note.is_empty() {
            @html.p(class="mc-review-history-note", d.note)
          } else {
            @html.nothing
          },
        ],
      ),
    )
  }
  @html.section(class="mc-review-section", [
    @html.h3(class="mc-today-panel-title", "Decision history"),
    if rows.is_empty() {
      @html.p(class="mc-today-muted", "No decisions recorded yet.")
    } else {
      @html.ul(class="mc-review-history-list", rows)
    },
  ])
}

///|
fn approval_comparison_view(
  facts : @state.HomeReviewsFacts,
  entry : @state.HomeReviewEntry,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let req = entry.request
  let prev_label = match req.previous_revision_label {
    Some(lbl) => "Previous revision (\{lbl})"
    None => "Previous revision"
  }
  let left_items : Array[@html.Html] = [
    @html.p(class="mc-review-question", req.question),
    @html.section(class="mc-review-section", [
      @html.h3(class="mc-review-diff-heading", prev_label),
      @html.div(
        class="mc-review-diff-box mc-review-diff-prev",
        if req.previous_revision_summary.is_empty() {
          "No previous revision summary."
        } else {
          req.previous_revision_summary
        },
      ),
    ]),
    @html.section(class="mc-review-section", [
      @html.h3(
        class="mc-review-diff-heading",
        "\{req.revision} · Requested change",
      ),
      @html.div(
        class="mc-review-diff-box mc-review-diff-next",
        if req.requested_change_summary.is_empty() {
          "No requested change summary."
        } else {
          req.requested_change_summary
        },
      ),
    ]),
  ]
  if req.linked_capability is Some(cap) {
    left_items.push(
      @html.button(
        type_="button",
        class="mc-review-link-card",
        on_click=emit(
          ReviewOpenLinkedProduct(
            entry.project.id,
            entry.workspace_id,
            cap,
            true,
          ),
        ),
        [
          @html.div(class="mc-review-link-lines", [
            @html.strong(cap),
            @html.span(class="mc-review-card-trail", "Capability"),
          ]),
          @html.span("›"),
        ],
      ),
    )
  }
  if req.linked_component is Some(comp) {
    left_items.push(
      @html.button(
        type_="button",
        class="mc-review-link-card",
        on_click=emit(
          ReviewOpenLinkedProduct(
            entry.project.id,
            entry.workspace_id,
            comp,
            false,
          ),
        ),
        [
          @html.div(class="mc-review-link-lines", [
            @html.strong(comp),
            @html.span(class="mc-review-card-trail", "Component"),
          ]),
          @html.span("›"),
        ],
      ),
    )
  }
  left_items.push(decision_history_section(req))

  let is_submitting = facts.submit_state is Submitting(_, _)
  let buttons_disabled = !req.can_respond || is_submitting
  let action_buttons : Array[@html.Html] = match req.raci_role {
    Accountable =>
      [
        @rui.button(
          class="mc-review-primary-cta",
          disabled=buttons_disabled,
          attrs=@html.Attrs::build().data_set("review-submit", "Approve"),
          on_click=emit(
            ReviewResponseSubmitted(
              entry.project.id,
              entry.workspace_id,
              req.id,
              req.revision,
              Approve,
            ),
          ),
          "Approve ✓",
        ),
        @rui.button(
          variant=Outline,
          class="mc-review-secondary-cta",
          disabled=buttons_disabled,
          attrs=@html.Attrs::build().data_set(
            "review-submit", "ReturnForRevision",
          ),
          on_click=emit(
            ReviewResponseSubmitted(
              entry.project.id,
              entry.workspace_id,
              req.id,
              req.revision,
              ReturnForRevision,
            ),
          ),
          "Return for revision",
        ),
      ]
    Responsible =>
      [
        @rui.button(
          class="mc-review-primary-cta",
          disabled=buttons_disabled,
          attrs=@html.Attrs::build().data_set("review-submit", "Approve"),
          on_click=emit(
            ReviewResponseSubmitted(
              entry.project.id,
              entry.workspace_id,
              req.id,
              req.revision,
              Approve,
            ),
          ),
          "Approve ✓",
        ),
        @rui.button(
          variant=Outline,
          class="mc-review-secondary-cta",
          disabled=buttons_disabled,
          attrs=@html.Attrs::build().data_set("review-submit", "RequestChanges"),
          on_click=emit(
            ReviewResponseSubmitted(
              entry.project.id,
              entry.workspace_id,
              req.id,
              req.revision,
              RequestChanges,
            ),
          ),
          "Request changes",
        ),
      ]
    Consulted =>
      [
        @rui.button(
          class="mc-review-primary-cta",
          disabled=buttons_disabled,
          attrs=@html.Attrs::build().data_set("review-submit", "Advise"),
          on_click=emit(
            ReviewResponseSubmitted(
              entry.project.id,
              entry.workspace_id,
              req.id,
              req.revision,
              Advise,
            ),
          ),
          "Send advice",
        ),
      ]
    Informed => []
  }

  let feedback_banner : @html.Html = match facts.submit_state {
    SubmitIdle => @html.nothing
    Submitting(_, kind) =>
      @html.div(
        class="mc-today-note",
        attrs=@html.Attrs::build().role("status"),
        "Submitting \{kind.label()} on \{req.revision}…",
      )
    Submitted(kind_label, rev) =>
      @html.div(
        class="mc-review-success-banner",
        attrs=@html.Attrs::build().role("status"),
        "Recorded \{kind_label} on revision \{rev}.",
      )
    StaleRevisionNotice(expected~, received~) =>
      @html.div(
        class="mc-today-note mc-today-note-bad",
        attrs=@html.Attrs::build()
          .role("alert")
          .data_set("stale-revision-alert", "true"),
        "Revision changed from \{received} to \{expected}. Your draft note was preserved — review the updated \{expected} change and submit again to confirm.",
      )
    SubmitError(reason) =>
      @html.div(
        class="mc-today-note mc-today-note-bad",
        attrs=@html.Attrs::build().role("alert"),
        reason,
      )
  }

  let right_items : Array[@html.Html] = [
    @html.div(class="mc-review-detail-head", [
      @html.span(class=action_badge_class(req.raci_role), req.raci_role.label()),
      @html.span(
        class="mc-review-artifact-rev",
        "\{req.artifact_id} · \{req.revision}",
      ),
    ]),
    @html.h2(class="mc-review-detail-title", "Your response"),
    @html.p(class="mc-review-card-trail", req.workflow_trail),
    @html.p(class="mc-review-requester", requester_prompt_line(req)),
    @html.p(class="mc-review-card-source", req.assignment_source),
    @html.p(class="mc-review-reason", req.authority_statement),
    assignment_details_disclosure(req, facts.details_expanded, emit),
    independence_card(req.independence),
  ]
  if !req.progress_effect.is_empty() {
    right_items.push(
      @html.div(class="mc-review-progress-callout", req.progress_effect),
    )
  }
  right_items.push(feedback_banner)
  right_items.push(
    @html.label(class="mc-review-note-label", [
      @html.span("Response note"),
      @html.textarea(
        class="mc-review-note-input",
        rows=3,
        placeholder="Add rationale or conditions for your response…",
        value=facts.draft_note,
        attrs=@html.Attrs::build().data_set("review-note-input", req.id),
        on_input=text => emit(ReviewDraftChanged(text)),
        @html.nothing,
      ),
    ]),
  )
  for btn in action_buttons {
    right_items.push(btn)
  }
  if req.cannot_respond_reason is Some(reason) {
    right_items.push(
      @html.p(
        class="mc-review-disabled-note",
        attrs=@html.Attrs::build().role("status"),
        reason,
      ),
    )
  }

  @html.div(class="mc-reviews-grid mc-approval-grid", [
    @html.div(class="mc-reviews-left", left_items),
    @html.aside(class="mc-review-detail-card", right_items),
  ])
}

///|
/// The `Home / My reviews` view (and its Approval revision-comparison sub-view).
pub fn my_reviews_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let facts = model.home_reviews()
  let body : Array[@html.Html] = [
    reviews_header(model, facts, emit),
    reviews_banners(facts),
  ]
  if facts.waiting &&
    facts.requests.is_empty() &&
    facts.recent_notices.is_empty() {
    body.push(status_line("Loading reviews…"))
  } else if facts.approval_view_open && facts.selected_request is Some(entry) {
    body.push(approval_comparison_view(facts, entry, emit))
  } else {
    body.push(
      @html.div(class="mc-reviews-grid", [
        reviews_list_panel(facts, emit),
        reviews_detail_panel(facts, emit),
      ]),
    )
  }
  @html.div(class="mc-today mc-reviews", body)
}
