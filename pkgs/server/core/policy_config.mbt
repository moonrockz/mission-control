// Pure layered configuration decoding for `[policy.baseline]`,
// `[[policy.activities]]`, and `[work]` from `mission-control.toml` and
// `mission-control.local.toml` (design POL-1, WRK-1).
//
// Never reads or writes `.mission-control/workflow.toml`, which workflow
// settings serialization owns.

///|
/// Workspace configuration files read in precedence order for layered
/// `[policy]` and `[work]` settings (committed project files first, then local
/// overrides so `mission-control.local.toml` overrides `mission-control.toml`).
pub let workspace_layered_config_files : ReadOnlyArray[String] = [
  ".config/mission-control/config.yaml", ".config/mission-control/config.yml", ".config/mission-control/config.toml",
  ".mission-control/mission-control.yaml", ".mission-control/mission-control.yml",
  ".mission-control/mission-control.toml", "mission-control.yaml", "mission-control.yml",
  "mission-control.toml", "mission-control.local.yaml", "mission-control.local.yml",
  "mission-control.local.toml",
]

///|
/// Decoded `[policy.baseline]` and `[[policy.activities]]` configuration rules.
#derive(Eq, Debug)
pub(all) struct WorkspacePolicyConfig {
  baseline : @product.PolicyRule
  activities : ReadOnlyArray[@product.PolicyRule]
  problems : ReadOnlyArray[String]
}

///|
/// Decoded `[work]` configuration for personal work sources.
#derive(Eq, Debug)
pub(all) struct WorkspaceWorkConfig {
  github_assignments : Bool
  jira_fixture : String?
  actor : String?
  problems : ReadOnlyArray[String]
}

///|
/// Decoded `[reviews]` configuration for workspace review routing.
#derive(Eq, Debug)
pub(all) struct WorkspaceReviewsConfig {
  reviews_fixture : String?
  actor : String?
  problems : ReadOnlyArray[String]
}

///|
/// Decoded `[dry]` configuration for optional workspace-confined source
/// reuse snapshot inspection (Wave 7 DEC-3).
#derive(Eq, Debug)
pub(all) struct WorkspaceDryConfig {
  snapshot : String?
  problems : ReadOnlyArray[String]
}

///|
/// Decoded `[workflow_ledger.retention]` opt-in retention policy configuration
/// (`add-workflow-ledger` ARC-1). Absent by default (`configured: false`),
/// meaning zero archiving or local compaction occurs without an explicit rule.
#derive(Eq, Debug)
pub(all) struct WorkspaceWorkflowLedgerRetentionConfig {
  configured : Bool
  allow_archive : Bool
  allow_local_compaction : Bool
  allow_withdrawn_without_delivery : Bool
  min_completed_age_ms : Int64
  allowed_scopes : ReadOnlyArray[@app.WireReportScope]
  allowed_detail_classes : ReadOnlyArray[@app.WireRetentionDetailClass]
  problems : ReadOnlyArray[String]
}

///|
/// Default `[workflow_ledger.retention]` settings: no policy configured so all
/// local detail stays available (`Scenario: No policy`).
pub fn WorkspaceWorkflowLedgerRetentionConfig::defaults() -> WorkspaceWorkflowLedgerRetentionConfig {
  {
    configured: false,
    allow_archive: false,
    allow_local_compaction: false,
    allow_withdrawn_without_delivery: false,
    min_completed_age_ms: 0L,
    allowed_scopes: [],
    allowed_detail_classes: [],
    problems: [],
  }
}

///|
/// True when a valid `[workflow_ledger.retention]` rule is configured without
/// parse errors.
pub fn WorkspaceWorkflowLedgerRetentionConfig::is_configured(
  self : WorkspaceWorkflowLedgerRetentionConfig,
) -> Bool {
  self.configured && self.problems.is_empty()
}

///|
/// Decoded `[workflow_ledger]` opt-in shared Git journal configuration
/// (`add-workflow-ledger` PUB-1). Disabled by default until explicitly enabled.
#derive(Eq, Debug)
pub(all) struct WorkspaceWorkflowLedgerConfig {
  enabled : Bool
  branch : @app.WireJournalBranchName?
  problems : ReadOnlyArray[String]
}

///|
/// Decoded `[state_store]` opt-in consolidated orphan branch configuration
/// (`STORE-1`). Disabled by default; defaults its branch to
/// `"__mission-control__"` when enabled.
#derive(Eq, Debug)
pub(all) struct WorkspaceStateStoreConfig {
  enabled : Bool
  branch : @app.WireJournalBranchName?
  explicit_branch : Bool
  problems : ReadOnlyArray[String]
}

///|
/// Default `[policy.baseline]` rule when no workspace configuration overrides
/// it: `scheme = "default"`, `minimum = SeparateActors`,
/// `requires_classification = false`, `obligations = []`.
pub fn default_policy_baseline_rule() -> @product.PolicyRule {
  {
    id: "baseline:default",
    scheme: @product.SchemeId::default_scheme(),
    status: Active,
    authority: OrganizationBaseline,
    selector: @product.PolicySelector::any(),
    minimum: SeparateActors,
    obligations: [],
    requires_classification: false,
    rationale: Some("Default workspace baseline policy"),
  }
}

///|
/// Default `[work]` settings: zero personal work sources configured so
/// existing workspaces keep their open-PR `Action items` fallback until opted
/// in.
pub fn WorkspaceWorkConfig::defaults() -> WorkspaceWorkConfig {
  { github_assignments: false, jira_fixture: None, actor: None, problems: [], }
}

///|
/// True when at least one personal work source is configured under `[work]`.
pub fn WorkspaceWorkConfig::has_configured_sources(
  self : WorkspaceWorkConfig,
) -> Bool {
  self.github_assignments || self.jira_fixture is Some(_)
}

///|
/// Default `[reviews]` settings: unconfigured until a workspace opts in.
pub fn WorkspaceReviewsConfig::defaults() -> WorkspaceReviewsConfig {
  { reviews_fixture: None, actor: None, problems: [], }
}

///|
/// True when a review fixture source is configured under `[reviews]`.
pub fn WorkspaceReviewsConfig::has_configured_sources(
  self : WorkspaceReviewsConfig,
) -> Bool {
  self.reviews_fixture is Some(_)
}

///|
/// Default `[dry]` settings: unconfigured until a workspace opts in.
pub fn WorkspaceDryConfig::defaults() -> WorkspaceDryConfig {
  { snapshot: None, problems: [], }
}

///|
/// True when a DRY snapshot path is configured under `[dry]`.
pub fn WorkspaceDryConfig::has_configured_sources(
  self : WorkspaceDryConfig,
) -> Bool {
  self.snapshot is Some(_)
}

///|
/// Default `[workflow_ledger]` settings: opt-in publication disabled.
pub fn WorkspaceWorkflowLedgerConfig::defaults() -> WorkspaceWorkflowLedgerConfig {
  { enabled: false, branch: None, problems: [], }
}

///|
/// True when `[workflow_ledger]` is cleanly enabled with a valid dedicated
/// branch name and zero parse problems.
pub fn WorkspaceWorkflowLedgerConfig::is_configured(
  self : WorkspaceWorkflowLedgerConfig,
) -> Bool {
  self.enabled && self.branch is Some(_) && self.problems.is_empty()
}

///|
/// Default `[state_store]` settings: opt-in consolidated state store disabled.
pub fn WorkspaceStateStoreConfig::defaults() -> WorkspaceStateStoreConfig {
  { enabled: false, branch: None, explicit_branch: false, problems: [], }
}

///|
/// True when `[state_store]` is cleanly enabled with a valid consolidated
/// branch name and zero parse or conflict problems.
pub fn WorkspaceStateStoreConfig::is_configured(
  self : WorkspaceStateStoreConfig,
) -> Bool {
  self.enabled && self.branch is Some(_) && self.problems.is_empty()
}

///|
/// All configured baseline and activity policy rules in canonical order.
pub fn WorkspacePolicyConfig::all_rules(
  self : WorkspacePolicyConfig,
) -> ReadOnlyArray[@product.PolicyRule] {
  let out : Array[@product.PolicyRule] = [self.baseline]
  for rule in self.activities {
    out.push(rule)
  }
  ReadOnlyArray::from_array(out)
}

///|
fn json_tier_of(
  value : Json,
  context : String,
  problems : Array[String],
) -> @product.AssuranceTier? {
  match value {
    String(raw) =>
      match @product.AssuranceTier::of_text(raw) {
        Some(t) => Some(t)
        None => {
          problems.push(
            "\{context}: invalid assurance tier `\{raw}`; expected 1/separate-actors, 2/independent-review, or 3/independent-human-approval.",
          )
          None
        }
      }
    Number(n, ..) =>
      match @product.AssuranceTier::of_level(n.to_int()) {
        Some(t) => Some(t)
        None => {
          problems.push(
            "\{context}: invalid assurance tier `\{n}`; expected 1, 2, or 3.",
          )
          None
        }
      }
    _ => {
      problems.push("\{context}: assurance tier must be a string or integer.")
      None
    }
  }
}

///|
fn json_obligations_of(
  value : Json,
  context : String,
  problems : Array[String],
) -> ReadOnlyArray[@product.PolicyObligation] {
  let out : Array[@product.PolicyObligation] = []
  let parse_one = (raw : String) => {
    try {
      let ob = @product.PolicyObligation::of_text(raw)
      if !out.contains(ob) {
        out.push(ob)
      }
    } catch {
      _ => problems.push("\{context}: invalid mandatory condition `\{raw}`.")
    }
  }
  match value {
    Array(items) =>
      for item in items {
        match item {
          String(raw) => parse_one(raw)
          _ =>
            problems.push(
              "\{context}: each mandatory condition must be a string.",
            )
        }
      }
    String(raw) => parse_one(raw)
    _ =>
      problems.push(
        "\{context}: `mandatory_conditions` must be a list of strings.",
      )
  }
  out.sort_by(@product.PolicyObligation::compare)
  ReadOnlyArray::from_array(out)
}

///|
fn json_optional_non_empty_string(
  fields : Map[String, Json],
  key : String,
  context : String,
  problems : Array[String],
) -> String? {
  match fields.get(key) {
    None | Some(Null) => None
    Some(String(raw)) => {
      let trimmed = raw.trim().to_owned()
      if trimmed.is_empty() {
        None
      } else {
        Some(trimmed)
      }
    }
    Some(_) => {
      problems.push("\{context}: `\{key}` must be a string.")
      None
    }
  }
}

///|
fn json_optional_bool(
  fields : Map[String, Json],
  key : String,
  default_val : Bool,
  context : String,
  problems : Array[String],
) -> Bool {
  match fields.get(key) {
    None | Some(Null) => default_val
    Some(True) => true
    Some(False) => false
    Some(_) => {
      problems.push("\{context}: `\{key}` must be a boolean.")
      default_val
    }
  }
}

///|
/// Decodes `[policy.baseline]` and `[[policy.activities]]` from layered
/// configuration files `(rel_path, content)` in precedence order.
pub fn parse_workspace_policy_config(
  files : ArrayView[(String, String)],
) -> WorkspacePolicyConfig {
  let default_baseline = default_policy_baseline_rule()
  let problems : Array[String] = []
  let cfg = match load_committed_project_config(files) {
    Ok(Some(c)) => c
    Ok(None) =>
      return { baseline: default_baseline, activities: [], problems: [], }
    Err((rel, reason)) => {
      problems.push("Failed to parse `\{rel}` for `[policy]`: \{reason}")
      return {
        baseline: default_baseline,
        activities: [],
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }

  let mut baseline = default_baseline
  match config_section_json(cfg, "policy") {
    Some(Object(policy_obj)) => {
      match policy_obj.get("baseline") {
        Some(Object(base_obj)) => {
          let scheme_text = json_optional_non_empty_string(
            base_obj, "scheme", "[policy.baseline]", problems,
          ).unwrap_or("default")
          let scheme = @product.SchemeId(scheme_text) catch {
            _ => @product.SchemeId::default_scheme()
          }
          let minimum = match base_obj.get("minimum_assurance") {
            Some(v) =>
              json_tier_of(v, "[policy.baseline].minimum_assurance", problems).unwrap_or(
                SeparateActors,
              )
            None =>
              match base_obj.get("minimum-assurance") {
                Some(v) =>
                  json_tier_of(
                    v, "[policy.baseline].minimum-assurance", problems,
                  ).unwrap_or(SeparateActors)
                None => SeparateActors
              }
          }
          let requires_classification = json_optional_bool(
            base_obj, "requires_classification", false, "[policy.baseline]", problems,
          )
          let obligations : ReadOnlyArray[@product.PolicyObligation] = match
            base_obj.get("mandatory_conditions") {
            Some(v) =>
              json_obligations_of(
                v, "[policy.baseline].mandatory_conditions", problems,
              )
            None =>
              match base_obj.get("mandatory-conditions") {
                Some(v) =>
                  json_obligations_of(
                    v, "[policy.baseline].mandatory-conditions", problems,
                  )
                None => []
              }
          }
          let rationale = json_optional_non_empty_string(
            base_obj, "rationale", "[policy.baseline]", problems,
          )
          baseline = {
            id: "baseline:\{scheme.to_string()}",
            scheme,
            status: Active,
            authority: OrganizationBaseline,
            selector: @product.PolicySelector::any(),
            minimum,
            obligations,
            requires_classification,
            rationale: match rationale {
              Some(r) => Some(r)
              None => Some("Configured [policy.baseline]")
            },
          }
        }
        Some(_) =>
          problems.push("`[policy.baseline]` must be a TOML/YAML table.")
        None => ()
      }

      let activities : Array[@product.PolicyRule] = []
      match policy_obj.get("activities") {
        Some(Array(items)) =>
          for idx, item in items {
            let ctx = "[[policy.activities]][\{idx}]"
            guard item is Object(act_obj) else {
              problems.push("\{ctx}: expected a table.")
              continue
            }
            guard json_optional_non_empty_string(
                act_obj, "activity", ctx, problems,
              )
              is Some(activity_name) else {
              problems.push("\{ctx}: `activity` is required.")
              continue
            }
            let scheme = match
              json_optional_non_empty_string(act_obj, "scheme", ctx, problems) {
              Some(s) => @product.SchemeId(s) catch { _ => baseline.scheme }
              None => baseline.scheme
            }
            let minimum = match act_obj.get("minimum_assurance") {
              Some(v) =>
                json_tier_of(v, "\{ctx}.minimum_assurance", problems).unwrap_or(
                  SeparateActors,
                )
              None =>
                match act_obj.get("minimum-assurance") {
                  Some(v) =>
                    json_tier_of(v, "\{ctx}.minimum-assurance", problems).unwrap_or(
                      SeparateActors,
                    )
                  None => SeparateActors
                }
            }
            let requires_classification = json_optional_bool(
              act_obj, "requires_classification", false, ctx, problems,
            )
            let obligations : ReadOnlyArray[@product.PolicyObligation] = match
              act_obj.get("mandatory_conditions") {
              Some(v) =>
                json_obligations_of(v, "\{ctx}.mandatory_conditions", problems)
              None =>
                match act_obj.get("mandatory-conditions") {
                  Some(v) =>
                    json_obligations_of(
                      v,
                      "\{ctx}.mandatory-conditions",
                      problems,
                    )
                  None => []
                }
            }
            let rationale = json_optional_non_empty_string(
              act_obj, "rationale", ctx, problems,
            )
            activities.push({
              id: "activity:\{activity_name}",
              scheme,
              status: Active,
              authority: WorkflowAuthority(activity_name),
              selector: {
                ..@product.PolicySelector::any(),
                activity: Some(activity_name),
              },
              minimum,
              obligations,
              requires_classification,
              rationale,
            })
          }
        Some(_) =>
          problems.push("`[[policy.activities]]` must be an array of tables.")
        None => ()
      }
      {
        baseline,
        activities: ReadOnlyArray::from_array(activities),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
    Some(_) => {
      problems.push("`[policy]` must be a TOML/YAML table.")
      {
        baseline,
        activities: [],
        problems: ReadOnlyArray::from_array(problems),
      }
    }
    None =>
      {
        baseline,
        activities: [],
        problems: ReadOnlyArray::from_array(problems),
      }
  }
}

///|
/// Decodes `[work]` from layered configuration files `(rel_path, content)` in
/// precedence order.
pub fn parse_workspace_work_config(
  files : ArrayView[(String, String)],
) -> WorkspaceWorkConfig {
  let problems : Array[String] = []
  let cfg = match load_committed_project_config(files) {
    Ok(Some(c)) => c
    Ok(None) => return WorkspaceWorkConfig::defaults()
    Err((rel, reason)) => {
      problems.push("Failed to parse `\{rel}` for `[work]`: \{reason}")
      return {
        ..WorkspaceWorkConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
  match config_section_json(cfg, "work") {
    None => WorkspaceWorkConfig::defaults()
    Some(Object(work_obj)) => {
      let github_assignments = json_optional_bool(
        work_obj, "github_assignments", false, "[work]", problems,
      )
      let jira_fixture = json_optional_non_empty_string(
        work_obj, "jira_fixture", "[work]", problems,
      )
      let actor = json_optional_non_empty_string(
        work_obj, "actor", "[work]", problems,
      )
      {
        github_assignments,
        jira_fixture,
        actor,
        problems: ReadOnlyArray::from_array(problems),
      }
    }
    Some(_) => {
      problems.push("`[work]` must be a TOML/YAML table.")
      {
        ..WorkspaceWorkConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
}

///|
/// Decodes `[reviews]` from layered configuration files `(rel_path, content)`
/// in precedence order. Never touches `.mission-control/workflow.toml`.
pub fn parse_workspace_reviews_config(
  files : ArrayView[(String, String)],
) -> WorkspaceReviewsConfig {
  let problems : Array[String] = []
  let cfg = match load_committed_project_config(files) {
    Ok(Some(c)) => c
    Ok(None) => return WorkspaceReviewsConfig::defaults()
    Err((rel, reason)) => {
      problems.push("Failed to parse `\{rel}` for `[reviews]`: \{reason}")
      return {
        ..WorkspaceReviewsConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
  match config_section_json(cfg, "reviews") {
    None => WorkspaceReviewsConfig::defaults()
    Some(Object(rev_obj)) => {
      let reviews_fixture = json_optional_non_empty_string(
        rev_obj, "reviews_fixture", "[reviews]", problems,
      )
      let actor = json_optional_non_empty_string(
        rev_obj, "actor", "[reviews]", problems,
      )
      { reviews_fixture, actor, problems: ReadOnlyArray::from_array(problems), }
    }
    Some(_) => {
      problems.push("`[reviews]` must be a TOML/YAML table.")
      {
        ..WorkspaceReviewsConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
}

///|
/// Decodes `[dry]` from layered configuration files `(rel_path, content)` in
/// precedence order. Never touches `.mission-control/workflow.toml`.
pub fn parse_workspace_dry_config(
  files : ArrayView[(String, String)],
) -> WorkspaceDryConfig {
  let problems : Array[String] = []
  let cfg = match load_committed_project_config(files) {
    Ok(Some(c)) => c
    Ok(None) => return WorkspaceDryConfig::defaults()
    Err((rel, reason)) => {
      problems.push("Failed to parse `\{rel}` for `[dry]`: \{reason}")
      return {
        ..WorkspaceDryConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
  match config_section_json(cfg, "dry") {
    None => WorkspaceDryConfig::defaults()
    Some(Object(dry_obj)) => {
      let snapshot = json_optional_non_empty_string(
        dry_obj, "snapshot", "[dry]", problems,
      )
      { snapshot, problems: ReadOnlyArray::from_array(problems), }
    }
    Some(_) => {
      problems.push("`[dry]` must be a TOML/YAML table.")
      {
        ..WorkspaceDryConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
}

///|
fn extract_explicit_branch_field(
  section_name : String,
  obj : Map[String, Json],
  problems : Array[String],
) -> (Bool, @app.WireJournalBranchName?) {
  match obj.get("branch") {
    None | Some(Null) => (false, None)
    Some(String(raw)) =>
      (
        true,
        Some(@app.WireJournalBranchName(raw)) catch {
          err => {
            problems.push(
              "`[\{section_name}].branch` is invalid: \{err.message()}",
            )
            None
          }
        },
      )
    Some(_) => {
      problems.push("`[\{section_name}].branch` must be a string.")
      (true, None)
    }
  }
}

///|
/// Decodes `[state_store]` from layered configuration files
/// `(rel_path, content)` in precedence order (`STORE-1`). Defaults to disabled
/// and uses `"__mission-control__"` when enabled without an explicit `branch`.
/// Fails closed with `ConflictingJournalBranchConfig` if `[workflow_ledger]`
/// explicitly configures a branch different from `[state_store]`'s effective
/// branch (including when `[state_store]` uses its default).
pub fn parse_workspace_state_store_config(
  files : ArrayView[(String, String)],
) -> WorkspaceStateStoreConfig {
  let problems : Array[String] = []
  let cfg = match load_committed_project_config(files) {
    Ok(Some(c)) => c
    Ok(None) => return WorkspaceStateStoreConfig::defaults()
    Err((rel, reason)) => {
      problems.push("Failed to parse `\{rel}` for `[state_store]`: \{reason}")
      return {
        ..WorkspaceStateStoreConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
  match config_section_json(cfg, "state_store") {
    None => WorkspaceStateStoreConfig::defaults()
    Some(Object(ss_obj)) => {
      let enabled = match ss_obj.get("enabled") {
        None | Some(Null) => false
        Some(True) => true
        Some(False) => false
        Some(_) => {
          problems.push("`[state_store].enabled` must be a boolean.")
          false
        }
      }
      let (explicit_branch, parsed_explicit) = extract_explicit_branch_field(
        "state_store", ss_obj, problems,
      )
      let parsed_branch : @app.WireJournalBranchName? = if explicit_branch {
        parsed_explicit
      } else if enabled {
        Some(@app.WireJournalBranchName::default_state_store_branch())
      } else {
        None
      }
      if enabled && parsed_branch is Some(ss_branch) {
        if config_section_json(cfg, "workflow_ledger") is Some(Object(wl_obj)) {
          let wl_problems : Array[String] = []
          let (wl_has_explicit, wl_branch) = extract_explicit_branch_field(
            "workflow_ledger", wl_obj, wl_problems,
          )
          if wl_has_explicit {
            match wl_branch {
              Some(other) if other != ss_branch =>
                problems.push(
                  "ConflictingJournalBranchConfig: `[state_store]` targets '\{ss_branch}' but `[workflow_ledger].branch` explicitly targets '\{other}'; align both or remove one setting.",
                )
              None =>
                for p in wl_problems {
                  problems.push(p)
                }
              _ => ()
            }
          }
        }
      }
      let effective_enabled = enabled &&
        parsed_branch is Some(_) &&
        problems.is_empty()
      let effective_branch = if effective_enabled {
        parsed_branch
      } else {
        None
      }
      {
        enabled: effective_enabled,
        branch: effective_branch,
        explicit_branch,
        problems: ReadOnlyArray::from_array(problems),
      }
    }
    Some(_) => {
      problems.push("`[state_store]` must be a TOML/YAML table.")
      {
        ..WorkspaceStateStoreConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
}

///|
/// Decodes `[workflow_ledger]` from layered configuration files
/// `(rel_path, content)` in precedence order. Fails closed when `branch` is
/// invalid, attempts to reuse `factory-ledger`, or conflicts with an enabled
/// `[state_store]` effective branch. Never touches
/// `.mission-control/workflow.toml`.
pub fn parse_workspace_workflow_ledger_config(
  files : ArrayView[(String, String)],
) -> WorkspaceWorkflowLedgerConfig {
  let problems : Array[String] = []
  let cfg = match load_committed_project_config(files) {
    Ok(Some(c)) => c
    Ok(None) => return WorkspaceWorkflowLedgerConfig::defaults()
    Err((rel, reason)) => {
      problems.push(
        "Failed to parse `\{rel}` for `[workflow_ledger]`: \{reason}",
      )
      return {
        ..WorkspaceWorkflowLedgerConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
  let state_store = parse_workspace_state_store_config(files)
  match config_section_json(cfg, "workflow_ledger") {
    None =>
      if state_store.is_configured() {
        { enabled: true, branch: state_store.branch, problems: [], }
      } else if !state_store.problems.is_empty() {
        {
          ..WorkspaceWorkflowLedgerConfig::defaults(),
          problems: state_store.problems,
        }
      } else {
        WorkspaceWorkflowLedgerConfig::defaults()
      }
    Some(Object(wl_obj)) => {
      let explicit_enabled : Bool? = match wl_obj.get("enabled") {
        None | Some(Null) => None
        Some(True) => Some(true)
        Some(False) => Some(false)
        Some(_) => {
          problems.push("`[workflow_ledger].enabled` must be a boolean.")
          Some(false)
        }
      }
      let enabled = match explicit_enabled {
        Some(value) => value
        None => state_store.is_configured()
      }
      let (wl_has_explicit_branch, parsed_explicit) = extract_explicit_branch_field(
        "workflow_ledger", wl_obj, problems,
      )
      let parsed_branch : @app.WireJournalBranchName? = if wl_has_explicit_branch {
        parsed_explicit
      } else if enabled {
        if state_store.is_configured() {
          state_store.branch
        } else {
          Some(@app.WireJournalBranchName::default_branch())
        }
      } else {
        None
      }
      for p in state_store.problems {
        if !problems.contains(p) {
          problems.push(p)
        }
      }
      let effective_enabled = enabled &&
        parsed_branch is Some(_) &&
        problems.is_empty()
      let effective_branch = if effective_enabled {
        parsed_branch
      } else {
        None
      }
      {
        enabled: effective_enabled,
        branch: effective_branch,
        problems: ReadOnlyArray::from_array(problems),
      }
    }
    Some(_) => {
      problems.push("`[workflow_ledger]` must be a TOML/YAML table.")
      {
        ..WorkspaceWorkflowLedgerConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
}

///|
/// Decodes `[workflow_ledger.retention]` from layered configuration files
/// `(rel_path, content)` in precedence order (`add-workflow-ledger` ARC-1).
/// Absent by default so no automatic retention or local compaction occurs
/// without explicit policy rules.
pub fn parse_workspace_workflow_ledger_retention_config(
  files : ArrayView[(String, String)],
) -> WorkspaceWorkflowLedgerRetentionConfig {
  let problems : Array[String] = []
  let cfg = match load_committed_project_config(files) {
    Ok(Some(c)) => c
    Ok(None) => return WorkspaceWorkflowLedgerRetentionConfig::defaults()
    Err((rel, reason)) => {
      problems.push(
        "Failed to parse `\{rel}` for `[workflow_ledger.retention]`: \{reason}",
      )
      return {
        ..WorkspaceWorkflowLedgerRetentionConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
  let wl_obj = match config_section_json(cfg, "workflow_ledger") {
    None => return WorkspaceWorkflowLedgerRetentionConfig::defaults()
    Some(Object(o)) => o
    Some(_) => return WorkspaceWorkflowLedgerRetentionConfig::defaults()
  }
  let ret_obj = match wl_obj.get("retention") {
    None | Some(Null) =>
      return WorkspaceWorkflowLedgerRetentionConfig::defaults()
    Some(Object(o)) => o
    Some(_) => {
      problems.push("`[workflow_ledger.retention]` must be a TOML/YAML table.")
      return {
        ..WorkspaceWorkflowLedgerRetentionConfig::defaults(),
        problems: ReadOnlyArray::from_array(problems),
      }
    }
  }
  let read_bool = fn(key : String, default_val : Bool) -> Bool {
    match ret_obj.get(key) {
      None | Some(Null) => default_val
      Some(True) => true
      Some(False) => false
      Some(_) => {
        problems.push("`[workflow_ledger.retention].\{key}` must be a boolean.")
        false
      }
    }
  }
  let allow_archive = read_bool("allow_archive", false)
  let allow_local_compaction = read_bool("allow_local_compaction", false)
  let allow_withdrawn_without_delivery = read_bool(
    "allow_withdrawn_without_delivery", true,
  )
  let min_completed_age_ms : Int64 = match ret_obj.get("min_completed_age_ms") {
    None | Some(Null) => 0L
    Some(Number(n, ..)) =>
      if n.floor() != n || n < 0.0 || n > 9007199254740991.0 {
        problems.push(
          "`[workflow_ledger.retention].min_completed_age_ms` must be a non-negative integer.",
        )
        0L
      } else {
        n.to_int64()
      }
    Some(_) => {
      problems.push(
        "`[workflow_ledger.retention].min_completed_age_ms` must be a non-negative integer.",
      )
      0L
    }
  }
  let scopes : Array[@app.WireReportScope] = []
  match ret_obj.get("scopes") {
    None | Some(Null) => scopes.push(Private)
    Some(Array(items)) =>
      for item in items {
        match item {
          String("private") | String("Private") =>
            if !scopes.contains(Private) {
              scopes.push(Private)
            }
          String("published") | String("Published") =>
            if !scopes.contains(Published) {
              scopes.push(Published)
            }
          _ =>
            problems.push(
              "`[workflow_ledger.retention].scopes` entries must be \"private\" or \"published\".",
            )
        }
      }
    Some(_) =>
      problems.push("`[workflow_ledger.retention].scopes` must be an array.")
  }
  let detail_classes : Array[@app.WireRetentionDetailClass] = []
  match ret_obj.get("detail_classes") {
    None | Some(Null) => detail_classes.push(SummaryOnly)
    Some(Array(items)) =>
      for item in items {
        match item {
          String("summary-only") | String("SummaryOnly") =>
            if !detail_classes.contains(SummaryOnly) {
              detail_classes.push(SummaryOnly)
            }
          String("local-attempt-detail") | String("LocalAttemptDetail") =>
            if !detail_classes.contains(LocalAttemptDetail) {
              detail_classes.push(LocalAttemptDetail)
            }
          String("local-detail-mirror") | String("LocalDetailMirror") =>
            if !detail_classes.contains(LocalDetailMirror) {
              detail_classes.push(LocalDetailMirror)
            }
          _ =>
            problems.push(
              "`[workflow_ledger.retention].detail_classes` entries must be \"summary-only\", \"local-attempt-detail\", or \"local-detail-mirror\".",
            )
        }
      }
    Some(_) =>
      problems.push(
        "`[workflow_ledger.retention].detail_classes` must be an array.",
      )
  }
  {
    configured: problems.is_empty() && (allow_archive || allow_local_compaction),
    allow_archive,
    allow_local_compaction,
    allow_withdrawn_without_delivery,
    min_completed_age_ms,
    allowed_scopes: ReadOnlyArray::from_array(scopes),
    allowed_detail_classes: ReadOnlyArray::from_array(detail_classes),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Reads layered workspace configuration files (`mission-control.toml` through
/// `mission-control.local.toml`) in precedence order via pure `Inquiry`.
pub fn read_workspace_layered_config_files(
  workspace_root : FolderPath,
) -> Inquiry[Array[(String, String)]] {
  fn step(
    idx : Int32,
    acc : Array[(String, String)],
  ) -> Inquiry[Array[(String, String)]] {
    if idx >= workspace_layered_config_files.length() {
      return Done(acc)
    }
    let rel = workspace_layered_config_files[idx]
    let segments : Array[String] = rel
      .split("/")
      .map(s => s.to_owned())
      .collect()
    let path = workspace_root.join(segments)
    ReadFile(path, answer => {
      if answer is Found(content) {
        acc.push((rel, content))
      }
      step(idx + 1, acc)
    })
  }
  step(0, [])
}

///|
pub extend WorkspacePolicyConfig with Eq::{not_equal, equal}

///|
pub extend WorkspacePolicyConfig with @debug.Debug::{to_repr}

///|
pub extend WorkspaceWorkConfig with Eq::{not_equal, equal}

///|
pub extend WorkspaceWorkConfig with @debug.Debug::{to_repr}

///|
pub extend WorkspaceReviewsConfig with Eq::{not_equal, equal}

///|
pub extend WorkspaceReviewsConfig with @debug.Debug::{to_repr}

///|
pub extend WorkspaceDryConfig with Eq::{not_equal, equal}

///|
pub extend WorkspaceDryConfig with @debug.Debug::{to_repr}

///|
pub extend WorkspaceWorkflowLedgerConfig with Eq::{not_equal, equal}

///|
pub extend WorkspaceWorkflowLedgerConfig with @debug.Debug::{to_repr}

///|
pub extend WorkspaceWorkflowLedgerRetentionConfig with Eq::{not_equal, equal}

///|
pub extend WorkspaceWorkflowLedgerRetentionConfig with @debug.Debug::{to_repr}
