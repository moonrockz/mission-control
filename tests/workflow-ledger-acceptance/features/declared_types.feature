Feature: One declaration for each view of a project
  A team declares its types in one file. The catalog, the Problems panel, the
  dictionary, the commands and the ledger all use that file and give the same
  answer.

  Scenario: Acme declares a suite, a component and a kind of effort
    Given a registered Git project configured with product-lifecycle-v1
    And the workspace has file "mission-control.toml":
      """
      [kb]
      use = ["product"]
      """
    And the workspace has file ".mission-control/dictionary/team.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .

      acme:EnterpriseSuite a rdfs:Class ;
        rdfs:label "Enterprise Suite" ;
        rdfs:subClassOf mc:ProductSuite .
      acme:ServiceModule a rdfs:Class ;
        rdfs:label "Service Module" ;
        rdfs:subClassOf mc:Component .
      acme:DiscoveryTrack a rdfs:Class ;
        rdfs:label "Discovery Track" ;
        rdfs:subClassOf mc:Effort .
      acme:FirstGuild a rdfs:Class ;
        rdfs:label "Guild" ;
        rdfs:subClassOf mc:Product .
      acme:SecondGuild a rdfs:Class ;
        rdfs:label "Guild" ;
        rdfs:subClassOf mc:Component .
      """
    And the workspace has file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      title: Acme
      ---
      * [Acme Office](suite.md) - Documents, mail and calendars.
      * [Acme Mail](mail/product.md) - Mail for each team.
      * [Sync](mail/sync.md) - Copies mail between devices.
      """
    And the workspace has file "kb/suite.md":
      """
      ---
      type: Enterprise Suite
      title: Acme Office
      description: Documents, mail and calendars.
      ---
      """
    And the workspace has file "kb/mail/product.md":
      """
      ---
      type: Product
      title: Acme Mail
      description: Mail for each team.
      ---

      ## Charter

      Each team reads its mail in one place.
      """
    And the workspace has file "kb/mail/sync.md":
      """
      ---
      type: Service Module
      title: Sync
      product: /mail/product.md
      description: Copies mail between devices.
      ---
      """
    When I run CLI on the files of the project:
      """
      kb validate kb --format jsonl
      """
    Then the CLI exits with 1
    And CLI stdout contains "product-missing-charter"
    And CLI stdout contains "declared-type-invalid"
    And the Problems panel has the same findings about documents as the last validation
    And the dictionary has the same problems of declared types as the last validation
    And the catalog shows "Acme Office" as a suite with the declared type "Enterprise Suite"
    And the catalog shows "Sync" as a component with the declared type "Service Module"
    When I run CLI:
      """
      product list --format text
      """
    Then the CLI exits with 0
    And CLI stdout contains "Enterprise Suite"
    When I run CLI:
      """
      ledger effort E1 --effort-kind "Discovery Track" --title "Offline Mail" --producer pm:alex --rationale "Find out what teams need"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger report progress --format text
      """
    Then the CLI exits with 0
    And CLI stdout contains "E1 [Discovery Track] Offline Mail"
