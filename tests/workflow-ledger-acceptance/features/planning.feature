Feature: One plan for each view of a project
  A team writes its milestones, workstreams and roadmaps as documents. The
  Problems panel and `kb validate` check them with the same rules and find the
  same documents, also in a mount.

  Background:
    Given a registered Git project configured with product-lifecycle-v1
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
      * [Work intake](intake.md) - Work from outside.
      * [Beta](beta.md) - The beta of the platform.
      """
    And the workspace has file ".shared/streams/intake.md":
      """
      ---
      type: Workstream
      title: Work intake
      id: work-intake
      description: Work from outside.
      ---
      """
    And the workspace has file ".shared/streams/beta.md":
      """
      ---
      type: Milestone
      title: Beta
      id: beta
      owner: Platform team
      description: The beta of the platform.
      ---

      ## Conditions

      - One team uses it.
      """
    And the workspace has file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      title: Plans
      ---
      * [Traceable intake](intake.md) - Follow work from outside.
      * [Beta](beta.md) - The beta of Acme.
      * [Plan](plan.md) - The plan.
      """
    And the workspace has file "kb/intake.md":
      """
      ---
      type: Milestone
      title: Traceable intake
      id: traceable-intake
      owner: Intake team
      target: 2027-01-31
      workstream: shared:streams:/intake.md
      description: Follow work from outside.
      ---

      ## Conditions

      - A person can follow an issue to the release.
      """
    And the workspace has file "kb/beta.md":
      """
      ---
      type: Release Gate
      title: Beta
      id: beta
      target: end of Q1
      description: The beta of Acme.
      ---
      """
    And the workspace has file "kb/plan.md":
      """
      ---
      type: Roadmap
      title: Plan
      description: The plan.
      milestones:
        - milestone: /beta.md
          confidence: committed
        - /intake.md
        - /index.md
      ---
      """

  Scenario: The command and the Problems panel have the same findings
    Given the workspace has file "mission-control.toml":
      """
      [kb]
      use = ["planning"]

      [workspace.mounts.shared]
      kind = "folder"
      role = "knowledge-base"
      path = ".shared"
      access = "read-only"
      """
    When I run CLI on the files of the project:
      """
      kb validate kb .shared/streams --format jsonl
      """
    Then the CLI exits with 0
    And CLI stdout contains "id `beta` is also the id of `shared:streams:/beta.md`"
    And CLI stdout contains "milestone-missing-owner"
    And CLI stdout contains "milestone-missing-conditions"
    And CLI stdout contains "milestone-invalid-target"
    And CLI stdout contains "milestone `/index.md` does not resolve"
    And CLI stdout does not contain "planning-invalid-link"
    And the Problems panel has the same findings about documents as the last validation
    # A change in the mount changes the next answer of both.
    Given the workspace no longer has file ".shared/streams/intake.md"
    When I run CLI on the files of the project:
      """
      kb validate kb .shared/streams --format jsonl
      """
    Then CLI stdout contains "planning-invalid-link"
    And the Problems panel has the same findings about documents as the last validation

  Scenario: A workspace without the profile has no planning finding
    When I run CLI on the files of the project:
      """
      kb validate kb .shared/streams --format jsonl
      """
    Then the CLI exits with 0
    And CLI stdout does not contain "planning-"
    And CLI stdout does not contain "milestone-"

  Scenario: A bundle uses the profile for itself
    Given the workspace has file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      title: Plans
      x-mission-control:
        use: [planning]
      ---
      * [Traceable intake](intake.md) - Follow work from outside.
      * [Beta](beta.md) - The beta of Acme.
      * [Plan](plan.md) - The plan.
      """
    When I run CLI on the files of the project:
      """
      kb validate kb .shared/streams --format jsonl
      """
    Then the CLI exits with 0
    And CLI stdout contains "planning-invalid-link"
    And CLI stdout does not contain "planning-duplicate-id"
    And the Problems panel has the same findings about documents as the last validation

  Scenario: A rule pack at the path of the profile
    Given the workspace has file "mission-control.toml":
      """
      [kb]
      use = ["planning"]
      """
    And the workspace has file "planning":
      """
      pack: house
      rules:
        - name: plan-needs-risks
          select: { type: Roadmap }
          section: Risks
      """
    When I run CLI on the files of the project:
      """
      kb validate kb --format jsonl
      """
    Then CLI stdout contains "Write `./planning` to use the file"
    And CLI stdout does not contain "plan-needs-risks"
    And the Problems panel has a problem with the text "Write `./planning` to use the file"
    Given the workspace has file "mission-control.toml":
      """
      [kb]
      use = ["./planning"]
      """
    When I run CLI on the files of the project:
      """
      kb validate kb --format jsonl
      """
    Then CLI stdout contains "plan-needs-risks"
    And CLI stdout does not contain "Write `./planning`"
    And CLI stdout does not contain "milestone-"
    And the Problems panel has no problem with the text "Write `./planning`"
