Feature: Workflow CLI commands
  Users, scripts, and agents list, show, validate, and inspect effective
  merged workflows through the shared server contract commands in text or
  JSONL format.

  Scenario: Workflow noun without a verb prints usage and exits with 2
    When I run "mission-control workflow"
    Then the exit code is 2
    And standard error mentions "Usage: mission-control workflow <command>"
    And standard error mentions "workflow list"
    And standard error mentions "workflow show"
    And standard error mentions "workflow validate"
    And standard error mentions "workflow effective"

  Scenario: List workflows as text
    Given the file ".mission-control/workflow.toml":
      """
      [workflow]
      preset = "product-lifecycle-v1"
      """
    And the file ".mission-control/workflows/team-flow.yaml":
      """
      workflow: team-flow
      title: Team Flow
      extends: openspec-sdlc-v1
      """
    When I run "mission-control workflow list"
    Then the exit code is 0
    And standard output mentions "NAME"
    And standard output mentions "TITLE"
    And standard output mentions "KIND"
    And standard output mentions "LAYER"
    And standard output mentions "ACTIVE"
    And standard output mentions "STAGES"
    And standard output mentions "NESTED"
    And standard output mentions "product-lifecycle-v1"
    And standard output mentions "team-flow"

  Scenario: List workflows as JSONL
    Given the file ".mission-control/workflow.toml":
      """
      [workflow]
      preset = "product-lifecycle-v1"
      """
    When I run "mission-control workflow list --format jsonl"
    Then the exit code is 0
    And standard output has 6 "workflow.pack" records
    And each line has the key v and one record key
    And the "workflow.pack" records have the version "0.1.0"
    And standard output mentions "\"name\":\"product-lifecycle-v1\""
    And standard output mentions "\"name\":\"improvement-v1\""
    And standard output mentions "\"active\":true"

  Scenario: Unknown project on workflow list
    When I run "mission-control workflow list nope"
    Then the exit code is 1
    And standard error mentions "no project matches 'nope'"
    And standard output is empty

  Scenario: Show product lifecycle workflow as text
    When I run "mission-control workflow show product-lifecycle-v1"
    Then the exit code is 0
    And standard output mentions "product-lifecycle-v1"
    And standard output mentions "intake"
    And standard output mentions "explore"
    And standard output mentions "refine"
    And standard output mentions "deliver"
    And standard output mentions "release"
    And standard output mentions "improve"
    And standard output mentions "refine -> deliver [gate: ready]"
    And standard output mentions "openspec-sdlc-v1"

  Scenario: Show workflow in JSONL format
    When I run "mission-control workflow show product-lifecycle-v1 --format jsonl"
    Then the exit code is 0
    And standard output has 1 "workflow.pack" records
    And each line has the key v and one record key
    And the "workflow.pack" records have the version "0.1.0"
    And standard output mentions "\"name\":\"product-lifecycle-v1\""
    And standard output mentions "\"gate\":\"ready\""
    And standard output mentions "\"nested_workflows\":[\"openspec-sdlc-v1\""

  Scenario: Unknown workflow name on show
    When I run "mission-control workflow show no-such-flow --format jsonl"
    Then the exit code is 1
    And standard output has 1 "error" records
    And standard output mentions "no-such-flow"

  Scenario: Clean workflow packs pass validation
    Given the file ".mission-control/workflows/team-flow.yaml":
      """
      workflow: team-flow
      title: Team Flow
      extends: product-lifecycle-v1
      stages:
        - id: deliver
          roles:
            - release-manager
      """
    When I run "mission-control workflow validate"
    Then the exit code is 0
    And standard output mentions "0 findings in 1 pack"

  Scenario: Cyclic nested workflow fails validation in JSONL without trailing error record
    Given the file ".mission-control/workflow.toml":
      """
      [workflow]
      preset = "cycle-a"
      """
    And the file ".mission-control/workflows/a.yaml":
      """
      workflow: cycle-a
      title: Cycle A
      initial: run
      stages:
        - id: run
          label: Run
          workflows: [cycle-b]
      """
    And the file ".mission-control/workflows/b.yaml":
      """
      workflow: cycle-b
      title: Cycle B
      initial: run
      stages:
        - id: run
          label: Run
          workflows: [cycle-a]
      """
    When I run "mission-control workflow validate --format jsonl"
    Then the exit code is 1
    And JSONL records include a "workflow.finding" record
    And the last line is a "workflow.validation" record
    And standard output has 0 "error" records
    And each line has the key v and one record key
    And the "workflow.finding" records have the version "0.1.0"
    And the "workflow.validation" records have the version "0.1.0"
    And standard output mentions "workflow-nested-cycle"
    And standard output mentions "\"valid\":false"

  Scenario: Inspect effective merged workflow as text
    Given the file ".mission-control/workflow.toml":
      """
      [workflow]
      preset = "team-product"
      """
    And the file ".mission-control/workflows/team-product.yaml":
      """
      workflow: team-product
      title: Team Product
      extends: product-lifecycle-v1
      stages:
        - id: deliver
          roles:
            - release-manager
      """
    When I run "mission-control workflow effective"
    Then the exit code is 0
    And standard output mentions "Effective workflow: team-product"
    And standard output mentions "refine -> deliver [gate: ready]"
    And standard output mentions "Nested workflows:"
    And standard output mentions "openspec-sdlc-v1"
    And standard output mentions "Applied packs:"

  Scenario: Inspect effective workflow for a specific preset in JSONL
    When I run "mission-control workflow effective --preset product-lifecycle-v1 --format jsonl"
    Then the exit code is 0
    And standard output has 1 "workflow.effective" records
    And each line has the key v and one record key
    And the "workflow.effective" records have the version "0.1.0"
    And standard output mentions "\"name\":\"product-lifecycle-v1\""
    And standard output mentions "\"children\":[{\"name\":\"openspec-sdlc-v1\""
    And standard output mentions "\"applied\":[{"

  Scenario: CLI rejects mismatched server contract version
    Given the server contract version is "0.0.1"
    When I run "mission-control workflow list --format jsonl"
    Then the exit code is 1
    And standard output has 1 "error" records
    And standard output mentions "0.0.1"
    And standard output mentions "does not match CLI contract version"

  Scenario: Unavailable workspace reply for workflow list
    Given the server workflows are unavailable: "workspace folder /w is unavailable"
    When I run "mission-control workflow list --format jsonl"
    Then the exit code is 1
    And standard output has 1 "error" records
    And standard output mentions "workspace folder /w is unavailable"

  Scenario: CLI rejects base 0.15.0 server omitting workflow_contract_version
    Given the server omits workflow_contract_version
    When I run "mission-control workflow list --format jsonl"
    Then the exit code is 1
    And standard output has 1 "error" records
    And standard output mentions "workflow contract version"

  Scenario: CLI rejects server with mismatched workflow_contract_version
    Given the server workflow contract version is 1
    When I run "mission-control workflow effective --format jsonl"
    Then the exit code is 1
    And standard output has 1 "error" records
    And standard output mentions "server workflow contract version 1"

  Scenario: Show change pack faithfully preserves omitted step flags and removals in text
    Given the file ".mission-control/workflows/team-tweak.yaml":
      """
      workflow: team-tweak
      title: Team Tweak
      extends: product-lifecycle-v1
      stages:
        - id: refine
          remove-roles: [product-owner]
          steps:
            - id: adversarial-review
              roles: [security-reviewer]
        - id: deliver
          remove-workflows: [lid-v1]
      """
    When I run "mission-control workflow show team-tweak"
    Then the exit code is 0
    And standard output mentions "remove-roles: Product owner"
    And standard output mentions "remove-workflows: lid-v1"
    And standard output mentions "- adversarial-review (roles: Security reviewer)"
    And standard output does not mention "[disabled]"
    And standard output does not mention "[enabled]"

  Scenario: Show change pack faithfully preserves omitted step flags and removals in JSONL
    Given the file ".mission-control/workflows/team-tweak.yaml":
      """
      workflow: team-tweak
      title: Team Tweak
      extends: product-lifecycle-v1
      stages:
        - id: refine
          remove-roles: [product-owner]
          steps:
            - id: adversarial-review
              roles: [security-reviewer]
        - id: deliver
          remove-workflows: [lid-v1]
      """
    When I run "mission-control workflow show team-tweak --format jsonl"
    Then the exit code is 0
    And standard output has 1 "workflow.pack" records
    And each line has the key v and one record key
    And standard output mentions "\"remove_roles\":[{\"iri\":\"https://mission-control.local/ns/role#product-owner\""
    And standard output mentions "\"remove_workflows\":[\"lid-v1\"]"
    And standard output does not mention "\"enabled\""
    And standard output does not mention "\"overridable\""
