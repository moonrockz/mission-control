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
    Some(ResourceTarget(resource_id~, ..)) => Some("Resource: \{resource_id}")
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
    Some(WorkspaceTarget(_)) => label
    None => label
  }
}

///|
/// Computes the next index in a radio group on `ArrowRight`/`ArrowDown` (+1) or
/// `ArrowLeft`/`ArrowUp` (-1), wrapping around.
fn radio_step_index(key : String, current : Int32, len : Int32) -> Int32? {
  guard len > 1 else { return None }
  match key {
    "ArrowRight" | "ArrowDown" => Some((current + 1) % len)
    "ArrowLeft" | "ArrowUp" => Some((current + len - 1) % len)
    _ => None
  }
}

///|
fn composer_view(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let agents = model.agents
  let draft = agents.composer
  let connected = model.connection is Connected
  let has_ws = model.active_workspace_ref() is Some(_)
  let effective_policies = agents.effective_policies_for(draft.provider_id)
  let selected_provider_ready = match
    draft.provider_id.bind(id => agents.provider_by_id(id)) {
    Some(p) => p.availability is Available(..)
    None => false
  }
  let submit_locked = agents.submit
    is (Submitting(..) | PendingReconciliation(..) | ReconciledMissing(..))
  let can_submit = connected &&
    has_ws &&
    selected_provider_ready &&
    !submit_locked &&
    !draft.prompt.trim().is_empty()
  // Provider picker with roving tabindex & arrow-key navigation across available providers.
  let available_provider_ids : Array[String] = agents.providers
    .iter()
    .filter(p => p.availability is Available(..))
    .map(p => p.id)
    .collect()
  let provider_section : @html.Html = if agents.providers_loading &&
    agents.providers.is_empty() {
    @html.div(class="mc-agent-muted", "Discovering installed CLI agents…")
  } else if agents.providers_error is Some(err) {
    @html.div(
      class="mc-agent-alert mc-agent-alert-bad",
      attrs=@html.Attrs::build().role("alert"),
      err,
    )
  } else if agents.providers.is_empty() {
    @html.div(
      class="mc-agent-alert mc-agent-alert-warn",
      "No CLI agent providers detected. Install claude, codex, gemini, or opencode and refresh.",
    )
  } else {
    @html.div(
      class="mc-agent-provider-grid",
      attrs=@html.Attrs::build().role("radiogroup").aria_label("Agent provider"),
      agents.providers
      .iter()
      .map(p => {
        let (status_text, is_avail) = provider_availability_label(
          p.availability,
        )
        let is_selected = draft.provider_id == Some(p.id)
        let enabled = is_avail && !submit_locked
        let cls = if is_selected {
          "mc-agent-provider-opt is-selected"
        } else {
          "mc-agent-provider-opt"
        }
        let avail_idx = available_provider_ids
          .iter()
          .fold(init=(-1, 0), (acc, id) => {
            if acc.0 >= 0 {
              acc
            } else if id == p.id {
              (acc.1, acc.1 + 1)
            } else {
              (-1, acc.1 + 1)
            }
          }).0
        let base_attrs = @ui.enabled_attrs(enabled)
          .attribute("type", "button")
          .role("radio")
          .aria_checked(if is_selected { "true" } else { "false" })
          .tabindex(
            if is_selected || (draft.provider_id is None && avail_idx == 0) {
              0
            } else {
              -1
            },
          )
          .data_set("provider-id", p.id)
          .on_keydown(event => {
            guard enabled && avail_idx >= 0 else { return @cmd.none }
            match
              radio_step_index(
                event.key(),
                avail_idx,
                available_provider_ids.length(),
              ) {
              Some(next_idx) => {
                event.prevent_default()
                emit(
                  @state.AgentComposerProviderSelected(
                    available_provider_ids[next_idx],
                  ),
                )
              }
              None => @cmd.none
            }
          })
        @html.button(
          class=cls,
          attrs=base_attrs,
          on_click=if enabled {
            emit(@state.AgentComposerProviderSelected(p.id))
          } else {
            @cmd.none
          },
          [
            @html.span(class="mc-agent-provider-name", p.display_name),
            @html.span(class="mc-agent-provider-status", status_text),
          ],
        )
      })
      .collect(),
    )
  }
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
    items
  }
  let action_section = @html.div(
    class="mc-agent-chip-row",
    attrs=@html.Attrs::build().role("radiogroup").aria_label("Authoring action"),
    action_choices
    .iter()
    .mapi((idx, pair) => {
      let (act, title) = pair
      let active = draft.action == act
      @html.button(
        class=if active {
          "mc-agent-seg-btn is-selected"
        } else {
          "mc-agent-seg-btn"
        },
        attrs=@ui.enabled_attrs(!submit_locked)
          .attribute("type", "button")
          .role("radio")
          .aria_checked(if active { "true" } else { "false" })
          .tabindex(if active { 0 } else { -1 })
          .data_set("action-id", act.wire_id())
          .on_keydown(event => {
            guard !submit_locked else { return @cmd.none }
            match radio_step_index(event.key(), idx, action_choices.length()) {
              Some(next_idx) => {
                event.prevent_default()
                emit(
                  @state.AgentComposerActionSelected(action_choices[next_idx].0),
                )
              }
              None => @cmd.none
            }
          }),
        on_click=if !submit_locked {
          emit(@state.AgentComposerActionSelected(act))
        } else {
          @cmd.none
        },
        title,
      )
    })
    .collect(),
  )
  // Policy segmented control: renders all three policies and explicitly disables
  // any policy excluded by `effective_allowed_mutations` (never `declared_capabilities`).
  let all_policies : Array[@app.AgentMutationPolicyDto] = [
    ReadOnly,
    WorkspaceWrite,
    IsolatedWorktree,
  ]
  let allowed_policies : Array[@app.AgentMutationPolicyDto] = all_policies
    .iter()
    .filter(p => effective_policies.contains(p))
    .collect()
  let policy_section = @html.div(class="mc-agent-field", [
    @html.span(class="mc-agent-label", "Mutation policy"),
    @html.div(
      class="mc-agent-seg-group",
      attrs=@html.Attrs::build()
        .role("radiogroup")
        .aria_label("Mutation policy")
        .data_set("policy-group", "effective"),
      all_policies
      .iter()
      .map(pol => {
        let allowed = effective_policies.contains(pol)
        let enabled = allowed && !submit_locked
        let active = draft.mutation_policy == pol
        let allowed_idx = allowed_policies
          .iter()
          .fold(init=(-1, 0), (acc, item) => {
            if acc.0 >= 0 {
              acc
            } else if item == pol {
              (acc.1, acc.1 + 1)
            } else {
              (-1, acc.1 + 1)
            }
          }).0
        let btn_title = if allowed {
          policy_description(pol)
        } else {
          "Disabled by effective server policy ceiling"
        }
        @html.button(
          class=if active {
            "mc-agent-seg-btn is-selected"
          } else {
            "mc-agent-seg-btn"
          },
          title=btn_title,
          attrs=@ui.enabled_attrs(enabled)
            .attribute("type", "button")
            .role("radio")
            .aria_checked(if active { "true" } else { "false" })
            .tabindex(if active { 0 } else { -1 })
            .data_set("mutation-policy", policy_label(pol))
            .on_keydown(event => {
              guard enabled && allowed_idx >= 0 else { return @cmd.none }
              match
                radio_step_index(
                  event.key(),
                  allowed_idx,
                  allowed_policies.length(),
                ) {
                Some(next_idx) => {
                  event.prevent_default()
                  emit(
                    @state.AgentComposerPolicySelected(
                      allowed_policies[next_idx],
                    ),
                  )
                }
                None => @cmd.none
              }
            }),
          on_click=if enabled {
            emit(@state.AgentComposerPolicySelected(pol))
          } else {
            @cmd.none
          },
          policy_label(pol),
        )
      })
      .collect(),
    ),
    @html.p(
      class="mc-agent-field-hint",
      policy_description(draft.mutation_policy),
    ),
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
  @html.div(class="mc-agent-body mc-agent-composer", [
    match target_summary_text(draft.target, draft.target_label) {
      Some(summary) =>
        @html.div(
          class="mc-agent-target-chip",
          attrs=@html.Attrs::build().data_set("agent-target", summary),
          [@assets.decorative_icon(FileText), @html.span(summary)],
        )
      None => @html.nothing
    },
    @html.div(class="mc-agent-field", [
      @html.span(class="mc-agent-label", "Provider"),
      provider_section,
    ]),
    @html.div(class="mc-agent-field", [
      @html.span(class="mc-agent-label", "Action"),
      action_section,
    ]),
    policy_section,
    @html.label(class="mc-agent-field", [
      @html.span(class="mc-agent-label", "Model override (optional)"),
      @html.input(
        class="mc-agent-input",
        value=draft.model,
        placeholder="Provider default",
        attrs=@ui.enabled_attrs(!submit_locked),
        on_input=v => emit(@state.AgentComposerModelTyped(v)),
      ),
    ]),
    @html.label(class="mc-agent-field", [
      @html.span(class="mc-agent-label", "Prompt"),
      @html.textarea(
        id=@state.agent_composer_prompt_id,
        class="mc-agent-textarea",
        rows=4,
        value=draft.prompt,
        placeholder="Describe what the agent should inspect or author…",
        attrs=@ui.enabled_attrs(!submit_locked),
        on_input=v => emit(@state.AgentComposerPromptTyped(v)),
        @html.nothing,
      ),
    ]),
    match draft.validation_error {
      Some(err) =>
        @html.div(
          class="mc-agent-alert mc-agent-alert-bad",
          attrs=@html.Attrs::build().role("alert"),
          err,
        )
      None => @html.nothing
    },
    submit_banner,
    @html.div(class="mc-agent-composer-footer", [
      @rui.button(
        variant=Default,
        size=Sm,
        attrs=@ui.enabled_attrs(can_submit).data_set("agent-submit", "start"),
        on_click=if can_submit {
          emit(@state.AgentStartSubmitted)
        } else {
          @cmd.none
        },
        [
          @assets.decorative_icon(Play),
          @html.span(
            match agents.submit {
              Submitting(op=StartOp(..)) => "Starting…"
              PendingReconciliation(op=StartOp(..)) => "Reconciling…"
              _ => "Start session"
            },
          ),
        ],
      ),
    ]),
  ])
}
