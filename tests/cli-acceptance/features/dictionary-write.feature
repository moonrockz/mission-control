Feature: Dictionary commands record a term
  A user, a script or an agent adds a concept, a non-preferred label or a
  deprecation to a Turtle file of the local dictionary folder. A command that
  cannot make its change writes no file.

  Scenario: Add makes a concept in English
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Stage' --definition 'A place where a work item is.' --alt 'workflow state'"
    Then the exit code is 0
    And standard output is:
      """
      added  Stage  <https://mission-control.local/dict/stage>  .mission-control/dictionary/local.ttl
      """
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:altLabel "workflow state"@en ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """

  Scenario: Add gives a record in the JSONL format
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Stage' --definition 'A place where a work item is.' --format jsonl"
    Then the exit code is 0
    And standard output is:
      """
      {"v":"0.1.0","dictionary.write":{"file":".mission-control/dictionary/local.ttl","changed":true,"change":{"Add":{"iri":"https://mission-control.local/dict/stage","label":"Stage"}}}}
      """

  Scenario: A write command gives a file that show reads
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Stage' --definition 'A place where a work item is.' --alt 'workflow state'"
    And I run "mission-control dictionary show"
    Then the exit code is 0
    And standard output is:
      """
      Stage  concept  current  <https://mission-control.local/dict/stage>
      """
    And standard error is empty

  Scenario: Add refuses a blank definition
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Stage' --definition ' '"
    Then the exit code is 2
    And the command changed no file
    And nothing is at ".mission-control/dictionary/local.ttl"
    And standard error mentions "--definition"
    And standard error mentions "the text must not be blank"

  Scenario: Add refuses a blank label
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add ' ' --definition 'A place.'"
    Then the exit code is 2
    And nothing is at ".mission-control/dictionary/local.ttl"
    And standard error mentions "the text must not be blank"

  Scenario: Add refuses a blank non-preferred label
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Stage' --definition 'A place.' --alt ''"
    Then the exit code is 2
    And nothing is at ".mission-control/dictionary/local.ttl"
    And standard error mentions "--alt"

  Scenario: Alias refuses a blank label
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary alias Stage ' '"
    Then the exit code is 2
    And the command changed no file
    And standard error mentions "LABEL"
    And standard error mentions "the text must not be blank"

  Scenario: Deprecate refuses a blank replacement
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary deprecate Stage --replaced-by ''"
    Then the exit code is 2
    And the command changed no file
    And standard error mentions "--replaced-by"
    And standard error mentions "the text must not be blank"

  Scenario: Add writes a text without the space at its ends
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add ' Stage ' --definition ' A place. ' --alt ' workflow state '"
    Then the exit code is 0
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:altLabel "workflow state"@en ;
          skos:definition "A place."@en ;
          skos:prefLabel "Stage"@en .
      """

  Scenario: Add writes a file in a subfolder and makes the folder
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Runbook' --definition 'The steps of an operation.' --file kinds/operations.ttl"
    Then the exit code is 0
    And standard output is:
      """
      added  Runbook  <https://mission-control.local/dict/runbook>  .mission-control/dictionary/kinds/operations.ttl
      """
    And a folder is at ".mission-control/dictionary/kinds"
    And the dictionary file "kinds/operations.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:runbook a skos:Concept ;
          skos:definition "The steps of an operation."@en ;
          skos:prefLabel "Runbook"@en .
      """

  Scenario: Add refuses a file path that leaves the folder
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Notes' --definition 'A text.' --file ../../notes.ttl"
    Then the exit code is 2
    And the command changed no file
    And nothing is at "notes.ttl"
    And standard error mentions "../../notes.ttl"

  Scenario: Add refuses a file that is not Turtle
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Loan' --definition 'A text.' --file terms.rdf"
    Then the exit code is 2
    And nothing is at ".mission-control/dictionary/terms.rdf"
    And standard error mentions "terms.rdf"

  Scenario: Add refuses an absolute file path
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Loan' --definition 'A text.' --file /tmp/terms.ttl"
    Then the exit code is 2
    And nothing is at "/tmp/terms.ttl"
    And standard error mentions "/tmp/terms.ttl"

  Scenario: Add makes the IRI of a concept of the local file from the label
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Work item' --definition 'A unit of work.'"
    Then the exit code is 0
    And standard output is:
      """
      added  Work item  <https://mission-control.local/dict/work-item>  .mission-control/dictionary/local.ttl
      """

  Scenario: Add puts a concept in the one scheme of the file, with the prefix of the file
    Given the dictionary file "artifact-kinds.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:scheme a skos:ConceptScheme ;
          skos:prefLabel "Artifact kinds"@en .
      """
    When I run "mission-control dictionary add 'Wave plan' --definition 'The waves of a campaign.' --file artifact-kinds.ttl"
    Then the exit code is 0
    And standard output is:
      """
      added  Wave plan  <https://mission-control.local/ns/artifact-kind#wave-plan>  .mission-control/dictionary/artifact-kinds.ttl
      """
    And the dictionary file "artifact-kinds.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:scheme a skos:ConceptScheme ;
          skos:prefLabel "Artifact kinds"@en .

      kind:wave-plan a skos:Concept ;
          skos:definition "The waves of a campaign."@en ;
          skos:inScheme kind:scheme ;
          skos:prefLabel "Wave plan"@en .
      """

  Scenario: Add uses the IRI that the user gives
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'C#' --definition 'A language.' --iri https://example.org/lang#c-sharp"
    Then the exit code is 0
    And standard output is:
      """
      added  C#  <https://example.org/lang#c-sharp>  .mission-control/dictionary/local.ttl
      """

  Scenario: Add takes the next free IRI when two labels have one slug
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:c a skos:Concept ;
          skos:definition "A language."@en ;
          skos:prefLabel "C++"@en .
      """
    When I run "mission-control dictionary add 'C#' --definition 'A second language.'"
    Then the exit code is 0
    And standard output is:
      """
      added  C#  <https://mission-control.local/dict/c-2>  .mission-control/dictionary/local.ttl
      """

  Scenario: Add refuses a given IRI that has statements
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary add 'Phase' --definition 'A second name.' --iri https://mission-control.local/dict/stage"
    Then the exit code is 1
    And the command changed no file
    And standard output is empty
    And standard error is:
      """
      mission-control: the dictionary already has statements about <https://mission-control.local/dict/stage>
      """

  Scenario: Add refuses a given IRI that is not absolute
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Phase' --definition 'A second name.' --iri phase"
    Then the exit code is 1
    And nothing is at ".mission-control/dictionary/local.ttl"
    And standard error is:
      """
      mission-control: 'phase' is not an absolute IRI
      """

  Scenario: Add refuses the label of a concept that exists
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary add 'stage' --definition 'A second definition.'"
    Then the exit code is 1
    And the command changed no file
    And standard error is:
      """
      mission-control: 'stage' is a label of the term 'Stage' <https://mission-control.local/dict/stage>
      """

  Scenario: Alias refuses a non-preferred label that is the preferred label of a different term
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:definition "A check on a transition."@en ;
          skos:prefLabel "Gate"@en .

      local:stage a skos:Concept ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary alias Stage 'gate'"
    Then the exit code is 1
    And the command changed no file
    And standard error is:
      """
      mission-control: 'gate' is a label of the term 'Gate' <https://mission-control.local/dict/gate>
      """

  Scenario: Add accepts a label of the intrinsic vocabulary
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary add 'Product' --definition 'A thing that a team delivers.'"
    Then the exit code is 0
    And standard output is:
      """
      added  Product  <https://mission-control.local/dict/product>  .mission-control/dictionary/local.ttl
      """

  Scenario: Two files can each have a concept with one preferred label
    Given the dictionary file "artifact-kinds.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:proposal a skos:Concept ;
          skos:definition "The reason and the scope of a change."@en ;
          skos:prefLabel "Proposal"@en .
      """
    And the dictionary file "frameworks/openspec.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix openspec: <https://mission-control.local/ns/framework/openspec#> .

      openspec:scheme a skos:ConceptScheme ;
          skos:prefLabel "OpenSpec"@en .
      """
    When I run "mission-control dictionary add 'Proposal' --definition 'The proposal.md of an OpenSpec change.' --file frameworks/openspec.ttl"
    Then the exit code is 0
    And standard output is:
      """
      added  Proposal  <https://mission-control.local/ns/framework/openspec#proposal>  .mission-control/dictionary/frameworks/openspec.ttl
      """

  Scenario: Alias adds a non-preferred label to a class and keeps the other statements
    Given the dictionary file "delivery-model.ttl":
      """
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix delivery: <https://mission-control.local/ns/delivery#> .

      delivery:Place a rdfs:Class ;
          rdfs:label "Place"@en .

      delivery:Stage a rdfs:Class ;
          rdfs:label "Stage"@en ;
          rdfs:subClassOf delivery:Place .
      """
    When I run "mission-control dictionary alias Stage 'workflow node'"
    Then the exit code is 0
    And standard output is:
      """
      alias  Stage  <https://mission-control.local/ns/delivery#Stage>  .mission-control/dictionary/delivery-model.ttl
      """
    And the dictionary file "delivery-model.ttl" is:
      """
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix delivery: <https://mission-control.local/ns/delivery#> .
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .

      delivery:Place a rdfs:Class ;
          rdfs:label "Place"@en .

      delivery:Stage a rdfs:Class ;
          rdfs:label "Stage"@en ;
          rdfs:subClassOf delivery:Place ;
          skos:altLabel "workflow node"@en .
      """

  Scenario: The same alias a second time changes no file
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary alias Stage 'workflow node'"
    And I run "mission-control dictionary alias stage 'Workflow Node' --format jsonl"
    Then the exit code is 0
    And the command changed no file
    And standard output is:
      """
      {"v":"0.1.0","dictionary.write":{"file":".mission-control/dictionary/local.ttl","changed":false,"change":{"Alias":{"iri":"https://mission-control.local/dict/stage","label":"Stage","alt_label":"Workflow Node"}}}}
      """

  Scenario: Deprecate marks a term and records its replacement
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:requirements-specification a skos:Concept ;
          skos:definition "The requirements of a change."@en ;
          skos:prefLabel "Requirements specification"@en .

      local:spec-delta a skos:Concept ;
          skos:definition "An old name of the requirements of a change."@en ;
          skos:prefLabel "Spec Delta"@en .
      """
    When I run "mission-control dictionary deprecate 'Spec Delta' --replaced-by 'Requirements specification'"
    Then the exit code is 0
    And standard output is:
      """
      deprecated  Spec Delta  <https://mission-control.local/dict/spec-delta>  .mission-control/dictionary/local.ttl  replaced by <https://mission-control.local/dict/requirements-specification>
      """
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix dcterms: <http://purl.org/dc/terms/> .

      local:requirements-specification a skos:Concept ;
          skos:definition "The requirements of a change."@en ;
          skos:prefLabel "Requirements specification"@en .

      local:spec-delta a skos:Concept ;
          dcterms:isReplacedBy local:requirements-specification ;
          owl:deprecated true ;
          skos:definition "An old name of the requirements of a change."@en ;
          skos:prefLabel "Spec Delta"@en .
      """

  Scenario: Deprecate with a new replacement keeps one replacement
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix dcterms: <http://purl.org/dc/terms/> .

      local:a a skos:Concept ;
          skos:prefLabel "Alpha"@en .

      local:b a skos:Concept ;
          skos:prefLabel "Beta"@en .

      local:old a skos:Concept ;
          dcterms:isReplacedBy local:a ;
          owl:deprecated true ;
          skos:prefLabel "Old name"@en .
      """
    When I run "mission-control dictionary deprecate 'Old name' --replaced-by Beta"
    Then the exit code is 0
    And the dictionary file "local.ttl" has the line "    dcterms:isReplacedBy local:b ;"
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix dcterms: <http://purl.org/dc/terms/> .

      local:a a skos:Concept ;
          skos:prefLabel "Alpha"@en .

      local:b a skos:Concept ;
          skos:prefLabel "Beta"@en .

      local:old a skos:Concept ;
          dcterms:isReplacedBy local:b ;
          owl:deprecated true ;
          skos:prefLabel "Old name"@en .
      """

  Scenario: Deprecate refuses a replacement that is deprecated
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .

      local:a a skos:Concept ;
          skos:prefLabel "Alpha"@en .

      local:b a skos:Concept ;
          owl:deprecated true ;
          skos:prefLabel "Beta"@en .
      """
    When I run "mission-control dictionary deprecate Alpha --replaced-by Beta"
    Then the exit code is 1
    And the command changed no file
    And standard error is:
      """
      mission-control: the replacement 'Beta' is deprecated. Give a term that is in use
      """

  Scenario: Deprecate refuses the term as its own replacement
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:a a skos:Concept ;
          skos:prefLabel "Alpha"@en .
      """
    When I run "mission-control dictionary deprecate Alpha --replaced-by alpha"
    Then the exit code is 1
    And the command changed no file
    And standard error mentions "cannot replace itself"

  Scenario: Deprecate refuses a replacement that the dictionary does not have
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:a a skos:Concept ;
          skos:prefLabel "Alpha"@en .
      """
    When I run "mission-control dictionary deprecate Alpha --replaced-by 'No Such Term'"
    Then the exit code is 1
    And the command changed no file
    And standard error mentions "No Such Term"

  Scenario: Deprecate without a replacement keeps the replacement that the term has
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix dcterms: <http://purl.org/dc/terms/> .

      local:requirements-specification a skos:Concept ;
          skos:prefLabel "Requirements specification"@en .

      local:spec-delta a skos:Concept ;
          dcterms:isReplacedBy local:requirements-specification ;
          owl:deprecated true ;
          skos:prefLabel "Spec Delta"@en .
      """
    When I run "mission-control dictionary deprecate 'Spec Delta'"
    Then the exit code is 0
    And the command changed no file
    And standard output is:
      """
      unchanged  Spec Delta  <https://mission-control.local/dict/spec-delta>  .mission-control/dictionary/local.ttl  replaced by <https://mission-control.local/dict/requirements-specification>
      """

  Scenario: The same deprecate command a second time changes no file
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:requirements-specification a skos:Concept ;
          skos:prefLabel "Requirements specification"@en .

      local:spec-delta a skos:Concept ;
          skos:prefLabel "Spec Delta"@en .
      """
    When I run "mission-control dictionary deprecate 'Spec Delta' --replaced-by 'Requirements specification'"
    And I run "mission-control dictionary deprecate 'Spec Delta' --replaced-by 'Requirements specification'"
    Then the exit code is 0
    And the command changed no file
    And standard output is:
      """
      unchanged  Spec Delta  <https://mission-control.local/dict/spec-delta>  .mission-control/dictionary/local.ttl  replaced by <https://mission-control.local/dict/requirements-specification>
      """

  Scenario: A write command refuses a label that two terms have, and accepts the IRI of one
    Given the dictionary file "artifact-kinds.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:proposal a skos:Concept ;
          skos:prefLabel "Proposal"@en .
      """
    And the dictionary file "frameworks/openspec.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix openspec: <https://mission-control.local/ns/framework/openspec#> .

      openspec:proposal a skos:Concept ;
          skos:prefLabel "Proposal"@en .
      """
    When I run "mission-control dictionary deprecate Proposal"
    Then the exit code is 1
    And the command changed no file
    And standard error is:
      """
      mission-control: 2 terms match 'Proposal'. Use the IRI of one of them: <https://mission-control.local/ns/artifact-kind#proposal>, <https://mission-control.local/ns/framework/openspec#proposal>
      """
    When I run "mission-control dictionary deprecate https://mission-control.local/ns/framework/openspec#proposal"
    Then the exit code is 0
    And standard output is:
      """
      deprecated  Proposal  <https://mission-control.local/ns/framework/openspec#proposal>  .mission-control/dictionary/frameworks/openspec.ttl
      """
    And the dictionary file "frameworks/openspec.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix openspec: <https://mission-control.local/ns/framework/openspec#> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .

      openspec:proposal a skos:Concept ;
          owl:deprecated true ;
          skos:prefLabel "Proposal"@en .
      """

  Scenario: A write command refuses a term of a mounted dictionary
    Given the environment variable "HOME" is "/home/ada"
    And the environment variable "XDG_CONFIG_HOME" is "/home/ada/.config"
    And the file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [workspace.mounts.glossary]
      kind = "folder"
      role = "dictionary"
      path = "/org/glossary"
      """
    And the file "/org/glossary/ledger.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .

      <https://example.org/glossary/ledger> a skos:Concept ;
          skos:prefLabel "Ledger"@en .
      """
    And the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary alias Ledger 'general ledger'"
    Then the exit code is 1
    And the command changed no file
    And standard error is:
      """
      mission-control: the term 'Ledger' <https://example.org/glossary/ledger> is not in the local dictionary folder .mission-control/dictionary. The command writes only that folder
      """

  Scenario: A write command refuses a term of an RDF/XML file
    Given the dictionary file "terms.rdf":
      """
      <?xml version="1.0"?>
      <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
               xmlns:skos="http://www.w3.org/2004/02/skos/core#">
        <skos:Concept rdf:about="https://example.org/terms/loan">
          <skos:prefLabel xml:lang="en">Loan</skos:prefLabel>
        </skos:Concept>
      </rdf:RDF>
      """
    When I run "mission-control dictionary deprecate Loan"
    Then the exit code is 1
    And the command changed no file
    And standard error is:
      """
      mission-control: the term <https://example.org/terms/loan> is in .mission-control/dictionary/terms.rdf. The command writes only Turtle files (.ttl)
      """
