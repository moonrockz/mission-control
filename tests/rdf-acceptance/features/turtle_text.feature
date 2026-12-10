Feature: Prefix declarations and stable Turtle text
  The RDF library gives the prefix declarations of a Turtle document, and
  writes one Turtle text for one set of triples and one list of prefixes.

  Scenario: Two declarations
    Given the Turtle document:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      PREFIX kind: <https://mission-control.local/ns/artifact-kind#>
      kind:design a skos:Concept .
      """
    When a caller asks for the prefix declarations
    Then the prefix declarations are:
      """
      skos http://www.w3.org/2004/02/skos/core#
      kind https://mission-control.local/ns/artifact-kind#
      """

  Scenario: Prefix declared again
    Given the Turtle document:
      """
      @prefix ex: <https://a.example/> .
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix ex: <https://b.example/> .
      """
    When a caller asks for the prefix declarations
    Then the prefix declarations are:
      """
      ex https://b.example/
      skos http://www.w3.org/2004/02/skos/core#
      """

  Scenario: Empty prefix
    Given the Turtle document:
      """
      @prefix : <https://mission-control.local/dict/> .
      """
    When a caller asks for the prefix declarations
    Then the prefix declarations are:
      """
       https://mission-control.local/dict/
      """

  Scenario: Document with a syntax error
    Given the Turtle document:
      """
      @prefix ex: <https://a.example/> .
      ex:a ex:b ex:c
      ex:d ex:e ex:f .
      """
    When a caller asks for the prefix declarations
    Then the request raises a Turtle parse error with line 3

  Scenario: Relative namespace with the base of the caller
    Given the Turtle document:
      """
      @prefix : <#> .
      :stage a <http://www.w3.org/2004/02/skos/core#Concept> .
      """
    When a caller asks for the prefix declarations with the base IRI "https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl"
    Then the prefix declarations are:
      """
       https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl#
      """

  Scenario: Relative namespace without a base
    Given the Turtle document:
      """
      @prefix : <#> .
      """
    When a caller asks for the prefix declarations
    Then the request raises a Turtle parse error with line 1

  Scenario: Same triples as the parser
    Given the Turtle document:
      """
      @prefix : <#> .
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      :stage a skos:Concept ;
        skos:related <other.ttl#gate> .
      """
    When the document is written again with its own prefix declarations and the base IRI "https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl"
    Then the Turtle text is:
      """
      @prefix : <https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl#> .
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .

      :stage a skos:Concept ;
          skos:related <https://mission-control.local/files/workspace/.mission-control/dictionary/other.ttl#gate> .
      """
    And a parse of the Turtle text without a base IRI gives the same triples

  # A reader finds a term by its name, so the order is the order of the
  # characters, and a shorter IRI is not first. `rdf:type` is the first
  # predicate of a subject, and `RFC` is before `change proposal` because a
  # capital letter is before each small letter.
  Scenario: Order of the statements
    Given the Turtle document:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .
      _:note skos:note "A note." .
      kind:spec skos:prefLabel "Spec"@en ; a skos:Concept .
      kind:proposal skos:prefLabel "Proposal"@en ;
        skos:altLabel "change proposal"@en, "RFC"@en ;
        skos:broader kind:spec ;
        a skos:Concept .
      """
    And the list of prefixes:
      """
      skos http://www.w3.org/2004/02/skos/core#
      kind https://mission-control.local/ns/artifact-kind#
      """
    When the triples of the document are serialized with the list of prefixes
    Then the Turtle text is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:proposal a skos:Concept ;
          skos:altLabel "RFC"@en, "change proposal"@en ;
          skos:broader kind:spec ;
          skos:prefLabel "Proposal"@en .

      kind:spec a skos:Concept ;
          skos:prefLabel "Spec"@en .

      _:note skos:note "A note." .
      """

  # A person writes `owl:deprecated true`. The writer gives the same word, and
  # keeps the full form for a boolean with a different text.
  Scenario: Boolean word
    Given the Turtle document:
      """
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix xsd: <http://www.w3.org/2001/XMLSchema#> .
      <https://a.example/old> owl:deprecated "true"^^xsd:boolean .
      <https://a.example/new> owl:deprecated false .
      <https://a.example/odd> owl:deprecated "1"^^xsd:boolean .
      """
    And the list of prefixes:
      """
      owl http://www.w3.org/2002/07/owl#
      xsd http://www.w3.org/2001/XMLSchema#
      """
    When the triples of the document are serialized with the list of prefixes
    Then the Turtle text is:
      """
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix xsd: <http://www.w3.org/2001/XMLSchema#> .

      <https://a.example/new> owl:deprecated false .

      <https://a.example/odd> owl:deprecated "1"^^xsd:boolean .

      <https://a.example/old> owl:deprecated true .
      """

  # The subject `kind:a` is the first term of the text, so `kind` is the first
  # prefix that the text uses. The list has `skos` first, and the list decides.
  # The predicate of `skos` is first in the text because `http:` is before
  # `https:` in the order of the characters.
  Scenario: Order of the declarations
    Given the Turtle document:
      """
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      kind:a kind:first kind:b .
      kind:a skos:related kind:b .
      """
    And the list of prefixes:
      """
      skos http://www.w3.org/2004/02/skos/core#
      kind https://mission-control.local/ns/artifact-kind#
      """
    When the triples of the document are serialized with the list of prefixes
    Then the Turtle text is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:a skos:related kind:b ;
          kind:first kind:b .
      """

  Scenario: Prefix that no triple uses
    Given the Turtle document:
      """
      <https://a.example/s> <https://a.example/p> "v" .
      """
    And the list of prefixes:
      """
      owl http://www.w3.org/2002/07/owl#
      ex https://a.example/
      """
    When the triples of the document are serialized with the list of prefixes
    Then the Turtle text is:
      """
      @prefix ex: <https://a.example/> .

      ex:s ex:p "v" .
      """

  Scenario: Prefix name two times
    Given the Turtle document:
      """
      <https://b.example/term> <https://a.example/p> <https://a.example/o> .
      """
    And the list of prefixes:
      """
      ex https://a.example/
      ex https://b.example/
      """
    When the triples of the document are serialized with the list of prefixes
    Then the Turtle text is:
      """
      @prefix ex: <https://a.example/> .

      <https://b.example/term> ex:p ex:o .
      """
