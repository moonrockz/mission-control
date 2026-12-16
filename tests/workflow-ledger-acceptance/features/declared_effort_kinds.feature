Feature: Kinds of effort that a project declares
  The RDF files of a project declare the kinds of effort of the team below
  mc:Effort. The ledger records the kind that it saw at the registration.

  Scenario: A declared kind is visible in the links and the progress
    Given a registered Git project configured with product-lifecycle-v1
    And the workspace has file ".mission-control/dictionary/team.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:DiscoveryTrack a rdfs:Class ;
        rdfs:label "Discovery Track" ;
        rdfs:subClassOf mc:Effort .
      """
    When I run CLI:
      """
      ledger effort E1 --effort-kind "Discovery Track" --title "Offline Search" --producer pm:alex --rationale "Find out what field engineers need"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger links --format text
      """
    Then the CLI exits with 0
    And CLI stdout contains "[Discovery Track] E1 (Offline Search)"
    When I run CLI:
      """
      ledger report progress --format text
      """
    Then the CLI exits with 0
    And CLI stdout contains "Discovery Track"
    When I run CLI:
      """
      ledger links --format jsonl
      """
    Then CLI stdout contains "https://acme.example/terms#DiscoveryTrack"

  Scenario: A spelling mistake is refused with the accepted kinds
    Given a registered Git project configured with product-lifecycle-v1
    And the workspace has file ".mission-control/dictionary/team.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:DiscoveryTrack a rdfs:Class ;
        rdfs:label "Discovery Track" ;
        rdfs:subClassOf mc:Effort .
      acme:PlatformSuite a rdfs:Class ;
        rdfs:label "Platform Suite" ;
        rdfs:subClassOf mc:ProductSuite .
      """
    When I run CLI:
      """
      ledger effort E1 --effort-kind Epik --title "Offline Search" --producer pm:alex --rationale "Wrong kind"
      """
    Then the CLI exits with 1
    And CLI stderr contains "no kind of effort 'Epik'"
    And CLI stderr contains "Epic, Sprint, Spree, FeaturePush, Campaign, Discovery Track."
    When I run CLI:
      """
      ledger effort E1 --effort-kind "Platform Suite" --title "Offline Search" --producer pm:alex --rationale "A type of product is not a kind of effort"
      """
    Then the CLI exits with 1
    And CLI stderr contains "no kind of effort 'Platform Suite'"
    When I run CLI:
      """
      ledger links --format text
      """
    Then the CLI exits with 0
    And CLI stdout does not contain "Offline Search"

  Scenario: The progress stays complete when the label changes and when the declaration is removed
    Given a registered Git project configured with product-lifecycle-v1
    And the workspace has file ".mission-control/dictionary/team.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:DiscoveryTrack a rdfs:Class ;
        rdfs:label "Discovery Track" ;
        rdfs:subClassOf mc:Effort .
      """
    When I run CLI:
      """
      ledger effort E1 --effort-kind "discovery track" --title "Offline Search" --producer pm:alex --rationale "Find out what field engineers need"
      """
    Then the CLI exits with 0
    Given the workspace has file ".mission-control/dictionary/team.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:DiscoveryTrack a rdfs:Class ;
        rdfs:label "Research Track" ;
        rdfs:subClassOf mc:Epic .
      """
    When I run CLI:
      """
      ledger link l-1 --from work:bead-1 --to "effort:Research Track:E1" --relation contributes-to --producer pm:alex --rationale "The new label"
      """
    Then the CLI exits with 0
    And CLI stdout contains "[Discovery Track] E1 (Offline Search)  work_items=1"
    Given the workspace no longer has file ".mission-control/dictionary/team.ttl"
    When I run CLI:
      """
      ledger link l-2 --from work:bead-2 --to "effort:Discovery Track:E1" --relation contributes-to --producer pm:alex --rationale "The recorded label"
      """
    Then the CLI exits with 0
    And CLI stdout contains "[Discovery Track] E1 (Offline Search)  work_items=2"
    When I run CLI:
      """
      ledger link l-3 --from work:bead-3 --to effort:https://acme.example/terms#DiscoveryTrack:E1 --relation contributes-to --producer pm:alex --rationale "The IRI"
      """
    Then the CLI exits with 0
    And CLI stdout contains "[Discovery Track] E1 (Offline Search)  work_items=3"
    When I run CLI:
      """
      ledger effort E2 --effort-kind "Discovery Track" --title "Second" --producer pm:alex --rationale "No file declares the kind"
      """
    Then the CLI exits with 1
    And CLI stderr contains "no kind of effort 'Discovery Track'"

  Scenario: A link with another kind than the registration is refused
    Given a registered Git project configured with product-lifecycle-v1
    When I run CLI:
      """
      ledger effort E1 --effort-kind epic --title "Offline Search" --producer pm:alex --rationale "Group the work"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-1 --from work:bead-1 --to effort:sprint:E1 --relation contributes-to --producer pm:alex --rationale "Wrong kind"
      """
    Then the CLI exits with 1
    And CLI stderr contains "Effort 'E1' has the kind 'Epic' and not 'Sprint'."
    When I run CLI:
      """
      ledger links --format text
      """
    Then CLI stdout contains "[Epic] E1 (Offline Search)  work_items=0"

  Scenario: The journal has a kind with a public IRI and not one with a private path
    Given a registered Git project with a bare origin, seeded factory-ledger, and opt-in workflow-ledger branch
    And the workspace has file ".mission-control/dictionary/team.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:DiscoveryTrack a rdfs:Class ;
        rdfs:label "Discovery Track" ;
        rdfs:subClassOf mc:Effort .
      <file:///home/alice/private/track> a rdfs:Class ;
        rdfs:label "Private Track" ;
        rdfs:subClassOf mc:Effort .
      """
    When I run CLI:
      """
      ledger effort E1 --effort-kind "Discovery Track" --title "Offline Search" --producer pm:alex --rationale "Public kind"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort E2 --effort-kind "Private Track" --title "Second" --producer pm:alex --rationale "Private kind"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-1 --from work:bead-1 --to "effort:Private Track:E2" --relation contributes-to --producer pm:alex --rationale "A link to the private kind"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger publish preview --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL publication preview excludes 2 facts, leaks no "alice", and saves the confirmation digest
    When I confirm publication with the saved preview digest
    Then the CLI exits with 0
    And the JSONL publication status is "Published" with at least 1 published fact
    And the shared origin workflow-ledger branch contains no "alice" and leaves factory-ledger, main, and issues unchanged
    And the published progress report of a second clone contains "Discovery Track"
