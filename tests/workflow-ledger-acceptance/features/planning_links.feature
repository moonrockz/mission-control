Feature: A person links work to a milestone and records its result in the view
  The planning view shows a milestone with no work, and a person corrects that in
  the same view. One change adds and removes links in one step. The server finds
  the name of the person, so no request has it.

  Background:
    Given a registered Git project with a bare origin, seeded factory-ledger, and opt-in workflow-ledger branch
    And the workspace has file ".mission-control/dictionary/team.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:ReleaseGate rdfs:label "Release Gate" ; rdfs:subClassOf mc:Milestone .
      acme:Programme rdfs:label "Programme" ; rdfs:subClassOf mc:Workstream .
      """
    And the workspace has file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      title: Plans
      ---
      * [Traceable intake](intake.md) - Follow work from outside.
      * [Beta](beta.md) - The beta of the platform.
      * [Work intake](stream.md) - Work from outside.
      * [First quarter](q1.md) - The order of the targets.
      """
    And the workspace has file "kb/intake.md":
      """
      ---
      type: Milestone
      title: Traceable intake
      id: traceable-intake
      owner: Intake team
      target: 2020-01
      workstream: /stream.md
      description: Follow work from outside.
      ---

      ## Conditions

      - A person can follow an issue to the canary release.
      """
    And the workspace has file "kb/beta.md":
      """
      ---
      type: Release Gate
      title: Beta
      id: beta
      owner: Platform team
      target: 2999-12-31
      description: The beta of the platform.
      ---

      ## Conditions

      - One team uses it.
      """
    And the workspace has file "kb/stream.md":
      """
      ---
      type: Workstream
      title: Work intake
      id: work-intake
      owner: Intake team
      description: Work from outside.
      ---
      """
    And the workspace has file "kb/q1.md":
      """
      ---
      type: Roadmap
      title: First quarter
      owner: Product team
      description: The order of the targets.
      milestones:
        - milestone: /beta.md
          confidence: high
        - milestone: /intake.md
          confidence: needs a decision
        - /gone.md
      ---
      """

    And the workspace has file "mission-control.toml":
      """
      [work]
      github_assignments = false
      jira_fixture = "fixtures/jira.json"
      """
    And the workspace has file "fixtures/jira.json":
      """
      [
        { "id": "ACME-7", "title": "Read an issue", "kind": "task", "unassigned_visible": true },
        { "id": "acme/platform#7", "title": "Track an issue", "kind": "pr", "url": "https://github.com/acme/platform/pull/7", "unassigned_visible": true }
      ]
      """
    And I run these CLI commands:
      """
      ledger effort github-intake --effort-kind campaign --title "GitHub intake" --producer pm:alex --rationale "Build the intake"
      ledger effort care --effort-kind "Programme" --title "Customer care" --producer pm:alex --rationale "Keep the users"
      ledger link l-1 --from pr:github.com/acme/platform#7 --to milestone:beta --relation contributes-to --producer pm:alex --rationale "One change"
      ledger link l-2 --from work:bead-1 --to effort:campaign:github-intake --relation contributes-to --producer pm:alex --rationale "One issue"
      """

  Scenario: The list has the work of each source one time
    When I read the work of the milestone "traceable-intake"
    Then the list of work is:
      """
      effort:Campaign:github-intake | GitHub intake
      effort:Programme:care | Customer care
      work:bead-1 | bead-1
      work:ACME-7 | Read an issue | Jira task
      pr:github.com/acme/platform#7 | Track an issue | Jira pull request | other beta
      """
    And each source of the list is available

  Scenario: A workstream has the title of its document
    Given I run these CLI commands:
      """
      ledger link l-3 --from effort:workstream:work-intake --to milestone:beta --relation contributes-to --producer pm:alex --rationale "The stream reaches the beta"
      """
    When I read the work of the milestone "beta"
    Then the list of work is:
      """
      effort:Campaign:github-intake | GitHub intake
      effort:Programme:care | Customer care
      effort:Workstream:work-intake | Work intake | linked
      work:bead-1 | bead-1
      work:ACME-7 | Read an issue | Jira task
      pr:github.com/acme/platform#7 | Track an issue | Jira pull request | linked
      """

  Scenario: A source is not available
    Given the workspace has file "fixtures/jira.json":
      """
      not JSON
      """
    When I read the work of the milestone "traceable-intake"
    Then the list of work is:
      """
      effort:Campaign:github-intake | GitHub intake
      effort:Programme:care | Customer care
      work:bead-1 | bead-1
      pr:github.com/acme/platform#7 | acme/platform#7 | other beta
      """
    And the list names the missing source "Jira"

  Scenario: A person links two items and the milestone counts both
    When I change the work of the milestone "traceable-intake" because "Part of the target":
      """
      link effort:campaign:github-intake
      link work:ACME-7
      """
    Then the change has 2 new links and 0 removed links
    And the milestone "traceable-intake" has these direct links:
      """
      effort:Campaign:github-intake
      work:ACME-7
      """
    When I run CLI:
      """
      planning list
      """
    Then the CLI output has these lines:
      """
      2 traceable-intake Traceable intake Milestone 2020-01 overdue - needs a decision Intake team 1 2 0
      """
    When I run CLI:
      """
      ledger links --format jsonl
      """
    Then each link from the view has the name of the person and the reason "Part of the target"

  Scenario: The same selection twice gives no second link
    When I change the work of the milestone "traceable-intake" because "Part of the target":
      """
      link work:ACME-7
      """
    And I change the work of the milestone "traceable-intake" because "Again":
      """
      link work:ACME-7
      """
    Then the change has 0 new links and 0 removed links
    And the milestone "traceable-intake" has these direct links:
      """
      work:ACME-7
      """

  Scenario: An effort with a declared kind
    When I change the work of the milestone "traceable-intake" because "Care moves it":
      """
      link effort:Programme:care
      """
    Then the change has 1 new link and 0 removed links

  Scenario: A new campaign gets its link in the same step
    When I change the work of the milestone "traceable-intake" because "A new push":
      """
      new campaign GitHub intake
      """
    Then the change has 1 new link and 0 removed links
    And the milestone "traceable-intake" has these direct links:
      """
      effort:Campaign:github-intake-2
      """

  Scenario: One link is refused, so there is no new record
    When I change the work of the milestone "traceable-intake" because "Part of the target":
      """
      link work:ACME-7
      link effort:epic:github-intake
      """
    Then the change is refused with "github-intake"
    And the milestone "traceable-intake" has no direct link

  Scenario: A link to a different milestone stays
    When I change the work of the milestone "traceable-intake" because "Not here":
      """
      unlink l-1
      """
    Then the change is refused with "does not go to this milestone"
    And the milestone "beta" has these direct links:
      """
      pr:github.com/acme/platform#7
      """

  Scenario: Undo gives the links as they were before
    When I change the work of the milestone "beta" because "It moved":
      """
      unlink l-1
      link work:ACME-7
      """
    Then the change has 1 new link and 1 removed link
    When I undo the change
    Then the change has 1 new link and 1 removed link
    And the milestone "beta" has these direct links:
      """
      pr:github.com/acme/platform#7
      """

  Scenario: A link that another person removed is not a problem
    When I change the work of the milestone "beta" because "It moved":
      """
      unlink l-1
      """
    And I change the work of the milestone "beta" because "It moved, and this is new":
      """
      unlink l-1
      link work:ACME-7
      """
    Then the change has 1 new link and 0 removed links
    And the milestone "beta" has these direct links:
      """
      work:ACME-7
      """

  Scenario: A change with nothing in it
    When I change the work of the milestone "beta" because "Nothing":
      """
      """
    Then the change is refused with "no work to link"

  Scenario: A milestone with no document
    When I change the work of the milestone "unknown" because "Part of the target":
      """
      link work:ACME-7
      """
    Then the change is refused with "No document in the main folder of the project has the milestone id 'unknown'"

  Scenario: A person records that a milestone is reached
    When I record for the milestone "beta" the result "Achieved" with "One team uses it"
    Then the result has the name of the person
    When I run CLI:
      """
      planning list
      """
    Then the CLI output has these lines:
      """
      1 beta Beta Release Gate 2999-12-31 reached
      """

  Scenario: A partial result does not reach a milestone
    When I record for the milestone "traceable-intake" the result "PartiallyAchieved" with "One path is missing"
    Then the result has the name of the person
    When I run CLI:
      """
      planning list
      """
    Then the CLI output has these lines:
      """
      2 traceable-intake Traceable intake Milestone 2020-01 overdue
      """

  Scenario: The private links are damaged
    Given the private links of the project are damaged
    When I change the work of the milestone "beta" because "Part of the target":
      """
      link work:ACME-7
      """
    Then the change is refused with "of the private records of this project is damaged"
    And the planning data says that the private records are "Damaged"

  Scenario: A newer version wrote the private links
    Given a newer version wrote the private links of the project
    When I change the work of the milestone "beta" because "Part of the target":
      """
      link work:ACME-7
      """
    Then the change is refused with "Update Mission Control to read them"
    And the planning data says that the private records are "NewerVersion"
