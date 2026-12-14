///|
test "required_lf_rules covers factory, selected agent wrappers, and optional OpenSpec schema" {
  let rules = required_lf_rules(
    [Codex, Claude, Cursor],
    openspec_schema=Some(@extension.SchemaName::MoonrockzDesign),
  )
  assert_eq(rules.map(r => r.line()), [
    ".agents/skills/** text eol=lf", ".agents/factory/** text eol=lf", ".config/factory.lock.json text eol=lf",
    ".claude/skills/** text eol=lf", ".cursor/skills/** text eol=lf", "openspec/schemas/moonrockz-design/** text eol=lf",
    "openspec/extensions.lock.json text eol=lf",
  ])
}

///|
test "missing_lf_rules recognizes global and directory wildcard coverage and respects overrides" {
  let rules = required_lf_rules(
    [Claude],
    openspec_schema=Some(@extension.SchemaName::MoonrockzDesign),
  )
  // Global wildcard satisfies all rules.
  assert_eq(missing_lf_rules(Some("* text=auto eol=lf\n"), rules), [])
  // Broader directory wildcard covers schema-specific pattern.
  let broad =
    #|.agents/** text eol=lf
    #|.config/** text eol=lf
    #|.claude/skills/** text eol=lf
    #|openspec/** text eol=lf
    #|
  assert_eq(missing_lf_rules(Some(broad), rules), [])
  // Later `-text` or `eol=crlf` override cancels earlier coverage.
  let overridden =
    #|* text=auto eol=lf
    #|.claude/skills/** -text
    #|openspec/schemas/moonrockz-design/** text eol=crlf
    #|
  assert_eq(missing_lf_rules(Some(overridden), rules).map(r => r.pattern()), [
    ".claude/skills/**", "openspec/schemas/moonrockz-design/**",
  ])
}

///|
test "merge_lf_rules preserves existing content and is idempotent" {
  let rules = required_lf_rules([Claude])
  let existing = "# Keep comments\n*.png binary"
  let merged = merge_lf_rules(Some(existing), rules)
  guard merged is Some(updated) else { fail("expected merged text") }
  assert_true(updated.has_prefix("# Keep comments\n*.png binary\n"))
  assert_eq(merge_lf_rules(Some(updated), rules), None)
}
