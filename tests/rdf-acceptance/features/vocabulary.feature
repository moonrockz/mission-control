Feature: Vocabulary term projection
  The RDF library projects SKOS, RDFS and OWL vocabulary terms from a
  dataset. Each term has a kind, a label, a definition and broader links.

  Scenario: OWL ontology in RDF/XML gives class and property terms
    Given the RDF file "fibo-like.rdf"
    When the vocabulary terms are projected
    Then the projection has 2 terms of kind "Class"
    And the projection has 1 terms of kind "Property"
    And the projection has 3 terms
    And the term "https://example.org/fibo/CurrencyAmount" has the label "currency amount"
    And the term "https://example.org/fibo/CurrencyAmount" has the broader link "https://example.org/fibo/MonetaryAmount"
    And the term "https://example.org/fibo/CurrencyAmount" has 1 broader links
    And the term "https://example.org/fibo/hasCurrency" has the label "has currency"
