// Layer-4 AI Agent Sessions composer: provider availability picker, action +
// bound target chip, `effective_allowed_mutations` policy selector (never
// `declared_capabilities`), optional model override, prompt input, and safe
// idempotent `client_request_id` retry banner (`UI-1`).

///|
fn provider_availability_label(
  avail : @app.AgentProviderAvailabilityDto,
) -> (String, Bool) {
  match avail {
    Available(version~) => ("Available (\{version})", true)
    NotFound => ("Not installed", false)
    Disabled => ("Disabled", false)
    Unusable(reason~) => ("Unavailable: \{reason}", false)
  }
}

///|
fn policy_description(policy : @app.AgentMutationPolicyDto) -> String {
  match policy {
    ReadOnly =>
      "Reads workspace context and returns a verified proposal diff. Never writes files without explicit apply."
    WorkspaceWrite =>
      "Allows direct edits inside the active workspace with post-turn verification."
    IsolatedWorktree =>
      "Runs edits inside a dedicated Git worktree branch with post-turn verification."
  }
}

///|
fn target_summary_text(
  target : @app.AgentActionTargetDto?,
  label : String?,
) -> String? {
  match target {
    Some(DocumentPath(path~, ..)) => Some("Document: \{path}")
    Some(ResourceTarget(resource_id~, ..)) =>
      match (resource_id.has_prefix("milestone:"), label) {
        (true, Some(title)) => Some("Milestone: \{title}")
        _ =>
          match (resource_id.has_prefix("ledger-repair:"), label) {
            (true, Some(title)) => Some(title)
            _ => Some("Resource: \{resource_id}")
          }
      }
    Some(PartRange(path~, part_id~, ..)) => Some("Part: \{path} (§\{part_id})")
    Some(
      FindingRef(
        document_path~,
        rule_id~,
        part_id_or_ordinal~,
        occurrence_index~,
        ..
      ),
    ) =>
      Some(
        "Finding: \{rule_id} in \{document_path} (\{part_id_or_ordinal}#\{occurrence_index})",
      )
    Some(DictionaryTarget(graph_id=Some(g), ..)) =>
      Some("Data Dictionary (\{g})")
    Some(DictionaryTarget(graph_id=None, ..)) => Some("Data Dictionary")
    Some(RulePackTarget(pack_path~, ..)) => Some("Rule pack: \{pack_path}")
    Some(ProductForm(form)) =>
      match label {
        Some(_) => label
        None => Some("Product form: \{form.form_id}")
      }
    Some(WorkspaceTarget(_)) => label
    None => label
  }
}

///|
fn provider_name(id : String) -> String {
  @ui.agent_provider_name(id)
}

///|
fn provider_mark(id : String) -> @html.Html {
  @ui.agent_provider_mark(id)
}

///|
fn effort_label(level : @app.AgentEffortDto) -> String {
  match level {
    Low => "Low"
    Medium => "Medium"
    High => "High"
  }
}

///|
fn agent_model_label(id : String) -> String {
  @ui.agent_model_label(id)
}

///|
/// Shared by a new session and each follow-up. Native selects keep keyboard and mobile behavior.
fn prompt_box(
  agents : @state.AgentsState,
  draft : @state.AgentComposerDraft,
  emit : @cmd.Emit[@state.Msg],
  target~ : @html.Html,
  session~ : String?,
  can_send~ : Bool,
) -> @html.Html {
  let enabled = agents.submit is SubmitIdle
  let id = draft.provider_id.unwrap_or("")
  let provider = agents.provider_by_id(id)
  let options : Array[@html.Html] = [
    @html.option(
      value="",
      selected=draft.model.is_empty() && !draft.custom_model,
      "Default",
    ),
  ]
  if provider is Some(p) {
    for model in p.models {
      options.push(
        @html.option(
          value=model.id,
          selected=!draft.custom_model && draft.model == model.id,
          agent_model_label(model.id),
        ),
      )
    }
  }
  options.push(
    @html.option(value="__custom__", selected=draft.custom_model, "Custom…"),
  )
  let levels = agents.efforts(draft)
  let selected = agents.valid_effort(draft)
  let effort_options = [
    @html.option(value="", selected=selected is None, "Auto"),
  ]
  for level in levels {
    effort_options.push(
      @html.option(
        value=effort_label(level),
        selected=selected == Some(level),
        effort_label(level),
      ),
    )
  }
  let is_start = session is None
  let label = if is_start { "Start session" } else { "Send follow-up" }
  let label = label +
    " (Enter, Ctrl+Enter or Cmd+Enter · Shift+Enter for a new line)"
  let send = enabled &&
    can_send &&
    (!draft.custom_model || !draft.model.trim().is_empty())
  let submit = if send {
    match session {
      None => emit(@state.AgentStartSubmitted)
      Some(sid) => emit(@state.AgentTurnSubmitted(sid))
    }
  } else {
    @cmd.none
  }
  let hint = "Auto uses the agent default. This model has no advertised effort levels."
  @html.div(class="mc-agent-prompt-box", [
    target,
    @html.textarea(
      id=@state.agent_composer_prompt_id,
      class="mc-agent-textarea",
      rows=if is_start { 4 } else { 3 },
      value=if is_start { draft.prompt } else { agents.follow_up_prompt },
      placeholder=if is_start {
        "Describe what the agent should inspect or author…"
      } else {
        "Ask a follow-up…"
      },
      attrs=@ui.enabled_attrs(enabled)
        .aria_label(if is_start { "Prompt" } else { "Follow-up prompt" })
        .on_keydown(event => {
          guard send &&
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
            submit
          }
        }),
      on_input=v => {
        emit(
          if is_start {
            @state.AgentComposerPromptTyped(v)
          } else {
            @state.AgentFollowUpPromptTyped(v)
          },
        )
      },
      @html.nothing,
    ),
    if draft.custom_model {
      @html.input(
        class="mc-agent-input",
        value=draft.model,
        placeholder="Custom model ID",
        attrs=@ui.enabled_attrs(enabled).aria_label("Custom model ID"),
        on_input=v => emit(@state.AgentComposerModelTyped(v)),
      )
    } else {
      @html.nothing
    },
    if agents.agent_menu && is_start {
      @html.div(
        id="agent-provider-list",
        class="mc-agent-choices",
        attrs=@html.Attrs::build()
          .tabindex(-1)
          .role("group")
          .aria_label("Available agents"),
        agents.providers
        .iter()
        .map(p => {
          let (description, available) = provider_availability_label(
            p.availability,
          )
          @html.button(
            class="mc-agent-choice",
            attrs=@ui.enabled_attrs(available && enabled)
              .data_set("provider-id", p.id)
              .aria_pressed((p.id == id).to_string()),
            on_click=if available && enabled {
              emit(@state.AgentComposerProviderSelected(p.id))
            } else {
              @cmd.none
            },
            [
              provider_mark(p.id),
              @html.span(class="mc-agent-muted", description),
            ],
          )
        })
        .collect(),
      )
    } else {
      @html.nothing
    },
    @html.div(class="mc-agent-toolbar", [
      if is_start {
        @html.button(
          id="agent-provider",
          class="mc-agent-plain",
          attrs=@ui.enabled_attrs(enabled && !agents.providers.is_empty())
            .aria_label("Agent, " + provider_name(id))
            .aria_expanded(agents.agent_menu.to_string()),
          on_click=emit(@state.AgentMenuChanged(!agents.agent_menu)),
          [provider_mark(id), @assets.decorative_icon(ChevronDown, size=Xs)],
        )
      } else {
        provider_mark(id)
      },
      @html.select(
        class="mc-agent-compact",
        title="Model",
        attrs=@ui.enabled_attrs(enabled).aria_label("Model"),
        on_change=@cmd.Emit(value => {
          if value == "__custom__" {
            emit(@state.AgentModelChosen("", true))
          } else {
            emit(@state.AgentModelChosen(value, false))
          }
        }),
        options,
      ),
      @html.label(
        class="mc-agent-plain",
        title=if levels.is_empty() { hint } else { "Reasoning effort" },
        [
          @assets.decorative_icon(Gauge, size=Md),
          @html.select(
            class="mc-agent-compact",
            attrs=@ui.enabled_attrs(enabled && !levels.is_empty())
              .aria_label("Effort")
              .attribute(
                "aria-description",
                if levels.is_empty() {
                  hint
                } else {
                  "Reasoning effort"
                },
              ),
            on_change=@cmd.Emit(value => {
              emit(
                @state.AgentEffortChosen(
                  levels
                  .iter()
                  .find_first(level => effort_label(level) == value),
                ),
              )
            }),
            effort_options,
          ),
        ],
      ),
      @rui.button(
        variant=Default,
        size=IconSm,
        title=label,
        style=["margin-left:auto;flex:none"],
        attrs=@ui.enabled_attrs(send)
          .aria_label(label)
          .data_set("agent-submit", if is_start { "start" } else { "turn" }),
        on_click=submit,
        @assets.decorative_icon(ArrowUp),
      ),
    ]),
    if levels.is_empty() && !draft.model.is_empty() {
      @html.span(class="mc-agent-field-hint", hint)
    } else {
      @html.nothing
    },
  ])
}

///|
fn composer_view(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let agents = model.agents
  let draft = agents.composer
  let connected = model.connection is Connected
  let has_ws = model.active_agent_workspace_id() is Some(_)
  let effective_policies = agents.effective_policies_for(draft.provider_id)
  let selected_provider_ready = match
    draft.provider_id.bind(id => agents.provider_by_id(id)) {
    Some(p) => p.availability is Available(..)
    None => false
  }
  let submit_locked = agents.submit
    is (Submitting(..) | PendingReconciliation(..) | ReconciledMissing(..))
  let target_error = model.composer_target_validation_error()
  let can_submit = connected &&
    has_ws &&
    selected_provider_ready &&
    effective_policies.contains(draft.mutation_policy) &&
    agents.replacement is None &&
    !submit_locked &&
    target_error is None &&
    !draft.prompt.trim().is_empty()
  // Action choices backed by closed `AgentAuthoringAction`.
  let action_choices : Array[(@state.AgentAuthoringAction, String)] = {
    let items : Array[(@state.AgentAuthoringAction, String)] = []
    if !agents.actions.is_empty() {
      for desc in agents.actions {
        if @state.AgentAuthoringAction::of_wire_id(desc.id) is Some(act) {
          items.push((act, desc.display_name))
        }
      }
    }
    if items.is_empty() {
      for act in @state.AgentAuthoringAction::all() {
        items.push((act, act.display_name()))
      }
    }
    // Only the `Roadmap` and `Repair records` flows start these actions.
    items.retain(item => !(item.0 is (LinkWork | RepairRecords)))
    if draft.action is (LinkWork | RepairRecords) {
      items.push((draft.action, draft.action.display_name()))
    }
    items
  }
  let policies : Array[@app.AgentMutationPolicyDto] = [
    ReadOnly,
    WorkspaceWrite,
    IsolatedWorktree,
  ]
  let controls = @html.div(class="mc-agent-options", [
    @html.select(
      class="mc-agent-compact",
      attrs=@ui.enabled_attrs(!submit_locked).aria_label("Authoring action"),
      on_change=@cmd.Emit(value => {
        match @state.AgentAuthoringAction::of_wire_id(value) {
          Some(action) => emit(@state.AgentComposerActionSelected(action))
          None => @cmd.none
        }
      }),
      action_choices.map(pair => {
        @html.option(
          value=pair.0.wire_id(),
          selected=pair.0 == draft.action,
          pair.1,
        )
      }),
    ),
    if draft.action is (LinkWork | RepairRecords) {
      @html.span(class="mc-agent-plain", [
        @assets.decorative_icon(Shield, size=Md),
        @html.span(policy_label(ReadOnly)),
      ])
    } else {
      @html.label(
        class="mc-agent-plain",
        title=policy_description(draft.mutation_policy),
        [
          @assets.decorative_icon(Shield, size=Md),
          @html.select(
            class="mc-agent-compact",
            attrs=@ui.enabled_attrs(!submit_locked).aria_label(
              "Mutation policy",
            ),
            on_change=@cmd.Emit(value => {
              match
                effective_policies
                .iter()
                .find_first(p => policy_label(p) == value) {
                Some(p) => emit(@state.AgentComposerPolicySelected(p))
                None => @cmd.none
              }
            }),
            policies.map(p => {
              let allowed = effective_policies.contains(p)
              let label = policy_label(p)
              @html.option(
                value=label,
                selected=p == draft.mutation_policy,
                disabled=!allowed,
                title=if allowed {
                  policy_description(p)
                } else {
                  "Disabled by effective server policy ceiling"
                },
                attrs=@html.Attrs::build()
                  .data_set("mutation-policy", label)
                  .aria_disabled((!allowed).to_string()),
                if allowed {
                  label
                } else {
                  label + " (disabled by policy)"
                },
              )
            }),
          ),
        ],
      )
    },
  ])
  // Reconciliation / retry notice
  let submit_banner : @html.Html = match agents.submit {
    PendingReconciliation(op=StartOp(..)) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-warn",
        attrs=@html.Attrs::build().role("status"),
        "Connection dropped while starting the session. Replaying safely on reconnect…",
      )
    ReconciledMissing(op=StartOp(..), notice~) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-warn",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.span(notice),
          @html.div(class="mc-agent-composer-footer", [
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=@ui.enabled_attrs(connected),
              on_click=if connected {
                emit(@state.AgentRetrySubmit)
              } else {
                @cmd.none
              },
              "Retry safely",
            ),
            @rui.button(
              variant=Ghost,
              size=Sm,
              on_click=emit(@state.AgentSubmitDiscardRequested),
              "Discard",
            ),
          ]),
        ],
      )
    _ => @html.nothing
  }
  // Action-specific target selector / inline guidance.
  let target_section : @html.Html = match draft.action {
    AuthorRegoRule => {
      let existing_opts = model.editable_rule_pack_options()
      let select_groups : Array[@html.Html] = []
      if !existing_opts.is_empty() {
        let existing_nodes : Array[@html.Html] = []
        for opt in existing_opts {
          let is_sel = draft.rule_target_choice == ExistingRulePack(opt.path)
          existing_nodes.push(
            @html.option(
              value="existing:" + opt.path.as_str(),
              selected=is_sel,
              opt.label,
            ),
          )
        }
        select_groups.push(
          @html.optgroup(label="Existing rule packs", existing_nodes),
        )
      }
      // If an existing path was bound (e.g. from Rules view before plan list
      // populated), preserve it as a selectable option so the select stays in sync.
      match draft.rule_target_choice {
        ExistingRulePack(path) if !existing_opts.iter().any(o => o.path == path) =>
          select_groups.push(
            @html.optgroup(label="Selected rule pack", [
              @html.option(
                value="existing:" + path.as_str(),
                selected=true,
                path.as_str(),
              ),
            ]),
          )
        _ => ()
      }
      select_groups.push(
        @html.optgroup(label="Create new rule file", [
          @html.option(
            value="__new_yaml__",
            selected=draft.rule_target_choice is NewYamlRulePack,
            "New YAML rule pack (\{@state.canonical_yaml_rule_pack_path})",
          ),
          @html.option(
            value="__new_rego__",
            selected=draft.rule_target_choice is NewRegoPolicy,
            "New Rego policy (\{@state.canonical_rego_policy_path})",
          ),
          @html.option(
            value="__custom__",
            selected=draft.rule_target_choice is CustomRulePackPath,
            "Custom path…",
          ),
        ]),
      )
      let show_path_input = !(draft.rule_target_choice is ExistingRulePack(_))
      let hint_node : @html.Html = match target_error {
        Some(err) =>
          @html.p(
            class="mc-agent-field-error",
            attrs=@html.Attrs::build().role("status"),
            err,
          )
        None =>
          @html.p(
            class="mc-agent-field-hint",
            if show_path_input {
              "Workspace-relative .yaml, .yml, or .rego file path (created if it does not exist yet)."
            } else {
              "Targets the selected editable workspace rule file."
            },
          )
      }
      @html.div(class="mc-agent-field", [
        @html.label(
          class="mc-agent-label",
          for_=@state.agent_rule_target_select_id,
          "Target rule pack or Rego file",
        ),
        @html.select(
          id=@state.agent_rule_target_select_id,
          class="mc-agent-select",
          attrs=@ui.enabled_attrs(!submit_locked)
            .aria_label("Target rule pack or Rego file")
            .data_set("agent-rule-target-picker", "true"),
          on_change=@cmd.Emit(raw => {
            guard !submit_locked else { return @cmd.none }
            if raw == "__new_yaml__" {
              emit(
                @state.AgentComposerRuleTargetChoiceSelected(NewYamlRulePack),
              )
            } else if raw == "__new_rego__" {
              emit(@state.AgentComposerRuleTargetChoiceSelected(NewRegoPolicy))
            } else if raw == "__custom__" {
              emit(
                @state.AgentComposerRuleTargetChoiceSelected(CustomRulePackPath),
              )
            } else if raw.has_prefix("existing:") {
              match
                (Some(@state.RulePackTargetPath(raw[9:].to_owned())) catch {
                  _ => None
                }) {
                Some(clean) =>
                  emit(
                    @state.AgentComposerRuleTargetChoiceSelected(
                      ExistingRulePack(clean),
                    ),
                  )
                None => @cmd.none
              }
            } else {
              @cmd.none
            }
          }),
          select_groups,
        ),
        if show_path_input {
          @html.input(
            id=@state.agent_rule_target_path_id,
            class="mc-agent-input",
            value=draft.rule_target_input,
            placeholder="rules/my-pack.yaml or rules/my-policy.rego",
            attrs=@ui.enabled_attrs(!submit_locked)
              .aria_label("Workspace-relative rule file path")
              .data_set("agent-rule-target-path", "true"),
            on_input=v => emit(@state.AgentComposerRuleTargetPathTyped(v)),
          )
        } else {
          @html.nothing
        },
        hint_node,
      ])
    }
    AuthorDocument
    | ResolveFindings
    | AuthorDataDictionary
    | LinkWork
    | RepairRecords =>
      match target_error {
        Some(err) =>
          @html.div(
            class="mc-agent-alert mc-agent-alert-warn",
            attrs=@html.Attrs::build().role("status"),
            err,
          )
        None => @html.nothing
      }
    General => @html.nothing
  }

  let target = match draft.action {
    General => @html.nothing
    AuthorRegoRule =>
      if agents.target_open || target_error is Some(_) {
        @html.div(class="mc-agent-editor", [
          target_section,
          @rui.button(
            variant=Ghost,
            size=Sm,
            attrs=@ui.enabled_attrs(target_error is None),
            on_click=emit(@state.AgentEditTarget(false)),
            "Done",
          ),
        ])
      } else {
        @html.button(
          id="agent-edit-target",
          class="mc-agent-plain mc-agent-file",
          attrs=@ui.enabled_attrs(!submit_locked)
            .data_set("agent-target", draft.rule_target_input)
            .aria_label("Edit target " + draft.rule_target_input),
          on_click=emit(@state.AgentEditTarget(true)),
          [
            @assets.decorative_icon(FileText, size=Md),
            @html.span(draft.rule_target_input),
            @assets.decorative_icon(ChevronDown, size=Xs),
          ],
        )
      }
    _ =>
      match target_summary_text(draft.target, draft.target_label) {
        Some(label) =>
          @html.div(
            class="mc-agent-file",
            attrs=@html.Attrs::build().data_set("agent-target", label),
            [@assets.decorative_icon(FileText), @html.span(label)],
          )
        None => target_section
      }
  }
  @html.div(class="mc-agent-body mc-agent-composer", [
    if agents.replacement is Some(replacement) {
      @html.div(class="mc-agent-alert mc-agent-alert-warn", [
        @html.span(
          "Replace the unsent draft with " +
          replacement.target_label.unwrap_or(replacement.action.display_name()) +
          "?",
        ),
        @rui.button(
          variant=Ghost,
          size=Sm,
          on_click=emit(@state.AgentReplaceDraft(false)),
          "Keep draft",
        ),
        @rui.button(
          variant=Outline,
          size=Sm,
          on_click=emit(@state.AgentReplaceDraft(true)),
          "Replace draft",
        ),
      ])
    } else {
      @html.nothing
    },
    controls,
    if draft.action is LinkWork {
      link_work_context()
    } else if draft.action is RepairRecords {
      repair_records_context()
    } else {
      @html.nothing
    },
    prompt_box(agents, draft, emit, target~, session=None, can_send=can_submit),
    if agents.providers_error is Some(err) {
      @html.div(class="mc-agent-alert mc-agent-alert-bad", err)
    } else if !selected_provider_ready && !agents.providers_loading {
      @html.div(
        class="mc-agent-muted",
        "No agent available. Check the installed agents and refresh.",
      )
    } else {
      @html.nothing
    },
    if draft.validation_error is Some(err) {
      @html.div(
        class="mc-agent-alert mc-agent-alert-bad",
        attrs=@html.Attrs::build().role("alert"),
        err,
      )
    } else {
      @html.nothing
    },
    submit_banner,
  ])
}
