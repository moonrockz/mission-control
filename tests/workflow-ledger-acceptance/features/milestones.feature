Feature: Work and results of a milestone in the ledger
  A team writes a milestone as a document. The ledger records which work
  contributes to it and if a person said that it is reached. A spelling mistake
  does not become a milestone.

  Background:
    Given a registered Git project with a bare origin, seeded factory-ledger, and opt-in workflow-ledger branch
    And the workspace has file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      title: Plans
      ---
      * [Traceable intake](intake.md) - Follow work from outside.
      """
    And the workspace has file "kb/intake.md":
      """
      ---
      type: Milestone
      title: Traceable intake
      id: traceable-intake
      owner: Intake team
      description: Follow work from outside.
      ---

      ## Conditions

      - A person can follow an issue to the canary release.
      """

  Scenario: Work contributes to a milestone and a person records the result
    When I run CLI:
      """
      ledger link l-1 --from effort:campaign:github-intake --to milestone:traceable-intake --relation contributes-to --producer pm:alex --rationale "The campaign builds the intake"
      """
    Then the CLI exits with 0
    And CLI stdout contains "effort:Campaign:github-intake --ContributesTo--> milestone:traceable-intake"
    When I run CLI:
      """
      ledger observe --observation outcome --subject milestone:traceable-intake --status achieved --summary "Each condition is true" --producer pm:alex --rationale "Checked with the team"
      """
    Then the CLI exits with 0
    # The document can go away later. The records keep the identifier.
    Given the workspace no longer has file "kb/intake.md"
    When I run CLI:
      """
      ledger links --format text
      """
    Then the CLI exits with 0
    And CLI stdout contains "milestone:traceable-intake"
    When I run CLI:
      """
      ledger report history --format text
      """
    Then the CLI exits with 0
    And CLI stdout contains "Assessed milestone:traceable-intake outcome=Achieved"
    When I run CLI:
      """
      ledger link l-2 --from work:bead-1 --to milestone:traceable-intake --relation contributes-to --producer pm:alex --rationale "The document is gone"
      """
    Then the CLI exits with 1
    And CLI stderr contains "The project has no active milestone document."

  Scenario Outline: A link with the wrong direction or relation is refused
    When I run CLI:
      """
      ledger link l-1 --from <from> --to <to> --relation <relation> --producer pm:alex --rationale "Not valid"
      """
    Then the CLI exits with 1
    And CLI stderr contains "<message>"
    When I run CLI:
      """
      ledger links --format text
      """
    Then the CLI exits with 0
    And CLI stdout does not contain "milestone:"

    Examples:
      | from                       | to                         | relation          | message                                      |
      | milestone:traceable-intake | effort:epic:intake         | contributes-to    | Work contributes to a milestone              |
      | milestone:traceable-intake | milestone:traceable-intake | contributes-to    | Work contributes to a milestone              |
      | work:bead-1                | milestone:traceable-intake | executes-for      | Use the relation 'contributes-to'            |
      | work:bead-1                | milestone:traceable-intake | produces-artifact | Use the relation 'contributes-to'            |
      | run:run-1                  | milestone:traceable-intake | contributes-to    | 'run:run-1' cannot contribute to a milestone |
      | discovery:intake@r1        | milestone:traceable-intake | contributes-to    | cannot contribute to a milestone             |

  Scenario Outline: The profile planning has no effect on the check of a milestone
    Given the workspace has file "mission-control.toml":
      """
      [kb]
      use = [<profiles>]

      [workspace.mounts.shared]
      kind = "folder"
      role = "knowledge-base"
      path = ".shared"
      access = "read-only"
      """
    And the workspace has file ".mission-control/dictionary/team.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:ReleaseGate rdfs:label "Release Gate" ; rdfs:subClassOf mc:Milestone .
      """
    And the workspace has file ".shared/streams/index.md":
      """
      ---
      okf_version: "0.3"
      title: Streams
      ---
      * [Gate](gate.md) - The gate of the platform.
      """
    And the workspace has file ".shared/streams/gate.md":
      """
      ---
      type: Release Gate
      title: Gate
      id: platform-gate
      description: The gate of the platform.
      ---
      """
    When I run CLI:
      """
      ledger link l-1 --from work:bead-1 --to milestone:traceable-intke --relation contributes-to --producer pm:alex --rationale "A spelling mistake"
      """
    Then the CLI exits with 1
    And CLI stderr contains "The milestones are: platform-gate, traceable-intake."
    When I run CLI:
      """
      ledger link l-1 --from work:bead-1 --to milestone:platform-gate --relation contributes-to --producer pm:alex --rationale "A declared type in a mount"
      """
    Then the CLI exits with 0
    Given the workspace has file "kb/old.md":
      """
      ---
      type: Milestone
      title: The first intake
      id: traceable-intake
      owner: Intake team
      archived: true
      description: An earlier milestone with the same identifier.
      ---
      """
    When I run CLI:
      """
      ledger link l-2 --from work:bead-1 --to milestone:traceable-intake --relation contributes-to --producer pm:alex --rationale "Two documents"
      """
    Then the CLI exits with 1
    And CLI stderr contains "'kb:/intake.md', 'kb:/old.md' (archived)"
    Given the workspace no longer has file "kb/intake.md"
    When I run CLI:
      """
      ledger observe --observation outcome --subject milestone:traceable-intake --status achieved --summary "Done" --producer pm:alex --rationale "Archived"
      """
    Then the CLI exits with 1
    And CLI stderr contains "is archived in 'kb:/old.md'"

    Examples:
      | profiles   |
      |            |
      | "planning" |

  Scenario: A feature push accepts no new effort
    When I run CLI:
      """
      ledger effort q3 --effort-kind feature-push --title "Q3" --producer pm:alex --rationale "The old kind"
      """
    Then the CLI exits with 1
    And CLI stderr contains "accepts no new effort"
    And CLI stderr contains "Use 'epic' or 'campaign'."
    When I run CLI:
      """
      ledger link l-1 --from work:bead-1 --to effort:feature-push:q3 --relation contributes-to --producer pm:alex --rationale "The old kind in a link"
      """
    Then the CLI exits with 1
    When I run CLI:
      """
      ledger effort q3 --effort-kind epic --title "Q3" --producer pm:alex --rationale "The result"
      """
    Then the CLI exits with 0
    And CLI stdout contains "[Epic] q3 (Q3)  work_items=0"

  Scenario: The journal has the identifier of a milestone and nothing of its document
    When I run CLI:
      """
      ledger effort work-intake --effort-kind workstream --title "Work intake" --producer pm:alex --rationale "A stream of work"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-1 --from effort:workstream:work-intake --to milestone:traceable-intake --relation contributes-to --producer pm:alex --rationale "The stream builds the intake"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger publish preview --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL publication preview excludes 0 facts, leaks no "intake.md", and saves the confirmation digest
    When I confirm publication with the saved preview digest
    Then the CLI exits with 0
    And the JSONL publication status is "Published" with at least 2 published fact
    And the shared origin workflow-ledger branch contains no "intake.md" and leaves factory-ledger, main, and issues unchanged
    And the shared origin workflow-ledger branch contains no "canary release" and leaves factory-ledger, main, and issues unchanged
    And the published history report of a second clone contains "effort:workstream:work-intake -> milestone:traceable-intake"

  Scenario: A withdrawal that a person publishes before its link
    When I run CLI:
      """
      ledger effort github-intake --effort-kind campaign --title "GitHub intake" --producer pm:alex --rationale "Build the intake"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-1 --from work:bead-1 --to effort:campaign:github-intake --relation contributes-to --producer pm:alex --rationale "Part of the campaign"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger unlink l-1 --producer pm:alex --rationale "Not part of the campaign"
      """
    Then the CLI exits with 0
    When I publish only the withdrawal of the link "l-1"
    Then the JSONL publication status is "Published" with at least 1 published fact
    When I publish the other records
    Then the JSONL publication status is "Published" with at least 3 published fact
    And the published progress report of a second clone contains "distinct: work=0"
