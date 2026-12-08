Feature: Registered agent routes
  Scenario: Registered Markdown, TOML and skill-only routes
    When routes are checked
    Then all routes pass

  Scenario: Windows line endings
    Given documents use CRLF
    When routes are checked
    Then all routes pass

  Scenario: Missing agent wrapper
    Given file ".claude/agents/reviewer.md" is missing
    When routes are checked
    Then a failure contains "AGENTS.md:3"
    And a failure contains ".claude/agents/reviewer.md"

  Scenario: Missing provider skill wrapper
    Given file ".claude/skills/review/SKILL.md" is missing
    When routes are checked
    Then a failure contains ".claude/skills/review/SKILL.md"

  Scenario: Extra empty cell is malformed
    Given registry text "| Gamma |" becomes "|| Gamma |"
    When routes are checked
    Then a failure contains "expected three nonempty routing cells"

  Scenario: Missing canonical skill
    Given file ".agents/skills/review/SKILL.md" is missing
    When routes are checked
    Then a failure contains "missing file"
    And a failure contains ".agents/skills/review/SKILL.md"

  Scenario: Crossed agent route
    Given file ".codex/agents/reviewer.toml" contains:
      """
      developer_instructions = "Read `.agents/skills/ui-design/SKILL.md`."
      """
    When routes are checked
    Then a failure contains "AGENTS.md:4"
    And a failure contains "expected .agents/skills/review/SKILL.md"

  Scenario: Markdown metadata is not an instruction
    Given file ".claude/skills/review/SKILL.md" contains:
      """
      ---
      description: Read `.agents/skills/review/SKILL.md`.
      ---
      Read some other skill.
      """
    When routes are checked
    Then a failure contains "missing canonical reference in instructions"

  Scenario: CRLF metadata is still not an instruction
    Given file ".claude/skills/review/SKILL.md" contains:
      """
      ---
      name: review
      description: Read `.agents/skills/review/SKILL.md`.
      ---
      Read some other skill.
      """
    And documents use CRLF
    When routes are checked
    Then a failure contains "missing canonical reference in instructions"

  Scenario: TOML metadata is not an instruction
    Given file ".codex/agents/reviewer.toml" contains:
      """
      description = "Read `.agents/skills/review/SKILL.md`."
      developer_instructions = "Read something else."
      """
    When routes are checked
    Then a failure contains "missing canonical reference in instructions"

  Scenario: TOML without instruction field
    Given file ".codex/agents/reviewer.toml" contains:
      """
      description = "Read `.agents/skills/review/SKILL.md`."
      """
    When routes are checked
    Then a failure contains "missing TOML developer_instructions"

  Scenario: Malformed TOML cannot supply instructions
    Given file ".codex/agents/reviewer.toml" contains:
      """
      developer_instructions = INVALID
      """
    When routes are checked
    Then a failure contains "AGENTS.md:4: .codex/agents/reviewer.toml"

  Scenario: Unclosed frontmatter is a failure
    Given file ".claude/skills/review/SKILL.md" contains:
      """
      ---
      description: Read `.agents/skills/review/SKILL.md`.
      """
    When routes are checked
    Then a failure contains "unclosed Markdown frontmatter"

  Scenario: Crossed skill-only invocation
    Given registry text "`review` skill" becomes "`ui-design` skill"
    When routes are checked
    Then a failure contains "InvalidRoute(5"
    And a failure contains "expected skill invocation `review`"

  Scenario: Optional leading pipe cannot hide a wrong route
    Given registry text "| Gamma | `review` skill" becomes "Gamma | `ui-design` skill"
    When routes are checked
    Then a failure contains "InvalidRoute(5"
    And a failure contains "expected skill invocation `review`"

  Scenario: A middle row without a leading pipe still checks its file
    Given registry text "| Beta |" becomes "Beta |"
    And file ".codex/agents/reviewer.toml" is missing
    When routes are checked
    Then a failure contains "AGENTS.md:4: .codex/agents/reviewer.toml"

  Scenario: A middle row without a leading pipe cannot hide later defects
    Given registry text "| Beta |" becomes "Beta |"
    And registry text "`review` skill" becomes "`ui-design` skill"
    When routes are checked
    Then a failure contains "InvalidRoute(5"

  Scenario: Tables with optional outer pipes are checked
    Given file "AGENTS.md" contains:
      """
      Agent | Agent wrapper | Review skill
      --- | --- | ---
      Real | `review` skill | `.agents/skills/review/SKILL.md`
      """
    When routes are checked
    Then all routes pass

  Scenario: Crossed table identity
    Given registry text "`.claude/skills/review/SKILL.md`" becomes "`.claude/skills/ui-design/SKILL.md`"
    When routes are checked
    Then a failure contains "expected canonical skill .agents/skills/ui-design/SKILL.md"

  Scenario: Empty document cannot report success
    Given file "AGENTS.md" contains:
      """
      # No routes
      """
    When routes are checked
    Then a failure contains "no agent routing tables"

  Scenario: Empty table cannot report success
    Given file "AGENTS.md" contains:
      """
      | Agent | Agent wrapper | Review skill |
      | --- | --- | --- |
      """
    When routes are checked
    Then a failure contains "routing table has no rows"

  Scenario: Fenced examples are ignored
    Given file "AGENTS.md" contains:
      """
      ```markdown
      | Agent | Agent wrapper | Review skill |
      | --- | --- | --- |
      | Wrong | `wrong` skill | `.agents/skills/absent/SKILL.md` |
      ```

      | Agent | Agent wrapper | Review skill |
      | --- | --- | --- |
      | Real | `review` skill | `.agents/skills/review/SKILL.md` |
      """
    When routes are checked
    Then all routes pass

  Scenario: Malformed selected row
    Given registry text "| Gamma | `review` skill |" becomes "| Gamma |"
    When routes are checked
    Then a failure contains "expected three nonempty routing cells"

  Scenario: Traversal in a route
    Given registry text ".claude/agents/reviewer.md" becomes "../reviewer.md"
    When routes are checked
    Then a failure contains "invalid repository route"

  Scenario: Missing table separator
    Given registry text "| --- | --- | --- |" becomes "| invalid | separator | row |"
    When routes are checked
    Then a failure contains "missing routing table separator"
