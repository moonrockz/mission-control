Feature: Install and check the OpenSpec schema bundles
  The tools CLI installs html-design or moonrockz-design into a repository, records them in
  openspec/extensions.lock.json, and checks the installed files against the lock and the bundle.

  Scenario: Fresh moonrockz-design repository
    Given an empty repository
    When the user installs "moonrockz-design" with tools version "0.3.0"
    Then the output is "moonrockz-design: OK"
    And the lock names "moonrockz-design" and tools version "0.3.0"
    And the lock records the seven files of "moonrockz-design"
    And the config file selects "moonrockz-design"
    And the bundle check of the same tool version is "moonrockz-design snapshot: OK"

  Scenario: Hand copy of the released zip
    Given the files of moonrockz-design.zip without a lock
    When the user installs "moonrockz-design" with tools version "0.3.0"
    Then the output is "moonrockz-design: OK"
    And the schema files keep their bytes
    And the lock names "moonrockz-design" and tools version "0.3.0"

  Scenario: Hand-edited copy
    Given the files of moonrockz-design.zip without a lock
    And the user appends "# local" to "openspec/schemas/moonrockz-design/schema.yaml"
    When the user installs "moonrockz-design" with tools version "0.3.0"
    Then the output is "Local or unmanaged file: openspec/schemas/moonrockz-design/schema.yaml. Review and move it aside before installing."
    And no file changes

  Scenario: CRLF hand copy without a lock
    Given the files of moonrockz-design.zip with CRLF line endings and no lock
    When the user installs "moonrockz-design" with tools version "0.3.0"
    Then the output is "Line endings: openspec/schemas/moonrockz-design/LICENSE has CRLF in place of LF. Add \"openspec/schemas/moonrockz-design/LICENSE text eol=lf\" to .gitattributes and check the file out again."
    And no file changes

  Scenario: Update without the option
    Given a "moonrockz-design" install by tools version "0.2.0"
    When the user installs with tools version "0.3.0"
    Then the output is "moonrockz-design: OK"
    And the lock names "moonrockz-design" and tools version "0.3.0"

  Scenario: html-design lock and moonrockz-design option
    Given a "html-design" install by tools version "0.3.0"
    When the user installs "moonrockz-design" with tools version "0.3.0"
    Then the output is "Lock records html-design; this install selects moonrockz-design. Remove openspec/extensions.lock.json and the files of html-design first to change the schema."
    And no file changes

  Scenario: Edited moonrockz-design template
    Given a "moonrockz-design" install by tools version "0.3.0"
    And the user appends "local note" to "openspec/schemas/moonrockz-design/templates/design.md"
    When the user checks the snapshot
    Then the output is "Extension drift: openspec/schemas/moonrockz-design/templates/design.md"
    And no file changes

  Scenario: Wrong default schema for moonrockz-design
    Given a "moonrockz-design" install by tools version "0.3.0"
    And the config selects "html-design"
    When the user checks the snapshot
    Then the output is "Default schema must be moonrockz-design"

  Scenario: moonrockz-design without a lock
    Given a "moonrockz-design" install by tools version "0.3.0"
    And the lock is removed
    When the user checks the snapshot
    Then the output is "Missing file: openspec/extensions.lock.json"

  Scenario: Unreadable lock in a moonrockz-design repository
    Given a "moonrockz-design" install by tools version "0.3.0"
    And the lock is "{}"
    And the user removes "openspec/schemas/moonrockz-design/templates/spec.md"
    When the user checks the snapshot
    Then the output is "Unsupported extension lock; Missing file: openspec/schemas/moonrockz-design/templates/spec.md"

  Scenario: Retired file already removed
    Given a format 1 html-design lock that records the retired script, which is absent
    When the user installs with tools version "0.3.0"
    Then the output is "html-design: OK"
    And the lock does not record "scripts/openspec-ext.mbtx"

  Scenario: Path outside the repository
    Given a "moonrockz-design" install by tools version "0.3.0"
    And the lock records the key "../secret.txt"
    When the user checks the snapshot
    Then the output is "Unsupported extension lock"
    And no file changes

  Scenario: Path outside the repository in an install
    Given a "moonrockz-design" install by tools version "0.3.0"
    And the lock records the key "../secret.txt"
    When the user installs with tools version "0.3.0"
    Then the output is "Unsupported extension lock (the lock key \"../secret.txt\" is not a managed path); restore it from version control"
    And no file changes

  Scenario: Setup of a moonrockz-design repository
    Given a "moonrockz-design" install by tools version "0.3.0"
    When the user runs setup with OpenSpec "2.3.0"
    Then the output is "moonrockz-design snapshot: OK; init --scope project --tools agents,codex,claude,github-copilot,cursor,grok,gemini,opencode --profile core --no-animation"
