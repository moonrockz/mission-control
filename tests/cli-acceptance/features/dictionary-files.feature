Feature: Dictionary commands keep the dictionary files safe
  A command writes a dictionary file in the canonical form, in the workspace
  root only, and in one step. The command format gives a file the canonical
  form.

  Scenario: A dictionary folder that is a link out of the workspace gets no file
    Given the folder "/tmp/elsewhere" exists
    And ".mission-control/dictionary" is a link to "/tmp/elsewhere"
    When I run "mission-control dictionary add 'Stage' --definition 'A place.'"
    Then the exit code is 1
    And nothing is at "/tmp/elsewhere/local.ttl"
    And standard output is empty
    And standard error mentions ".mission-control/dictionary"
    And standard error mentions "outside the workspace root"

  Scenario: A dictionary file that is a link out of the workspace is not changed
    Given the file "/outside/local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And ".mission-control/dictionary/local.ttl" is a link to "/outside/local.ttl"
    When I run "mission-control dictionary add 'Gate' --definition 'A check on a transition.'"
    Then the exit code is 1
    And the command changed no file
    And standard error mentions "local.ttl"

  Scenario: A link without a target is replaced, and nothing is written outside the workspace
    Given the folder "/outside" exists
    And ".mission-control/dictionary/local.ttl" is a link to "/outside/new.ttl"
    When I run "mission-control dictionary add 'Gate' --definition 'A check on a transition.'"
    Then nothing is at "/outside/new.ttl"

  Scenario: A subfolder that is a link out of the workspace gets no file
    Given the folder "/outside/kinds" exists
    And the folder ".mission-control/dictionary" exists
    And ".mission-control/dictionary/kinds" is a link to "/outside/kinds"
    When I run "mission-control dictionary add 'Runbook' --definition 'The steps of an operation.' --file kinds/operations.ttl"
    Then the exit code is 1
    And nothing is at "/outside/kinds/operations.ttl"
    And standard error mentions "Local Dictionary/kinds: skipped (outside the source root)"

  Scenario: A change of one concept changes only the lines of that concept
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

      local:work-item a skos:Concept ;
          skos:definition "A unit of work."@en ;
          skos:prefLabel "Work item"@en .
      """
    When I run "mission-control dictionary alias Stage 'workflow state'"
    Then the exit code is 0
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:definition "A check on a transition."@en ;
          skos:prefLabel "Gate"@en .

      local:stage a skos:Concept ;
          skos:altLabel "workflow state"@en ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .

      local:work-item a skos:Concept ;
          skos:definition "A unit of work."@en ;
          skos:prefLabel "Work item"@en .
      """

  # The text of the file is the text of the scenario `Add makes a concept in
  # English`, which runs on Linux.
  Scenario: Add writes the same bytes on Windows
    Given the machine runs Windows and the working directory is "C:\code\app"
    And the folder ".mission-control\dictionary" exists
    When I run "mission-control dictionary add 'Stage' --definition 'A place where a work item is.' --alt 'workflow state'"
    Then the exit code is 0
    And standard output is:
      """
      added  Stage  <https://mission-control.local/dict/stage>  .mission-control/dictionary/local.ttl
      """
    And the dictionary file "local.ttl" has no CR character
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:altLabel "workflow state"@en ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """

  Scenario: Format resolves a relative IRI against the base IRI of the file
    Given the dictionary file "terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .

      <#stage> a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary show"
    Then standard output is:
      """
      Stage  concept  current  <https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl#stage>
      """
    When I run "mission-control dictionary format terms.ttl"
    Then the exit code is 0
    And standard output is:
      """
      formatted  .mission-control/dictionary/terms.ttl
      """
    And the dictionary file "terms.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .

      <https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl#stage> a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary show"
    Then standard output is:
      """
      Stage  concept  current  <https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl#stage>
      """

  Scenario: A write command refuses a file with a comment
    Given the dictionary file "local.ttl":
      """
      # The terms of the project.
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary alias Stage 'workflow node'"
    Then the exit code is 1
    And the command changed no file
    And standard error is:
      """
      mission-control: .mission-control/dictionary/local.ttl is not in the canonical form. Run 'mission-control dictionary format' first. It removes the comments of the file
      """

  Scenario: A write command accepts CRLF line ends and writes LF line ends
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """
    And the dictionary file "local.ttl" has CRLF line ends
    When I run "mission-control dictionary alias Stage 'workflow node'"
    Then the exit code is 0
    And the dictionary file "local.ttl" has no CR character
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:altLabel "workflow node"@en ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """

  Scenario: A change that the file already has needs no canonical form
    Given the dictionary file "local.ttl":
      """
      # The terms of the project.
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en ;
          skos:altLabel "workflow node"@en .
      """
    When I run "mission-control dictionary alias Stage 'workflow node'"
    Then the exit code is 0
    And the command changed no file
    And standard output is:
      """
      unchanged  Stage  <https://mission-control.local/dict/stage>  .mission-control/dictionary/local.ttl
      """

  Scenario: Format gives the canonical form to a file that a person wrote
    Given the dictionary file "delivery-model.ttl":
      """
      # The delivery model of the project.
      @prefix delivery: <https://mission-control.local/ns/delivery#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .

      # A stage is a place.
      delivery:Stage rdfs:subClassOf delivery:Place ;
        rdfs:label "Stage"@en ;
        a rdfs:Class .

      delivery:Place a rdfs:Class ; rdfs:label "Place"@en .
      """
    When I run "mission-control dictionary format delivery-model.ttl"
    Then the exit code is 0
    And standard output is:
      """
      formatted  .mission-control/dictionary/delivery-model.ttl
      """
    And the dictionary file "delivery-model.ttl" is:
      """
      @prefix delivery: <https://mission-control.local/ns/delivery#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .

      delivery:Place a rdfs:Class ;
          rdfs:label "Place"@en .

      delivery:Stage a rdfs:Class ;
          rdfs:label "Stage"@en ;
          rdfs:subClassOf delivery:Place .
      """

  Scenario: Format changes no file that is in the canonical form
    Given the dictionary file "artifact-kinds.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:proposal a skos:Concept ;
          skos:prefLabel "Proposal"@en .
      """
    And the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary format"
    Then the exit code is 0
    And the command changed no file
    And standard output is:
      """
      unchanged  .mission-control/dictionary/artifact-kinds.ttl
      unchanged  .mission-control/dictionary/local.ttl
      """

  Scenario: Format deduplicates repeated noncanonical file arguments
    Given the dictionary file "local.ttl":
      """
      # Comment on local.
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ; skos:prefLabel "Stage"@en .
      """
    And the dictionary file "other.ttl":
      """
      # Comment on other.
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ; skos:prefLabel "Gate"@en .
      """
    When I run "mission-control dictionary format local.ttl local.ttl other.ttl local.ttl"
    Then the exit code is 0
    And standard output is:
      """
      formatted  .mission-control/dictionary/local.ttl
      formatted  .mission-control/dictionary/other.ttl
      """
    And standard error is empty
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And the dictionary file "other.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en .
      """

  Scenario: Format with --check names a file that is not in the canonical form and writes no file
    Given the dictionary file "artifact-kinds.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:proposal a skos:Concept ;
          skos:prefLabel "Proposal"@en .

      kind:design a skos:Concept ;
          skos:prefLabel "Design"@en .
      """
    And the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary format --check"
    Then the exit code is 1
    And the command changed no file
    And standard output is:
      """
      not canonical  .mission-control/dictionary/artifact-kinds.ttl
      unchanged  .mission-control/dictionary/local.ttl
      """
    And standard error is empty

  Scenario: Format with --check gives records and no error record in the JSONL format
    Given the dictionary file "artifact-kinds.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix kind: <https://mission-control.local/ns/artifact-kind#> .

      kind:proposal a skos:Concept ;
          skos:prefLabel "Proposal"@en .

      kind:design a skos:Concept ;
          skos:prefLabel "Design"@en .
      """
    When I run "mission-control dictionary format --check --format jsonl"
    Then the exit code is 1
    And standard output is:
      """
      {"v":"0.1.0","dictionary.write":{"file":".mission-control/dictionary/artifact-kinds.ttl","changed":false,"change":{"Format":{"canonical":false}}}}
      """
    And standard error is empty

  Scenario: Format with --check names a file with CRLF line ends
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And the dictionary file "local.ttl" has CRLF line ends
    When I run "mission-control dictionary format --check"
    Then the exit code is 1
    And the command changed no file
    And standard output is:
      """
      not canonical  .mission-control/dictionary/local.ttl
      """
    And standard error is empty

  Scenario: Format writes LF line ends for a file with CRLF line ends
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And the dictionary file "local.ttl" has CRLF line ends
    When I run "mission-control dictionary format"
    Then the exit code is 0
    And standard output is:
      """
      formatted  .mission-control/dictionary/local.ttl
      """
    And the dictionary file "local.ttl" has no CR character
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """

  Scenario: Format accepts a declaration that no statement uses and that has the name of a prefix of the dictionary
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <https://unused.example/> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a <http://www.w3.org/2004/02/skos/core#Concept> ;
          <http://www.w3.org/2004/02/skos/core#prefLabel> "Stage"@en .
      """
    When I run "mission-control dictionary format local.ttl"
    Then the exit code is 0
    And standard output is:
      """
      formatted  .mission-control/dictionary/local.ttl
      """
    And standard error is empty
    And the dictionary file "local.ttl" is:
      """
      @prefix local: <https://mission-control.local/dict/> .
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """

  Scenario: The file that format wrote for an unused declaration is in the canonical form
    Given the dictionary file "local.ttl":
      """
      @prefix local: <https://mission-control.local/dict/> .
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary format --check"
    Then the exit code is 0
    And the command changed no file
    And standard output is:
      """
      unchanged  .mission-control/dictionary/local.ttl
      """

  Scenario: Format refuses a file that does not exist
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary format nothing.ttl"
    Then the exit code is 2
    And standard output is empty
    And standard error is:
      """
      mission-control: the local dictionary folder has no file 'nothing.ttl'
      Run 'mission-control dictionary format --help' for help.
      """

  Scenario: Format refuses a file path that leaves the folder
    Given the folder ".mission-control/dictionary" exists
    When I run "mission-control dictionary format ../notes.ttl"
    Then the exit code is 2
    And standard error mentions "../notes.ttl"

  Scenario: Format changes no file when a file has a syntax error
    Given the dictionary file "bad.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en
      """
    When I run "mission-control dictionary format bad.ttl"
    Then the exit code is 1
    And the command changed no file
    And standard error mentions "bad.ttl: Turtle parse error on line 5"

  Scenario: Format does not write an empty file
    Given the dictionary file "notes.ttl":
      """
      # A note for the next term.
      # No statement yet.
      """
    When I run "mission-control dictionary format notes.ttl"
    Then the exit code is 1
    And the command changed no file
    And standard error is:
      """
      mission-control: .mission-control/dictionary/notes.ttl has no statement
      """

  Scenario: A write that the system refuses keeps the old file
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And the system refuses each change of a file
    When I run "mission-control dictionary alias Stage 'workflow node'"
    Then the exit code is 1
    And the command changed no file
    And standard output is empty
    And standard error is:
      """
      mission-control: cannot write .mission-control/dictionary/local.ttl (Permission denied). The file is not changed
      """

  Scenario: A file that a second program changed during the command is kept
    Given the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And a second program writes the dictionary file "local.ttl" while the command runs:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary alias Stage 'workflow node'"
    Then the exit code is 1
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And standard error is:
      """
      mission-control: .mission-control/dictionary/local.ttl changed while the command ran, so the command did not replace it. Run the command again
      """

  Scenario: A new file that a second program made during the command is kept
    Given the folder ".mission-control/dictionary" exists
    And a second program makes the dictionary file "local.ttl" while the command runs:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en .
      """
    When I run "mission-control dictionary add 'Stage' --definition 'A place where a work item is.' --format jsonl"
    Then the exit code is 1
    And the dictionary file "local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en .
      """
    And the last line of standard output is an error record that mentions "exists now"
