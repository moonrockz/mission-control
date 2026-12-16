Feature: The first plan of a team
  The files and the commands are the ones of the guide `docs/guides/planning.md`.
  The check, the command, the planning view and the ledger report agree on one
  plan.

  Scenario: A team writes a plan, links the work and records a result
    Given a registered Git project with a bare origin, seeded factory-ledger, and opt-in workflow-ledger branch
    And the workspace has file ".mission-control/dictionary/types.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:ReleaseGate a rdfs:Class ;
        rdfs:label "Release Gate" ;
        rdfs:comment "A milestone that blocks a release." ;
        rdfs:subClassOf mc:Milestone .
      """
    And the workspace has file "mission-control.toml":
      """
      [kb]
      use = ["planning"]
      """
    And the workspace has file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      title: Billing
      ---
      * [Corrections without support](corrections.md) - A customer corrects an invoice with no help.
      * [Beta](beta.md) - Two customers use the corrections.
      * [Invoices](invoices.md) - Everything that a customer does with an invoice.
      * [Billing 2027](2027.md) - The order of the next results for billing.
      """
    And the workspace has file "kb/corrections.md":
      """
      ---
      type: Milestone
      title: Corrections without support
      id: self-corrections
      owner: Billing team
      target: 2999-02
      workstream: /invoices.md
      description: A customer corrects an invoice with no help.
      ---

      ## Conditions

      - A customer can correct the address of an open invoice.
      - The corrected invoice keeps a link to the first one.
      """
    And the workspace has file "kb/beta.md":
      """
      ---
      type: Release Gate
      title: Beta
      id: beta
      owner: Billing team
      description: Two customers use the corrections.
      ---

      ## Conditions

      - Two customers correct an invoice in one month.
      """
    And the workspace has file "kb/invoices.md":
      """
      ---
      type: Workstream
      title: Invoices
      id: invoices
      owner: Billing team
      description: Everything that a customer does with an invoice.
      ---
      """
    And the workspace has file "kb/2027.md":
      """
      ---
      type: Roadmap
      title: Billing 2027
      owner: Product team
      description: The order of the next results for billing.
      milestones:
        - milestone: /corrections.md
          confidence: medium
        - milestone: /beta.md
      ---
      """
    When I run CLI on the files of the project:
      """
      kb validate kb
      """
    Then the CLI exits with 0
    And CLI stdout contains "0 errors, 0 warnings, 0 info in 5 documents"
    When I run these CLI commands:
      """
      ledger effort edits --effort-kind campaign --title "Invoice edits" --producer pm:alex --rationale "Build the corrections"
      ledger link edits-1 --from effort:campaign:edits --to milestone:self-corrections --relation contributes-to --producer pm:alex --rationale "The first condition"
      ledger link edits-2 --from pr:github.com/acme/billing#7 --to effort:campaign:edits --relation contributes-to --producer pm:alex --rationale "The form for the address"
      ledger link edits-3 --from effort:campaign:edits --to effort:workstream:invoices --relation contributes-to --producer pm:alex --rationale "Part of the work on invoices"
      ledger observe --observation outcome --subject milestone:self-corrections --status achieved --summary "Three customers corrected an invoice" --producer pm:alex --rationale "Checked each condition"
      planning list --roadmap kb/2027.md
      """
    Then the CLI exits with 0
    And the CLI output has these lines:
      """
      Roadmap: Billing 2027 (kb:/2027.md, owner Product team)
      1 self-corrections Corrections without support Milestone 2999-02 reached achieved (pm:alex,
      2 beta Beta Release Gate - open - - Billing team 0 0 0
      """
    When I run CLI:
      """
      planning list --type "release gate"
      """
    Then the CLI exits with 0
    And CLI stdout contains "Beta"
    And CLI stdout does not contain "Corrections without support"
    When I run CLI:
      """
      planning list --format jsonl
      """
    Then the CLI exits with 0
    And CLI stdout contains "Invoices"
    And the planning records have the data of the server
    When I run CLI:
      """
      ledger report progress --effort edits --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL progress report for "edits" shows 1 distinct PR with 1 attribution paths
    When I run CLI:
      """
      ledger link wrong --from effort:campaign:edits --to milestone:self-correction --relation contributes-to --producer pm:alex --rationale "A spelling mistake"
      """
    Then CLI stderr contains "self-corrections"
