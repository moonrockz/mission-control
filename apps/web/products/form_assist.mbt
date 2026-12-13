// Pure Products Studio `Assist form` panel and inline per-field review cards
// (`UI-1`, Task 4.3). Pure — zero `extern "js"`, zero DOM, zero transport.

///|
fn effort_label(effort : @app.AgentEffortDto) -> String {
  match effort {
    Low => "Low"
    Medium => "Medium"
    High => "High"
  }
}

///|
fn parse_effort_opt(raw : String) -> @app.AgentEffortDto? {
  match raw {
    "low" => Some(Low)
    "medium" => Some(Medium)
    "high" => Some(High)
    _ => None
  }
}

///|
fn effort_value(effort : @app.AgentEffortDto?) -> String {
  match effort {
    Some(Low) => "low"
    Some(Medium) => "medium"
    Some(High) => "high"
    None => ""
  }
}

///|
fn field_dom_key(field : @app.ProductFormFieldId) -> String {
  match field {
    Title => "title"
    Description => "description"
    Owner => "owner"
    Version => "version"
    VersioningStrategy => "versioning-strategy"
    Lifecycle => "lifecycle"
    ComponentKind => "component-kind"
    Tags => "tags"
    Repositories => "repositories"
    CharterPreamble => "charter-preamble"
    CharterWhy => "charter-why"
    CharterWho => "charter-who"
    CharterNot => "charter-not"
    CustomAttribute(key~) => "attr-\{key}"
  }
}

///|
/// Renders the `Assist form` toggle button in the Products Studio header.
fn assist_form_header_button(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  if !model.agents.actions.is_empty() &&
    !model.agents.actions.iter().any(a => a.id == "assist-form") {
    return @html.nothing
  }
  let assist = model.products_authoring.assist
  let open = assist.is_open()
  let running = assist.phase
    is (AssistStarting(..)
    | AssistReconcilingStart(..)
    | AssistRunning(..)
    | AssistCancelling(..))
  @html.button(
    id=@state.studio_assist_toggle_id,
    type_="button",
    class=if open {
      "mc-prod-btn mc-prod-assist-btn-active"
    } else {
      "mc-prod-btn"
    },
    attrs=@html.Attrs::build().aria_expanded(
      if open {
        "true"
      } else {
        "false"
      },
    ),
    on_click=emit(FormAssistAction(ToggleAssistPanel)),
    [
      @assets.decorative_icon(Bot, size=Sm),
      @html.text(
        if running {
          "Assist form (running…)"
        } else {
          "Assist form"
        },
      ),
    ],
  )
}

///|
fn find_source_label(
  sources : ReadOnlyArray[@app.ProductFormEvidenceSource],
  id : String,
) -> String {
  for s in sources {
    if s.id == id {
      return s.label
    }
  }
  id
}

///|
fn assist_findings_list(
  findings : ReadOnlyArray[@app.ProductFinding],
) -> @html.Html {
  if findings.is_empty() {
    return @html.nothing
  }
  @html.ul(
    class="mc-assist-findings",
    findings
    .iter()
    .map(f => {
      let sev_cls = match f.severity {
        Error => "mc-pill-bad"
        Warning => "mc-pill-warn"
        Info => "mc-chip-tag"
      }
      @html.li(class="mc-assist-finding-item", [
        @html.span(class=sev_cls, f.rule),
        @html.span(f.message),
      ])
    })
    .collect(),
  )
}

///|
/// Renders the Products Studio `Assist form` control, disclosure, status,
/// sources/omissions summary, placement confirmation, and apply bar.
fn assist_form_panel(
  model : @state.Model,
  draft : @state.ProductStudioDraft,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let assist = model.products_authoring.assist
  if !assist.is_open() {
    return @html.nothing
  }
  let connected = model.connection is Connected
  let has_ws = model.active_workspace_ref() is Some(_)

  let header = @html.div(class="mc-assist-panel-head", [
    @html.div(class="mc-assist-panel-title-group", [
      @assets.decorative_icon(Bot, size=Sm),
      @html.strong("Assist form"),
      @html.span(class="mc-chip-tag", [
        @assets.decorative_icon(Shield, size=Xs),
        @html.text(" Read-only"),
      ]),
    ]),
    match assist.phase {
      AssistStarting(..)
      | AssistReconcilingStart(..)
      | AssistRunning(..)
      | AssistCancelling(..) => @html.nothing
      _ =>
        @html.button(
          id="mc-assist-close",
          type_="button",
          class="mc-prod-btn",
          on_click=emit(FormAssistAction(CloseAssistPanel)),
          "Close",
        )
    },
  ])

  let body : @html.Html = match assist.phase {
    AssistClosed => @html.nothing
    AssistComposing => {
      let disclosure = @html.div(class="mc-assist-disclosure", [
        @html.span(
          "Sends this open form draft, eligible blank or checked fields, and bounded read-only workspace evidence (docs, products, dictionary, intent, mounts) to the selected provider. Zero workspace files are modified. The session list shows only the short mode/identity label (no unsaved create titles or placement paths); the stored session log keeps your prompt, provenance, read-only tool activity/reasoning, and the verified suggestion outcome (including any Title placement impact), not the full form snapshot or workspace evidence packet.",
        ),
      ])

      let provider_controls : @html.Html = if !connected {
        @html.div(
          id=@state.studio_assist_status_id,
          class="mc-prod-banner-err",
          attrs=@html.Attrs::build().role("alert").tabindex(-1),
          "Disconnected from Mission Control. Manual form editing remains available; reconnect to run Assist form.",
        )
      } else if !has_ws {
        @html.div(
          id=@state.studio_assist_status_id,
          class="mc-prod-banner-err",
          attrs=@html.Attrs::build().role("alert").tabindex(-1),
          "Assist form requires a registered workspace. Manual form editing remains available.",
        )
      } else {
        match assist.providers {
          AssistProvidersIdle | AssistProvidersLoading(_) =>
            @html.div(
              class="mc-prod-hint",
              attrs=@html.Attrs::build().role("status"),
              "Checking available read-only agent providers…",
            )
          AssistProvidersFailed(reason) =>
            @html.div(
              id=@state.studio_assist_status_id,
              class="mc-prod-banner-err",
              attrs=@html.Attrs::build().role("alert").tabindex(-1),
              [
                @html.span("Could not load providers: \{reason}"),
                @html.button(
                  type_="button",
                  class="mc-prod-btn",
                  on_click=emit(FormAssistAction(RetryLoadAssistProviders)),
                  "Retry",
                ),
              ],
            )
          AssistProvidersReady(all_providers) => {
            let capable = @state.read_only_capable_providers(all_providers)
            if capable.is_empty() {
              @html.div(
                id=@state.studio_assist_status_id,
                class="mc-prod-banner-err",
                attrs=@html.Attrs::build().role("alert").tabindex(-1),
                "No available agent provider permits ReadOnly execution. Manual form editing remains available.",
              )
            } else {
              let effective = assist.effective_provider()
              let eff_id = effective.map(p => p.id).unwrap_or("")
              let models : Array[@app.AgentModelOptionDto] = match effective {
                Some(p) => p.models
                None => []
              }
              let efforts = assist.efforts()
              let valid_effort = assist.valid_effort()
              let model_options : Array[@html.Html] = [
                @html.option(
                  value="",
                  selected=!assist.custom_model &&
                    assist.selected_model.is_empty(),
                  "Provider default",
                ),
              ]
              for m in models {
                model_options.push(
                  @html.option(
                    value=m.id,
                    selected=!assist.custom_model &&
                      m.id == assist.selected_model,
                    @ui.agent_model_label(m.id),
                  ),
                )
              }
              model_options.push(
                @html.option(
                  value="__custom__",
                  selected=assist.custom_model,
                  "Custom…",
                ),
              )
              @html.div(class="mc-assist-pickers", [
                @html.div(class="mc-prod-field", [
                  @html.label(class="mc-prod-label", "Provider (Read-only)"),
                  @html.div(class="mc-assist-provider-row", [
                    @ui.agent_provider_mark(eff_id),
                    @html.select(
                      id="mc-assist-provider",
                      class="mc-prod-select",
                      attrs=@html.Attrs::build().aria_label(
                        "Provider (Read-only)",
                      ),
                      on_change=v => {
                        emit(FormAssistAction(SelectAssistProvider(v)))
                      },
                      capable
                      .iter()
                      .map(p => {
                        @html.option(
                          value=p.id,
                          selected=p.id == eff_id,
                          p.display_name,
                        )
                      })
                      .collect(),
                    ),
                  ]),
                ]),
                @html.div(class="mc-prod-field", [
                  @html.label(class="mc-prod-label", "Model"),
                  if models.is_empty() {
                    @html.input(
                      id="mc-assist-model",
                      class="mc-prod-input",
                      value=assist.selected_model,
                      placeholder="Provider default",
                      attrs=@html.Attrs::build().aria_label("Model"),
                      on_input=v => emit(FormAssistAction(SetAssistModel(v))),
                    )
                  } else {
                    @html.div(class="mc-assist-model-group", [
                      @html.select(
                        id="mc-assist-model",
                        class="mc-prod-select",
                        attrs=@html.Attrs::build().aria_label("Model"),
                        on_change=v => {
                          if v == "__custom__" {
                            emit(FormAssistAction(ChooseAssistModel("", true)))
                          } else {
                            emit(FormAssistAction(ChooseAssistModel(v, false)))
                          }
                        },
                        model_options,
                      ),
                      if assist.custom_model {
                        @html.input(
                          id="mc-assist-custom-model",
                          class="mc-prod-input",
                          value=assist.selected_model,
                          placeholder="Custom model ID",
                          attrs=@html.Attrs::build().aria_label(
                            "Custom model ID",
                          ),
                          on_input=v => {
                            emit(FormAssistAction(SetAssistModel(v)))
                          },
                        )
                      } else {
                        @html.nothing
                      },
                    ])
                  },
                ]),
                if !efforts.is_empty() {
                  @html.div(class="mc-prod-field", [
                    @html.label(class="mc-prod-label", "Effort"),
                    @html.select(
                      id="mc-assist-effort",
                      class="mc-prod-select",
                      attrs=@html.Attrs::build().aria_label("Effort"),
                      on_change=v => {
                        emit(
                          FormAssistAction(
                            SelectAssistEffort(parse_effort_opt(v)),
                          ),
                        )
                      },
                      [
                        @html.option(
                          value="",
                          selected=valid_effort is None,
                          "Default",
                        ),
                        ..efforts
                        .iter()
                        .map(ef => {
                          @html.option(
                            value=effort_value(Some(ef)),
                            selected=valid_effort == Some(ef),
                            effort_label(ef),
                          )
                        })
                        .collect(),
                      ],
                    ),
                  ])
                } else {
                  @html.nothing
                },
              ])
            }
          }
        }
      }

      let blanks = @state.draft_blank_eligible_fields(draft)
      let locked = @state.draft_replaceable_locked_fields(draft)
      let has_complex_attrs = draft.attributes.iter().any(a => !a.is_scalar)

      let eligibility_block = @html.div(class="mc-assist-eligibility", [
        @html.div(class="mc-prod-hint", [
          @html.strong("Blank fields included automatically: "),
          @html.text(
            if blanks.is_empty() {
              "None (select populated fields below to request replacements)."
            } else {
              blanks
              .iter()
              .map(@state.form_assist_field_label)
              .collect()
              .join(", ")
            },
          ),
        ]),
        if !locked.is_empty() {
          @html.div(class="mc-assist-locked-group", [
            @html.span(
              class="mc-prod-label",
              "Populated fields (protected by default — check any field you want replaced):",
            ),
            @html.div(
              class="mc-assist-checkbox-list",
              locked
              .iter()
              .map(field => {
                let checked = assist.requested_fields
                  .iter()
                  .any(f => f == field)
                @html.label(
                  class="mc-assist-field-toggle",
                  attrs=@html.Attrs::build().data_set(
                    "assist-replace-field",
                    field_dom_key(field),
                  ),
                  [
                    @html.input(input_type=Checkbox, checked~, on_change=_ => {
                      emit(FormAssistAction(ToggleRequestedField(field)))
                    }),
                    @html.text(@state.form_assist_field_label(field)),
                  ],
                )
              })
              .collect(),
            ),
            if has_complex_attrs {
              @html.span(
                class="mc-prod-hint",
                "Structured/complex custom attributes always stay protected and are never overwritten.",
              )
            } else {
              @html.nothing
            },
          ])
        } else {
          @html.nothing
        },
      ])

      let issues_block : @html.Html = if assist.capture_issues.is_empty() {
        @html.nothing
      } else {
        @html.div(
          id=@state.studio_assist_issues_id,
          class="mc-prod-banner-err",
          attrs=@html.Attrs::build().role("alert").tabindex(-1),
          assist.capture_issues
          .iter()
          .map(i => @html.div("• \{i.message}"))
          .collect(),
        )
      }

      let can_submit = assist.can_submit(model, draft)

      @html.div(class="mc-assist-compose-body", [
        disclosure,
        provider_controls,
        @html.div(class="mc-prod-field", [
          @html.label(
            class="mc-prod-label",
            "Optional guidance for Assist form",
          ),
          @html.input(
            id=@state.studio_assist_prompt_id,
            class="mc-prod-input",
            value=assist.prompt,
            placeholder="e.g. Focus on architecture docs and service ownership",
            attrs=@html.Attrs::build()
              .aria_label("Optional guidance for Assist form")
              .on_keydown(event => {
                guard can_submit &&
                  event.key() == "Enter" &&
                  !event.shift_key() &&
                  !event.alt_key() &&
                  !event.is_composing() else {
                  @cmd.none
                }
                event.prevent_default()
                if event.repeat() {
                  @cmd.none
                } else {
                  emit(FormAssistAction(SubmitAssistForm))
                }
              }),
            on_input=v => emit(FormAssistAction(SetAssistPrompt(v))),
          ),
        ]),
        eligibility_block,
        issues_block,
        @html.div(class="mc-assist-actions", [
          @html.button(
            id=@state.studio_assist_submit_id,
            type_="button",
            class="mc-prod-btn mc-prod-btn-primary",
            title="Run Assist form (Enter, Ctrl+Enter or Cmd+Enter)",
            disabled=!can_submit,
            on_click=if can_submit {
              emit(FormAssistAction(SubmitAssistForm))
            } else {
              @cmd.none
            },
            [
              @assets.decorative_icon(Bot, size=Sm),
              @html.text("Run Assist form"),
            ],
          ),
        ]),
      ])
    }
    AssistStarting(..)
    | AssistReconcilingStart(..)
    | AssistRunning(..)
    | AssistCancelling(..) => {
      let status_text = match assist.phase {
        AssistStarting(..) => "Starting read-only Assist form turn…"
        AssistReconcilingStart(..) =>
          "Connection dropped before start completed; reconciling safely on reconnect…"
        AssistRunning(..) =>
          "Collecting workspace evidence and verifying grounded field suggestions…"
        AssistCancelling(..) => "Cancelling Assist form turn…"
        _ => ""
      }
      let can_cancel = !(assist.phase is AssistCancelling(..))
      @html.div(
        id=@state.studio_assist_status_id,
        class="mc-assist-running",
        attrs=@html.Attrs::build()
          .role("status")
          .aria_live("polite")
          .tabindex(-1),
        [
          @html.span(status_text),
          @html.button(
            id="mc-assist-cancel",
            type_="button",
            class="mc-prod-btn",
            disabled=!can_cancel,
            on_click=emit(FormAssistAction(CancelAssistForm)),
            [
              @assets.decorative_icon(Square, size=Xs),
              @html.text(if can_cancel { "Cancel" } else { "Cancelling…" }),
            ],
          ),
        ],
      )
    }
    AssistReviewing(
      outcome~,
      suggestions~,
      findings~,
      placement_impact~,
      selected_fields~,
      placement_confirmed~,
      sources_expanded~,
      preview_state~,
      ..
    ) => {
      let selected_count = selected_fields.length()
      let total_count = suggestions.length()
      let needs_placement_confirm = @state.subset_requires_placement_confirmation(
        selected_fields, placement_impact,
      )
      let preview_busy = preview_state is SubsetPreviewPending(..)
      let can_apply = selected_count > 0 &&
        !preview_busy &&
        (!needs_placement_confirm || placement_confirmed)

      let placement_banner : @html.Html = match placement_impact {
        Some(pi) if needs_placement_confirm =>
          @html.div(
            class="mc-assist-placement-banner",
            attrs=@html.Attrs::build()
              .role("region")
              .aria_label("Destination placement change"),
            [
              @html.div(class="mc-assist-placement-copy", [
                @html.strong("Title suggestion changes create destination: "),
                @html.span(
                  class="mc-prod-mono",
                  "\{pi.original_bundle_dir}:\{pi.original_document_path}",
                ),
                @html.text(" → "),
                @html.span(
                  class="mc-prod-mono",
                  "\{pi.proposed_bundle_dir}:\{pi.proposed_document_path}",
                ),
                if pi.original_bootstrap_bundle != pi.proposed_bootstrap_bundle {
                  @html.text(
                    if pi.proposed_bootstrap_bundle {
                      " (will scaffold new bundle)"
                    } else {
                      " (uses existing bundle)"
                    },
                  )
                } else {
                  @html.nothing
                },
              ]),
              @html.label(class="mc-assist-field-toggle", [
                @html.input(
                  id=@state.studio_assist_confirm_placement_id,
                  input_type=Checkbox,
                  checked=placement_confirmed,
                  attrs=if preview_busy {
                    @html.Attrs::build().attribute("disabled", "")
                  } else {
                    @html.Attrs::build()
                  },
                  on_change=_ => {
                    emit(FormAssistAction(TogglePlacementConfirmed))
                  },
                ),
                @html.text("Confirm destination placement change"),
              ]),
            ],
          )
        _ => @html.nothing
      }

      let preview_feedback : @html.Html = match preview_state {
        SubsetPreviewIdle => @html.nothing
        SubsetPreviewPending(..) =>
          @html.div(
            class="mc-prod-hint",
            attrs=@html.Attrs::build().role("status").aria_live("polite"),
            "Verifying selected fields against ProductProfile…",
          )
        SubsetPreviewFailed(message~, findings=sub_findings) =>
          @html.div(
            id=@state.studio_assist_preview_error_id,
            class="mc-prod-banner-err",
            attrs=@html.Attrs::build().role("alert").tabindex(-1),
            [@html.div(message), assist_findings_list(sub_findings)],
          )
      }

      let sources_disclosure = @html.div(class="mc-assist-sources", [
        @html.button(
          type_="button",
          class="mc-prod-btn",
          attrs=@html.Attrs::build().aria_expanded(
            if sources_expanded {
              "true"
            } else {
              "false"
            },
          ),
          on_click=emit(FormAssistAction(ToggleAssistSources)),
          [
            @assets.decorative_icon(
              if sources_expanded {
                ChevronDown
              } else {
                ChevronRight
              },
              size=Xs,
            ),
            @html.text(
              "Sources (\{outcome.sources.length()}) & omissions (\{outcome.omissions.length()})",
            ),
          ],
        ),
        if sources_expanded {
          @html.div(class="mc-assist-sources-body", [
            if !outcome.sources.is_empty() {
              @html.ul(
                class="mc-assist-source-list",
                outcome.sources
                .iter()
                .map(src => {
                  @html.li([
                    @html.span(class="mc-prod-mono", src.id),
                    @html.text(" — \{src.label} (\{src.category})"),
                    if src.excerpt_truncated {
                      @html.span(class="mc-chip-tag", " truncated")
                    } else {
                      @html.nothing
                    },
                  ])
                })
                .collect(),
              )
            } else {
              @html.span(class="mc-prod-hint", "No workspace evidence sources.")
            },
            if !outcome.omissions.is_empty() {
              @html.div(class="mc-assist-omissions", [
                @html.strong("Omissions:"),
                @html.ul(
                  outcome.omissions
                  .iter()
                  .map(o => {
                    @html.li("\{o.category} (\{o.omitted_count}): \{o.reason}")
                  })
                  .collect(),
                ),
              ])
            } else {
              @html.nothing
            },
          ])
        } else {
          @html.nothing
        },
      ])

      @html.div(class="mc-assist-review-bar", [
        @html.div(
          id=@state.studio_assist_status_id,
          class="mc-assist-review-summary",
          attrs=@html.Attrs::build()
            .role("status")
            .aria_live("polite")
            .tabindex(-1),
          [
            @html.span(
              "\{total_count} verified suggestion(s) ready — \{selected_count} selected. Review inline suggestions below, then apply to your unsaved draft (nothing is saved to disk until you choose Save).",
            ),
          ],
        ),
        assist_findings_list(findings),
        placement_banner,
        preview_feedback,
        @html.div(class="mc-assist-actions", [
          @html.button(
            id=@state.studio_assist_apply_id,
            type_="button",
            class="mc-prod-btn mc-prod-btn-primary",
            disabled=!can_apply,
            on_click=emit(FormAssistAction(ApplySelectedSuggestions)),
            [
              @assets.decorative_icon(Check, size=Sm),
              @html.text(
                if preview_busy {
                  "Verifying selection…"
                } else {
                  "Apply selected (\{selected_count}) to draft"
                },
              ),
            ],
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            disabled=preview_busy,
            on_click=emit(FormAssistAction(SelectAllSuggestions)),
            "Select all",
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            disabled=preview_busy,
            on_click=emit(FormAssistAction(ClearSelectedSuggestions)),
            "Clear selection",
          ),
          @html.button(
            type_="button",
            class="mc-prod-btn",
            disabled=preview_busy,
            on_click=emit(FormAssistAction(ResetAssistToCompose)),
            "Start again",
          ),
        ]),
        sources_disclosure,
      ])
    }
    AssistTerminalNotice(kind~, message~, findings~, missing_fields~, ..) => {
      let is_error = kind is (NoticeRefused | NoticeFailed | NoticeMissingInput)
      let cls = match kind {
        NoticeMerged => "mc-assist-notice mc-assist-notice-good"
        NoticeRefused | NoticeFailed | NoticeMissingInput =>
          "mc-prod-banner-err"
        NoticeNoSuggestions | NoticeCancelled | NoticeSuperseded =>
          "mc-assist-notice"
      }
      @html.div(
        id=@state.studio_assist_status_id,
        class=cls,
        attrs=@html.Attrs::build()
          .role(if is_error { "alert" } else { "status" })
          .aria_live("polite")
          .tabindex(-1),
        [
          @html.div(message),
          if !missing_fields.is_empty() {
            @html.div(
              class="mc-prod-hint",
              "Missing required input: " +
              missing_fields
              .iter()
              .map(@state.form_assist_field_label)
              .collect()
              .join(", "),
            )
          } else {
            @html.nothing
          },
          assist_findings_list(findings),
          @html.div(class="mc-assist-actions", [
            @html.button(
              id="mc-assist-start-again",
              type_="button",
              class="mc-prod-btn",
              on_click=emit(FormAssistAction(ResetAssistToCompose)),
              "Start again",
            ),
          ]),
        ],
      )
    }
  }

  @html.section(
    id="mc-studio-assist-panel",
    class="mc-assist-panel",
    attrs=@html.Attrs::build().aria_label("Assist form"),
    [header, body],
  )
}

///|
/// Renders an inline per-field suggestion card directly below `field` inside
/// Products Studio when `AssistReviewing` contains a non-dismissed suggestion
/// for `field` (`UI-1`, Task 4.3).
fn inline_field_suggestion_card(
  model : @state.Model,
  draft : @state.ProductStudioDraft,
  field : @app.ProductFormFieldId,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  guard model.products_authoring.assist.phase
    is AssistReviewing(
      outcome~,
      suggestions~,
      selected_fields~,
      dismissed_fields~,
      preview_state~,
      ..
    ) else {
    return @html.nothing
  }
  if dismissed_fields.iter().any(f => f == field) {
    return @html.nothing
  }
  guard suggestions.iter().find_first(s => s.field == field) is Some(suggestion) else {
    return @html.nothing
  }
  let selected = selected_fields.iter().any(f => f == field)
  let busy = preview_state is SubsetPreviewPending(..)
  let current_text = @state.draft_current_field_display(draft, field)
  let proposed_text = @state.format_form_assist_field_value(suggestion.value)
  let dom_key = field_dom_key(field)

  @html.div(
    class=if selected {
      "mc-assist-inline-card mc-assist-inline-card-selected"
    } else {
      "mc-assist-inline-card"
    },
    attrs=@html.Attrs::build()
      .data_set("assist-suggestion-field", dom_key)
      .role("group")
      .aria_label("Suggested \{@state.form_assist_field_label(field)}"),
    [
      @html.div(class="mc-assist-inline-head", [
        @html.label(class="mc-assist-field-toggle", [
          @html.input(
            id="mc-assist-select-\{dom_key}",
            input_type=Checkbox,
            checked=selected,
            attrs=@html.Attrs::build().disabled(busy),
            on_change=_ => {
              emit(FormAssistAction(ToggleSuggestionSelected(field)))
            },
          ),
          @html.strong("Include suggestion"),
        ]),
        @html.div(class="mc-assist-inline-badges", [
          if suggestion.grounded {
            @html.span(
              class="mc-pill-good",
              suggestion.source_ids
              .iter()
              .map(id => find_source_label(outcome.sources, id))
              .collect()
              .join(", "),
            )
          } else {
            @html.span(class="mc-pill-warn", "Ungrounded")
          },
          @html.button(
            id="mc-assist-dismiss-\{dom_key}",
            type_="button",
            class="mc-prod-btn",
            disabled=busy,
            on_click=emit(FormAssistAction(DismissSuggestion(field))),
            "Dismiss",
          ),
        ]),
      ]),
      @html.div(class="mc-assist-inline-diff", [
        match current_text {
          Some(cur) =>
            @html.div(class="mc-assist-diff-row", [
              @html.span(class="mc-assist-diff-label", "Current:"),
              @html.span(class="mc-assist-diff-old", cur),
            ])
          None =>
            @html.div(class="mc-assist-diff-row", [
              @html.span(class="mc-assist-diff-label", "Current:"),
              @html.span(class="mc-prod-hint", "(blank)"),
            ])
        },
        @html.div(class="mc-assist-diff-row", [
          @html.span(class="mc-assist-diff-label", "Proposed:"),
          @html.span(class="mc-assist-diff-new", proposed_text),
        ]),
      ]),
      if !suggestion.rationale.trim().is_empty() {
        @html.div(class="mc-prod-hint", suggestion.rationale)
      } else {
        @html.nothing
      },
    ],
  )
}
