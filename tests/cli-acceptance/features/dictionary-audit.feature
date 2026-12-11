Feature: Dictionary audit of Markdown files
  A user, a script or an agent finds each line of the Markdown files of a
  workspace that has a non-preferred label or the label of a deprecated term.
  A relative path starts at the workspace root.

  Background:
    Given the dictionary file "terms.ttl":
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

      local:sprint a skos:Concept ;
          owl:deprecated true ;
          skos:prefLabel "Sprint"@en .

      local:stage a skos:Concept ;
          skos:altLabel "workflow state"@en ;
          skos:prefLabel "Stage"@en .

      local:work-item a skos:Concept ;
          skos:altLabel "workflow item"@en ;
          skos:prefLabel "Work item"@en .
      """

  Scenario: A non-preferred label is a finding with the preferred term
    Given the file "docs/guides/web-ui.md" has the text "Each workflow state has a contract." in line 41
    When I run "mission-control dictionary audit docs/guides"
    Then the exit code is 1
    And standard output is:
      """
      docs/guides/web-ui.md:41: 'workflow state' is a non-preferred label. Use 'Stage'.
      1 finding in 1 file
      """
    And standard error is empty
    And the command called no server

  Scenario: A finding is a record in the JSONL format, and findings give no error record
    Given the file "docs/guides/web-ui.md" has the text "Each workflow state has a contract." in lines 3 and 90
    When I run "mission-control dictionary audit docs/guides --format jsonl"
    Then the exit code is 1
    And standard output is:
      """
      {"v":"0.1.0","dictionary.finding":{"file":"docs/guides/web-ui.md","line":3,"label":"workflow state","kind":"NonPreferred","iri":"https://mission-control.local/dict/stage","excerpt":"Each workflow state has a contract.","preferred":"Stage","preferred_iri":"https://mission-control.local/dict/stage"}}
      {"v":"0.1.0","dictionary.finding":{"file":"docs/guides/web-ui.md","line":90,"label":"workflow state","kind":"NonPreferred","iri":"https://mission-control.local/dict/stage","excerpt":"Each workflow state has a contract.","preferred":"Stage","preferred_iri":"https://mission-control.local/dict/stage"}}
      {"v":"0.1.0","dictionary.audit":{"files":1,"findings":2}}
      """
    And standard output has 0 "error" records
    And standard error is empty

  Scenario: A deprecated term with a replacement names the replacement
    Given the file "notes.md" has the text "A spec delta is a file." in line 7
    When I run "mission-control dictionary audit notes.md"
    Then the exit code is 1
    And standard output is:
      """
      notes.md:7: 'Spec Delta' is deprecated. Use 'Requirements specification'.
      1 finding in 1 file
      """

  Scenario: A deprecated term without a replacement names no preferred term
    Given the file "notes.md":
      """
      The sprint ends on Friday.
      """
    When I run "mission-control dictionary audit notes.md"
    Then the exit code is 1
    And standard output is:
      """
      notes.md:1: 'Sprint' is deprecated.
      1 finding in 1 file
      """

  Scenario: A line with the preferred label gives no finding
    Given the file "notes.md":
      """
      A stage, which older text names a workflow state, has a contract.
      """
    When I run "mission-control dictionary audit notes.md"
    Then the exit code is 0
    And standard output is:
      """
      0 findings in 1 file
      """
    And standard error is empty

  Scenario: The audit record counts each finding record, from the first line of a file
    Given the file "notes.md":
      """
      A workflow state on the first line.

      A workflow item after an empty line.
      The last line has a workflow state.
      """
    When I run "mission-control dictionary audit notes.md --format jsonl"
    Then the exit code is 1
    And standard output is:
      """
      {"v":"0.1.0","dictionary.finding":{"file":"notes.md","line":1,"label":"workflow state","kind":"NonPreferred","iri":"https://mission-control.local/dict/stage","excerpt":"A workflow state on the first line.","preferred":"Stage","preferred_iri":"https://mission-control.local/dict/stage"}}
      {"v":"0.1.0","dictionary.finding":{"file":"notes.md","line":3,"label":"workflow item","kind":"NonPreferred","iri":"https://mission-control.local/dict/work-item","excerpt":"A workflow item after an empty line.","preferred":"Work item","preferred_iri":"https://mission-control.local/dict/work-item"}}
      {"v":"0.1.0","dictionary.finding":{"file":"notes.md","line":4,"label":"workflow state","kind":"NonPreferred","iri":"https://mission-control.local/dict/stage","excerpt":"The last line has a workflow state.","preferred":"Stage","preferred_iri":"https://mission-control.local/dict/stage"}}
      {"v":"0.1.0","dictionary.audit":{"files":1,"findings":3}}
      """
    And standard output has 3 "dictionary.finding" records
    And standard error is empty

  Scenario: Each line with a label is a finding
    Given the file "notes.md" has the text "A workflow state." in lines 3 and 90
    When I run "mission-control dictionary audit notes.md"
    Then the exit code is 1
    And standard output is:
      """
      notes.md:3: 'workflow state' is a non-preferred label. Use 'Stage'.
      notes.md:90: 'workflow state' is a non-preferred label. Use 'Stage'.
      2 findings in 1 file
      """

  Scenario: The command reports the labels that the server reports for a document
    Given the file "openspec/changes/add-status/proposal.md":
      """
      ## Why

      Each workflow state has a contract.

      ## What Changes

      - A workflow item gets a status.
      """
    When I run "mission-control dictionary audit openspec/changes/add-status/proposal.md --format jsonl"
    Then the exit code is 1
    And the labels of the findings are "workflow state, workflow item"
    And the server reports the same labels for "openspec/changes/add-status/proposal.md"

  Scenario: A relative path starts at the workspace root, not at the working directory
    Given the file "/code/app/.mission-control/dictionary/terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:altLabel "workflow state"@en ;
          skos:prefLabel "Stage"@en .
      """
    And the file "/code/app/docs/guide.md":
      """
      A workflow state of the application.
      """
    And the file "/tmp/docs/other.md":
      """
      A workflow state of a different folder.
      """
    And the working directory is "/tmp"
    When I run "mission-control dictionary audit docs --root /code/app"
    Then the exit code is 1
    And standard output is:
      """
      docs/guide.md:1: 'workflow state' is a non-preferred label. Use 'Stage'.
      1 finding in 1 file
      """

  Scenario: A path that does not exist is a wrong use of the command
    When I run "mission-control dictionary audit nothing-here"
    Then the exit code is 2
    And standard output is empty
    And standard error is:
      """
      mission-control: 'nothing-here' does not exist. A relative path starts at the workspace root
      Run 'mission-control dictionary audit --help' for help.
      """

  Scenario: An audit needs a path
    When I run "mission-control dictionary audit"
    Then the exit code is 2
    And standard output is empty
    And standard error mentions "PATH"

  Scenario: A path that is a link out of the workspace is a wrong use of the command
    Given the file "/outside/docs/guide.md":
      """
      A workflow state of a different folder.
      """
    And "docs" is a link to "/outside/docs"
    When I run "mission-control dictionary audit docs"
    Then the exit code is 2
    And standard output is empty
    And standard error is:
      """
      mission-control: 'docs' is outside the workspace root
      Run 'mission-control dictionary audit --help' for help.
      """

  Scenario: A path outside the workspace root is a wrong use of the command
    Given the file "/outside/docs/guide.md":
      """
      A workflow state of a different folder.
      """
    When I run "mission-control dictionary audit /outside/docs"
    Then the exit code is 2
    And standard output is empty
    And standard error mentions "'/outside/docs' is outside the workspace root"

  Scenario: A hidden folder can be a path, and the walk skips the hidden entries below it
    Given the file ".agents/skills/review/SKILL.md":
      """
      Check each workflow state.
      """
    And the file ".agents/skills/.cache/copy.md":
      """
      Check each workflow state.
      """
    When I run "mission-control dictionary audit .agents/skills"
    Then the exit code is 1
    And standard output is:
      """
      .agents/skills/review/SKILL.md:1: 'workflow state' is a non-preferred label. Use 'Stage'.
      1 finding in 1 file
      """

  Scenario: The walk skips the folders of tools and reads a Markdown name with capital letters
    Given the file "docs/README.MD":
      """
      A workflow state.
      """
    And the file "docs/node_modules/pkg/readme.md":
      """
      A workflow state.
      """
    And the file "docs/_build/out.md":
      """
      A workflow state.
      """
    And the file "docs/target/out.md":
      """
      A workflow state.
      """
    And the file "docs/.draft.md":
      """
      A workflow state.
      """
    And the file "docs/notes.txt":
      """
      A workflow state.
      """
    When I run "mission-control dictionary audit docs"
    Then the exit code is 1
    And standard output is:
      """
      docs/README.MD:1: 'workflow state' is a non-preferred label. Use 'Stage'.
      1 finding in 1 file
      """

  Scenario: A linked file below a path is not read, and the audit reports the other files
    Given the file "docs/guides/web-ui.md":
      """
      Each workflow state has a contract.
      """
    And the file "/etc/secret.md":
      """
      The workflow state of a secret.
      """
    And "docs/guides/secret.md" is a link to "/etc/secret.md"
    When I run "mission-control dictionary audit docs"
    Then the exit code is 1
    And standard output is:
      """
      docs/guides/web-ui.md:1: 'workflow state' is a non-preferred label. Use 'Stage'.
      1 finding in 1 file
      """
    And standard error mentions "docs/guides/secret.md"
    And standard error mentions "outside the workspace root"

  Scenario: A problem of the walk is a record in the JSONL format
    Given the file "docs/guides/web-ui.md":
      """
      Each workflow state has a contract.
      """
    And the file "/etc/secret.md":
      """
      The workflow state of a secret.
      """
    And "docs/guides/secret.md" is a link to "/etc/secret.md"
    When I run "mission-control dictionary audit docs --format jsonl"
    Then the exit code is 1
    And standard output has 1 "dictionary.problem" records
    And standard output has 1 "dictionary.finding" records
    And standard output has 1 "dictionary.audit" records
    And the last line of standard output is an error record that mentions "docs/guides/secret.md"

  Scenario: A linked folder below a path gives one problem
    Given the file "docs/guide.md":
      """
      A stage has a contract.
      """
    And the file "/outside/shared/one.md":
      """
      A workflow state.
      """
    And the file "/outside/shared/two.md":
      """
      A workflow state.
      """
    And "docs/shared" is a link to "/outside/shared"
    When I run "mission-control dictionary audit docs --format jsonl"
    Then the exit code is 1
    And standard output has 1 "dictionary.problem" records
    And standard output has 0 "dictionary.finding" records
    And standard output mentions "docs/shared"

  Scenario: An audit of clean files exits with 0
    Given the folder "docs/guides" has 12 Markdown files without a label
    When I run "mission-control dictionary audit docs/guides"
    Then the exit code is 0
    And standard output is:
      """
      0 findings in 12 files
      """
    And standard error is empty

  Scenario: An audit that reads no Markdown file fails
    Given the file "assets/logo.svg":
      """
      <svg xmlns="http://www.w3.org/2000/svg"/>
      """
    When I run "mission-control dictionary audit assets"
    Then the exit code is 1
    And standard output is:
      """
      0 findings in 0 files
      """
    And standard error is:
      """
      mission-control: the audit read no Markdown file
      """

  Scenario: A file that the system refuses to read fails the audit after the other files
    Given the file "docs/guides/web-ui.md":
      """
      Each workflow state has a contract.
      """
    And the file "docs/guides/secret.md":
      """
      A workflow state.
      """
    And the system refuses the read of "docs/guides/secret.md"
    When I run "mission-control dictionary audit docs"
    Then the exit code is 1
    And standard output is:
      """
      docs/guides/web-ui.md:1: 'workflow state' is a non-preferred label. Use 'Stage'.
      1 finding in 1 file
      """
    And standard error mentions "docs/guides/secret.md"
    And standard error mentions "Permission denied"

  Scenario: A finding line on Windows has / between the names
    Given the machine runs Windows and the working directory is "C:\code\app"
    And the file ".mission-control\dictionary\terms.ttl":
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix local: <https://mission-control.local/dict/> .

      local:stage a skos:Concept ;
          skos:altLabel "workflow state"@en ;
          skos:prefLabel "Stage"@en .
      """
    And the file "docs\guides\web-ui.md" has the text "Each workflow state has a contract." in line 41
    When I run "mission-control dictionary audit docs\guides"
    Then the exit code is 1
    And standard output is:
      """
      docs/guides/web-ui.md:41: 'workflow state' is a non-preferred label. Use 'Stage'.
      1 finding in 1 file
      """
