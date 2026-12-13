// Pure projection helpers bridging `@product.PolicyEvaluation` and catalog
// capability/policy structures into `@app` wire DTOs (design CAT-1, POL-1).

///|
fn wire_assurance_tier(tier : @product.AssuranceTier) -> @app.AssuranceTier {
  match tier {
    SeparateActors => SeparateActors
    IndependentReview => IndependentReview
    IndependentHumanApproval => IndependentHumanApproval
  }
}

///|
fn wire_policy_status(status : @product.PolicyStatus) -> @app.PolicyStatus {
  match status {
    Active => Active
    Proposed => Proposed
  }
}

///|
fn wire_link_provenance(prov : @product.LinkProvenance) -> @app.LinkProvenance {
  match prov {
    Declared => Declared
    Discovered => Discovered
  }
}

///|
fn wire_capability_availability(
  av : @product.CapabilityAvailability,
) -> @app.CapabilityAvailability {
  match av {
    Available => Available
    Proposed => Proposed
    Custom(s) => Custom(s)
  }
}

///|
fn wire_policy_obligation(
  ob : @product.PolicyObligation,
) -> @app.PolicyObligationDto {
  match ob {
    Require(c) => Require(c.to_string())
    Prohibit(c) => Prohibit(c.to_string())
  }
}

///|
fn wire_policy_conflict(
  conflict : @product.PolicyConflict,
) -> @app.PolicyConflictDto {
  match conflict {
    WeakeningAttempted(
      higher_authority~,
      higher_minimum~,
      lower_authority~,
      lower_minimum~,
      rule_id~,
    ) =>
      WeakeningAttempted(
        higher_authority=higher_authority.label(),
        higher_minimum=wire_assurance_tier(higher_minimum),
        lower_authority=lower_authority.label(),
        lower_minimum=wire_assurance_tier(lower_minimum),
        rule_id~,
      )
    ObligationContradiction(condition~, require_authority~, prohibit_authority~) =>
      ObligationContradiction(
        condition=condition.to_string(),
        require_authority=require_authority.label(),
        prohibit_authority=prohibit_authority.label(),
      )
    CategoryContradiction(
      scheme~,
      first_category~,
      first_authority~,
      second_category~,
      second_authority~,
    ) =>
      CategoryContradiction(
        scheme=scheme.to_string(),
        first_category=first_category.to_string(),
        first_authority=first_authority.label(),
        second_category=second_category.to_string(),
        second_authority=second_authority.label(),
      )
  }
}

///|
fn wire_matched_rule(
  rule : @product.MatchedPolicyRule,
) -> @app.MatchedPolicyRuleDto {
  {
    rule_id: rule.rule_id,
    scheme: rule.scheme.to_string(),
    status: wire_policy_status(rule.status),
    authority: rule.authority.label(),
    minimum: wire_assurance_tier(rule.minimum),
    obligations: ReadOnlyArray::from_array(
      rule.obligations.iter().map(wire_policy_obligation).collect(),
    ),
    rationale: rule.rationale,
  }
}

///|
fn wire_classification(
  cls : @product.RiskClassificationState,
) -> @app.RiskClassificationDto {
  match cls {
    Classified(scheme~, category~, status~, reason~, provenance~) =>
      Classified(
        scheme=scheme.to_string(),
        category=category.to_string(),
        status=wire_policy_status(status),
        reason~,
        provenance=wire_link_provenance(provenance),
      )
    MissingRequired(scheme~, reason~) =>
      MissingRequired(scheme=scheme.to_string(), reason~)
    NotRequired => NotRequired
  }
}

///|
/// Converts a pure `@product.PolicyEvaluation` into its wire DTO summary.
pub fn policy_summary_of_evaluation(
  eval : @product.PolicyEvaluation,
) -> @app.PolicyApplicabilitySummary {
  {
    effective_minimum: wire_assurance_tier(eval.effective_minimum),
    proposed_minimum: eval.proposed_minimum.map(wire_assurance_tier),
    obligations: ReadOnlyArray::from_array(
      eval.obligations.iter().map(wire_policy_obligation).collect(),
    ),
    proposed_obligations: ReadOnlyArray::from_array(
      eval.proposed_obligations.iter().map(wire_policy_obligation).collect(),
    ),
    classification: wire_classification(eval.classification),
    unknown_classification: eval.unknown_classification,
    matched_rules: ReadOnlyArray::from_array(
      eval.matched_rules.iter().map(wire_matched_rule).collect(),
    ),
    conflicts: ReadOnlyArray::from_array(
      eval.conflicts.iter().map(wire_policy_conflict).collect(),
    ),
  }
}

///|
fn stable_doc_selector_id(bundle_label : String, doc_path : String) -> String {
  "\{bundle_label}:\{doc_path}"
}

///|
/// Evaluates the configured workspace baseline policy without any catalog
/// documents (used for catalog-free repositories and `--include-baseline`).
pub fn evaluate_baseline_policy(
  policy_config : WorkspacePolicyConfig,
) -> @app.PolicyApplicabilitySummary {
  let eval = @product.evaluate_policy(policy_config.all_rules(), {
    suite: None,
    product: None,
    component: None,
    capability: None,
    source_paths: [],
    activity: None,
    classifications: [],
  })
  policy_summary_of_evaluation(eval)
}
