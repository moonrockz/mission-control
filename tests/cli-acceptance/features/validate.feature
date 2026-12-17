Feature: kb validate
  kb validate checks bundles, a set of documents or one document. Every rule
  reads the whole bundle; the targets choose which findings the command reports.

  Background:
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      * [Use TOML](/decisions/0002.md) - Use TOML
      """
    And the file "docs/decisions/0001.md":
      """
      ---
      type: Decision
      title: Use YAML
      description: Use YAML
      ---
      See [the intent](/intents/0009.md) and [the other](/decisions/0002.md).
      """
    And the file "docs/decisions/0002.md":
      """
      ---
      type: Decision
      title: Use TOML
      description: Use TOML
      tags: [platform]
      ---
      """
    And the file "rules/house.yaml":
      """
      pack: house
      rules:
        - name: decision-needs-context
          select: { type: Decision }
          section: Context
      """

  Scenario: Valid bundle
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings are "warn link-broken /decisions/0001.md"
    And the summary has 0 errors and 1 warnings for 3 documents, and "passes"
    And the exit code is 0

  Scenario: A paragraph link needs a list entry in the index
    Given the file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      See [Moonbase](products/moonbase/product.md).
      """
    And the file "kb/products/moonbase/product.md":
      """
      ---
      type: Product
      title: Moonbase
      description: Plan a mission.
      ---
      """
    When I run "mission-control kb validate kb --format text"
    Then standard output mentions "concept-not-indexed"
    And standard output mentions "/index.md"
    And standard output mentions "a list item that starts with a link"
    And standard output mentions "* [Moonbase](products/moonbase/product.md) - Plan a mission."
    And standard output does not mention "Plan a mission.)"
    And the exit code is 0

  Scenario: No target is the working directory
    When I run "mission-control kb validate --format jsonl"
    Then the summary has 0 errors and 1 warnings for 3 documents, and "passes"

  Scenario: Bundle with an error
    Given the file "old/index.md":
      """
      ---
      okf_version: "0.2"
      ---
      """
    And the file "old/a.md":
      """
      ---
      type: ""
      ---
      """
    When I run "mission-control kb validate old --format jsonl"
    Then the findings include "error concept-missing-type /a.md"
    And the exit code is 1

  Scenario: One document
    When I run "mission-control kb validate docs/decisions/0002.md --format jsonl"
    Then the findings are ""
    And the summary has 0 errors and 0 warnings for 1 documents, and "passes"

  Scenario: Broken link found from the target
    When I run "mission-control kb validate docs/decisions/0001.md --format jsonl"
    Then the findings are "warn link-broken /decisions/0001.md"

  Scenario: Path that does not exist
    When I run "mission-control kb validate nothing-here"
    Then the exit code is 2
    And standard error mentions "nothing-here"

  Scenario: Filter by type and by tag
    When I run "mission-control kb validate docs --select type=Decision --select tag=platform --format jsonl"
    Then the summary has 0 errors and 0 warnings for 1 documents, and "passes"

  Scenario: Findings piped back in
    Given standard input:
      """
      {"v":"0.1.0","finding":{"severity":"warn","rule":"link-broken","subject":"document","bundle":"docs","path":"/decisions/0001.md","message":"m"}}
      """
    When I run "mission-control kb validate --stdin --format jsonl"
    Then the findings are "warn link-broken /decisions/0001.md"
    And the summary has 0 errors and 1 warnings for 1 documents, and "passes"

  Scenario: Record without a document
    Given standard input:
      """
      {"v":"0.1.0","summary":{"errors":0,"warnings":0,"info":0,"fails":false,"checked":0}}
      """
    When I run "mission-control kb validate --stdin"
    Then the exit code is 2
    And standard error mentions "line 1"

  Scenario: Default depth and direction
    When I run "mission-control kb validate docs/decisions/0002.md --related --format jsonl"
    Then the summary has 0 errors and 1 warnings for 3 documents, and "passes"

  Scenario: Only dependents
    When I run "mission-control kb validate docs/decisions/0001.md --related --direction in --format jsonl"
    Then the summary has 0 errors and 1 warnings for 2 documents, and "passes"

  Scenario: Depth zero
    When I run "mission-control kb validate docs --related=0"
    Then the exit code is 2

  Scenario: Unknown direction
    When I run "mission-control kb validate docs --related --direction up"
    Then the exit code is 2
    And standard error mentions "up"

  Scenario: Rule pack
    When I run "mission-control kb validate docs --use rules/house.yaml --format jsonl"
    Then the findings include "warn decision-needs-context /decisions/0001.md"
    And the findings include "warn decision-needs-context /decisions/0002.md"

  Scenario: Standalone Rego policy
    Given the file "rules/decisions.rego":
      """
      package okf.decisions

      # METADATA
      # custom:
      #   okf:
      #     rule: decision-needs-tag
      #     severity: error
      deny_tag contains {"path": doc.path, "message": "decision needs at least one tag"} if {
        some doc in input.documents
        doc.type == "Decision"
        count(doc.tags) == 0
      }
      """
    When I run "mission-control kb validate docs --use rules/decisions.rego --format jsonl"
    Then the findings include "error decision-needs-tag /decisions/0001.md"
    And the findings do not include "error decision-needs-tag /decisions/0002.md"
    And the exit code is 1

  Scenario: A Rego rule source that does not exist
    When I run "mission-control kb validate docs --use rules/none.rego"
    Then the exit code is 2
    And standard error mentions "rules/none.rego"

  Scenario: A rule source that does not exist
    When I run "mission-control kb validate docs --use rules/none.yaml"
    Then the exit code is 2
    And standard error mentions "rules/none.yaml"

  Scenario: No rule sources
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings do not include "warn decision-needs-context /decisions/0001.md"

  Scenario: Invalid rule pack with a file target
    Given the file "rules/bad.yaml":
      """
      pack: bad
      rules:
        - name: Bad_Name
          section: Context
      """
    When I run "mission-control kb validate docs/decisions/0002.md --use rules/bad.yaml --format jsonl"
    Then the findings include "error rule-pack-invalid rules/bad.yaml"

  Scenario: Warning only
    When I run "mission-control kb validate docs"
    Then the exit code is 0

  Scenario: Warning only in strict mode
    When I run "mission-control kb validate docs --strict"
    Then the exit code is 1

  Scenario: Raise a severity
    When I run "mission-control kb validate docs --severity link-broken=error --format jsonl"
    Then the findings are "error link-broken /decisions/0001.md"
    And the exit code is 1

  Scenario: Unknown level
    When I run "mission-control kb validate docs --severity link-broken=loud"
    Then the exit code is 2
    And standard error mentions "loud"

  Scenario: Unknown command
    When I run "mission-control nope"
    Then the exit code is 2
    And standard error mentions "unknown command 'nope'"

  Scenario: Root rule reports field defined only by a bundle pack vocabulary
    Given the file "team-x/index.md":
      """
      ---
      okf_version: "0.3"
      title: Team X
      description: Team X docs
      x-mission-control:
        use: [.rules/vocab.yaml]
      ---
      * [Guide](/guide.md) - Guide
      """
    And the file "team-x/.rules/vocab.yaml":
      """
      pack: team-x-vocab
      vocabulary:
        - key: audience
          description: Target readers
      """
    And the file "team-x/guide.md":
      """
      ---
      type: Guide
      title: Guide
      description: Guide
      audience: developers
      ---
      # Guide
      """
    When I run "mission-control kb validate team-x --format jsonl"
    Then the findings include "info frontmatter-unknown-key /guide.md"
    And standard output mentions "audience"

  Scenario: Pack rule of policy root sees Change type from command-line openspec profile
    Given the file "mission-control.toml":
      """
      [kb]
      use = ["./rules/change-owner.yaml"]
      """
    And the file "rules/change-owner.yaml":
      """
      pack: change-owner
      rules:
        - name: change-needs-owner
          severity: error
          select: { type: Change }
          require: { fields: [owner] }
      """
    And the file "openspec/changes/add-status/proposal.md":
      """
      # Proposal

      Add status field.
      """
    When I run "mission-control kb validate openspec --use openspec --format jsonl"
    Then the findings include "error change-needs-owner /changes/add-status/proposal.md"
    And the exit code is 1

  Scenario Outline: Types that the workspace declares
    Given the file "mission-control.toml":
      """
      kb = { <settings> }
      """
    And the file ".mission-control/dictionary/types.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      @prefix acme: <https://acme.example/terms#> .
      acme:EnterpriseSuite rdfs:label "Enterprise Suite" ; rdfs:subClassOf mc:ProductSuite .
      """
    And the file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      * [Office](suite.md) - A suite
      """
    And the file "kb/suite.md":
      """
      ---
      type: Enterprise Suite
      title: Office
      description: A suite
      ---
      """
    When I run "mission-control kb validate kb --format jsonl <options>"
    Then the findings are "<findings>"

    Examples:
      | settings                                                             | options       | findings                                |
      | use = []                                                             |               |                                         |
      | use = ["product"]                                                    |               | error product-missing-charter /suite.md |
      | use = []                                                             | --use product | error product-missing-charter /suite.md |
      | use = ["product"], severity = { "product-missing-charter" = "warn" } |               | warn product-missing-charter /suite.md  |
      | use = ["product"], disable = ["product-missing-charter"]             |               |                                         |

  Scenario: A bundle outside a workspace has only its own types
    Given the absolute file "/shared/kb/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      * [Office](suite.md) - A suite
      * [Word](word.md) - A suite
      """
    And the absolute file "/shared/kb/types.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      <urn:acme:EnterpriseSuite> rdfs:label "Enterprise Suite" ; rdfs:subClassOf mc:ProductSuite .
      """
    And the absolute file "/shared/other/types.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      <urn:acme:OtherSuite> rdfs:label "Other Suite" ; rdfs:subClassOf mc:ProductSuite .
      """
    And the absolute file "/shared/kb/suite.md":
      """
      ---
      type: Enterprise Suite
      title: Office
      description: A suite
      ---
      """
    And the absolute file "/shared/kb/word.md":
      """
      ---
      type: Other Suite
      title: Word
      description: A suite
      ---
      """
    When I run "mission-control kb validate /shared/kb --use product --format jsonl"
    Then the findings are "error product-missing-charter /suite.md"

  Scenario: A dictionary file with a syntax error
    Given the file ".mission-control/dictionary/types.ttl":
      """
      @prefix mc: <urn:mc:vocab#> .
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      <urn:acme:EnterpriseSuite> rdfs:label "Enterprise Suite" ; rdfs:subClassOf mc:ProductSuite
      """
    When I run "mission-control kb validate docs --strict --format text"
    Then standard output mentions "warn declared-type-invalid: .mission-control/dictionary/types.ttl: Turtle parse error on line"
    And standard output mentions "The types that it declares are not known"
    And the exit code is 1

  Scenario: A circle of type declarations
    Given the file ".mission-control/dictionary/a.ttl":
      """
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      <urn:acme:A> rdfs:subClassOf <urn:acme:B> .
      """
    And the file ".mission-control/dictionary/b.ttl":
      """
      @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
      <urn:acme:B> rdfs:subClassOf <urn:acme:A> .
      """
    When I run "mission-control kb validate docs --format text"
    Then standard output mentions "warn declared-type-invalid: .mission-control/dictionary/a.ttl, .mission-control/dictionary/b.ttl: these classes are subclasses of each other: <urn:acme:A>, <urn:acme:B>"
    And the exit code is 0

  Scenario: A command for one bundle looks in the other bundles of the workspace
    Given the file "mission-control.toml":
      """
      kb = { use = ["planning"] }
      """
    And the file "kb/teams/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      * [Work intake](intake.md) - Work from outside
      * [Beta](beta.md) - A milestone
      """
    And the file "kb/teams/intake.md":
      """
      ---
      type: Workstream
      title: Work intake
      id: work-intake
      description: Work from outside
      ---
      """
    And the file "kb/teams/beta.md":
      """
      ---
      type: Milestone
      title: Beta
      id: beta
      description: A milestone
      archived: true
      ---
      """
    And the file "kb/plans/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      * [Beta](beta.md) - A milestone
      """
    And the file "kb/plans/beta.md":
      """
      ---
      type: Milestone
      title: Beta
      id: beta
      owner: Platform team
      workstream: ../teams/intake.md
      description: A milestone
      ---

      ## Conditions

      - One team uses it.
      """
    When I run "mission-control kb validate kb/plans --format jsonl"
    Then the findings are "warn planning-duplicate-id /beta.md"
    And the exit code is 0

  Scenario: A bundle has a rule pack at the path of the planning profile
    Given the file "kb/index.md":
      """
      ---
      okf_version: "0.3"
      x-mission-control:
        use: [planning]
      ---
      """
    And the file "kb/planning":
      """
      pack: house
      rules: []
      """
    When I run "mission-control kb validate kb --format text"
    Then standard output mentions "warn config-invalid: kb: `planning` is the built-in profile"
    And standard output mentions "Write `./planning` to use the file"
