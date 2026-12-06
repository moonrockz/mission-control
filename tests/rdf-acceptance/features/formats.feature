Feature: RDF format selection and Turtle family reading
  The RDF library picks a format from a file extension. It reads Turtle,
  TriG, N-Triples and N-Quads documents into datasets and reports syntax
  errors with line numbers.

  Scenario: Upper-case OWL extension selects RDF/XML
    When a caller asks for the format of "FIBO-Accounting.OWL"
    Then the RDF library selects "RDF/XML"

  Scenario: Unknown extension selects no format
    When a caller asks for the format of "notes.md"
    Then the RDF library selects no format

  Scenario: OWL restriction in Turtle
    Given the document:
      """
      @prefix ex: <https://example.org/> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      ex:Loan rdfs:subClassOf [ a owl:Restriction ; owl:onProperty ex:hasLender ; owl:someValuesFrom ex:Lender ] .
      """
    When the document is parsed as "Turtle"
    Then the dataset is isomorphic to the N-Quads:
      """
      <https://example.org/Loan> <http://www.w3.org/2000/01/rdf-schema#subClassOf> _:r .
      _:r <http://www.w3.org/1999/02/22-rdf-syntax-ns#type> <http://www.w3.org/2002/07/owl#Restriction> .
      _:r <http://www.w3.org/2002/07/owl#onProperty> <https://example.org/hasLender> .
      _:r <http://www.w3.org/2002/07/owl#someValuesFrom> <https://example.org/Lender> .
      """

  Scenario: Collection and relative IRI
    Given the document:
      """
      @base <https://example.org/> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      <A> owl:unionOf ( <B> <C> ) .
      """
    When the document is parsed as "Turtle"
    Then the dataset is isomorphic to the N-Quads:
      """
      <https://example.org/A> <http://www.w3.org/2002/07/owl#unionOf> _:l1 .
      _:l1 <http://www.w3.org/1999/02/22-rdf-syntax-ns#first> <https://example.org/B> .
      _:l1 <http://www.w3.org/1999/02/22-rdf-syntax-ns#rest> _:l2 .
      _:l2 <http://www.w3.org/1999/02/22-rdf-syntax-ns#first> <https://example.org/C> .
      _:l2 <http://www.w3.org/1999/02/22-rdf-syntax-ns#rest> <http://www.w3.org/1999/02/22-rdf-syntax-ns#nil> .
      """

  Scenario: Default and named graph blocks
    Given the document:
      """
      <https://example.org/s0> <https://example.org/p> "outside" .
      <https://example.org/g1> {
        <https://example.org/s1> <https://example.org/p> "inside" .
      }
      """
    When the document is parsed as "TriG"
    Then the dataset is isomorphic to the N-Quads:
      """
      <https://example.org/s0> <https://example.org/p> "outside" .
      <https://example.org/s1> <https://example.org/p> "inside" <https://example.org/g1> .
      """

  Scenario: N-Quads statement with a graph label
    Given the document:
      """
      <https://example.org/s> <https://example.org/p> "o" <https://example.org/g> .
      """
    When the document is parsed as "N-Quads"
    Then the dataset is isomorphic to the N-Quads:
      """
      <https://example.org/s> <https://example.org/p> "o" <https://example.org/g> .
      """

  Scenario: Relative reference without a base
    Given the document:
      """
      <Loan> a <https://example.org/Class> .
      """
    When the document is parsed as "Turtle"
    Then the RDF library raises a "Turtle" parse error with line 1

  Scenario: TriG graph block with a blank node name
    Given the document:
      """
      _:g { <https://example.org/s> <https://example.org/p> "o" . }
      """
    When the document is parsed as "TriG"
    Then the dataset contains 1 triple in a graph whose name is a blank node

  Scenario: N-Triples error on line three
    Given the document:
      """
      <https://example.org/s> <https://example.org/p> "a" .
      <https://example.org/s> <https://example.org/p> "b" .
      <https://example.org/s> <https://example.org/p> "c"
      """
    When the document is parsed as "N-Triples"
    Then the RDF library raises a "N-Triples" parse error with line 3

  Scenario: OWL class in RDF/XML
    Given the document:
      """
      <?xml version="1.0"?>
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
               xmlns:rdfs="http://www.w3.org/2000/01/rdf-schema#"
               xmlns:owl="http://www.w3.org/2002/07/owl#">
        <owl:Class rdf:about="https://example.org/Loan">
          <rdfs:label xml:lang="en">loan</rdfs:label>
          <rdfs:subClassOf rdf:resource="https://example.org/Contract"/>
        </owl:Class>
      </rdf:RDF>
      """
    When the document is parsed as "RDF/XML"
    Then the dataset is isomorphic to the N-Quads:
      """
      <https://example.org/Loan> <http://www.w3.org/1999/02/22-rdf-syntax-ns#type> <http://www.w3.org/2002/07/owl#Class> .
      <https://example.org/Loan> <http://www.w3.org/2000/01/rdf-schema#label> "loan"@en .
      <https://example.org/Loan> <http://www.w3.org/2000/01/rdf-schema#subClassOf> <https://example.org/Contract> .
      """

  Scenario: Malformed XML is refused
    Given the document:
      """
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description rdf:about="https://example.org/a">
      </rdf:RDF>
      """
    When the document is parsed as "RDF/XML"
    Then the RDF library raises a "RDF/XML" parse error with line 2

  Scenario: Fragment reference resolved against the caller base
    Given the document:
      """
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
               xmlns:rdfs="http://www.w3.org/2000/01/rdf-schema#">
        <rdf:Description rdf:about="#Loan">
          <rdfs:label>loan</rdfs:label>
        </rdf:Description>
      </rdf:RDF>
      """
    When the document is parsed as "RDF/XML" with the base IRI "https://example.org/terms.rdf"
    Then the dataset has the subject "https://example.org/terms.rdf#Loan"

  Scenario: JSON-LD vocabulary mapping and list
    Given the document:
      """
      {
        "@context": {"@vocab": "https://example.org/"},
        "@id": "https://example.org/team",
        "members": {"@list": ["a", "b"]}
      }
      """
    When the document is parsed as "JSON-LD"
    Then the dataset is isomorphic to the N-Quads:
      """
      <https://example.org/team> <https://example.org/members> _:l1 .
      _:l1 <http://www.w3.org/1999/02/22-rdf-syntax-ns#first> "a" .
      _:l1 <http://www.w3.org/1999/02/22-rdf-syntax-ns#rest> _:l2 .
      _:l2 <http://www.w3.org/1999/02/22-rdf-syntax-ns#first> "b" .
      _:l2 <http://www.w3.org/1999/02/22-rdf-syntax-ns#rest> <http://www.w3.org/1999/02/22-rdf-syntax-ns#nil> .
      """

  Scenario: JSON-LD remote context is refused
    Given the document:
      """
      {
        "@context": "https://schema.org/",
        "@id": "https://example.org/acme",
        "name": "Acme"
      }
      """
    When the document is parsed as "JSON-LD"
    Then the RDF library raises a "JSON-LD" parse error that names "https://schema.org/"

  Scenario: JSON-LD graph with a blank node name
    Given the document:
      """
      {
        "@context": {"@vocab": "https://example.org/"},
        "@id": "_:g",
        "@graph": [{"@id": "https://example.org/s", "p": "o"}]
      }
      """
    When the document is parsed as "JSON-LD"
    Then the dataset contains 1 triple in a graph whose name is a blank node

  Scenario: JSON-LD is not valid JSON
    Given the document:
      """
      {
        "@id": "https://example.org/s",
        "p": 
      }
      """
    When the document is parsed as "JSON-LD"
    Then the RDF library raises a "JSON-LD" parse error with line 4
