Feature: Extension checks of a rule pack
  A rule of a rule pack can ask an extension for its findings. Each scenario has the name of
  its scenario in the capability okf/extension-checks. The last seven scenarios have the names
  of the new scenarios of okf/rule-packs and okf/validation. A test double is the call port of
  the extension team-checks. Its guest is the guest of the example when a scenario names no
  other guest: for a target that starts with the open ticket PAY-1042 it gives a finding with a
  hint and 2 points, and for a target that starts with no ticket it gives a finding without
  points.

  The rule pack of the example is rules/notes.yaml of the policy root. Its classifier gives
  each paragraph of a release note the type Fix. Its rule release-note-fix-has-ticket has the
  severity warning, the weight 8, the selector { type: Release Note, part: { type: Fix } } and
  the check extension: team-checks. The release note of the example has the part 0.0 on line 6,
  "PAY-1042 No crash on start.", and the part 0.1 on line 8, "Faster start of the app.". In the
  long release note the part 0.0 has the lines 6 to 9.

  A step gives a finding as one line of text: the severity, the subject, the line, the part,
  the message, the hint and the points, with - for a value that the finding does not have.

  Scenario: Rule of the example
    When the rule pack of the example is parsed
    Then the pack has the rule "release-note-fix-has-ticket" with an extension check that names "team-checks"

  Scenario: Extension check and a Rego check
    When the rule pack "rules/notes.yaml" is parsed:
      """
      pack: team-notes
      rules:
        - name: release-note-fix-has-ticket
          select: { type: Release Note }
          extension: team-checks
          rego: |
            package notes
            deny contains "no"
      """
    Then the parse raises an error that names "`release-note-fix-has-ticket`" and "more than one check"

  Scenario: Value that is not an extension name
    When the rule pack "rules/notes.yaml" is parsed:
      """
      pack: team-notes
      rules:
        - name: release-note-fix-has-ticket
          select: { type: Release Note }
          extension: Team Checks
      """
    Then the parse raises an error that names "`release-note-fix-has-ticket`" and "`extension`"

  Scenario: Program without a host
    Given the extension "team-checks" is unavailable because the program has no host
    And the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          match: { kind: paragraph }
          assert: { type: Fix }
      rules:
        - name: release-note-fix-has-ticket
          severity: warn
          weight: "8"
          select: { type: Release Note, part: { type: Fix } }
          extension: team-checks
        - name: note-needs-owner
          severity: warn
          select: { type: Release Note }
          require: { fields: [owner] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the report has 1 findings of the rule "extension-unavailable"
    And each finding of the rule "extension-unavailable" names "team-checks"
    And the report has 0 findings of the rule "release-note-fix-has-ticket"
    And the extension got 0 requests
    # The library ran the other rule of the plan.
    And the report has 1 findings of the rule "note-needs-owner"

  Scenario: Rule that the configuration turns off
    Given the rule pack of the example
    And the configuration turns off the rule "release-note-fix-has-ticket"
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule plan uses no extension
    And the report has 0 findings of the rule "extension-unavailable"
    And the extension got 0 requests
    And the rule plan made 0 call ports

  Scenario: Document with two selected parts
    Given the rule pack of the example
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the extension got 1 requests
    And each call of the extension is a call of the export "check_v1"
    And the rule plan uses the extension "team-checks"
    And the report has 2 findings of the rule "release-note-fix-has-ticket"

  Scenario: Document without a selected part
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0", "message": "seen" }] }
      """
    And the document "releases/1.5.md" of the bundle "notes":
      """
      ---
      type: Release Note
      ---
      ## Fixes
      """
    When the knowledge is validated
    Then the extension got 0 requests
    And the report has 0 findings of the rule "release-note-fix-has-ticket"

  Scenario: Document that the selector does not match
    Given the rule pack of the example
    And the document "decisions/1.md" of the bundle "notes":
      """
      ---
      type: Decision
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    When the knowledge is validated
    Then the extension got 0 requests
    And the report has 0 findings of the rule "release-note-fix-has-ticket"

  Scenario: Plan of one bundle and a knowledge of five bundles
    Given the rule pack of the example
    And the scope of the rule plan is the bundle "ops"
    And the bundles "api, design, notes, ops, web" each have the release note of the example at "releases/1.5.md"
    When the knowledge is validated
    Then the extension got 1 requests
    And the rule plan made 1 call ports
    And the findings of the rule "release-note-fix-has-ticket" are:
      """
      warning ops:/releases/1.5.md line 6 part 0.0: PAY-1042 is still open | Close the ticket or move the fix. | 2
      warning ops:/releases/1.5.md line 8 part 0.1: the fix names no ticket | - | -
      """

  Scenario: Two validations
    Given the rule pack of the example
    # The knowledge gets the release notes in an order that is not the order of their paths.
    And the release note "releases/1.6.md" of the bundle "notes" with the ticket "PAY-3003"
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-1001"
    And the release note "releases/1.5.md" of the bundle "notes" with the ticket "PAY-2002"
    When the knowledge is validated
    And the knowledge is validated
    Then the extension got the requests for the tickets "PAY-1001, PAY-2002, PAY-3003, PAY-1001, PAY-2002, PAY-3003"
    And the records of the requests of the two validations are equal

  Scenario: Guest that keeps the facts of a bundle
    Given the guest counts its requests
    And the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      rules:
        - name: root-rule
          select: { type: Release Note }
          extension: team-checks
      """
    And the rule pack "ops/rules/notes.yaml" of the bundle "ops":
      """
      pack: ops-notes
      rules:
        - name: ops-rule
          select: { type: Release Note }
          extension: team-checks
      """
    And the release note of the example at "releases/1.4.md" of the bundle "ops"
    And the release note of the example at "releases/1.5.md" of the bundle "ops"
    When the knowledge is validated
    Then the extension got 4 requests
    # Each rule layer has its own call port, so each count starts from zero.
    And the rule plan made 2 call ports
    And the findings of the rule "root-rule" have the messages "0, 1"
    And the findings of the rule "ops-rule" have the messages "0, 1"

  Scenario: Request of the example
    Given the rule pack of the example
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the extension got 1 requests
    And each request has only the keys "rule, targets, view"
    And each request names the rule "release-note-fix-has-ticket"
    And each request has the targets "0.0, 0.1"
    And the view of each request has only the keys "lines, parts, ranges, resource"
    And each request has the fact type Fix only on the parts "0.0, 0.1"
    And each request has the text "PAY-1042 No crash on start."

  Scenario: Rule without a part selector
    Given the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      rules:
        - name: note-check
          select: { type: Release Note }
          extension: team-checks
      """
    And the guest gives the reply:
      """
      { "findings": [] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the extension got 1 requests
    And each request has only the keys "rule, view"
    And no request has the text "targets"

  Scenario: Fact that the rule does not count
    Given the rule pack of the example
    And the rule pack "ops/rules/notes.yaml" of the bundle "ops":
      """
      pack: ops-notes
      classify:
        - name: ops-sections
          match: { kind: section }
          assert: { type: Fix }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "ops"
    When the knowledge is validated
    # The classifier of the bundle gave the section its fact, so the scenario does not pass
    # without it.
    Then the full view of "releases/1.5.md" in the bundle "ops" has the fact "0 type=Fix"
    And the extension got 1 requests
    And each request has the targets "0.0, 0.1"
    And each request has the fact type Fix only on the parts "0.0, 0.1"

  Scenario: Problem fact of a classifier
    Given the guest fails each request of a classifier with the guest error "ticket table is absent"
    And the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          match: { kind: paragraph }
          assert: { type: Fix }
        - name: note-facts
          in: { type: Release Note }
          extension: team-checks
      rules:
        - name: release-note-fix-has-ticket
          severity: warn
          weight: "8"
          select: { type: Release Note, part: { type: Fix } }
          extension: team-checks
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the extension got 1 requests of a check
    And no request of a check has the text "classifier-problem"
    And the full view of "releases/1.5.md" in the bundle "notes" has 1 problems of a classifier

  # The unit tests of the library run this scenario on the four targets. This suite runs on
  # the native and the JavaScript targets.
  Scenario: Line with a surrogate that is not in a pair
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [] }
      """
    And the release note "releases/1.5.md" of the bundle "notes" has a surrogate that is not in a pair in a line
    When the knowledge is validated
    Then the extension got 1 requests
    And each request is valid UTF-8
    And each request has the character U+FFFD 1 times

  Scenario: Equal documents at two paths
    Given the rule pack of the example
    And the release note of the example at "releases/1.4.md" of the bundle "notes"
    And the release note of the example at "archive/1.4.md" of the bundle "notes"
    When the knowledge is validated
    Then the extension got 2 requests
    And the requests have equal bytes
    And no request has the text "1.4.md"
    And no request has the text "archive"
    And no request has the text "notes"
    And no request has the text "weight"
    And no request has the text "origin"

  Scenario: Weight that a bundle layer sets
    Given the rule pack of the example
    And the bundle layer of "design" sets the weight of the rule "release-note-fix-has-ticket" to "4"
    And the release note of the example at "releases/1.4.md" of the bundle "design"
    And the release note of the example at "releases/1.4.md" of the bundle "ops"
    When the knowledge is validated
    Then the rule plan gives the rule "release-note-fix-has-ticket" the weight "4"
    And the extension got 2 requests
    And the requests have equal bytes

  Scenario: Reply of the example
    Given the rule pack of the example
    And the guest gives the reply:
      """
      {
        "findings": [
          { "part": "0.0", "message": "PAY-1042 is still open", "hint": "Close the ticket or move the fix.", "points": "2" },
          { "part": "0.1", "message": "the fix names no ticket" }
        ]
      }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "release-note-fix-has-ticket" are:
      """
      warning notes:/releases/1.5.md line 6 part 0.0: PAY-1042 is still open | Close the ticket or move the fix. | 2
      warning notes:/releases/1.5.md line 8 part 0.1: the fix names no ticket | - | -
      """

  Scenario: Reply without a finding
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the extension got 1 requests
    And the report has 0 findings of the rule "release-note-fix-has-ticket"

  Scenario: Severity of the rule
    Given the rule pack of the example
    And the configuration sets the severity of the rule "release-note-fix-has-ticket" to error
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "release-note-fix-has-ticket" are:
      """
      error notes:/releases/1.5.md line 6 part 0.0: PAY-1042 is still open | Close the ticket or move the fix. | 2
      error notes:/releases/1.5.md line 8 part 0.1: the fix names no ticket | - | -
      """

  Scenario: Line inside a part
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "line": 8, "message": "the disk is not a cause" }] }
      """
    And the long release note at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "release-note-fix-has-ticket" are:
      """
      warning notes:/releases/1.5.md line 8 part 0.0: the disk is not a cause | - | -
      """

  Scenario: Finding on a document
    Given the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      rules:
        - name: release-note-fix-has-ticket
          severity: warn
          select: { type: Release Note }
          extension: team-checks
      """
    And the guest gives the reply:
      """
      { "findings": [{ "message": "the note has no date" }] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "release-note-fix-has-ticket" are:
      """
      warning notes:/releases/1.5.md line - part -: the note has no date | - | -
      """

  Scenario: Two equal finding objects
    Given the rule pack of the example
    And the guest gives the reply:
      """
      {
        "findings": [
          { "part": "0.0", "message": "PAY-1042 is still open", "points": "2" },
          { "part": "0.0", "line": 6, "message": "PAY-1042 is still open", "points": "2" }
        ]
      }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "release-note-fix-has-ticket" are:
      """
      warning notes:/releases/1.5.md line 6 part 0.0: PAY-1042 is still open | - | 2
      """

  Scenario: Two findings that differ only in the hint
    Given the rule pack of the example
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated with the reply:
      """
      {
        "findings": [
          { "part": "0.0", "line": 6, "message": "m", "hint": "a" },
          { "part": "0.0", "line": 6, "message": "m", "hint": "b" }
        ]
      }
      """
    And the knowledge is validated with the reply:
      """
      {
        "findings": [
          { "part": "0.0", "line": 6, "message": "m", "hint": "b" },
          { "part": "0.0", "line": 6, "message": "m", "hint": "a" }
        ]
      }
      """
    Then the reports of the two validations are equal
    And the findings of the rule "release-note-fix-has-ticket" are:
      """
      warning notes:/releases/1.5.md line 6 part 0.0: m | a | -
      warning notes:/releases/1.5.md line 6 part 0.0: m | b | -
      """

  Scenario: One finding object that is not valid
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "message": "ok" }, { "part": "0.1", "message": "" }] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 1 is not valid: the value of `message` is empty" for "releases/1.5.md" in the bundle "notes"

  Scenario: Second key in the reply
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [], "score": 90 }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the reply has the key `score`, which the contract does not have" for "releases/1.5.md" in the bundle "notes"

  # The unit tests of the library run this scenario on the four targets.
  Scenario: Reply that is nested too deep
    Given the rule pack of the example
    And the guest gives findings that are nested 2000000 levels deep
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only one failure, which names "128"

  Scenario: Part that is not a target
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.2", "message": "m" }] }
      """
    # The code block is the part 0.2. It is not a paragraph, so it is not a fix.
    And the document "releases/1.5.md" of the bundle "notes":
      """
      ---
      type: Release Note
      ---
      ## Fixes

      PAY-1042 No crash on start.

      Faster start of the app.

      ```
      mission-control kb validate
      ```
      """
    When the knowledge is validated
    Then each request has the targets "0.0, 0.1"
    And the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 0 is not valid: the value of `part` is `0.2`, which is not a target of the request" for "releases/1.5.md" in the bundle "notes"

  Scenario: Points as a number
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "message": "m", "points": 2 }] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 0 is not valid: the value of `points` is not a text" for "releases/1.5.md" in the bundle "notes"

  Scenario: Points above the limit of a points value
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "message": "m", "points": "250" }] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 0 is not valid: the value of `points` is not a points value: `250`" for "releases/1.5.md" in the bundle "notes"

  Scenario: Severity in a reply
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "message": "m", "severity": "info" }] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 0 is not valid: it has the key `severity`, which the contract does not have" for "releases/1.5.md" in the bundle "notes"

  Scenario: Line for a part in a named scheme
    Given a provider gives each document one part with a selector in the scheme "office.selector/1"
    And the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: sheet-clause
          in: { type: Sheet }
          match: { kind: clause }
          assert: { type: Clause }
      rules:
        - name: release-note-fix-has-ticket
          select: { type: Sheet, part: { type: Clause } }
          extension: team-checks
      """
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0", "line": 2, "message": "m" }] }
      """
    And the document "sheets/1.md" of the bundle "notes":
      """
      ---
      type: Sheet
      ---
      a
      b
      """
    When the knowledge is validated
    Then the extension got 1 requests
    And each request has the targets "0"
    And the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 0 is not valid: it has the key `line`, and the part `0` has a selector in a named scheme, so it has no lines" for "sheets/1.md" in the bundle "notes"

  # The message has a line break, so the output of `kb validate` would have a second line
  # that looks like a finding.
  Scenario: Message with a line break
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "message": "ok\nerror: the build failed" }] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 0 is not valid: the value of `message` has a control character" for "releases/1.5.md" in the bundle "notes"

  Scenario: Hint with an escape character
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "message": "m", "hint": "a\u001b[2Jb" }] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 0 is not valid: the value of `hint` has a control character" for "releases/1.5.md" in the bundle "notes"

  Scenario: Message of 2000 code points outside the basic plane
    Given the rule pack of the example
    And the guest gives for the part "0.0" a message of 2000 times the code point U+1F600
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the one finding of the rule "release-note-fix-has-ticket" is a warning with a message of 2000 code points

  Scenario: Too many finding objects
    Given the rule pack of the example
    And the guest gives 10001 finding objects for the part "0.0"
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the reply has 10001 findings, which exceeds the limit of 10000 findings" for "releases/1.5.md" in the bundle "notes"

  Scenario: Sixty-fifth rule
    Given the rule pack "rules/many.yaml" of the policy root has 64 rules with an extension check for release notes
    And the rule pack "ops/rules/more.yaml" of the bundle "ops":
      """
      pack: ops-more
      rules:
        - name: one-more
          select: { type: Release Note }
          extension: team-checks
      """
    And the guest gives the reply:
      """
      { "findings": [{ "message": "seen" }] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "ops"
    When the knowledge is validated
    Then the report has 1 findings of the rule "rule-pack-invalid"
    And each finding of the rule "rule-pack-invalid" names "ops/rules/more.yaml"
    And each finding of the rule "rule-pack-invalid" names "the limit of 64 extension checks"
    # The 64 rules of the policy root ran for the one release note.
    And the extension got 64 requests
    And the report has 1 findings of the rule "note-63"
    And the report has 0 findings of the rule "one-more"

  Scenario: Instruction limit for one document
    Given the rule pack of the example
    And the call of the guest reaches the instruction limit for a request with the text "PAY-9999"
    And the release note "releases/1.4.md" of the bundle "notes" with the ticket "PAY-9999"
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "release-note-fix-has-ticket" are:
      """
      error pack rules/notes.yaml line - part -: /releases/1.4.md in the bundle notes: extension team-checks: the call reached the instruction limit | - | -
      warning notes:/releases/1.5.md line 6 part 0.0: PAY-1042 is still open | Close the ticket or move the fix. | 2
      warning notes:/releases/1.5.md line 8 part 0.1: the fix names no ticket | - | -
      """
    And the report has 0 findings of the rule "extension-stopped"

  Scenario: Error of the guest
    Given the rule pack of the example
    And each call of the guest ends with the guest error "ticket table is absent"
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "it reported the error: ticket table is absent" for "releases/1.5.md" in the bundle "notes"

  Scenario: Failure of a scoring rule in a scorecard
    Given the rule pack of the example
    And each call of the guest ends with the guest error "ticket table is absent"
    And 10 release notes of the bundle "notes"
    When the scorecards of the release notes are made
    Then the report has 10 findings of the rule "release-note-fix-has-ticket"
    And each of the 10 scorecards has no finding with points and the score 100 for each of its 2 parts
    And each of the 10 scorecards has one rule problem of "release-note-fix-has-ticket" on "rules/notes.yaml" for 10 findings

  Scenario: Stop after four failed calls
    Given the rule pack of the example
    And each call of the guest reaches the instruction limit
    And 500 release notes of the bundle "notes"
    When the knowledge is validated
    Then the report has 4 findings of the rule "release-note-fix-has-ticket"
    And each finding of the rule "release-note-fix-has-ticket" names "the call reached the instruction limit"
    And the report has 1 findings of the rule "extension-stopped"
    And each finding of the rule "extension-stopped" names "team-checks"
    # The plan asks the port before it writes a request.
    And the extension got 4 requests

  # The new scenarios of the capability okf/rule-packs.

  Scenario: Extension check on parts
    Given the rule pack of the example
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the report has 0 findings of the rule "rule-pack-invalid"
    And each request has the targets "0.0, 0.1"

  Scenario: Line where a requirement starts
    Given the rule pack "rules/specs.yaml" of the policy root:
      """
      pack: team-specs
      classify:
        - name: spec-requirement
          in: { type: Requirements Specification }
          match: { kind: section, level: 3, title: "Requirement: {name}" }
          assert: { type: Requirement, name: "{name}" }
      rules:
        - name: requirement-needs-scenario
          severity: warn
          select: { type: Requirements Specification, part: { type: Requirement, name: Score floor } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    # The requirement `Score floor` starts on line 12 and ends on line 20.
    And the document "specs/scoring.md" of the bundle "notes":
      """
      ---
      type: Requirements Specification
      ---
      # Spec Delta

      ## ADDED Requirements

      ### Requirement: Grade bands

      The library SHALL give each score a grade band.

      ### Requirement: Score floor

      The library SHALL keep each score
      at zero or above.

      A score has a floor:

      - zero
      - or above
      """
    When the knowledge is validated
    Then the report has 1 findings of the rule "requirement-needs-scenario"
    And the findings of the rule "requirement-needs-scenario" have the lines "12"

  Scenario: Line that an extension check gives
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "line": 8, "message": "m" }] }
      """
    And the long release note at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "release-note-fix-has-ticket" are:
      """
      warning notes:/releases/1.5.md line 8 part 0.0: m | - | -
      """

  Scenario: Line outside the part
    Given the rule pack of the example
    And the guest gives the reply:
      """
      { "findings": [{ "part": "0.0", "line": 12, "message": "m" }] }
      """
    And the long release note at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the rule "release-note-fix-has-ticket" reports only the failure "the finding object at index 0 is not valid: the value of `line` is 12, and the part `0.0` has the lines 6 to 9" for "releases/1.5.md" in the bundle "notes"

  # The new scenarios of the capability okf/validation.

  Scenario: Finding with points
    Given the rule pack "rules/notes.yaml" of the policy root:
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          match: { kind: paragraph }
          assert: { type: Fix }
      rules:
        - name: release-note-fix-has-ticket
          severity: warn
          weight: "8"
          select: { type: Release Note, part: { type: Fix } }
          extension: team-checks
        - name: note-needs-owner
          severity: warn
          weight: "8"
          select: { type: Release Note }
          require: { fields: [owner] }
      """
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "release-note-fix-has-ticket" have the points "2, -"
    And the findings of the rule "note-needs-owner" have the points "-"

  Scenario: Findings that differ only in the hint
    Given a rule "hints-a-b" that reports on line 6 of each release note the findings "hint=a, hint=b"
    And a rule "hints-b-a" that reports on line 6 of each release note the findings "hint=b, hint=a"
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "hints-a-b" have the hints "a, b"
    And the findings of the rule "hints-b-a" have the hints "a, b"

  Scenario: Findings that differ only in the points
    Given a rule "points-first" that reports on line 6 of each release note the findings "points=2, plain"
    And a rule "points-last" that reports on line 6 of each release note the findings "plain, points=2"
    And the release note of the example at "releases/1.5.md" of the bundle "notes"
    When the knowledge is validated
    Then the findings of the rule "points-first" have the points "-, 2"
    And the findings of the rule "points-last" have the points "-, 2"
