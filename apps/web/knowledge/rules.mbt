// Live Knowledge -> Rules workbench: three-pane policy list, rule list, and
// rule detail (Rule / Layers / Findings), plus narrow container picker and
// full keyboard/ARIA semantics (UI-1 through UI-6, VIEW-1 through VIEW-12).

///|
fn plural_word(count : Int32, singular : String, plural : String) -> String {
  if count == 1 {
    singular
  } else {
    plural
  }
}

///|
fn policy_kind_label(kind : @app.WirePolicyKind) -> String {
  match kind {
    Configuration => "Configuration"
    Profile => "Profile"
    BuiltInRuleSet => "Built-in set"
    MergeRules => "Rules of the merge"
    RulePack => "Rule pack"
    RegoPolicy => "Rego policy"
    BundleSettings => "Bundle settings"
    GatePolicy => "Gate policy"
  }
}

///|
fn policy_kind_lower(kind : @app.WirePolicyKind) -> String {
  match kind {
    Configuration => "configuration"
    Profile => "profile"
    BuiltInRuleSet => "built-in rule set"
    MergeRules => "rules of the merge"
    RulePack => "rule pack"
    RegoPolicy => "Rego policy"
    BundleSettings => "bundle settings"
    GatePolicy => "gate policy"
  }
}

///|
fn layer_label(layer : @app.WireRuleLayer) -> String {
  match layer {
    PolicyRoot => "Policy root"
    BundleLayer(label~) => "Bundle \{label}"
  }
}

///|
fn severity_label(severity : @app.WireRuleSeverity) -> String {
  match severity {
    Error => "error"
    Warning => "warning"
    Info => "info"
  }
}

///|
fn severity_pill_class(severity : @app.WireRuleSeverity) -> String {
  match severity {
    Error => "mc-pill-bad"
    Warning => "mc-pill-warn"
    Info => "mc-pill-brand"
  }
}

///|
/// Extracts the short 7-hex digest display text from a full `fnv1a64:...`
/// fingerprint (VIEW-8).
fn short_digest(full : String) -> String {
  let raw = if full.has_prefix("fnv1a64:") { full[8:].to_owned() } else { full }
  let buf = StringBuilder()
  let mut count = 0
  for ch in raw {
    if count >= 7 {
      break
    }
    buf.write_char(ch)
    count += 1
  }
  buf.to_string()
}

///|
fn short_digest_chip(full : String) -> @html.Html {
  @html.span(
    class="mc-rules-digest",
    title=full,
    attrs=@html.Attrs::build().aria_label(full),
    short_digest(full),
  )
}

///|
fn policy_count_summary(policy : @app.WirePolicy, gate_count : Int32) -> String {
  if policy.file is Some(TooLarge(..)) {
    return "too large"
  }
  match policy.kind {
    Configuration | BundleSettings => {
      let c = policy.change_count.unwrap_or(0)
      "\{c} \{plural_word(c, "change", "changes")}"
    }
    GatePolicy => "\{gate_count} \{plural_word(gate_count, "gate", "gates")}"
    Profile | BuiltInRuleSet | MergeRules | RulePack | RegoPolicy => {
      let c = policy.declared_rule_count
      "\{c} \{plural_word(c, "rule", "rules")}"
    }
  }
}

///|
fn bundle_label_for_source(
  plan : @app.WorkspaceRulePlan,
  source : @app.SourceId,
) -> String {
  match plan.bundles.iter().find_first(b => b.source == source) {
    Some(b) => b.label
    None => source.to_string()
  }
}

///|
fn parse_scope_value(
  plan : @app.WorkspaceRulePlan,
  raw : String,
) -> @app.WireRuleScope? {
  if raw == "__root__" {
    return Some(PolicyRoot)
  }
  match plan.bundles.iter().find_first(b => b.source.to_string() == raw) {
    Some(b) => Some(Bundle(source=b.source))
    None => None
  }
}

///|
fn format_not_run_reason(reason : @app.WireTestsNotRunReason) -> String {
  match reason {
    CheckFailed => "check failed"
    InputUnavailable => "input unavailable"
    LimitReached => "limit reached"
  }
}

///|
fn format_tests_summary(tests : @app.WirePolicyTests) -> (String, String) {
  match tests {
    NoTests => ("No tests", "mc-pill-muted")
    Ran(passed~, failed~, skipped~, errors~, not_run~) =>
      if failed == 0 && errors == 0 && skipped == 0 && not_run is None {
        ("\{passed} of \{passed} tests pass", "mc-pill-good")
      } else {
        let parts : Array[String] = ["\{passed} passed"]
        if failed > 0 {
          parts.push("\{failed} failed")
        }
        if errors > 0 {
          parts.push("\{errors} \{plural_word(errors, "error", "errors")}")
        }
        if skipped > 0 {
          parts.push("\{skipped} skipped")
        }
        if not_run is Some(nr) {
          parts.push(
            "\{nr.count} not run (\{format_not_run_reason(nr.reason)})",
          )
        }
        let cls = if failed > 0 || errors > 0 {
          "mc-pill-bad"
        } else {
          "mc-pill-warn"
        }
        (parts.join(", "), cls)
      }
    SuiteError(message~) => ("Suite error: \{message}", "mc-pill-bad")
    NotRun(reason) =>
      ("Tests not run (\{format_not_run_reason(reason)})", "mc-pill-warn")
  }
}

///|
fn format_change_source(source : @app.WireChangeSource) -> String {
  match source {
    Setting(file~, key~) => "\{key} of \{file}"
    CommandLineOption(option~) => "option \{option}"
    RuleDefinition(source~) => "definition in \{source}"
    Default(source~) => "default of \{source}"
  }
}

///|
fn format_refusal_reason(reason : @app.WireRefusalReason) -> String {
  match reason {
    NotOverridable => "the policy root does not mark the rule as overridable"
    RuleOfTheMerge => "only the policy root can change a rule of the merge"
    NoWeightAtRoot =>
      "a lower layer cannot give a weight to a rule without one at the policy root"
    MergeRuleTakesNoPoints => "a rule of the merge takes no points"
  }
}

///|
fn format_not_applied_reason(reason : @app.WireNotAppliedReason) -> String {
  match reason {
    TargetAbsent => "no rule has that name"
    TargetIsSelf => "the rule names itself"
    TargetLater => "the named rule is later in the merge order"
    TargetNotActive => "the named rule is not active"
    RuleNotActive => "the rule is not active"
  }
}

///|
fn asked_change_phrase(change : @app.WireRuleChange) -> String {
  match change {
    SetSeverity(severity~) => "for the severity \{severity_label(severity)}"
    SetWeight(weight~) => "for the weight \{weight.to_string()}"
    TurnOff => "to turn the rule off"
    MarkOverridable => "to mark the rule as overridable"
    PermitLowerFacts => "to permit facts of lower layers"
    ReplacedBy(rule~) => "to be replaced by \{rule}"
    Replaces(rule~) => "to replace \{rule}"
  }
}

///|
fn format_step_change(sc : @app.WireStepChange) -> String {
  let src = format_change_source(sc.source)
  match sc.result {
    Applied =>
      match sc.change {
        SetSeverity(severity~) =>
          "Severity \{severity_label(severity)} (\{src})"
        SetWeight(weight~) => "Weight \{weight.to_string()} (\{src})"
        TurnOff => "Turned off (\{src})"
        MarkOverridable => "Marked the rule as overridable (\{src})"
        PermitLowerFacts => "Permitted facts of lower layers (\{src})"
        ReplacedBy(rule~) => "Replaced by \{rule} (\{src})"
        Replaces(rule~) => "Replaces \{rule} (\{src})"
      }
    Refused(reason) =>
      "Asked \{asked_change_phrase(sc.change)} (\{src}). Refused: \{format_refusal_reason(reason)}."
    NotApplied(reason) =>
      "Asked \{asked_change_phrase(sc.change)} (\{src}). Not applied: \{format_not_applied_reason(reason)}."
  }
}

///|
fn format_counted_facts(counted : @app.WireCountedFacts) -> String {
  match counted {
    TrustedBy(PolicyRoot) => "The document, built-in code and the policy root"
    TrustedBy(BundleLayer(label~)) =>
      "The document, built-in code, the policy root and the bundle \{label}"
    EachFact => "Each fact, with the permit for the facts of lower layers"
    ClassifierProblems =>
      "The classifier problems of each origin that is not the document"
    MergeDecisions => "The decisions of the merge"
  }
}

///|
fn format_problem(problem : @app.WireRulePlanProblem) -> String {
  match problem {
    Setting(path~, key~, message~) => "\{path} (\{key}): \{message}"
    File(path~, reason~) => "\{path}: \{reason}"
    DuplicateDefinition(rule~, source~, layer~) =>
      "Duplicate definition of \{rule} in \{source} (\{layer_label(layer)})"
    UnknownRule(rule~, source~, layer~) =>
      "Unknown rule \{rule} in \{format_change_source(source)} (\{layer_label(layer)})"
    Merge(rule~, message~) => "\{rule}: \{message}"
  }
}

///|
fn format_omitted_work(
  plan : @app.WorkspaceRulePlan,
  omitted : ReadOnlyArray[@app.WireOmittedWork],
) -> String {
  let parts : Array[String] = []
  for item in omitted {
    match item {
      Tests(keys) => {
        let names = keys
          .iter()
          .map(k => {
            match plan.policies.iter().find_first(p => p.key == k) {
              Some(p) => p.name
              None => k
            }
          })
          .collect()
        parts.push("tests of \{names.join(", ")}")
      }
      Findings => parts.push("some findings")
    }
  }
  "Plan is incomplete because a request limit omitted: \{parts.join("; ")}."
}

///|
/// Builds the Policies navigation dock panel containing both the desktop
/// listbox and the narrow-container native `<select>` picker (UI-1, UI-3, UI-4).
fn policies_dock_panel(
  plan : @app.WorkspaceRulePlan,
  selected : @state.PolicyChoice,
  emit : @cmd.Emit[Msg],
) -> DockPanel {
  let groups = @state.policy_groups(plan)
  let all_options = @state.policy_options(plan)
  let gate_count = plan.gates.gates.length()
  let rule_count = plan.rules.length()
  let rule_policy_count = plan.policies
    .iter()
    .filter(p => !(p.kind is (Configuration | BundleSettings | GatePolicy)))
    .count()
  let all_summary = "\{rule_count} \{plural_word(rule_count, "rule", "rules")} in \{rule_policy_count} \{plural_word(rule_policy_count, "policy", "policies")}"

  let picker_children : Array[@html.Html] = [
    @html.option(
      value="__all__",
      selected=selected is AllRules,
      "All rules (\{all_summary})",
    ),
  ]
  for group in groups {
    let group_opts : Array[@html.Html] = []
    for p in group.policies {
      guard @state.PolicyKey::of_wire(p.key) is Some(pk) else { continue }
      let is_sel = selected == Policy(pk)
      let count_text = policy_count_summary(p, gate_count)
      group_opts.push(
        @html.option(
          value=pk.as_str(),
          selected=is_sel,
          "\{p.name} — \{policy_kind_label(p.kind)} (\{count_text})",
        ),
      )
    }
    if !group_opts.is_empty() {
      picker_children.push(@html.optgroup(label=group.label, group_opts))
    }
  }
  let narrow_picker = @html.div(class="mc-rules-policy-picker", [
    @html.select(
      id="mc-rules-policy-picker",
      class="mc-rules-policy-select",
      attrs=@html.Attrs::build().aria_label("Policy"),
      on_change=@cmd.Emit(raw => {
        if raw == "__all__" {
          emit(RulesPolicyChosen(AllRules))
        } else {
          match @state.PolicyKey::of_wire(raw) {
            Some(pk) => emit(RulesPolicyChosen(Policy(pk)))
            None => @cmd.none
          }
        }
      }),
      picker_children,
    ),
  ])

  let policy_keydown = (current : @state.PolicyChoice) => {
    @html.Attrs::build().on_keydown(event => {
      match
        @state.rules_policy_key_msg(
          key=event.key(),
          composing=event.is_composing(),
          ctrl=event.ctrl_key(),
          alt=event.alt_key(),
          meta=event.meta_key(),
          shift=event.shift_key(),
          all_options,
          current,
        ) {
        Some(msg) => {
          event.prevent_default()
          emit(msg)
        }
        None => @cmd.none
      }
    })
  }

  let all_selected = selected is AllRules
  let listbox_children : Array[@html.Html] = [
    @html.button(
      id=@state.rules_policy_option_id(AllRules),
      type_="button",
      class="mc-rules-policy-opt",
      attrs=policy_keydown(selected)
        .role("option")
        .aria_selected(all_selected.to_string())
        .tabindex(if all_selected { 0 } else { -1 })
        .aria_label("All rules, \{all_summary}")
        .on_focus(_ => emit(RulesListFocused(PolicyListFocus))),
      on_click=emit(RulesPolicyChosen(AllRules)),
      [
        @html.span(class="mc-rules-policy-name all-rules", "All rules"),
        @html.span(class="mc-rules-policy-meta", all_summary),
      ],
    ),
  ]

  for group in groups {
    let group_items : Array[@html.Html] = [
      @html.div(
        class="mc-rules-policy-group-label",
        attrs=@html.Attrs::build().role("presentation"),
        group.label,
      ),
    ]
    for p in group.policies {
      guard @state.PolicyKey::of_wire(p.key) is Some(pk) else { continue }
      let choice : @state.PolicyChoice = Policy(pk)
      let is_sel = selected == choice
      let kind_text = policy_kind_label(p.kind)
      let count_text = policy_count_summary(p, gate_count)
      group_items.push(
        @html.button(
          id=@state.rules_policy_option_id(choice),
          type_="button",
          class="mc-rules-policy-opt",
          attrs=policy_keydown(selected)
            .role("option")
            .aria_selected(is_sel.to_string())
            .tabindex(if is_sel { 0 } else { -1 })
            .aria_label("\{p.name}, \{kind_text}, \{count_text}")
            .on_focus(_ => emit(RulesListFocused(PolicyListFocus))),
          on_click=emit(RulesPolicyChosen(choice)),
          [
            @html.span(class="mc-rules-policy-name", p.name),
            @html.span(
              class="mc-rules-policy-meta",
              "\{kind_text}, \{count_text}",
            ),
          ],
        ),
      )
    }
    listbox_children.push(
      @html.div(
        class="mc-rules-policy-group",
        attrs=@html.Attrs::build().role("group").aria_label(group.label),
        group_items,
      ),
    )
  }

  let desktop_listbox = @html.div(
    class="mc-rules-policy-listbox",
    attrs=@html.Attrs::build().role("listbox").aria_label("Policies"),
    listbox_children,
  )

  {
    id: "policies",
    icon: Shield,
    label: "Policies",
    title: "Policies",
    count: "\{plan.policies.length()}",
    content: [narrow_picker, desktop_listbox],
  }
}

///|
fn scope_picker_view(
  plan : @app.WorkspaceRulePlan,
  current_scope : @app.WireRuleScope,
  allowed_bundles : ReadOnlyArray[@app.SourceId]?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let options : Array[@html.Html] = []
  match allowed_bundles {
    None => {
      // `All rules` offers Policy root and every bundle of the workspace tree.
      options.push(
        @html.option(
          value="__root__",
          selected=current_scope is PolicyRoot,
          "Policy root",
        ),
      )
      for b in plan.bundles {
        let is_sel = current_scope == Bundle(source=b.source)
        options.push(
          @html.option(value=b.source.to_string(), selected=is_sel, b.label),
        )
      }
    }
    Some(bundle_ids) =>
      // Policy absent from root plan (VIEW-11): offer only bundles whose plan has it.
      for source in bundle_ids {
        let is_sel = current_scope == Bundle(source~)
        options.push(
          @html.option(
            value=source.to_string(),
            selected=is_sel,
            bundle_label_for_source(plan, source),
          ),
        )
      }
  }
  @html.select(
    id="mc-rules-scope-picker",
    class="mc-rules-scope-select",
    attrs=@html.Attrs::build().aria_label("Scope"),
    on_change=@cmd.Emit(raw => {
      match parse_scope_value(plan, raw) {
        Some(scope) => emit(RulesScopeChosen(scope))
        None => @cmd.none
      }
    }),
    options,
  )
}

///|
fn refresh_button_view(emit : @cmd.Emit[Msg]) -> @html.Html {
  @html.button(
    id="mc-rules-refresh",
    type_="button",
    class="mc-rules-refresh-btn",
    on_click=emit(RulesRefreshRequested),
    [@assets.decorative_icon(Refresh, size=Sm), @html.span("Refresh")],
  )
}

///|
fn policy_score_note(policy : @app.WirePolicy) -> Array[@html.Html] {
  let notes : Array[@html.Html] = []
  match policy.layer {
    BundleLayer(label~) =>
      match policy.kind {
        Profile =>
          notes.push(
            @html.p(
              class="mc-rules-score-note",
              "This profile is product code and can change a score in the bundle \{label}.",
            ),
          )
        RulePack | RegoPolicy | BuiltInRuleSet => {
          notes.push(
            @html.p(
              class="mc-rules-score-note",
              "The rules of this \{policy_kind_lower(policy.kind)} have no weight.",
            ),
          )
          for rep in policy.replaces_scoring {
            notes.push(
              @html.p(
                class="mc-rules-score-note",
                "Replaces the scoring rule \{rep.rule} with the weight \{rep.weight.to_string()}.",
              ),
            )
          }
        }
        Configuration | BundleSettings | MergeRules | GatePolicy => ()
      }
    PolicyRoot =>
      match policy.kind {
        MergeRules | Configuration | BundleSettings | GatePolicy => ()
        Profile | BuiltInRuleSet | RulePack | RegoPolicy =>
          if policy.rules_can_have_weight {
            let note = if policy.in_root_plan {
              "The policy root names this \{policy_kind_lower(policy.kind)}, so its rules can have a weight."
            } else {
              "The rules of this \{policy_kind_lower(policy.kind)} can have a weight."
            }
            notes.push(@html.p(class="mc-rules-score-note", note))
          }
      }
  }
  notes
}

///|
fn rules_enlist_button(
  model : Model,
  plan : @app.WorkspaceRulePlan,
  policy : @app.WirePolicy?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let kb_opt = model.active_live_knowledge()
  match
    (
      model.active_agent_workspace_id(),
      policy.bind(p => {
        @state.editable_rule_pack_path(p, plan=Some(plan), kb=kb_opt)
      }),
    ) {
    (Some(ws_id), Some(pack_path)) => {
      let trigger_id = "mc-enlist-rule-pack"
      let act = @state.Action::EnlistRulePack(
        workspace_id=ws_id,
        pack_path~,
        label=pack_path,
        trigger_id=Some(trigger_id),
      )
      let ok = act.enabled(model)
      @rui.button(
        id=trigger_id,
        variant=Outline,
        size=Sm,
        title="Enlist agent on \{pack_path}",
        attrs=@ui.enabled_attrs(ok).data_set("enlist-rule-pack", pack_path),
        on_click=if ok { emit(ActionChosen(act)) } else { @cmd.none },
        [@assets.decorative_icon(Terminal, size=Xs), @html.span("Enlist agent")],
      )
    }
    _ =>
      @rui.button(
        variant=Outline,
        size=Sm,
        title="Built-in rule sets, All rules, and read-only gates cannot be authored directly",
        attrs=@ui.enabled_attrs(false).data_set(
          "enlist-rule-disabled", "readonly",
        ),
        on_click=@cmd.none,
        [@assets.decorative_icon(Terminal, size=Xs), @html.span("Enlist agent")],
      )
  }
}

///|
fn rules_new_pack_button(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  match model.active_agent_workspace_id() {
    Some(ws_id) => {
      let trigger_id = @state.rules_new_pack_button_id
      let act = @state.Action::NewRulePackWithAgent(
        workspace_id=ws_id,
        trigger_id=Some(trigger_id),
      )
      let ok = act.enabled(model)
      @rui.button(
        id=trigger_id,
        variant=Outline,
        size=Sm,
        title="Author a new rule pack or Rego policy with an agent",
        attrs=@ui.enabled_attrs(ok).data_set("new-rule-pack", "true"),
        on_click=if ok { emit(ActionChosen(act)) } else { @cmd.none },
        [@assets.decorative_icon(Plus, size=Xs), @html.span("New rule pack")],
      )
    }
    None => @html.nothing
  }
}

///|
fn policy_header_view(
  model : Model,
  plan : @app.WorkspaceRulePlan,
  choice : @state.PolicyChoice,
  current_scope : @app.WireRuleScope,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  match @state.selected_policy_entry(plan, choice) {
    None =>
      // `All rules` header: scope choice + New rule pack + disabled Enlist + Refresh.
      @html.div(class="mc-rules-policy-header", [
        @html.div(class="mc-rules-header-top", [
          @html.div(class="mc-rules-header-title-wrap", [
            @html.h2(
              id=@state.rules_list_heading_id,
              class="mc-rules-list-heading all-rules",
              attrs=@html.Attrs::build().tabindex(-1),
              "All rules",
            ),
          ]),
          @html.div(class="mc-rules-header-controls", [
            scope_picker_view(plan, current_scope, None, emit),
            rules_new_pack_button(model, emit),
            rules_enlist_button(model, plan, None, emit),
            refresh_button_view(emit),
          ]),
        ]),
      ])
    Some(policy) => {
      let header_parts : Array[@html.Html] = []
      let show_bundle_scope_picker = !policy.in_root_plan &&
        !policy.in_bundle_plans.is_empty() &&
        !(policy.layer is BundleLayer(_))
      let controls : Array[@html.Html] = []
      if show_bundle_scope_picker {
        controls.push(
          scope_picker_view(
            plan,
            current_scope,
            Some(policy.in_bundle_plans),
            emit,
          ),
        )
      }
      controls.push(rules_new_pack_button(model, emit))
      controls.push(rules_enlist_button(model, plan, Some(policy), emit))
      controls.push(refresh_button_view(emit))
      header_parts.push(
        @html.div(class="mc-rules-header-top", [
          @html.div(class="mc-rules-header-title-wrap", [
            @html.span(
              class="mc-rules-header-eyebrow",
              "\{policy_kind_label(policy.kind)}, \{layer_label(policy.layer)}",
            ),
            @html.h2(
              id=@state.rules_list_heading_id,
              class="mc-rules-list-heading",
              attrs=@html.Attrs::build().tabindex(-1),
              policy.name,
            ),
          ]),
          @html.div(class="mc-rules-header-controls", controls),
        ]),
      )

      // File status (rule packs & standalone Rego policies).
      match policy.file {
        Some(Read(check~, tests~, digest~)) => {
          let check_pill = match check {
            Passed => @html.span(class="mc-pill-good", "Check passed")
            Failed(line~, message~) =>
              @html.span(
                class="mc-pill-bad",
                "Check failed (line \{line}): \{message}",
              )
          }
          let (tests_text, tests_cls) = format_tests_summary(tests)
          header_parts.push(
            @html.div(class="mc-rules-pills", [
              check_pill,
              @html.span(class=tests_cls, tests_text),
              short_digest_chip(digest),
            ]),
          )
        }
        Some(TooLarge(path~, size_bytes~, limit_bytes~)) => {
          header_parts.push(
            @html.div(class="mc-rules-pills", [
              @html.span(class="mc-pill-bad", "too large"),
            ]),
          )
          header_parts.push(
            @html.p(
              class="mc-rules-score-note",
              "\{path} is \{size_bytes} bytes, above the limit of \{limit_bytes} bytes.",
            ),
          )
        }
        Some(Unreadable(path~, reason~)) => {
          header_parts.push(
            @html.div(class="mc-rules-pills", [
              @html.span(class="mc-pill-bad", "unreadable"),
            ]),
          )
          header_parts.push(
            @html.p(class="mc-rules-score-note", "\{path}: \{reason}"),
          )
        }
        None => ()
      }

      // Gate policy digest.
      if policy.kind is GatePolicy {
        header_parts.push(
          @html.div(class="mc-rules-pills", [
            short_digest_chip(plan.gates.digest),
          ]),
        )
      }

      // Configuration and BundleSettings files, change count, and setting problems.
      if policy.kind is (Configuration | BundleSettings) {
        let count = policy.change_count.unwrap_or(0)
        header_parts.push(
          @html.div(class="mc-rules-pills", [
            @html.span(
              class="mc-pill-muted",
              "\{count} \{plural_word(count, "change", "changes")}",
            ),
          ]),
        )
        if policy.files is Some(files) && !files.is_empty() {
          header_parts.push(
            @html.p(
              class="mc-rules-score-note",
              "Files: \{files.iter().collect().join(", ")}",
            ),
          )
        }
        let matches_policy_path = (path : String) => {
          match policy.files {
            Some(fs) => fs.contains(path) || path == policy.name
            None => path == policy.name
          }
        }
        let cfg_problems = plan.problems
          .iter()
          .filter(prob => {
            match prob {
              Setting(path~, ..) | File(path~, ..) => matches_policy_path(path)
              _ => false
            }
          })
          .collect()
        for prob in cfg_problems {
          header_parts.push(
            @html.p(class="mc-rules-score-note", format_problem(prob)),
          )
        }
      }

      // Declared vs in-plan rule counts when they differ.
      if policy.kind
        is (Profile | BuiltInRuleSet | MergeRules | RulePack | RegoPolicy) {
        let in_plan = plan.rules
          .iter()
          .filter(r => r.policy == policy.key)
          .count()
        if in_plan < policy.declared_rule_count {
          header_parts.push(
            @html.p(
              class="mc-rules-score-note",
              "Declares \{policy.declared_rule_count} \{plural_word(policy.declared_rule_count, "rule", "rules")}, \{in_plan} in this plan.",
            ),
          )
        }
      }

      // Score note (omitted for TooLarge / Unreadable files).
      if !(policy.file is Some(TooLarge(..) | Unreadable(..))) {
        for note in policy_score_note(policy) {
          header_parts.push(note)
        }
      }

      @html.div(class="mc-rules-policy-header", header_parts)
    }
  }
}

///|
fn filter_chips_view(
  counts : @state.RuleChipCounts,
  active : @state.RuleFilter,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let chips = @state.RuleFilter::all()
    .iter()
    .map(filter => {
      let count = counts.for_filter(filter)
      let is_active = active == filter
      let aria = "\{filter.label()}, \{count} \{plural_word(count, "rule", "rules")}"
      @html.button(
        type_="button",
        class=if is_active { "mc-chip-btn active" } else { "mc-chip-btn" },
        attrs=@html.Attrs::build()
          .aria_pressed(is_active.to_string())
          .aria_label(aria),
        on_click=emit(RulesFilterChosen(filter)),
        "\{filter.label()} \{count}",
      )
    })
    .collect()
  @html.div(
    class="mc-rules-chips",
    attrs=@html.Attrs::build().role("group").aria_label("Filter rules"),
    chips,
  )
}

///|
fn rule_row_view(
  rule : @app.WirePlannedRule,
  sel : @state.SelectedRule,
  is_selected : Bool,
  all_options : ReadOnlyArray[@state.SelectedRule],
  current : @state.SelectedRule?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let inactive = @state.is_inactive_rule(rule)
  let refused = @state.rule_has_refused_replacement(rule)
  let sev_text = severity_label(rule.severity)
  let dot_class = if inactive {
    "mc-rules-sev-dot inactive"
  } else {
    "mc-rules-sev-dot \{sev_text}"
  }
  let dot_aria = if inactive { "\{sev_text}, not active" } else { sev_text }
  let trail : @html.Html = match rule.state {
    TurnedOff(..) => @html.span(class="mc-rules-row-trail", "off")
    Replaced(..) => @html.span(class="mc-rules-row-trail", "replaced")
    Active =>
      if refused {
        @html.span(class="mc-rules-row-trail refused", "refused")
      } else if rule.weight > @numerics.Decimal::zero() {
        @html.span(class="mc-rules-row-trail", rule.weight.to_string())
      } else {
        @html.nothing
      }
  }
  @html.button(
    id=@state.rules_rule_option_id(sel),
    type_="button",
    class="mc-rules-row",
    attrs=@html.Attrs::build()
      .role("option")
      .aria_selected(is_selected.to_string())
      .tabindex(if is_selected { 0 } else { -1 })
      .on_focus(_ => emit(RulesListFocused(RuleListFocus)))
      .on_keydown(event => {
        match
          @state.rules_rule_key_msg(
            key=event.key(),
            composing=event.is_composing(),
            ctrl=event.ctrl_key(),
            alt=event.alt_key(),
            meta=event.meta_key(),
            shift=event.shift_key(),
            all_options,
            current,
          ) {
          Some(msg) => {
            event.prevent_default()
            emit(msg)
          }
          None => @cmd.none
        }
      }),
    on_click=emit(RulesRuleSelected(sel)),
    [
      @html.span(
        class=dot_class,
        attrs=@html.Attrs::build().role("img").aria_label(dot_aria),
        @html.nothing,
      ),
      @html.span(
        class=if inactive {
          "mc-rules-row-name inactive"
        } else {
          "mc-rules-row-name"
        },
        rule.name,
      ),
      trail,
    ],
  )
}

///|
fn rule_listbox_view(
  plan : @app.WorkspaceRulePlan,
  choice : @state.PolicyChoice,
  rows : ReadOnlyArray[@app.WirePlannedRule],
  selected : @state.SelectedRule?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let parsed_rows : Array[(@app.WirePlannedRule, @state.SelectedRule)] = []
  let option_arr : Array[@state.SelectedRule] = []
  for rule in rows {
    if @state.SelectedRule::of_rule(rule) is Some(sel) {
      parsed_rows.push((rule, sel))
      option_arr.push(sel)
    }
  }
  if parsed_rows.is_empty() {
    return @html.div(class="mc-rules-empty", "No rules match this filter.")
  }
  let option_ids = ReadOnlyArray::from_array(option_arr[:])
  let active_sel = match selected {
    Some(s) if option_ids.contains(s) => Some(s)
    _ => option_ids.get(0)
  }
  let items : Array[@html.Html] = []
  let mut last_policy : String? = None
  for pair in parsed_rows {
    let (rule, sel) = pair
    if choice is AllRules && last_policy != Some(rule.policy) {
      last_policy = Some(rule.policy)
      let (kind_text, name_text) = match
        plan.policies.iter().find_first(p => p.key == rule.policy) {
        Some(p) => (policy_kind_label(p.kind), p.name)
        None => ("Policy", rule.policy)
      }
      items.push(
        @html.div(
          class="mc-rules-group-head",
          attrs=@html.Attrs::build().role("presentation"),
          [
            @html.span(kind_text),
            @html.span(class="mc-rules-group-head-name", name_text),
          ],
        ),
      )
    }
    let is_sel = active_sel == Some(sel)
    items.push(rule_row_view(rule, sel, is_sel, option_ids, active_sel, emit))
  }
  @html.div(
    class="mc-rules-listbox",
    attrs=@html.Attrs::build().role("listbox").aria_label("Rules"),
    items,
  )
}

///|
fn gate_listbox_view(
  gates : ReadOnlyArray[@app.WireGateEntry],
  selected_name : @state.GateName?,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let parsed_gates : Array[(@app.WireGateEntry, @state.GateName)] = []
  let name_arr : Array[@state.GateName] = []
  for gate in gates {
    if @state.GateName::of_wire(gate.name) is Some(gn) {
      parsed_gates.push((gate, gn))
      name_arr.push(gn)
    }
  }
  if parsed_gates.is_empty() {
    return @html.div(class="mc-rules-empty", "No gates in this policy.")
  }
  let names = ReadOnlyArray::from_array(name_arr[:])
  let active_name = match selected_name {
    Some(n) if names.contains(n) => Some(n)
    _ => names.get(0)
  }
  let items = parsed_gates
    .iter()
    .map(pair => {
      let (gate, gate_name) = pair
      let is_sel = active_name == Some(gate_name)
      let (dot_cls, dot_label, trail) = match gate.failing {
        Evaluated(failing_items) =>
          if failing_items.is_empty() {
            ("mc-rules-sev-dot info", "passing", "0 failing")
          } else {
            (
              "mc-rules-sev-dot error",
              "failing",
              "\{failing_items.length()} failing",
            )
          }
        Unavailable(_) =>
          ("mc-rules-sev-dot warning", "unavailable", "unavailable")
      }
      @html.button(
        id=@state.rules_gate_option_id(gate_name),
        type_="button",
        class="mc-rules-row",
        attrs=@html.Attrs::build()
          .role("option")
          .aria_selected(is_sel.to_string())
          .tabindex(if is_sel { 0 } else { -1 })
          .on_focus(_ => emit(RulesListFocused(RuleListFocus)))
          .on_keydown(event => {
            match
              @state.rules_gate_key_msg(
                key=event.key(),
                composing=event.is_composing(),
                ctrl=event.ctrl_key(),
                alt=event.alt_key(),
                meta=event.meta_key(),
                shift=event.shift_key(),
                names,
                active_name,
              ) {
              Some(msg) => {
                event.prevent_default()
                emit(msg)
              }
              None => @cmd.none
            }
          }),
        on_click=emit(RulesGateSelected(gate_name)),
        [
          @html.span(
            class=dot_cls,
            attrs=@html.Attrs::build().role("img").aria_label(dot_label),
            @html.nothing,
          ),
          @html.span(class="mc-rules-row-name", gate.name),
          @html.span(class="mc-rules-row-trail", trail),
        ],
      )
    })
    .collect()
  @html.div(
    class="mc-rules-listbox",
    attrs=@html.Attrs::build().role("listbox").aria_label("Gates"),
    items,
  )
}

///|
fn rule_is_active_by_name(plan : @app.WorkspaceRulePlan, name : String) -> Bool {
  match plan.rules.iter().find_first(r => r.name == name) {
    Some(r) => r.state is Active
    None => false
  }
}

///|
/// Builds the inactive / refused replacement explanatory notes for the `Rule`
/// tab, reporting which named rules run from their final states (UI-1).
fn rule_status_notes(
  plan : @app.WorkspaceRulePlan,
  rule : @app.WirePlannedRule,
) -> Array[@html.Html] {
  let notes : Array[@html.Html] = []
  match rule.state {
    Active => ()
    TurnedOff(by~) => {
      let who = match by {
        PolicyRoot => "The configuration turns this rule off."
        BundleLayer(label~) =>
          "The bundle layer of \{label} turns this rule off."
      }
      notes.push(
        @html.div(class="mc-rules-note-box", "\{who} This rule does not run."),
      )
    }
    Replaced(by~) => {
      let replacer_runs = rule_is_active_by_name(plan, by)
      let replacer_status = if replacer_runs {
        "\{by} runs."
      } else {
        "\{by} does not run."
      }
      notes.push(
        @html.div(
          class="mc-rules-note-box",
          "Replaced by \{by}. This rule does not run; \{replacer_status}",
        ),
      )
    }
  }
  let self_active = rule.state is Active
  for step in rule.steps {
    for sc in step.changes {
      match (sc.change, sc.result) {
        (ReplacedBy(rule=other), Refused(reason)) => {
          let other_active = rule_is_active_by_name(plan, other)
          let outcome = match (self_active, other_active) {
            (true, true) => "Both \{rule.name} and \{other} run."
            (true, false) => "\{rule.name} runs, and \{other} does not run."
            (false, true) => "\{rule.name} does not run, and \{other} runs."
            (false, false) => "Neither \{rule.name} nor \{other} runs."
          }
          notes.push(
            @html.div(
              class="mc-rules-note-box",
              "\{other} (\{format_change_source(sc.source)}) asked to replace this rule. Refused: \{format_refusal_reason(reason)}. \{outcome}",
            ),
          )
        }
        (Replaces(rule=other), Refused(reason)) => {
          let other_active = rule_is_active_by_name(plan, other)
          let outcome = match (self_active, other_active) {
            (true, true) => "Both \{rule.name} and \{other} run."
            (true, false) => "\{rule.name} runs, and \{other} does not run."
            (false, true) => "\{rule.name} does not run, and \{other} runs."
            (false, false) => "Neither \{rule.name} nor \{other} runs."
          }
          notes.push(
            @html.div(
              class="mc-rules-note-box",
              "This rule (\{format_change_source(sc.source)}) asked to replace \{other}. Refused: \{format_refusal_reason(reason)}. \{outcome}",
            ),
          )
        }
        _ => ()
      }
    }
  }
  notes
}

///|
fn scope_field_label(field : @app.WireScopeField) -> String {
  match field {
    SharedExclusions => "Shared exclusions"
    Targets => "Targets"
    Exclusions => "Exclusions"
  }
}

///|
fn scope_summary(item : @app.WireScopeDecision, name : String) -> String {
  let base = scope_field_label(item.field)
  let label = match item.owner {
    Some(owner) if owner != name => base + " (" + owner + ")"
    _ => base
  }
  let values = if item.selectors.is_empty() {
    "none"
  } else {
    item.selectors.join(", ")
  }
  label + " · " + values
}

///|
fn rule_tab_content(
  plan : @app.WorkspaceRulePlan,
  rule : @app.WirePlannedRule,
  policy : @app.WirePolicy?,
) -> @html.Html {
  let parts : Array[@html.Html] = []
  if rule.description is Some(desc) && !desc.is_empty() {
    parts.push(@html.p(class="mc-rules-desc", desc))
  }
  for note in rule_status_notes(plan, rule) {
    parts.push(note)
  }
  let dl_items : Array[@html.Html] = []
  let effective = rule.scope_history
    .iter()
    .filter(s => s.outcome is Effective)
    .collect()
  dl_items.push(@html.dt("Rule scope"))
  if !effective.any(s => s.field is Targets) {
    dl_items.push(@html.dd("All targets"))
  }
  for item in effective {
    dl_items.push(@html.dd(scope_summary(item, rule.name)))
  }
  if !effective.any(s => !(s.field is Targets)) {
    dl_items.push(@html.dd("No exclusions"))
  }
  if rule.selector_text is Some(sel) {
    dl_items.push(@html.dt("Applies to"))
    dl_items.push(@html.dd(@html.code(class="mc-rules-code-inline", sel)))
  }
  dl_items.push(@html.dt("Check"))
  dl_items.push(
    @html.dd(@html.code(class="mc-rules-code-inline", rule.check_text)),
  )
  let defined_text = match policy {
    Some(p) =>
      "\{layer_label(rule.defined_in)}, \{policy_kind_lower(p.kind)} \{p.name}"
    None => "\{layer_label(rule.defined_in)}, \{rule.policy}"
  }
  dl_items.push(@html.dt("Defined in"))
  dl_items.push(@html.dd(defined_text))
  dl_items.push(@html.dt("Counts facts of"))
  dl_items.push(@html.dd(format_counted_facts(rule.counted)))
  let sev_text = if rule.severity == rule.default_severity {
    "\{severity_label(rule.severity)} (default)"
  } else {
    "\{severity_label(rule.severity)}, default \{severity_label(rule.default_severity)}"
  }
  dl_items.push(@html.dt("Severity"))
  dl_items.push(@html.dd(sev_text))
  let is_merge_rule = match policy {
    Some(p) => p.kind is MergeRules
    None => rule.counted is (MergeDecisions | ClassifierProblems)
  }
  let zero = @numerics.Decimal::zero()
  let weight_text = if is_merge_rule {
    "none (no points)"
  } else if rule.weight == zero && rule.default_weight == zero {
    "none"
  } else if rule.weight == rule.default_weight {
    "\{rule.weight.to_string()} for each finding"
  } else if rule.weight == zero {
    "none, default \{rule.default_weight.to_string()}"
  } else {
    "\{rule.weight.to_string()} for each finding, default \{rule.default_weight.to_string()}"
  }
  dl_items.push(@html.dt("Weight"))
  dl_items.push(@html.dd(weight_text))

  parts.push(@html.dl(class="mc-rules-dl", dl_items))
  @html.fragment(parts)
}

///|
fn layers_tab_content(
  plan : @app.WorkspaceRulePlan,
  rule : @app.WirePlannedRule,
  policy : @app.WirePolicy?,
) -> @html.Html {
  let origin_title = match policy {
    Some(p) => "\{policy_kind_label(p.kind)} \{p.name}"
    None => rule.policy
  }
  let steps_items : Array[@html.Html] = [
    @html.li(class="mc-rules-step origin", [
      @html.span(class="mc-rules-step-title", origin_title),
      @html.span(
        class="mc-rules-step-body",
        "Defines the rule: \{severity_label(rule.default_severity)}, weight \{rule.default_weight.to_string()}",
      ),
    ]),
  ]
  for item in rule.scope_history {
    let status = match item.outcome {
      Refused => "Refused"
      Effective => "Applied"
      Superseded => "Superseded"
    }
    let origin = item.origin.unwrap_or(layer_label(item.layer))
    steps_items.push(
      @html.li(class="mc-rules-step", [
        @html.span(class="mc-rules-step-title", status + " · " + origin),
        @html.span(class="mc-rules-step-body", scope_summary(item, rule.name)),
      ]),
    )
  }
  for step in rule.steps {
    // VIEW-10: in the scope of the policy root, never show a bundle layer step.
    if plan.scope is PolicyRoot && step.layer is BundleLayer(_) {
      continue
    }
    let step_cls = if step.changes.is_empty() {
      "mc-rules-step noop"
    } else {
      "mc-rules-step"
    }
    let body : @html.Html = if step.changes.is_empty() {
      @html.span(class="mc-rules-step-body", "No change.")
    } else {
      @html.ul(
        class="mc-rules-step-changes",
        step.changes
        .iter()
        .map(sc => @html.li(class="mc-rules-step-body", format_step_change(sc)))
        .collect(),
      )
    }
    steps_items.push(
      @html.li(class=step_cls, [
        @html.span(class="mc-rules-step-title", layer_label(step.layer)),
        body,
      ]),
    )
  }
  let children : Array[@html.Html] = [
    @html.ol(class="mc-rules-timeline", steps_items),
  ]
  if plan.scope is PolicyRoot {
    children.push(
      @html.p(
        class="mc-rules-hint",
        "Select the scope of a bundle to see its layer",
      ),
    )
  }
  @html.fragment(children)
}

///|
fn finding_subject_text(subject : @app.WireFindingSubject) -> String {
  match subject {
    Document(path~) => path
    PolicyFile(path~) => path
    Configuration(path~) => path
    Other(label~) => label
  }
}

///|
fn findings_tab_content(
  model : Model,
  emit : @cmd.Emit[Msg],
  plan : @app.WorkspaceRulePlan,
  rule : @app.WirePlannedRule,
) -> @html.Html {
  if rule.findings.is_empty() && rule.finding_count == 0 {
    return @html.p(class="mc-rules-desc", "No findings in this scope.")
  }
  let zero = @numerics.Decimal::zero()
  let documents = model.document_destinations()
  let rows = rule.findings
    .iter()
    .map(f => {
      let meta : Array[@html.Html] = []
      if f.line is Some(line) {
        meta.push(@html.span("line \{line}"))
      }
      if plan.scope is PolicyRoot {
        let scope_text = match f.evaluated_in {
          PolicyRoot => "policy root"
          Bundle(source~) => bundle_label_for_source(plan, source)
        }
        meta.push(@html.span(class="mc-chip-tag", scope_text))
      }
      let score_or_sev = if f.points > zero {
        @html.span("-\{f.points.to_string()}")
      } else {
        @html.span(
          class=severity_pill_class(f.severity),
          severity_label(f.severity),
        )
      }
      meta.push(score_or_sev)
      let body : Array[@html.Html] = [
        @html.span(class="mc-rules-finding-top", [
          @html.span(
            class="mc-rules-finding-subject",
            finding_subject_text(f.subject),
          ),
          @html.span(class="mc-rules-finding-meta", meta),
        ]),
        if f.message.is_empty() {
          @html.nothing
        } else {
          @html.span(class="mc-rules-finding-msg", f.message)
        },
      ]
      if @state.finding_problem(rule.name, f) is Some(problem) &&
        !(model.problem_destination_among(documents, problem) is NoDestination) {
        @html.li(
          class="mc-rules-finding",
          @html.button(
            type_="button",
            class="mc-finding-open",
            on_click=emit(FindingActivated(problem)),
            body,
          ),
        )
      } else {
        @html.li(class="mc-rules-finding", body)
      }
    })
    .collect()
  let parts : Array[@html.Html] = [@html.ul(class="mc-rules-findings", rows)]
  if rule.finding_count > rule.findings.length() {
    let remaining = rule.finding_count - rule.findings.length()
    parts.push(@html.p(class="mc-rules-hint", "and \{remaining} more"))
  }
  @html.fragment(parts)
}

///|
fn format_line_span(span : @app.WireLineSpan) -> String {
  if span.start_line() == span.end_line() {
    "line \{span.start_line()}"
  } else {
    "lines \{span.start_line()}–\{span.end_line()}"
  }
}

///|
fn definition_code_language(
  lang : @app.WireDefinitionLanguage,
) -> @ui.CodeLanguage {
  match lang {
    Yaml => Yaml
    Rego => Rego
  }
}

///|
fn definition_tab_content(
  model : Model,
  target : @app.WireRuleDefinitionTarget,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  match model.active_rule_definition_load(target) {
    None | Some(RuleDefinitionLoading) =>
      @html.div(
        class="mc-rules-def-loading",
        attrs=@html.Attrs::build().aria_busy("true"),
        @html.p(class="mc-rules-desc", "Loading definition…"),
      )
    Some(RuleDefinitionRefused(reason)) =>
      @html.div(class="mc-rules-note-box", "Definition unavailable: \{reason}")
    Some(RuleDefinitionUndecodable) =>
      @html.div(
        class="mc-rules-note-box",
        "Could not read the reply of read_rule_definition.",
      )
    Some(RuleDefinitionReady(reply)) =>
      match reply {
        Source(kind=_, language~, source~, path~, span~, digest~, note~) => {
          let meta_parts : Array[@html.Html] = []
          let location_label = match path {
            Some(p) => p
            None => "mc.gates"
          }
          meta_parts.push(@html.span(class="mc-rules-def-path", location_label))
          if span is Some(s) {
            meta_parts.push(
              @html.span(class="mc-pill-muted", format_line_span(s)),
            )
          }
          if digest is Some(d) {
            meta_parts.push(short_digest_chip(d))
          }
          let blocks : Array[@html.Html] = [
            @html.div(class="mc-rules-def-meta", meta_parts),
          ]
          if note is Some(n) && !n.is_empty() {
            blocks.push(@html.p(class="mc-rules-score-note", n))
          }
          let copy_id = @state.rules_definition_copy_id(target)
          blocks.push(
            @ui.code_viewer(
              source,
              lang=definition_code_language(language),
              label="Rule definition from \{location_label}",
              copy_id~,
              word_wrap=model.word_wrap,
              on_toggle_wrap=emit(WordWrapToggled),
              on_copy=(src, btn_id) => emit(CopyCodeRequested(src, btn_id)),
            ),
          )
          @html.fragment(blocks)
        }
        BuiltInEngine(summary~, ..) => @html.p(class="mc-rules-desc", summary)
        NotFound(reason~) => @html.div(class="mc-rules-note-box", reason)
        Unavailable(reason~, ..) => @html.div(class="mc-rules-note-box", reason)
      }
  }
}

///|
fn rule_detail_pane(
  model : Model,
  plan : @app.WorkspaceRulePlan,
  rule : @app.WirePlannedRule?,
  tab : @state.RuleTab,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard rule is Some(r) else {
    return @html.div(
      class="mc-rules-detail-pane",
      @html.p(class="mc-rules-desc", "Select a rule to inspect its details."),
    )
  }
  let policy = plan.policies.iter().find_first(p => p.key == r.policy)
  let policy_name = match policy {
    Some(p) => p.name
    None => r.policy
  }
  let is_merge_rule = match policy {
    Some(p) => p.kind is MergeRules
    None => r.counted is (MergeDecisions | ClassifierProblems)
  }
  let has_definition = @state.is_rule_with_definition(r)
  let active_tab = tab.effective(has_definition~)
  let pills : Array[@html.Html] = [
    @html.span(
      class=severity_pill_class(r.severity),
      severity_label(r.severity),
    ),
  ]
  if is_merge_rule {
    pills.push(@html.span(class="mc-pill-muted", "no points"))
  } else if r.weight > @numerics.Decimal::zero() {
    pills.push(
      @html.span(class="mc-pill-muted", "\{r.weight.to_string()} points"),
    )
  } else {
    pills.push(@html.span(class="mc-pill-muted", "no weight"))
  }
  match r.state {
    Active => ()
    TurnedOff(..) => pills.push(@html.span(class="mc-pill-muted", "turned off"))
    Replaced(..) => pills.push(@html.span(class="mc-pill-muted", "replaced"))
  }
  if r.overridable {
    pills.push(@html.span(class="mc-pill-muted", "overridable"))
  }
  if @state.rule_has_refused_replacement(r) {
    pills.push(@html.span(class="mc-pill-warn", "replacement refused"))
  }

  let tab_buttons = @state.RuleTab::for_rule(has_definition~)
    .iter()
    .map(t => {
      let is_active = active_tab == t
      let label = match t {
        FindingsTab => "Findings \{r.finding_count}"
        RuleTab | DefinitionTab | LayersTab => t.label()
      }
      @html.button(
        id=@state.rules_detail_tab_id(t),
        type_="button",
        class="mc-rules-tab",
        attrs=@html.Attrs::build()
          .role("tab")
          .aria_selected(is_active.to_string())
          .aria_controls(@state.rules_detail_panel_id(t))
          .tabindex(if is_active { 0 } else { -1 })
          .on_keydown(event => {
            match
              @state.rules_tab_key_msg(
                key=event.key(),
                composing=event.is_composing(),
                ctrl=event.ctrl_key(),
                alt=event.alt_key(),
                meta=event.meta_key(),
                shift=event.shift_key(),
                active_tab,
                has_definition~,
              ) {
              Some(msg) => {
                event.prevent_default()
                emit(msg)
              }
              None => @cmd.none
            }
          }),
        on_click=emit(RulesTabChosen(t)),
        label,
      )
    })
    .collect()

  let panel_body = match active_tab {
    RuleTab => rule_tab_content(plan, r, policy)
    DefinitionTab => {
      let target_opt : @app.WireRuleDefinitionTarget? = Some(
        @app.WireRuleDefinitionTarget::rule(policy=r.policy, name=r.name),
      ) catch {
        _ => None
      }
      match target_opt {
        Some(target) => definition_tab_content(model, target, emit)
        None =>
          @html.div(
            class="mc-rules-note-box",
            "Invalid rule definition target.",
          )
      }
    }
    LayersTab => layers_tab_content(plan, r, policy)
    FindingsTab => findings_tab_content(model, emit, plan, r)
  }

  @html.div(class="mc-rules-detail-pane", [
    @html.div(class="mc-rules-detail-head", [
      @html.span(class="mc-rules-header-eyebrow", "Rule, \{policy_name}"),
      @html.h2(
        id=@state.rules_detail_heading_id,
        class="mc-rules-detail-heading",
        attrs=@html.Attrs::build().tabindex(-1),
        r.name,
      ),
      @html.div(class="mc-rules-pills", pills),
    ]),
    @html.div(
      class="mc-rules-tablist",
      attrs=@html.Attrs::build().role("tablist").aria_label("Rule detail"),
      tab_buttons,
    ),
    @html.div(
      id=@state.rules_detail_panel_id(active_tab),
      class="mc-rules-tabpanel",
      attrs=@html.Attrs::build()
        .role("tabpanel")
        .aria_labelledby(@state.rules_detail_tab_id(active_tab)),
      panel_body,
    ),
  ])
}

///|
fn gate_detail_pane(
  model : Model,
  gates : ReadOnlyArray[@app.WireGateEntry],
  selected_name : @state.GateName?,
  gate_tab : @state.GateTab,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let active = match selected_name {
    Some(n) =>
      match gates.iter().find_first(g => g.name == n.as_str()) {
        Some(found) => Some(found)
        None => gates.get(0)
      }
    None => gates.get(0)
  }
  guard active is Some(gate) else {
    return @html.div(
      class="mc-rules-detail-pane",
      @html.p(class="mc-rules-desc", "No gate selected."),
    )
  }
  let allow_pill = if gate.in_allow {
    @html.span(class="mc-pill-brand", "Required by allow")
  } else {
    @html.span(class="mc-pill-muted", "Not required by allow")
  }
  let failing_body : @html.Html = match gate.failing {
    Evaluated(items) =>
      if items.is_empty() {
        @html.p(class="mc-rules-desc", "No live items fail this gate.")
      } else {
        @html.ul(
          class="mc-rules-findings",
          items
          .iter()
          .map(id => {
            @html.li(
              class="mc-rules-finding",
              @html.span(class="mc-rules-finding-subject", id),
            )
          })
          .collect(),
        )
      }
    Unavailable(reason~) =>
      @html.div(
        class="mc-rules-note-box",
        "Failing items are not available: \{reason}",
      )
  }
  let tab_buttons = @state.GateTab::all()
    .iter()
    .map(t => {
      let is_active = gate_tab == t
      @html.button(
        id=@state.rules_gate_tab_id(t),
        type_="button",
        class="mc-rules-tab",
        attrs=@html.Attrs::build()
          .role("tab")
          .aria_selected(is_active.to_string())
          .aria_controls(@state.rules_gate_panel_id(t))
          .tabindex(if is_active { 0 } else { -1 })
          .on_keydown(event => {
            match
              @state.rules_gate_tab_key_msg(
                key=event.key(),
                composing=event.is_composing(),
                ctrl=event.ctrl_key(),
                alt=event.alt_key(),
                meta=event.meta_key(),
                shift=event.shift_key(),
                gate_tab,
              ) {
              Some(msg) => {
                event.prevent_default()
                emit(msg)
              }
              None => @cmd.none
            }
          }),
        on_click=emit(RulesGateTabChosen(t)),
        t.label(),
      )
    })
    .collect()
  let panel_body : @html.Html = match gate_tab {
    GateInfoTab =>
      @html.fragment([
        @html.p(class="mc-rules-desc", gate.description),
        @html.span(class="mc-rules-header-eyebrow", "Failing live items"),
        failing_body,
      ])
    GateDefinitionTab => {
      let target_opt : @app.WireRuleDefinitionTarget? = Some(
        @app.WireRuleDefinitionTarget::gate(name=gate.name),
      ) catch {
        _ => None
      }
      match target_opt {
        Some(target) => definition_tab_content(model, target, emit)
        None =>
          @html.div(
            class="mc-rules-note-box",
            "Invalid gate definition target.",
          )
      }
    }
  }
  @html.div(class="mc-rules-detail-pane", [
    @html.div(class="mc-rules-detail-head", [
      @html.span(class="mc-rules-header-eyebrow", "Gate policy, mc.gates"),
      @html.h2(
        id=@state.rules_detail_heading_id,
        class="mc-rules-detail-heading gate",
        attrs=@html.Attrs::build().tabindex(-1),
        gate.name,
      ),
      @html.div(class="mc-rules-pills", [allow_pill]),
    ]),
    @html.div(
      class="mc-rules-tablist",
      attrs=@html.Attrs::build().role("tablist").aria_label("Gate detail"),
      tab_buttons,
    ),
    @html.div(
      id=@state.rules_gate_panel_id(gate_tab),
      class="mc-rules-tabpanel",
      attrs=@html.Attrs::build()
        .role("tabpanel")
        .aria_labelledby(@state.rules_gate_tab_id(gate_tab)),
      panel_body,
    ),
  ])
}

///|
fn problems_banner_view(plan : @app.WorkspaceRulePlan) -> @html.Html {
  let notices : Array[@html.Html] = []
  for prob in plan.problems {
    notices.push(@html.div(format_problem(prob)))
  }
  if plan.completeness is Incomplete(omitted~) {
    notices.push(@html.div(format_omitted_work(plan, omitted)))
  }
  if notices.is_empty() {
    @html.nothing
  } else {
    @html.div(
      class="mc-rules-problems",
      attrs=@html.Attrs::build().role("status"),
      notices,
    )
  }
}

///|
fn notice_card_with_actions(
  title : String,
  body : String,
  actions : Array[@html.Html],
) -> @html.Html {
  @html.div(
    class="mc-rules-notice-wrap",
    @html.div(
      class="mc-surface-card",
      style=[
        "max-width:38rem;padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:0.75rem",
      ],
      [
        @html.h2(
          id=@state.rules_list_heading_id,
          style=["margin:0;font-size:1rem;font-weight:650"],
          attrs=@html.Attrs::build().tabindex(-1),
          title,
        ),
        @html.p(class="mc-rules-desc", body),
        @html.div(
          style=["display:flex;flex-wrap:wrap;gap:0.5rem;align-items:center"],
          actions,
        ),
      ],
    ),
  )
}

///|
/// Top-level `Rules` view of the Knowledge perspective (UI-1 through UI-6).
fn rules_workbench(model : Model, emit : @cmd.Emit[Msg]) -> PerspectiveView {
  guard model.active_workspace_ref() is Some(_) else {
    return PerspectiveView::of_canvas(
      @html.div(
        class="mc-rules-notice-wrap",
        @html.div(
          class="mc-surface-card",
          style=[
            "max-width:36rem;padding:1.25rem 1.5rem;display:flex;flex-direction:column;gap:0.5rem",
          ],
          [
            @html.h2(style=["margin:0;font-size:1rem;font-weight:650"], "Rules"),
            @html.p(
              class="mc-rules-desc",
              "The Rules view needs a live workspace.",
            ),
          ],
        ),
      ),
    )
  }
  let rp = model.rule_plans
  match model.active_rule_plan_load() {
    Some(RulePlanTooLarge(limit_bytes~, size_bytes~, policies~, rules~)) => {
      // Spec: show a notice with limit, size, policies and rules, and NO pane.
      let actions : Array[@html.Html] = [refresh_button_view(emit)]
      if rp.scope is Bundle(_) {
        actions.push(
          @html.button(
            id="mc-rules-back-to-root",
            type_="button",
            class="mc-rules-refresh-btn",
            on_click=emit(RulesScopeChosen(PolicyRoot)),
            "Policy root",
          ),
        )
      }
      PerspectiveView::of_canvas(
        notice_card_with_actions(
          "Rule plan is too large for a reply",
          "This rule plan has \{policies} \{plural_word(policies, "policy", "policies")} and \{rules} \{plural_word(rules, "rule", "rules")} (\{size_bytes} bytes), which exceeds the reply limit of \{limit_bytes} bytes.",
          actions,
        ),
      )
    }
    Some(RulePlanUndecodable) => {
      let nav = model
        .known_rule_plan()
        .map(known => policies_dock_panel(known, rp.policy, emit))
      {
        navigation: nav,
        canvas: notice_card_with_actions(
          "Could not read rule plan",
          @state.rule_plan_decode_notice(),
          [refresh_button_view(emit)],
        ),
        inspector: [],
      }
    }
    Some(RulePlanRefused(reason)) => {
      let nav = model
        .known_rule_plan()
        .map(known => policies_dock_panel(known, rp.policy, emit))
      {
        navigation: nav,
        canvas: notice_card_with_actions("Rule plan unavailable", reason, [
          refresh_button_view(emit),
        ]),
        inspector: [],
      }
    }
    None | Some(RulePlanLoading) => {
      let nav = model
        .known_rule_plan()
        .map(known => policies_dock_panel(known, rp.policy, emit))
      let loading_canvas = @html.div(class="mc-rules-canvas", [
        @html.div(
          class="mc-rules-list-pane",
          attrs=@html.Attrs::build().aria_busy("true"),
          [
            @html.div(class="mc-rules-policy-header", [
              @html.h2(
                id=@state.rules_list_heading_id,
                class="mc-rules-list-heading all-rules",
                attrs=@html.Attrs::build().tabindex(-1),
                "Loading rule plan…",
              ),
            ]),
            @html.div(class="mc-rules-empty", "Loading rules for this scope…"),
          ],
        ),
        @html.div(
          class="mc-rules-detail-pane",
          @html.p(class="mc-rules-desc", "Loading rule details…"),
        ),
      ])
      { navigation: nav, canvas: loading_canvas, inspector: [], }
    }
    Some(RulePlanReady(plan)) => {
      let nav = policies_dock_panel(plan, rp.policy, emit)
      let is_gate_policy = match @state.selected_policy_entry(plan, rp.policy) {
        Some(p) => p.kind is GatePolicy
        None => false
      }
      let (list_body, detail_pane) = if is_gate_policy {
        (
          gate_listbox_view(plan.gates.gates, rp.selected_gate, emit),
          gate_detail_pane(
            model,
            plan.gates.gates,
            rp.selected_gate,
            rp.gate_tab,
            emit,
          ),
        )
      } else {
        let proj = @state.project_rule_list(plan, rp.policy, rp.filter)
        let active_rule = @state.selected_rule_entry(
          proj.rows,
          rp.selected_rule,
        )
        (
          @html.fragment([
            filter_chips_view(proj.counts, rp.filter, emit),
            rule_listbox_view(
              plan,
              rp.policy,
              proj.rows,
              rp.selected_rule,
              emit,
            ),
          ]),
          rule_detail_pane(model, plan, active_rule, rp.tab, emit),
        )
      }
      let canvas = @html.div(class="mc-rules-canvas", [
        @html.div(class="mc-rules-list-pane", [
          problems_banner_view(plan),
          policy_header_view(model, plan, rp.policy, rp.scope, emit),
          list_body,
        ]),
        detail_pane,
      ])
      { navigation: Some(nav), canvas, inspector: [], }
    }
  }
}
