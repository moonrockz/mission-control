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

///|
test "missing_lf_rules detects narrower subtree overrides and independent -text + eol=lf" {
  let rules = required_lf_rules([Claude])
  // Case 1: Narrower subtree override after a broad LF rule.
  let narrow =
    #|.agents/skills/** text eol=lf
    #|.agents/factory/** text eol=lf
    #|.config/factory.lock.json text eol=lf
    #|.claude/skills/** text eol=lf
    #|.agents/skills/code-review/** eol=crlf
    #|
  assert_eq(missing_lf_rules(Some(narrow), rules).map(r => r.pattern()), [
    ".agents/skills/**",
  ])
  let repaired_narrow = merge_lf_rules(Some(narrow), rules)
  guard repaired_narrow is Some(fixed_narrow) else {
    fail("expected repaired narrow override")
  }
  assert_eq(missing_lf_rules(Some(fixed_narrow), rules), [])
  assert_eq(merge_lf_rules(Some(fixed_narrow), rules), None)

  // Case 2: Global `* -text` followed by `eol=lf` without re-enabling `text`.
  let disabled_text =
    #|* -text
    #|.agents/skills/** eol=lf
    #|.agents/factory/** text eol=lf
    #|.config/factory.lock.json text eol=lf
    #|.claude/skills/** text eol=lf
    #|
  assert_eq(
    missing_lf_rules(Some(disabled_text), rules).map(r => r.pattern()),
    [".agents/skills/**"],
  )
  let repaired_text = merge_lf_rules(Some(disabled_text), rules)
  guard repaired_text is Some(fixed_text) else {
    fail("expected repaired text override")
  }
  assert_eq(missing_lf_rules(Some(fixed_text), rules), [])
  assert_eq(merge_lf_rules(Some(fixed_text), rules), None)

  // Case 3: Global `*.md eol=crlf` overrides markdown subtrees, while `*.png binary` does not.
  let ext_override =
    #|.agents/skills/** text eol=lf
    #|.agents/factory/** text eol=lf
    #|.config/factory.lock.json text eol=lf
    #|.claude/skills/** text eol=lf
    #|*.png binary
    #|*.md eol=crlf
    #|
  assert_eq(missing_lf_rules(Some(ext_override), rules).map(r => r.pattern()), [
    ".agents/skills/**", ".agents/factory/**", ".claude/skills/**",
  ])
}
