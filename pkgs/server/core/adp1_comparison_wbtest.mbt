// Task 5.2 fixture comparison test (removed in Task 6.2): verifies that the
// new view-based OpenSpec projection agrees with `extract_requirements` and
// `extract_tasks` on every standard fixture and differs ONLY on the documented
// rows of ADP-1.

///|
test "Task 5.2: view-based adapter agrees with legacy parsers and differs only on ADP-1 rows" {
  // 1. Standard spec delta + main spec + task list -> exact equality!
  let standard_delta =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Emit audit event
    #|The server SHALL emit an audit record on write.
    #|
    #|#### Scenario: Write succeeded
    #|- **WHEN** a user writes a concept
    #|- **THEN** an audit entry is appended
    #|
    #|## MODIFIED Requirements
    #|
    #|### Requirement: Existing rule
    #|The server SHALL validate the rule.
    #|
    #|#### Scenario: Validated
    #|- **WHEN** a rule is checked
    #|- **THEN** it passes
    #|
  let (old_r, new_r, _, _, old_e, new_e) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/specs/a/spec.md", standard_delta,
  )
  assert_eq(old_r, new_r)
  assert_eq(old_e, new_e)

  let standard_tasks =
    #|## 1. Setup
    #|
    #|- [x] 1.1 Define DTO
    #|- [ ] 1.2 Wire handler
    #|- [ ] Plain task without number
    #|
  let (_, _, old_t, new_t, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/tasks.md", standard_tasks,
  )
  assert_eq(old_t, new_t)

  // 2. Documented ADP-1 differences:
  // Row 1: lowercase `## added requirements`
  let (o1, n1, _, _, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/specs/a/spec.md", "## added requirements\n\n### Requirement: Score floor\nThe gate SHALL pass.\n",
  )
  assert_eq(o1.length(), 0)
  assert_eq(n1.length(), 1)
  assert_eq(n1[0].title().as_str(), "Score floor")

  // Row 2: `### Requirement:` before first level-2 heading
  let (o2, n2, _, _, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/specs/a/spec.md", "### Requirement: Early\nThe system SHALL work.\n",
  )
  assert_eq(o2.length(), 0)
  assert_eq(n2.length(), 1)
  assert_eq(n2[0].kind(), Added)

  // Row 3: `### Requirement:` without a name
  let (o3, n3, _, _, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/specs/a/spec.md", "## ADDED Requirements\n\n### Requirement:\nOrphan text.\n",
  )
  assert_eq(o3.length(), 1)
  assert_eq(o3[0].title().as_str(), "Requirement")
  assert_eq(n3.length(), 0)

  // Row 5: `- WHEN ...` without `**` marks
  let (o5, n5, _, _, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/specs/a/spec.md", "## ADDED Requirements\n\n### Requirement: S\nThe system SHALL work.\n\n#### Scenario: Plain\n- WHEN plain\n- **THEN** ok\n",
  )
  assert_eq(o5[0].scenarios()[0].when_text(), "plain")
  assert_eq(n5[0].scenarios()[0].when_text(), "")

  // Row 6: `- **when**` lowercase and `- **GIVEN**`
  let (o6, n6, _, _, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/specs/a/spec.md", "## ADDED Requirements\n\n### Requirement: S\nThe system SHALL work.\n\n#### Scenario: Given\n- **GIVEN** a gate\n- **when** checked\n- **THEN** ok\n",
  )
  assert_eq(o6[0].scenarios()[0].when_text(), "")
  assert_eq(n6[0].scenarios()[0].when_text(), "a gate AND checked")

  // Row 7: Two `- **WHEN**` items joined with ` AND ` instead of space
  let (o7, n7, _, _, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/specs/a/spec.md", "## ADDED Requirements\n\n### Requirement: S\nThe system SHALL work.\n\n#### Scenario: Two\n- **WHEN** first\n- **WHEN** second\n- **THEN** ok\n",
  )
  assert_eq(o7[0].scenarios()[0].when_text(), "first second")
  assert_eq(n7[0].scenarios()[0].when_text(), "first AND second")

  // Row 8: `* [x] 2.1 ...` and `- [~] 2.2 ...`
  let (_, _, o8, n8, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/tasks.md", "* [x] 2.1 Star task\n- [~] 2.2 Tilde task\n",
  )
  assert_eq(o8.length(), 0)
  assert_eq(n8.length(), 2)
  assert_eq((n8[0].code(), n8[0].completed()), ("2.1", true))
  assert_eq((n8[1].code(), n8[1].completed()), ("2.2", false))

  // Row 9: `- [ ] 1. Write the docs` (not a valid TaskNumber)
  let (_, _, o9, n9, _, _) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/tasks.md", "- [ ] 1. Write the docs\n",
  )
  assert_eq(o9[0].code(), "1.")
  assert_eq(n9[0].code(), "")
  assert_eq(n9[0].label().as_str(), "1. Write the docs")

  // Row 10: Rename-only spec delta -> no EmptySpec
  let (_, _, _, _, o10_empty, n10_empty) = compare_openspec_doc_legacy_vs_view(
    "openspec/changes/c/specs/a/spec.md", "## RENAMED Requirements\n\n- FROM: Legacy\n- TO: Modern\n",
  )
  assert_eq(o10_empty, true)
  assert_eq(n10_empty, false)
}
