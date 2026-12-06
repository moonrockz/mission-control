Feature: Data Dictionary from knowledge bundles
  The Data Dictionary loads the RDF files of the dictionary folders, of the
  mounted dictionaries and of the available knowledge bundles into named
  graphs, and reports the kind and the source graph of each term.

  Scenario: Local and mounted Turtle glossaries loaded together
    Given a workspace folder "/code/payments"
    And folder "/org/pci-dict" exists
    And file "/code/payments/.mission-control/dictionary/local.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/local/Key> a skos:Concept ; skos:prefLabel "Key" .
      """
    And file "/org/pci-dict/org.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/org/Pan> a skos:Concept ; skos:prefLabel "Pan" .
      """
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.pci-dict]
      kind = "folder"
      role = "dictionary"
      path = "/org/pci-dict"
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary has 2 graphs
    And the dictionary graph with the term "Pan" has access "read-only"
    And the dictionary graph with the term "Key" has access "read-write"
    And the term "Pan" has Turtle and JSON-LD renderings
    And the term "Key" has Turtle and JSON-LD renderings

  Scenario: Dictionary files in subfolders and other formats
    Given a workspace folder "/code/payments"
    And folder "/org/pci-dict" exists
    And file "/org/pci-dict/org.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/org/Pan> a skos:Concept ; skos:prefLabel "Pan" .
      """
    And file "/org/pci-dict/terms/products.rdf" has text:
      """
      <?xml version="1.0"?>
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
               xmlns:skos="http://www.w3.org/2004/02/skos/core#">
        <skos:Concept rdf:about="https://example.org/org/Product">
          <skos:prefLabel>Product</skos:prefLabel>
        </skos:Concept>
      </rdf:RDF>
      """
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.pci-dict]
      kind = "folder"
      role = "dictionary"
      path = "/org/pci-dict"
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary has 1 graphs
    And the dictionary graph named "pci-dict" has the terms "Pan, Product"

  Scenario: FIBO in an OKF bundle at depth
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/finance/fibo/FND/Accounting/CurrencyAmount.rdf" has text:
      """
      <?xml version="1.0"?>
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
               xmlns:rdfs="http://www.w3.org/2000/01/rdf-schema#"
               xmlns:owl="http://www.w3.org/2002/07/owl#">
        <owl:Class rdf:about="https://example.org/fibo/CurrencyAmount">
          <rdfs:label xml:lang="en">currency amount</rdfs:label>
        </owl:Class>
      </rdf:RDF>
      """
    And file "/code/payments/kb/finance/glossary.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/glossary/Loan> a skos:Concept ; skos:prefLabel "Loan"@en .
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary has 1 graphs
    And the dictionary graph named "kb/finance" has access "read-only"
    And the dictionary graph named "kb/finance" has the terms "Loan, currency amount"

  Scenario: Declared folder bundle with a dictionary
    Given a workspace folder "/code/payments"
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.bundles.glossary]
      path = "glossary"
      """
    And file "/code/payments/glossary/terms.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/terms/Payment> a skos:Concept ; skos:prefLabel "Payment" .
      <https://example.org/terms/Refund> a skos:Concept ; skos:prefLabel "Refund" .
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary has 1 graphs
    And the dictionary graph named "glossary" has access "read-only"
    And the dictionary graph named "glossary" has the terms "Payment, Refund"

  Scenario: Bundle in a knowledge base mount
    Given a workspace folder "/code/payments"
    And file "/org/pci-kb/index.md" declares okf_version "0.3"
    And file "/org/pci-kb/vocab/org.jsonld" has text:
      """
      {
        "@context": {"skos": "http://www.w3.org/2004/02/skos/core#"},
        "@id": "#Team",
        "@type": "skos:Concept",
        "skos:prefLabel": "Team"
      }
      """
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      access = "read-write"
      path = "/org/pci-kb"
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary has 1 graphs
    And the dictionary graph named "org-kb:." has access "read-write"
    And the dictionary graph named "org-kb:." has the terms "Team"
    And the term "Team" has the IRI "https://mission-control.local/files/mount/org-kb/vocab/org.jsonld#Team"

  Scenario: Nested bundle files load once
    Given a workspace folder "/code/payments"
    And config file "/code/payments/mission-control.toml" has text:
      """
      [workspace.bundles.docs]
      path = "docs"
      """
    And file "/code/payments/docs/kb/index.md" declares okf_version "0.3"
    And file "/code/payments/docs/kb/glossary.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/glossary/Loan> a skos:Concept ; skos:prefLabel "Loan" .
      """
    And file "/code/payments/docs/top.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/top/Workspace> a skos:Concept ; skos:prefLabel "Workspace" .
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary graph named "docs/kb" has the terms "Loan"
    And the term "Loan" is in 1 graphs
    And the dictionary graph named "docs" has the terms "Workspace"

  Scenario: Symbolic link out of the workspace
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/finance/external.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/secret/Key> a skos:Concept ; skos:prefLabel "Secret" .
      """
    And path "/code/payments/kb/finance/external.ttl" resolves via realpath to "/outside/secret.ttl"
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary has no term "Secret"
    And the dictionary problems include "kb/finance/external.ttl"

  Scenario: Symbolic link out of a mount
    Given a workspace folder "/code/payments"
    And file "/org/pci-kb/index.md" declares okf_version "0.3"
    And file "/org/pci-kb/terms/shared.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/secret/Key> a skos:Concept ; skos:prefLabel "Secret" .
      """
    And path "/org/pci-kb/terms/shared.ttl" resolves via realpath to "/code/payments/shared.ttl"
    And config file "/home/ada/.config/mission-control/mission-control.toml" has text:
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary has no term "Secret"
    And the dictionary problems include "org-kb"
    And the dictionary problems include "terms/shared.ttl"

  Scenario: Relative IRI in RDF/XML
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/finance/terms.rdf" has text:
      """
      <?xml version="1.0"?>
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
               xmlns:owl="http://www.w3.org/2002/07/owl#">
        <owl:Class rdf:about="#Loan"/>
      </rdf:RDF>
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary has an entry with the IRI "https://mission-control.local/files/workspace/kb/finance/terms.rdf#Loan"

  Scenario: Syntax error in one file
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/finance/good.ttl" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://example.org/glossary/Loan> a skos:Concept ; skos:prefLabel "Loan" .
      """
    And file "/code/payments/kb/finance/bad.rdf" has text:
      """
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
               xmlns:owl="http://www.w3.org/2002/07/owl#">

        <owl:Class rdf:about="https://example.org/Loan">

      </rdf:RDF>
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary graph named "kb/finance" has the terms "Loan"
    And the dictionary problems include "bad.rdf"
    And the dictionary problems include "RDF/XML parse error on line 4"

  Scenario: Remote JSON-LD context
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/finance/org.jsonld" has text:
      """
      {
        "@context": "https://schema.org/",
        "@id": "https://example.org/org",
        "name": "Org"
      }
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the dictionary problems include "org.jsonld"
    And the dictionary problems include "https://schema.org/"

  Scenario: OWL class entry
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/finance/loan.ttl" has text:
      """
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix ex: <https://example.org/> .
      ex:Loan a owl:Class ; rdfs:label "loan"@en .
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the term "loan" has the IRI "https://example.org/Loan"
    And the term "loan" has kind "class"

  Scenario: Named graph in a TriG file
    Given a workspace folder "/code/payments"
    And file "/code/payments/kb/finance/index.md" declares okf_version "0.3"
    And file "/code/payments/kb/finance/terms.trig" has text:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix ex: <https://example.org/> .
      ex:Fee a skos:Concept ; skos:prefLabel "Fee" .
      <https://example.org/lending> {
        ex:Loan a skos:Concept ; skos:prefLabel "Loan" .
      }
      """
    When the dictionary is listed for workspace "/code/payments"
    Then the term "Loan" is in the graph named "kb/finance"
    And the term "Loan" has the source graph "https://example.org/lending"
    And the term "Fee" has no source graph
