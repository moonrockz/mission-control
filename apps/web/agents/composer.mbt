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
  let busy = agents.submit is (Submitting(..) | PendingReconciliation(..))
  let can_submit = connected &&
    has_ws &&
    selected_provider_ready &&
    !busy &&
    !draft.prompt.trim().is_empty()
  // Provider picker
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
        let cls = if is_selected {
          "mc-agent-provider-opt is-selected"
        } else {
          "mc-agent-provider-opt"
        }
        @html.button(
          class=cls,
          attrs=@ui.enabled_attrs(is_avail)
            .attribute("type", "button")
            .role("radio")
            .aria_checked(if is_selected { "true" } else { "false" })
            .data_set("provider-id", p.id),
          on_click=if is_avail {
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
  // Action choices
  let action_choices : Array[(String, String)] = if agents.actions.is_empty() {
    [
      ("general", "General"),
      ("author-document", "Author Document"),
      ("resolve-findings", "Resolve Findings"),
      ("author-data-dictionary", "Author Data Dictionary"),
      ("author-rego-rule", "Author Rego Rule"),
    ]
  } else {
    agents.actions.iter().map(a => (a.id, a.display_name)).collect()
  }
  let action_section = @html.div(
    class="mc-agent-chip-row",
    attrs=@html.Attrs::build().role("radiogroup").aria_label("Authoring action"),
    action_choices
    .iter()
    .map(pair => {
      let (aid, title) = pair
      let active = draft.action_id == aid
      @html.button(
        class=if active {
          "mc-agent-seg-btn is-selected"
        } else {
          "mc-agent-seg-btn"
        },
        attrs=@html.Attrs::build()
          .attribute("type", "button")
          .role("radio")
          .aria_checked(if active { "true" } else { "false" })
          .data_set("action-id", aid),
        on_click=emit(@state.AgentComposerActionSelected(aid)),
        title,
      )
    })
    .collect(),
  )
  // Policy segmented control — STRICTLY filtered by `effective_allowed_mutations`!
  let policy_section = @html.div(class="mc-agent-field", [
    @html.span(class="mc-agent-label", "Mutation policy"),
    @html.div(
      class="mc-agent-seg-group",
      attrs=@html.Attrs::build()
        .role("radiogroup")
        .aria_label("Mutation policy")
        .data_set("policy-group", "effective"),
      effective_policies
      .iter()
      .map(pol => {
        let active = draft.mutation_policy == pol
        @html.button(
          class=if active {
            "mc-agent-seg-btn is-selected"
          } else {
            "mc-agent-seg-btn"
          },
          attrs=@html.Attrs::build()
            .attribute("type", "button")
            .role("radio")
            .aria_checked(if active { "true" } else { "false" })
            .data_set("mutation-policy", policy_label(pol)),
          on_click=emit(@state.AgentComposerPolicySelected(pol)),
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
    PendingReconciliation(is_start=true, ..) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-warn",
        attrs=@html.Attrs::build().role("status"),
        "Connection dropped while starting the session. Reconciling with server before allowing retry…",
      )
    ReconciledMissing(is_start=true, notice~, ..) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-warn",
        attrs=@html.Attrs::build().role("alert"),
        [
          @html.span(notice),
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
              Submitting(is_start=true, ..) => "Starting…"
              PendingReconciliation(is_start=true, ..) => "Reconciling…"
              _ => "Start session"
            },
          ),
        ],
      ),
    ]),
  ])
}
