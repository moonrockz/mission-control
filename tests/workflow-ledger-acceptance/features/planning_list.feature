Feature: The plan of a project with its work and its results
  A team writes its targets as documents and links its work in the ledger. The
  command `planning list` and the planning view show both in one reply. Nobody
  types a progress, and only a recorded outcome reaches a milestone.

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

  Scenario: A person reads the plan in the order of the roadmap
    When I run CLI:
      """
      planning list
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      Work and results from the private scope of the workflow ledger
      Roadmap: First quarter (kb:/q1.md, owner Product team)
      1 beta Beta Release Gate 2999-12-31 open - high Platform team 0 0 0
      2 traceable-intake Traceable intake Milestone 2020-01 overdue - needs a decision Intake team 0 0 0
      3 - /gone.md - - not found - - - - - -
      Workstreams
      work-intake Work intake Workstream Intake team kb:/stream.md 0 0 0
      """
    And CLI stdout does not contain "Milestones on no roadmap"

  Scenario: One pull request through two campaigns counts one time
    When I run these CLI commands:
      """
      ledger effort github-intake --effort-kind campaign --title "GitHub intake" --producer pm:alex --rationale "Build the intake"
      ledger effort triage --effort-kind campaign --title "Triage" --producer pm:alex --rationale "Build the triage"
      ledger link l-1 --from effort:campaign:github-intake --to milestone:traceable-intake --relation contributes-to --producer pm:alex --rationale "Part of the target"
      ledger link l-2 --from effort:campaign:triage --to milestone:traceable-intake --relation contributes-to --producer pm:alex --rationale "Part of the target"
      ledger link l-3 --from pr:github.com/acme/platform#7 --to effort:campaign:github-intake --relation contributes-to --producer pm:alex --rationale "One change"
      ledger link l-4 --from pr:github.com/acme/platform#7 --to effort:campaign:triage --relation contributes-to --producer pm:alex --rationale "One change"
      ledger link l-5 --from work:bead-1 --to effort:campaign:triage --relation contributes-to --producer pm:alex --rationale "One issue"
      ledger link l-6 --from effort:campaign:triage --to effort:campaign:github-intake --relation contributes-to --producer pm:alex --rationale "First half of a circle"
      ledger link l-7 --from effort:campaign:github-intake --to effort:campaign:triage --relation contributes-to --producer pm:alex --rationale "Second half of a circle"
      ledger observe --observation pr --pr pr:github.com/acme/platform#7 --state merged --producer pm:alex --rationale "Merged"
      planning list
      """
    Then the CLI exits with 0
    # All work is merged and nobody recorded an outcome.
    And the CLI output has these lines:
      """
      1 beta Beta Release Gate 2999-12-31 open - high Platform team 0 0 0
      2 traceable-intake Traceable intake Milestone 2020-01 overdue - needs a decision Intake team 2 1 1 (1 merged)
      """
    When I run these CLI commands:
      """
      ledger unlink l-1 --producer pm:alex --rationale "Not part of the target"
      ledger unlink l-2 --producer pm:alex --rationale "Not part of the target"
      planning list
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      2 traceable-intake Traceable intake Milestone 2020-01 overdue - needs a decision Intake team 0 0 0
      """

  Scenario: Only a recorded outcome reaches a milestone
    When I run these CLI commands:
      """
      ledger observe --observation outcome --subject milestone:traceable-intake --status partially-achieved --summary "Half" --producer pm:alex --rationale "Checked"
      planning list
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      2 traceable-intake Traceable intake Milestone 2020-01 overdue partially achieved (pm:alex,
      """
    When I run these CLI commands:
      """
      ledger observe --observation outcome --subject milestone:traceable-intake --status achieved --summary "Each condition is true" --producer pm:alex --rationale "Checked"
      planning list
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      2 traceable-intake Traceable intake Milestone 2020-01 reached achieved (pm:alex,
      """
    And CLI stdout contains "Intake team"
    When I retract the latest outcome
    Then the CLI exits with 0
    When I run CLI:
      """
      planning list
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      2 traceable-intake Traceable intake Milestone 2020-01 overdue partially achieved (pm:alex,
      """
    And CLI stdout does not contain "reached"

  Scenario: A milestone on no roadmap and a workstream without a document
    Given the workspace has file "kb/late.md":
      """
      ---
      type: Milestone
      title: Late idea
      id: late-idea
      owner: Intake team
      description: A target on no roadmap.
      ---
      """
    When I run these CLI commands:
      """
      ledger effort care --effort-kind Programme --title "Customer care" --producer pm:alex --rationale "A line of work"
      ledger link l-1 --from work:bead-1 --to effort:Programme:care --relation contributes-to --producer pm:alex --rationale "One issue"
      ledger effort work-intake --effort-kind workstream --title "Registered title" --producer pm:alex --rationale "The stream"
      ledger link l-2 --from work:bead-2 --to effort:workstream:work-intake --relation contributes-to --producer pm:alex --rationale "One issue"
      planning list
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      Milestones on no roadmap
      late-idea Late idea Milestone - open - - Intake team 0 0 0
      Workstreams
      work-intake Work intake Workstream Intake team kb:/stream.md 0 1 0
      care Customer care Programme - no document 0 1 0
      """
    And CLI stdout does not contain "Registered title"

  Scenario: Two documents with one identifier have no work
    Given the workspace has file "kb/old.md":
      """
      ---
      type: Milestone
      title: The first beta
      id: beta
      owner: Platform team
      archived: true
      description: An earlier target.
      ---
      """
    When I run CLI:
      """
      planning list --type "release gate"
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      kb:/beta.md: The id "beta" is also the id of kb:/old.md
      beta Beta Release Gate 2999-12-31 unknown - - Platform team unknown unknown unknown
      """
    And CLI stdout does not contain "The first beta"

  Scenario: The ledger is damaged
    When I run CLI:
      """
      ledger link l-1 --from work:bead-1 --to milestone:beta --relation contributes-to --producer pm:alex --rationale "One issue"
      """
    Then the CLI exits with 0
    Given the private links of the project are damaged
    When I run CLI:
      """
      planning list
      """
    Then the CLI exits with 0
    And CLI stderr contains "The work and the results are not known: "
    And the CLI output has these lines:
      """
      1 beta Beta Release Gate 2999-12-31 unknown - high Platform team unknown unknown unknown
      work-intake Work intake Workstream Intake team kb:/stream.md unknown unknown unknown
      """

  Scenario: The private and the shared scope stay separate in two clones
    Given the files of the workspace are on the shared origin
    When I run these CLI commands:
      """
      ledger link l-1 --from work:bead-1 --to milestone:traceable-intake --relation contributes-to --producer pm:alex --rationale "One issue"
      ledger link l-2 --from work:bead-2 --to milestone:beta --relation contributes-to --producer pm:alex --rationale "One issue"
      """
    Then the CLI exits with 0
    When I publish the other records
    Then the JSONL publication status is "Published" with at least 2 published fact
    When I run these CLI commands:
      """
      ledger unlink l-1 --producer pm:alex --rationale "Not published"
      ledger link l-3 --from work:bead-3 --to milestone:beta --relation contributes-to --producer pm:alex --rationale "Not published"
      planning list --scope private
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      1 beta Beta Release Gate 2999-12-31 open - high Platform team 0 2 0
      2 traceable-intake Traceable intake Milestone 2020-01 overdue - needs a decision Intake team 0 0 0
      """
    When I run CLI:
      """
      planning list --scope published
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      Work and results from the published scope of the workflow ledger
      1 beta Beta Release Gate 2999-12-31 open - high Platform team 0 1 0
      2 traceable-intake Traceable intake Milestone 2020-01 overdue - needs a decision Intake team 0 1 0
      """
    And a second clone prints for "planning list" these lines:
      """
      The private scope has no records. The shared journal has some: use --scope published.
      1 beta Beta Release Gate 2999-12-31 open - high Platform team 0 0 0
      """
    And a second clone prints for "planning list --scope published" these lines:
      """
      Work and results from the published scope of the workflow ledger
      1 beta Beta Release Gate 2999-12-31 open - high Platform team 0 1 0
      2 traceable-intake Traceable intake Milestone 2020-01 overdue - needs a decision Intake team 0 1 0
      """

  Scenario Outline: Select a type
    When I run CLI:
      """
      planning list --type "<type>"
      """
    Then the CLI exits with 0
    And CLI stdout contains "<shown>"
    And CLI stdout does not contain "<hidden>"

    Examples:
      | type                                 | shown            | hidden           |
      | Release Gate                         | Beta             | Traceable intake |
      | https://acme.example/terms#ReleaseGate | Beta           | Traceable intake |
      | milestone                            | Traceable intake | Work intake      |
      | milestone                            | Beta             | First quarter    |
      | workstream                           | Work intake      | Beta             |
      | roadmap                              | First quarter    | Workstreams      |

  Scenario: Select a roadmap
    Given the workspace has file "kb/q2.md":
      """
      ---
      type: Roadmap
      title: Second quarter
      description: The targets after the first quarter.
      milestones:
        - /beta.md
      ---
      """
    When I run CLI:
      """
      planning list --roadmap kb/q2.md
      """
    Then the CLI exits with 0
    And CLI stdout contains "Roadmap: Second quarter (kb:/q2.md)"
    And CLI stdout contains "Beta"
    And CLI stdout does not contain "First quarter"
    And CLI stdout does not contain "Traceable intake"
    And CLI stdout does not contain "Workstreams"

  Scenario Outline: A roadmap or a type that does not exist
    When I run CLI:
      """
      planning list <option>
      """
    Then the CLI exits with 2
    And CLI stderr contains "<message>"

    Examples:
      | option               | message                                                                     |
      | --roadmap kb/q9.md   | the roadmaps are: kb:/q1.md                                                 |
      | --type Feature       | the types are: Roadmap, Milestone, Workstream, Release Gate, Programme      |
      | --scope team         | use private or published                                                    |

  Scenario: The JSONL records have the data of the server
    When I run these CLI commands:
      """
      ledger effort github-intake --effort-kind campaign --title "GitHub intake" --producer pm:alex --rationale "Build the intake"
      ledger link l-1 --from effort:campaign:github-intake --to milestone:traceable-intake --relation contributes-to --producer pm:alex --rationale "Part of the target"
      ledger observe --observation outcome --subject milestone:beta --status achieved --summary "Done" --producer pm:alex --rationale "Checked"
      planning list --format jsonl
      """
    Then the CLI exits with 0
    And the planning records have the data of the server
    # A new document is in the next reply of the same server.
    Given the workspace has file "kb/late.md":
      """
      ---
      type: Milestone
      title: Late idea
      id: late-idea
      description: A target on no roadmap.
      ---
      """
    When I run CLI:
      """
      planning list --format jsonl
      """
    Then the CLI exits with 0
    And CLI stdout contains "late-idea"
    And the planning records have the data of the server

  Scenario: A roadmap in a mount
    Given the workspace has file "mission-control.toml":
      """
      [workspace.mounts.shared]
      kind = "folder"
      role = "knowledge-base"
      path = ".shared"
      access = "read-only"
      """
    And the workspace has file ".shared/plans/index.md":
      """
      ---
      okf_version: "0.3"
      title: Shared plans
      ---
      * [The year](year.md) - The plan of the company.
      """
    And the workspace has file ".shared/plans/year.md":
      """
      ---
      type: Roadmap
      title: The year
      description: The plan of the company.
      milestones:
        - kb:/beta.md
      ---
      """
    When I run CLI:
      """
      planning list --roadmap shared:plans:/year.md
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      Roadmap: The year (shared:plans:/year.md)
      1 beta Beta Release Gate 2999-12-31 open - - Platform team 0 0 0
      """

  Scenario: No planning documents
    Given the workspace no longer has file "kb/intake.md"
    And the workspace no longer has file "kb/beta.md"
    And the workspace no longer has file "kb/stream.md"
    And the workspace no longer has file "kb/q1.md"
    When I run CLI:
      """
      planning list
      """
    Then the CLI exits with 0
    And CLI stderr contains "No planning documents in Search Project."
    When I run CLI:
      """
      planning list --format jsonl
      """
    Then the CLI exits with 0
    And CLI stdout does not contain "planning."
