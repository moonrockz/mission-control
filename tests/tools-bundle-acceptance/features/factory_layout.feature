Feature: Shared install engine with a factory layout
  The shared bundle engine and host install and check a factory-layout bundle with
  .config/factory.lock.json, selection retirement, cross-version checks, and crafted-key refusal.

  Scenario: Fresh factory install with selection
    Given an empty repository
    When the user installs the test factory bundle with agents "claude,codex" and tools version "0.3.0"
    Then the output is "factory: OK"
    And the factory lock records agents "claude,codex" and tools version "0.3.0"
    And the file ".agents/skills/example/SKILL.md" exists
    And the file ".claude/skills/example/SKILL.md" exists
    And the factory bundle check of version "0.3.0" is "OK"

  Scenario: Dropping an agent retires its unchanged wrapper
    Given a test factory install with agents "claude,codex" by tools version "0.3.0"
    When the user installs the test factory bundle with agents "codex" and tools version "0.3.0"
    Then the output is "factory: OK"
    And the factory lock records agents "codex" and tools version "0.3.0"
    And the file ".claude/skills/example/SKILL.md" is absent
    And the factory bundle check of version "0.3.0" is "OK"

  Scenario: Edited retired wrapper refuses the install
    Given a test factory install with agents "claude,codex" by tools version "0.3.0"
    And the user appends "# local" to ".claude/skills/example/SKILL.md"
    When the user installs the test factory bundle with agents "codex" and tools version "0.3.0"
    Then the output is "Edited retired file: .claude/skills/example/SKILL.md. Review it and remove it before installing."
    And no file changes

  Scenario: Newer factory lock with unknown key and agent passes snapshot check
    Given a test factory install with agents "claude" by tools version "0.4.0"
    And the factory lock adds selection key "profile" with "scala" and agent "zed"
    When the user checks the factory snapshot
    Then the output is "OK"
    And no file changes

  Scenario: Bundle check of a different tool version reports tool-version and drift
    Given a test factory install with agents "claude" by tools version "0.3.0"
    And the user appends "# edit" to ".agents/skills/example/SKILL.md"
    When the user runs the factory bundle check with tools version "0.4.0"
    Then the output is "tool-version; drift .agents/skills/example/SKILL.md"
    And no file changes

  Scenario: Bundle check of the same version with an unknown key reports unsupported-lock
    Given a test factory install with agents "claude" by tools version "0.3.0"
    And the factory lock adds selection key "profile" with "scala" and agent "zed"
    When the user runs the factory bundle check with tools version "0.3.0"
    Then the output is "unsupported-lock"
    And no file changes

  Scenario: Crafted factory lock key is refused before any read
    Given a test factory install with agents "claude" by tools version "0.3.0"
    And the factory lock records the key ".git/HEAD"
    When the user checks the factory snapshot
    Then the output is "unsupported-lock"
    And no file changes
