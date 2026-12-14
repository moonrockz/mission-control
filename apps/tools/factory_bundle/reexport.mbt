///|
/// Re-export the canonical factory bundle definitions from
/// `moonrockz/openspec-ext/factory_bundle` so `mission-control-tools` and
/// `mission-control` share one offline source of truth.
pub using @shared {
  type Agent,
  type AgentListError,
  type FactorySourceError,
  type LfRule,
  type Profile,
  agents_of,
  bundle_of,
  embedded_files,
  factory_bundle,
  layout,
  merge_lf_rules,
  missing_lf_rules,
  missing_profile_message,
  parse_agents,
  problem_message,
  profile_destination,
  profile_of,
  refusal_message,
  required_lf_rules,
  retired,
  selection,
  template_destination,
  template_source,
  wrapper_text,
}
