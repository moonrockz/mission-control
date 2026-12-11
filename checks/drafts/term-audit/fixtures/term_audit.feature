Feature: Draft check of the terms
  The check runs `mission-control dictionary audit` for a workspace root and
  counts the findings for each term. These scenarios test the parts that need
  no process: the arguments, the choice of the paths, and the reading of the
  records of the command.

  Scenario: No argument
    Given the arguments ""
    When the arguments are parsed
    Then the workspace root is "."

  Scenario: Root of a caller
    Given the arguments "--root checks/drafts/term-audit/fixtures/with-finding"
    When the arguments are parsed
    Then the workspace root is "checks/drafts/term-audit/fixtures/with-finding"

  Scenario: Unknown argument
    Given the arguments "--nope"
    When the arguments are parsed
    Then the check gives a usage error

  Scenario: Root without a folder
    Given the arguments "--root"
    When the arguments are parsed
    Then the check gives a usage error

  Scenario: Root that is an option
    Given the arguments "--root --format"
    When the arguments are parsed
    Then the check gives a usage error

  Scenario: Folder without a guide folder
    Given the folder has "SOFTWARE_FACTORY.md"
    And the folder has "docs/guides"
    When the paths are chosen for the root "some/root"
    Then the check audits the paths "SOFTWARE_FACTORY.md docs/guides"
    And the command line is "moon run -q apps/cli -- dictionary audit --root some/root --format jsonl SOFTWARE_FACTORY.md docs/guides"

  Scenario: Folder with each default path
    Given the folder has each default path
    When the paths are chosen for the root "."
    Then the check audits the paths "SOFTWARE_FACTORY.md AGENTS.md .agents/skills docs/guides openspec/specs"
    And the command line is "moon run -q apps/cli -- dictionary audit --root . --format jsonl SOFTWARE_FACTORY.md AGENTS.md .agents/skills docs/guides openspec/specs"

  Scenario: Folder with no default path
    Given the folder has "README.md"
    When the paths are chosen for the root "empty/root"
    Then the check runs no audit for the folder "empty/root"

  Scenario: Finding of the command
    Given the command exits with 1
    And the command writes:
      """
      {"v":"0.1.0","dictionary.finding":{"file":"docs/guides/flow.md","line":5,"label":"workflow state","kind":"NonPreferred","iri":"https://mission-control.local/ns/delivery#Stage","excerpt":"Each work item has one workflow state.","preferred":"Stage","preferred_iri":"https://mission-control.local/ns/delivery#Stage"}}
      {"v":"0.1.0","dictionary.audit":{"files":2,"findings":1}}
      """
    When the output is read
    Then the check prints the line "docs/guides/flow.md:5: 'workflow state' is not preferred. Use 'Stage'."
    And the total for "Stage" is 1
    And the check prints the line "1 finding in 2 files"
    And the check exits with 1

  Scenario: Totals of two terms
    Given the command exits with 1
    And the command writes:
      """
      {"v":"0.1.0","dictionary.finding":{"file":"a.md","line":1,"label":"workflow state","kind":"NonPreferred","iri":"urn:t:stage","excerpt":"x","preferred":"Stage","preferred_iri":"urn:t:stage"}}
      {"v":"0.1.0","dictionary.finding":{"file":"a.md","line":2,"label":"workflow item","kind":"NonPreferred","iri":"urn:t:work-item","excerpt":"x","preferred":"Work item","preferred_iri":"urn:t:work-item"}}
      {"v":"0.1.0","dictionary.finding":{"file":"b.md","line":9,"label":"workflow node","kind":"NonPreferred","iri":"urn:t:stage","excerpt":"x","preferred":"Stage","preferred_iri":"urn:t:stage"}}
      {"v":"0.1.0","dictionary.audit":{"files":2,"findings":3}}
      """
    When the output is read
    Then the total for "Stage" is 2
    And the total for "Work item" is 1
    And the check prints the line "  2  Stage"
    And the check prints the line "3 findings in 2 files"
    And the check exits with 1

  Scenario: Deprecated term with no term to use
    Given the command exits with 1
    And the command writes:
      """
      {"v":"0.1.0","dictionary.finding":{"file":"notes.md","line":7,"label":"Spec Delta","kind":"Deprecated","iri":"urn:t:spec-delta","excerpt":"x"}}
      {"v":"0.1.0","dictionary.audit":{"files":1,"findings":1}}
      """
    When the output is read
    Then the check prints the line "notes.md:7: 'Spec Delta' is deprecated, with no term to use."
    And the total for "'Spec Delta' (deprecated, no term to use)" is 1
    And the check prints the line "1 finding in 1 file"
    And the check exits with 1

  Scenario: No finding
    Given the command exits with 0
    And the command writes:
      """
      {"v":"0.1.0","dictionary.audit":{"files":2,"findings":0}}
      """
    When the output is read
    Then the check prints "0 findings in 2 files"
    And the check exits with 0

  Scenario: Command that stops with a usage error
    Given the command exits with 2
    And the command writes to standard error "mission-control: no such path: docs/guides"
    When the output is read
    Then the check prints "the command exited with 2"
    And the check prints "mission-control: no such path: docs/guides"
    And the check does not print "0 findings"
    And the check exits with 1

  Scenario: Text that is not a record
    Given the command exits with 0
    And the command writes:
      """
      Finished. moon: ran 3 tasks, now up to date
      {"v":"0.1.0","dictionary.audit":{"files":2,"findings":0}}
      """
    And the command writes to standard error "a warning of the build"
    When the output is read
    Then the check prints "the command wrote text that is not a record: Finished. moon: ran 3 tasks, now up to date"
    And the check prints "a warning of the build"
    And the check does not print "0 findings"
    And the check exits with 1

  Scenario: Error record of the command
    Given the command exits with 1
    And the command writes:
      """
      {"v":"0.1.0","dictionary.problem":{"message":"Local Dictionary/bad.ttl: Turtle parse error on line 5"}}
      {"v":"0.1.0","error":{"message":"the dictionary has 1 problem"}}
      """
    When the output is read
    Then the check prints "Local Dictionary/bad.ttl: Turtle parse error on line 5"
    And the check prints "the dictionary has 1 problem"
    And the check does not print "0 findings"
    And the check exits with 1

  Scenario: Success with no audit record
    Given the command exits with 0
    And the command writes:
      """
      {"v":"0.1.0","dictionary.term":{"iri":"urn:t:stage","label":"Stage"}}
      """
    When the output is read
    Then the check prints "the command wrote no dictionary.audit record"
    And the check does not print "0 findings"
    And the check exits with 1

  Scenario: Audit record that disagrees with the findings
    Given the command exits with 1
    And the command writes:
      """
      {"v":"0.1.0","dictionary.audit":{"files":2,"findings":4}}
      """
    When the output is read
    Then the check prints "the record dictionary.audit has 4 findings, and the command wrote 0"
    And the check exits with 1

  Scenario: Exit code 1 with no finding and no error record
    Given the command exits with 1
    And the command writes:
      """
      {"v":"0.1.0","dictionary.audit":{"files":2,"findings":0}}
      """
    When the output is read
    Then the check prints "the command exited with 1 and wrote no finding and no error record"
    And the check exits with 1
