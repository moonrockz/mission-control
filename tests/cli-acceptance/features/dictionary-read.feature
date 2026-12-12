Feature: Dictionary commands read the Data Dictionary without a server
  A user, a script or an agent reads the terms of the Data Dictionary of a
  workspace from the files on the disk. The workspace root is the working
  directory, or the folder of --root.

  # The rows are in the order of the characters of the labels, so a longer
  # label can be first.
  Scenario: Show lists the terms and starts no server
    Given the dictionary file "terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en ;
          skos:altLabel "workflow state"@en ;
          skos:definition "A place where a work item is."@en .

      local:Gate a rdfs:Class ;
          rdfs:label "Gate"@en .

      local:artifact-kind a skos:Concept ;
          skos:prefLabel "Artifact kind"@en .
      """
    When I run "mission-control dictionary show"
    Then the exit code is 0
    And standard output is:
      """
      Artifact kind  concept  current  <https://mission-control.local/dict/artifact-kind>
      Gate  class  current  <https://mission-control.local/dict/Gate>
      Stage  concept  current  <https://mission-control.local/dict/stage>
      """
    And standard error is empty
    And the command called no server

  Scenario: Show gives the intrinsic vocabulary on request
    Given the dictionary file "terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary show --intrinsic"
    Then the exit code is 0
    And standard output has the line "Stage  concept  current  <https://mission-control.local/dict/stage>"
    And standard output has the line "Product  class  current  <urn:mc:vocab#Product>"

  Scenario: Show on Windows
    Given the machine runs Windows and the working directory is "C:\code\app"
    And the file ".mission-control\dictionary\terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary show --format jsonl"
    Then the exit code is 0
    And standard output is:
      """
      {"v":"0.1.0","dictionary.term":{"iri":"https://mission-control.local/dict/stage","label":"Stage","kind":"Concept","deprecated":false,"alt_labels":[],"origin":"Local","graph":"urn:mc:dict:local","file":".mission-control/dictionary/terms.ttl"}}
      """

  Scenario: The working directory is the workspace root
    Given the file "/code/app/.mission-control/dictionary/terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And the working directory is "/code/app"
    When I run "mission-control dictionary show"
    Then the exit code is 0
    And standard output is:
      """
      Stage  concept  current  <https://mission-control.local/dict/stage>
      """

  Scenario: A command in a subfolder does not search the folders above
    Given the file "/code/app/.mission-control/dictionary/terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And the folder "/code/app/docs" exists
    And the working directory is "/code/app/docs"
    When I run "mission-control dictionary show"
    Then the exit code is 2
    And standard output is empty
    And standard error is:
      """
      mission-control: /code/app/docs has no folder .mission-control/dictionary. Give the workspace root with --root
      Run 'mission-control dictionary show --help' for help.
      """

  Scenario: The option --root gives the workspace root
    Given the file "/code/app/.mission-control/dictionary/terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And the folder "/tmp" exists
    And the working directory is "/tmp"
    When I run "mission-control dictionary show --root /code/app"
    Then the exit code is 0
    And standard output is:
      """
      Stage  concept  current  <https://mission-control.local/dict/stage>
      """

  Scenario: The first term of a workspace needs the option --root
    Given the folder "/code/app" exists
    When I run "mission-control dictionary add 'Stage' --definition 'A place where a work item is.' --root /code/app"
    Then the exit code is 0
    And standard output is:
      """
      added  Stage  <https://mission-control.local/dict/stage>  .mission-control/dictionary/local.ttl
      """
    And the file "/code/app/.mission-control/dictionary/local.ttl" is:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:definition "A place where a work item is."@en ;
          skos:prefLabel "Stage"@en .
      """

  Scenario: The first term without the option makes no folder
    When I run "mission-control dictionary add 'Stage' --definition 'A place where a work item is.'"
    Then the exit code is 2
    And standard error mentions "--root"
    And nothing is at ".mission-control"

  Scenario: The command gives the terms that the server gives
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
    And the dictionary file "terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary show --intrinsic --format jsonl"
    Then the exit code is 0
    And standard output mentions "https://example.org/glossary/ledger"
    And standard output mentions "https://mission-control.local/dict/stage"
    And the server gives the same terms for the workspace

  Scenario: A dictionary file that links out of the workspace gives no term
    Given the file "/outside/external.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .

      <https://example.org/secret> a skos:Concept ;
          skos:prefLabel "Secret term"@en .
      """
    And ".mission-control/dictionary/external.ttl" is a link to "/outside/external.ttl"
    And the dictionary file "terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary show"
    Then the exit code is 1
    And standard output is:
      """
      Stage  concept  current  <https://mission-control.local/dict/stage>
      """
    And standard error mentions "external.ttl"

  Scenario: A syntax error in one file does not hide the terms of the other files
    Given the dictionary file "good.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    And the dictionary file "bad.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en
      """
    When I run "mission-control dictionary show"
    Then the exit code is 1
    And standard output is:
      """
      Stage  concept  current  <https://mission-control.local/dict/stage>
      """
    And standard error mentions "bad.ttl"
    And standard error mentions "bad.ttl: Turtle parse error on line 5"
    And standard error mentions "the dictionary has 1 problem"

  Scenario: A problem of the load is a record in the JSONL format
    Given the dictionary file "bad.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en
      """
    When I run "mission-control dictionary show --format jsonl"
    Then the exit code is 1
    And standard output has 1 "dictionary.problem" records
    And the last line of standard output is an error record that mentions "the dictionary has 1 problem"

  Scenario: A command that writes changes no file when the load has a problem
    Given the dictionary file "bad.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:gate a skos:Concept ;
          skos:prefLabel "Gate"@en
      """
    When I run "mission-control dictionary add 'Gate' --definition 'A check on a transition.'"
    Then the exit code is 1
    And the command changed no file
    And standard error mentions "bad.ttl"
    And standard error mentions "so the command changes no file"

  Scenario: A failure is an error record in the JSONL format
    Given the dictionary file "terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary alias 'No Such Term' 'other name' --format jsonl"
    Then the exit code is 1
    And the last line of standard output is an error record that mentions "No Such Term"
    And standard error mentions "No Such Term"

  Scenario: Show gives one term by a non-preferred label
    Given the dictionary file "terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en ;
          skos:altLabel "workflow state"@en ;
          skos:definition "A place where a work item is."@en .
      """
    When I run "mission-control dictionary show 'Workflow State'"
    Then the exit code is 0
    And standard output is:
      """
      Stage  <https://mission-control.local/dict/stage>
        kind: concept
        state: current
        non-preferred labels: workflow state
        definition: A place where a work item is.
        source: .mission-control/dictionary/terms.ttl (local dictionary folder)
        turtle:
          @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
          @prefix local: <https://mission-control.local/dict/> .

          local:stage a skos:Concept ;
              skos:altLabel "workflow state"@en ;
              skos:definition "A place where a work item is."@en ;
              skos:prefLabel "Stage"@en .
      """

  Scenario: Show gives each term of a label that two schemes have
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
    When I run "mission-control dictionary show Proposal"
    Then the exit code is 0
    And standard output mentions "Proposal  <https://mission-control.local/ns/artifact-kind#proposal>"
    And standard output mentions "Proposal  <https://mission-control.local/ns/framework/openspec#proposal>"

  Scenario: Show of a term that the dictionary does not have
    Given the dictionary file "terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:prefLabel "Stage"@en .
      """
    When I run "mission-control dictionary show 'No Such Term'"
    Then the exit code is 1
    And standard output is empty
    And standard error is:
      """
      mission-control: no term of the dictionary matches 'No Such Term'
      """

  Scenario: Shared vocabulary and a local role have the same label
    Given the locked team vocabulary
    And the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <urn:local:role> a skos:Concept ; skos:prefLabel "Reviewer" .
      """
    When I run "mission-control dictionary show Reviewer"
    Then the exit code is 0
    And standard output mentions "team/policy@1.0.0 from policy (standards bundle)"
    And standard output mentions "https://mission-control.local/files/standards/team/policy/terms.ttl#Reviewer"
    And standard output mentions "urn:local:role"

  Scenario: A conflicting definition names both sources
    Given the locked team vocabulary
    And the dictionary file "local.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      <https://mission-control.local/files/standards/team/policy/terms.ttl#Reviewer> a skos:Concept ; skos:prefLabel "Reviewer" ; skos:definition "Different." .
      """
    When I run "mission-control dictionary show Reviewer"
    Then the exit code is 1
    And standard error mentions "conflicting definitions"
    And standard error mentions "team/policy@1.0.0"
    And standard error mentions "Local Dictionary"

  Scenario: A conflicting statement has no local type or label
    Given the locked team vocabulary
    And the dictionary file "local.ttl":
      """
      <https://mission-control.local/files/standards/team/policy/terms.ttl#Reviewer> <http://www.w3.org/2004/02/skos/core#definition> "Different."@en .
      """
    When I run "mission-control dictionary show Reviewer"
    Then the exit code is 1
    And standard error mentions "conflicting definitions"
    And standard error mentions "team/policy@1.0.0"
    And standard error mentions "Local Dictionary"

  Scenario: A consumer cannot edit a shared term
    Given the locked team vocabulary
    When I run "mission-control dictionary alias Reviewer 'my alias'"
    Then the exit code is 1
    And standard error mentions "not in the local dictionary"
